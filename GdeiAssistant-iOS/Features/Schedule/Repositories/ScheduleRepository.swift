import Foundation

@MainActor
protocol ScheduleRepository {
    /// Pass nil to let the backend choose the current academic week.
    func fetchWeeklySchedule(weekIndex: Int?) async throws -> WeeklySchedule
    func fetchCurrentWeeklySchedule() async throws -> WeeklySchedule
}
