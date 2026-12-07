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
    private let now: () -> Date

    init(
        repository: any ScheduleRepository,
        initialWeekIndex: Int? = nil,
        currentWeekIndex: Int? = nil,
        currentWeekLearnedAt: Date? = nil,
        initialSectionTimes: SectionTimes? = nil,
        now: @escaping () -> Date = Date.init
    ) {
        self.repository = repository
        self.requestedWeekIndex = initialWeekIndex
        self.selectedWeekIndex = initialWeekIndex ?? 1
        self.serverCurrentWeekIndex = currentWeekIndex
        self.serverCurrentWeekMonday = currentWeekIndex == nil
            ? nil
            : SchedulePresentation.mondayOfWeek(containing: currentWeekLearnedAt ?? now())
        self.sectionTimes = initialSectionTimes ?? repository.cachedSectionTimes
        self.now = now
        self.selectedDayOfWeek = SchedulePresentation.weekdayIndex(for: now())
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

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
        let courses = SchedulePresentation.orderedCourses(
            schedule.days.first(where: { $0.dayOfWeek == tomorrowDay })?.courses ?? []
        )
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
        loadGeneration += 1
        let generation = loadGeneration
        if let weekIndex {
            requestedWeekIndex = max(1, weekIndex)
            selectedWeekIndex = max(1, weekIndex)
        }
        let requestedCurrentWeek = requestedWeekIndex == nil
        let requestedWeekMonday = SchedulePresentation.mondayOfWeek(containing: now())
        isLoading = true
        errorMessage = nil

        defer { if generation == loadGeneration { isLoading = false } }

        do {
            // The current-week path rejects a response without a week, so a fallback
            // week is never mistaken for the server's current week.
            let result = requestedCurrentWeek
                ? try await repository.fetchCurrentWeeklySchedule()
                : try await repository.fetchWeeklySchedule(weekIndex: requestedWeekIndex)
            guard generation == loadGeneration, !Task.isCancelled else { return }
            schedule = result
            selectedWeekIndex = result.weekIndex
            if requestedCurrentWeek {
                serverCurrentWeekIndex = result.weekIndex
                serverCurrentWeekMonday = requestedWeekMonday
            }
        } catch {
            guard generation == loadGeneration, !Task.isCancelled else { return }
            schedule = nil
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("schedule.loadFailed")
        }
    }

    func previousWeek() async {
        await loadSchedule(weekIndex: max(1, selectedWeekIndex - 1))
    }

    func nextWeek() async {
        await loadSchedule(weekIndex: selectedWeekIndex + 1)
    }
}
