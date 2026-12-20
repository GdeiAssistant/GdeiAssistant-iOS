#if DEBUG
import Foundation

@MainActor
final class MockScheduleRepository: ScheduleRepository {
    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    func fetchWeeklySchedule(weekIndex: Int?) async throws -> WeeklySchedule {
        try await Task.sleep(nanoseconds: 300_000_000)
        if MockAllWeeksAccount.isSignedIn {
            return MockAllWeeksAccount.schedule(week: weekIndex)
        }
        return MockFactory.makeWeeklySchedule(weekIndex: weekIndex ?? 6)
    }

    func fetchCurrentWeeklySchedule() async throws -> WeeklySchedule {
        if MockAllWeeksAccount.isSignedIn {
            // Like the remote mapping: no teaching week means the home card is unavailable.
            try await Task.sleep(nanoseconds: 300_000_000)
            throw MockAllWeeksError.currentWeekUnknown
        }
        // The existing synthetic dataset uses week 6; production resolves it on the server.
        return try await fetchWeeklySchedule(weekIndex: 6)
    }

    func fetchCurrentOrAllWeeksSchedule() async throws -> WeeklySchedule {
        if MockAllWeeksAccount.isSignedIn {
            return try await fetchWeeklySchedule(weekIndex: nil)
        }
        return try await fetchCurrentWeeklySchedule()
    }

    func fetchSectionTimes() async throws -> SectionTimes {
        MockFactory.makeSectionTimes()
    }
}
#endif
