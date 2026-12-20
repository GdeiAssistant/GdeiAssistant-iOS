import Foundation

@MainActor
protocol ScheduleRepository {
    /// Cached section times for the current session, if a fetch has already succeeded.
    var cachedSectionTimes: SectionTimes? { get }
    /// Pass nil to let the backend choose the current academic week.
    func fetchWeeklySchedule(weekIndex: Int?) async throws -> WeeklySchedule
    /// Strict current week for the home card: a response without a teaching week throws.
    /// `week: 0` (school calendar unknown) throws `CurrentScheduleError.weekUnknown`.
    func fetchCurrentWeeklySchedule() async throws -> WeeklySchedule
    /// Timetable request without a week. A school whose calendar is unknown answers
    /// with every course and `weekIndex == ScheduleWeeks.allWeeks`.
    func fetchCurrentOrAllWeeksSchedule() async throws -> WeeklySchedule
    func fetchSectionTimes() async throws -> SectionTimes
}

extension ScheduleRepository {
    var cachedSectionTimes: SectionTimes? { nil }

    func fetchCurrentOrAllWeeksSchedule() async throws -> WeeklySchedule {
        try await fetchCurrentWeeklySchedule()
    }

    func fetchSectionTimes() async throws -> SectionTimes {
        throw ScheduleSectionTimesError.unavailable
    }
}

enum ScheduleSectionTimesError: Error {
    case unavailable
}

/// The strict current-week request has no teaching week because the school
/// calendar is unknown. This is an expected answer, not a load failure.
enum CurrentScheduleError: Error, Equatable {
    case weekUnknown
}
