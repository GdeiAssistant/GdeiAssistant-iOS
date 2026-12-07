import Foundation

@MainActor
protocol ScheduleRepository {
    /// Cached section times for the current session, if a fetch has already succeeded.
    var cachedSectionTimes: SectionTimes? { get }
    /// Pass nil to let the backend choose the current academic week.
    func fetchWeeklySchedule(weekIndex: Int?) async throws -> WeeklySchedule
    func fetchCurrentWeeklySchedule() async throws -> WeeklySchedule
    func fetchSectionTimes() async throws -> SectionTimes
}

extension ScheduleRepository {
    var cachedSectionTimes: SectionTimes? { nil }

    func fetchSectionTimes() async throws -> SectionTimes {
        throw ScheduleSectionTimesError.unavailable
    }
}

enum ScheduleSectionTimesError: Error {
    case unavailable
}
