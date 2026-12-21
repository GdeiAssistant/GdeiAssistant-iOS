import Foundation
import Combine

@MainActor
final class ScheduleViewModel: ObservableObject {
    @Published var selectedWeekIndex: Int
    @Published var selectedDayOfWeek: Int
    @Published var schedule: WeeklySchedule?
    @Published private(set) var sectionTimes: SectionTimes?
    @Published var isLoading = false
    @Published var errorMessage: String?
    /// A request without a week answered `week: 0`: the school calendar is unknown, so the
    /// picker offers "All weeks" and `selectedWeekIndex` may be `ScheduleWeeks.allWeeks`.
    @Published private(set) var weekUnknown = false

    private var loadGeneration = 0
    /// nil means the backend decides the current academic week.
    private var requestedWeekIndex: Int?
    /// The week the server says is current, so dates and the today highlight are
    /// only shown for that week.
    private(set) var serverCurrentWeekIndex: Int?
    /// The Beijing Monday of the week in which `serverCurrentWeekIndex` was
    /// learned. Once the calendar crosses into another week the stored index is
    /// stale, so dates and the today highlight must stay hidden until a reload.
    private(set) var serverCurrentWeekMonday: Date?
    private let repository: any ScheduleRepository
    private let usesDefaultSectionTimes: Bool
    private let now: () -> Date

    init(
        repository: any ScheduleRepository,
        initialWeekIndex: Int? = nil,
        currentWeekIndex: Int? = nil,
        currentWeekLearnedAt: Date? = nil,
        initialSectionTimes: SectionTimes? = nil,
        usesDefaultSectionTimes: Bool = true,
        now: @escaping () -> Date = Date.init
    ) {
        self.repository = repository
        self.requestedWeekIndex = initialWeekIndex
        self.selectedWeekIndex = initialWeekIndex ?? 1
        self.serverCurrentWeekIndex = currentWeekIndex
        self.serverCurrentWeekMonday = currentWeekIndex == nil
            ? nil
            : SchedulePresentation.mondayOfWeek(containing: currentWeekLearnedAt ?? now())
        self.usesDefaultSectionTimes = usesDefaultSectionTimes
        self.sectionTimes = usesDefaultSectionTimes ? (initialSectionTimes ?? repository.cachedSectionTimes) : nil
        self.now = now
        self.selectedDayOfWeek = SchedulePresentation.weekdayIndex(for: now())
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    /// The loaded timetable lists every course of the term rather than one week.
    var showsAllWeeks: Bool {
        guard let schedule else { return false }
        return ScheduleWeeks.isAllWeeks(schedule.weekIndex)
    }

    /// The week picker is offered only while the week is unknown; a known week has none.
    var weekPickerOptions: [Int] {
        weekUnknown ? ScheduleWeeks.pickerOptions(includesAllWeeks: true) : []
    }

    /// Only "All weeks" has nothing before it; a known week keeps the original button behavior.
    var canGoToPreviousWeek: Bool {
        !(weekUnknown && ScheduleWeeks.isAllWeeks(selectedWeekIndex))
    }

    var todayCourses: [CourseItem] {
        guard let schedule else { return [] }
        let weekday = SchedulePresentation.weekdayIndex(for: now())
        let courses = schedule.days.first(where: { $0.dayOfWeek == weekday })?.courses ?? []
        return SchedulePresentation.orderedCourses(courses)
    }

    var todayDayOfWeek: Int {
        SchedulePresentation.weekdayIndex(for: now())
    }

    /// Dates and the today highlight are tied to the server's current week and
    /// to the Beijing week in which that week number was learned; an explicitly
    /// opened other week, an unknown server week, or a week boundary keeps them
    /// hidden.
    var showsCurrentWeekDates: Bool {
        guard let serverCurrentWeekIndex,
              let serverCurrentWeekMonday,
              let schedule,
              schedule.weekIndex == serverCurrentWeekIndex else {
            return false
        }
        return SchedulePresentation.mondayOfWeek(containing: now()) == serverCurrentWeekMonday
    }

    var todayHighlightDayOfWeek: Int? {
        showsCurrentWeekDates ? todayDayOfWeek : nil
    }

    func dayDateNumber(for dayOfWeek: Int) -> Int? {
        guard showsCurrentWeekDates else { return nil }
        return SchedulePresentation.dayNumber(
            forWeekday: dayOfWeek,
            inWeekContaining: now()
        )
    }

    /// Localized month-day for the selected day's section title, e.g. "12月4日".
    func dayDateText(for dayOfWeek: Int) -> String? {
        guard showsCurrentWeekDates else { return nil }
        return SchedulePresentation.monthDay(
            forWeekday: dayOfWeek,
            inWeekContaining: now()
        )
    }

    var selectedDayCourses: [CourseItem] {
        guard let schedule else { return [] }
        let courses = schedule.days.first(where: { $0.dayOfWeek == selectedDayOfWeek })?.courses ?? []
        return SchedulePresentation.orderedCourses(courses)
    }

    func startTimeText(for course: CourseItem) -> String? {
        SectionTimesSelection.startTimeText(for: course, in: sectionTimes)
    }

    func firstCourseIDOfToday(for dayOfWeek: Int) -> String? {
        guard todayHighlightDayOfWeek == dayOfWeek, let schedule else { return nil }
        return SchedulePresentation.orderedCourses(coursesThisWeek(in: schedule, on: dayOfWeek)).first?.id
    }

    func highlightedCourseID(for dayOfWeek: Int) -> String? {
        guard todayHighlightDayOfWeek == dayOfWeek, let schedule else { return nil }
        let courses = coursesThisWeek(in: schedule, on: dayOfWeek)
        let selection = SectionTimesSelection.selectNextClass(
            courses: courses,
            sectionTimes: sectionTimes,
            now: now()
        )
        switch selection {
        case .next(let course, _, _, _), .fallbackFirst(let course, _):
            return course.id
        case .allEnded, .noCourses:
            return nil
        }
    }

    private func coursesThisWeek(in schedule: WeeklySchedule, on dayOfWeek: Int) -> [CourseItem] {
        let courses = schedule.days.first(where: { $0.dayOfWeek == dayOfWeek })?.courses ?? []
        return courses.filter { $0.weekIndices.isEmpty || $0.weekIndices.contains(schedule.weekIndex) }
    }

    func tomorrowSummary() -> (count: Int, firstStartTime: String?)? {
        guard let schedule,
              todayHighlightDayOfWeek == selectedDayOfWeek,
              selectedDayOfWeek < 7 else {
            return nil
        }
        let tomorrowDay = selectedDayOfWeek + 1
        let courses = SchedulePresentation.orderedCourses(coursesThisWeek(in: schedule, on: tomorrowDay))
        guard let first = courses.first else { return nil }
        return (count: courses.count, firstStartTime: startTimeText(for: first))
    }

    func selectDay(_ dayOfWeek: Int) {
        selectedDayOfWeek = min(max(dayOfWeek, 1), 7)
    }

    func loadIfNeeded() async {
        if schedule == nil {
            await loadSchedule()
        }
        await loadSectionTimesIfNeeded()
    }

    private func loadSectionTimesIfNeeded() async {
        guard usesDefaultSectionTimes else { return }
        if let cached = repository.cachedSectionTimes {
            sectionTimes = cached
            return
        }
        guard sectionTimes == nil else { return }
        if let fetched = try? await repository.fetchSectionTimes() {
            sectionTimes = fetched
        }
    }

    /// Without a week it repeats the last request, so a retry still opens the current week.
    func loadSchedule(weekIndex: Int? = nil) async {
        if let weekIndex {
            requestedWeekIndex = max(1, weekIndex)
            selectedWeekIndex = max(1, weekIndex)
        }
        await performLoad()
    }

    /// Picker choice: week N requests that week; "All weeks" (only while the week is
    /// unknown) requests without a week so the server returns every course.
    func selectWeek(_ week: Int) async {
        let selection = ScheduleWeeks.resolveSelection(week, weekUnknown: weekUnknown)
        guard let requestWeek = ScheduleWeeks.requestWeek(for: selection) else {
            requestedWeekIndex = nil
            selectedWeekIndex = selection
            await performLoad()
            return
        }
        await loadSchedule(weekIndex: requestWeek)
    }

    private func performLoad() async {
        loadGeneration += 1
        let generation = loadGeneration
        let requestedCurrentWeek = requestedWeekIndex == nil
        let requestedWeekMonday = SchedulePresentation.mondayOfWeek(containing: now())
        isLoading = true
        errorMessage = nil

        defer { if generation == loadGeneration { isLoading = false } }

        do {
            // The current-week path rejects a response without a week, so a fallback
            // week is never mistaken for the server's current week.
            let result = requestedCurrentWeek
                ? try await repository.fetchCurrentOrAllWeeksSchedule()
                : try await repository.fetchWeeklySchedule(weekIndex: requestedWeekIndex)
            guard generation == loadGeneration, !Task.isCancelled else { return }
            if requestedCurrentWeek {
                schedule = result
                selectedWeekIndex = result.weekIndex
                weekUnknown = ScheduleWeeks.isAllWeeks(result.weekIndex)
                // Week 0 is not a teaching week: no dates or today highlight come from it.
                serverCurrentWeekIndex = weekUnknown ? nil : result.weekIndex
                serverCurrentWeekMonday = weekUnknown ? nil : requestedWeekMonday
            } else if let requestedWeekIndex, result.weekIndex < 1 {
                // An explicit week is never replaced by the all-weeks marker.
                schedule = WeeklySchedule(weekIndex: requestedWeekIndex, termName: result.termName, days: result.days)
                selectedWeekIndex = requestedWeekIndex
            } else {
                schedule = result
                selectedWeekIndex = result.weekIndex
            }
        } catch {
            guard generation == loadGeneration, !Task.isCancelled else { return }
            schedule = nil
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("schedule.loadFailed")
        }
    }

    func previousWeek() async {
        if weekUnknown && selectedWeekIndex <= 1 {
            // Week 1 steps back to "All weeks"; "All weeks" is the first entry.
            guard !ScheduleWeeks.isAllWeeks(selectedWeekIndex) else { return }
            await selectWeek(ScheduleWeeks.allWeeks)
            return
        }
        await loadSchedule(weekIndex: max(1, selectedWeekIndex - 1))
    }

    func nextWeek() async {
        await loadSchedule(weekIndex: selectedWeekIndex + 1)
    }
}
