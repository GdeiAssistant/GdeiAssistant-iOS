import Foundation
import Combine

@MainActor
final class ScheduleViewModel: ObservableObject {
    @Published var selectedWeekIndex: Int
    @Published var schedule: WeeklySchedule?
    @Published var isLoading = false
    @Published var errorMessage: String?

    private var loadGeneration = 0
    /// nil means the backend decides the current academic week.
    private var requestedWeekIndex: Int?
    private let repository: any ScheduleRepository

    init(repository: any ScheduleRepository, initialWeekIndex: Int? = nil) {
        self.repository = repository
        self.requestedWeekIndex = initialWeekIndex
        self.selectedWeekIndex = initialWeekIndex ?? 1
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var todayCourses: [CourseItem] {
        guard let schedule else { return [] }
        let weekday = Calendar.current.component(.weekday, from: Date())
        let normalizedWeekday = ((weekday + 5) % 7) + 1
        return schedule.days.first(where: { $0.dayOfWeek == normalizedWeekday })?.courses ?? []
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
        isLoading = true
        errorMessage = nil

        defer { if generation == loadGeneration { isLoading = false } }

        do {
            let result = try await repository.fetchWeeklySchedule(weekIndex: requestedWeekIndex)
            guard generation == loadGeneration, !Task.isCancelled else { return }
            schedule = result
            selectedWeekIndex = result.weekIndex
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
