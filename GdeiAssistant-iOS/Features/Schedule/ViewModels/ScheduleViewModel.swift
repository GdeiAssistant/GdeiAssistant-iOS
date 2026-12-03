import Foundation
import Combine

@MainActor
final class ScheduleViewModel: ObservableObject {
    @Published var selectedWeekIndex: Int
    @Published var selectedDayOfWeek: Int
    @Published var schedule: WeeklySchedule?
    @Published var isLoading = false
    @Published var errorMessage: String?

    private var loadGeneration = 0
    /// nil means the backend decides the current academic week.
    private var requestedWeekIndex: Int?
    /// The week the server says is current, so dates and the today highlight are
    /// only shown for that week.
    private(set) var serverCurrentWeekIndex: Int?
    private let repository: any ScheduleRepository
    private let now: () -> Date

    init(
        repository: any ScheduleRepository,
        initialWeekIndex: Int? = nil,
        currentWeekIndex: Int? = nil,
        now: @escaping () -> Date = Date.init
    ) {
        self.repository = repository
        self.requestedWeekIndex = initialWeekIndex
        self.selectedWeekIndex = initialWeekIndex ?? 1
        self.serverCurrentWeekIndex = currentWeekIndex
        self.now = now
        self.selectedDayOfWeek = SchedulePresentation.weekdayIndex(for: now())
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var todayCourses: [CourseItem] {
        guard let schedule else { return [] }
        let weekday = SchedulePresentation.weekdayIndex(for: now())
        return schedule.days.first(where: { $0.dayOfWeek == weekday })?.courses ?? []
    }

    var todayDayOfWeek: Int {
        SchedulePresentation.weekdayIndex(for: now())
    }

    /// Dates and the today highlight are tied to the server's current week; an
    /// explicitly opened other week keeps them hidden.
    var showsCurrentWeekDates: Bool {
        guard let serverCurrentWeekIndex, let schedule else { return false }
        return schedule.weekIndex == serverCurrentWeekIndex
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

    var selectedDayCourses: [CourseItem] {
        guard let schedule else { return [] }
        return schedule.days.first(where: { $0.dayOfWeek == selectedDayOfWeek })?.courses ?? []
    }

    func selectDay(_ dayOfWeek: Int) {
        selectedDayOfWeek = min(max(dayOfWeek, 1), 7)
    }

    func loadIfNeeded() async {
        guard schedule == nil else { return }
        await loadSchedule()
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
        isLoading = true
        errorMessage = nil

        defer { if generation == loadGeneration { isLoading = false } }

        do {
            let result = try await repository.fetchWeeklySchedule(weekIndex: requestedWeekIndex)
            guard generation == loadGeneration, !Task.isCancelled else { return }
            schedule = result
            selectedWeekIndex = result.weekIndex
            if requestedCurrentWeek {
                serverCurrentWeekIndex = result.weekIndex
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
