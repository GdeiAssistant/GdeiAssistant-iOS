import XCTest
@testable import GdeiAssistant_iOS

/// The synthetic mock account whose school calendar is unknown.
@MainActor
final class MockAllWeeksScheduleTests: XCTestCase {
    override func tearDown() {
        MockAllWeeksAccount.isSignedIn = false
        super.tearDown()
    }

    func testSyntheticDatasetAnswersEveryCourseWithWeekZero() {
        let schedule = MockAllWeeksAccount.schedule(week: nil)

        XCTAssertEqual(schedule.weekIndex, ScheduleWeeks.allWeeks)
        XCTAssertEqual(schedule.days.flatMap(\.courses).map(\.id).sorted(), ["w1", "w2", "w3", "w4", "w5"])
        // Two courses share Wednesday sections 3-4 with different week ranges.
        let layout = ScheduleWeeks.gridLayout(schedule)
        XCTAssertEqual(layout.stacked.map(\.id), ["w3"])
    }

    func testSyntheticDatasetExplicitWeekAnswersThatWeekOnly() {
        let schedule = MockAllWeeksAccount.schedule(week: 3)

        XCTAssertEqual(schedule.weekIndex, 3)
        XCTAssertEqual(schedule.days.flatMap(\.courses).map(\.id).sorted(), ["w1", "w2", "w4"])
    }

    func testSignInSelectsTheDatasetAndTheHomeCardReportsWeekUnknown() async throws {
        let auth = MockAuthRepository()
        _ = try await auth.login(request: LoginRequest(username: MockAllWeeksAccount.username, password: "gdeiassistant"))
        XCTAssertTrue(MockAllWeeksAccount.isSignedIn)

        let repository = MockScheduleRepository()
        let timetable = try await repository.fetchCurrentOrAllWeeksSchedule()
        XCTAssertEqual(timetable.weekIndex, ScheduleWeeks.allWeeks)
        do {
            _ = try await repository.fetchCurrentWeeklySchedule()
            XCTFail("The synthetic account has no current teaching week")
        } catch let error as CurrentScheduleError {
            XCTAssertEqual(error, .weekUnknown)
        }

        try await auth.logout()
        XCTAssertFalse(MockAllWeeksAccount.isSignedIn)
    }

    func testDefaultAccountKeepsAConcreteWeek() async throws {
        let auth = MockAuthRepository()
        _ = try await auth.login(request: LoginRequest(username: "gdeiassistant", password: "gdeiassistant"))
        XCTAssertFalse(MockAllWeeksAccount.isSignedIn)

        let repository = MockScheduleRepository()
        let timetable = try await repository.fetchCurrentOrAllWeeksSchedule()
        XCTAssertEqual(timetable.weekIndex, 6)
        XCTAssertFalse(timetable.days.flatMap(\.courses).isEmpty)
    }
}
