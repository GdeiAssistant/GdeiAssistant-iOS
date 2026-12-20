import XCTest
@testable import GdeiAssistant_iOS

/// `GET /schedule` answering `week: 0` (school calendar unknown): the home card shows
/// its week-unknown state, the timetable gets every course, known weeks keep their
/// requests, and genuine failures keep the failed state with retry.
@MainActor
final class HomeWeekUnknownTests: XCTestCase {
    private let allWeeksBody = #"{"success":true,"data":{"week":0,"scheduleList":[{"id":"w1","scheduleName":"Calculus","column":0,"row":0,"scheduleLength":2,"minScheduleWeek":1,"maxScheduleWeek":16},{"id":"w2","scheduleName":"Data Structures","column":2,"row":2,"scheduleLength":2,"minScheduleWeek":1,"maxScheduleWeek":8},{"id":"w3","scheduleName":"Operating Systems","column":2,"row":2,"scheduleLength":2,"minScheduleWeek":9,"maxScheduleWeek":16}]}}"#
    private let knownWeekBody = #"{"success":true,"data":{"week":8,"scheduleList":[{"id":"w1","scheduleName":"Calculus","column":0,"row":0,"scheduleLength":2,"minScheduleWeek":1,"maxScheduleWeek":16}]}}"#

    private var session: URLSession?

    override func tearDown() {
        session?.invalidateAndCancel()
        session = nil
        WeekUnknownURLProtocol.body = ""
        WeekUnknownURLProtocol.statusCode = 200
        WeekUnknownURLProtocol.requestedURLs = []
        super.tearDown()
    }

    private func makeRepository() throws -> RemoteScheduleRepository {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [WeekUnknownURLProtocol.self]
        let session = URLSession(configuration: configuration)
        self.session = session
        let environment = AppEnvironment(networkEnvironment: .prod, dataSourceMode: .remote, isDebug: false, clientType: "IOS")
        environment.baseURL = try XCTUnwrap(URL(string: "https://synthetic.example"))
        let apiClient = APIClient(environment: environment, session: session, tokenProvider: { nil }, onUnauthorized: {})
        return RemoteScheduleRepository(apiClient: apiClient)
    }

    private func weekQuery(_ url: URL) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?
            .first(where: { $0.name == "week" })?
            .value
    }

    private func monday() throws -> Date {
        // Monday 2026-10-12 08:00 in Beijing.
        try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-12T00:00:00Z"))
    }

    func testUnknownWeekShowsTheWeekUnknownStateRatherThanAFailureOrAnEmptyDay() async throws {
        let repository = try makeRepository()
        WeekUnknownURLProtocol.body = allWeeksBody
        let date = try monday()
        let viewModel = HomeViewModel(scheduleRepository: repository, now: { date })

        await viewModel.loadTodaySchedule()

        XCTAssertTrue(viewModel.scheduleWeekUnknown)
        XCTAssertFalse(viewModel.scheduleLoadFailed)
        XCTAssertNil(viewModel.currentSchedule)
        XCTAssertFalse(viewModel.isScheduleLoading)
        XCTAssertTrue(viewModel.todayCourses.isEmpty)
        XCTAssertNil(viewModel.scheduleLoadedDay)
        XCTAssertEqual(WeekUnknownURLProtocol.requestedURLs.count, 1)
        XCTAssertNil(WeekUnknownURLProtocol.requestedURLs.first.flatMap { weekQuery($0) })
    }

    func testServerErrorKeepsTheFailedStateAndRetryRecovers() async throws {
        let repository = try makeRepository()
        WeekUnknownURLProtocol.statusCode = 500
        WeekUnknownURLProtocol.body = #"{"success":false,"message":"unavailable"}"#
        let date = try monday()
        let viewModel = HomeViewModel(scheduleRepository: repository, now: { date })

        await viewModel.loadTodaySchedule()

        XCTAssertTrue(viewModel.scheduleLoadFailed)
        XCTAssertFalse(viewModel.scheduleWeekUnknown)
        XCTAssertNil(viewModel.currentSchedule)
        XCTAssertFalse(viewModel.isScheduleLoading)

        // Retry (the failed card's action) asks again and shows the known week.
        WeekUnknownURLProtocol.statusCode = 200
        WeekUnknownURLProtocol.body = knownWeekBody
        await viewModel.loadTodaySchedule()

        XCTAssertFalse(viewModel.scheduleLoadFailed)
        XCTAssertFalse(viewModel.scheduleWeekUnknown)
        XCTAssertEqual(viewModel.currentSchedule?.weekIndex, 8)
        XCTAssertEqual(viewModel.todayCourses.map(\.id), ["w1"])
        XCTAssertEqual(WeekUnknownURLProtocol.requestedURLs.count, 2)
    }

    func testInvalidWeekOrUndecodableBodyIsAFailureNotWeekUnknown() async throws {
        let repository = try makeRepository()
        let date = try monday()
        let viewModel = HomeViewModel(scheduleRepository: repository, now: { date })

        for body in [
            #"{"success":true,"data":{"week":25,"scheduleList":[]}}"#,
            #"{"success":true,"data":{"scheduleList":[]}}"#,
            "not json"
        ] {
            WeekUnknownURLProtocol.body = body
            await viewModel.loadTodaySchedule()

            XCTAssertTrue(viewModel.scheduleLoadFailed, body)
            XCTAssertFalse(viewModel.scheduleWeekUnknown, body)
            XCTAssertNil(viewModel.currentSchedule, body)
        }
    }

    func testKnownWeekAfterWeekUnknownClearsTheState() async throws {
        let repository = try makeRepository()
        WeekUnknownURLProtocol.body = allWeeksBody
        let date = try monday()
        let viewModel = HomeViewModel(scheduleRepository: repository, now: { date })

        await viewModel.loadTodaySchedule()
        XCTAssertTrue(viewModel.scheduleWeekUnknown)

        WeekUnknownURLProtocol.body = knownWeekBody
        await viewModel.loadTodaySchedule()

        XCTAssertFalse(viewModel.scheduleWeekUnknown)
        XCTAssertFalse(viewModel.scheduleLoadFailed)
        XCTAssertEqual(viewModel.currentSchedule?.weekIndex, 8)
    }

    func testGreetingHasNoCourseCountWithoutASchedule() throws {
        // HomeView passes a nil count while `currentSchedule` is nil (week unknown or failed).
        let date = try monday()
        let line = HomeViewModel.greetingLine(on: date, displayName: "Synthetic", courseCount: nil, localize: { $0 })
        XCTAssertEqual(line, "home.greeting.namedOnly")
        XCTAssertFalse(line.contains("home.greeting.courses"))
    }

    func testStrictCurrentWeekRejectsWeekZeroWithTheTypedSignal() async throws {
        let repository = try makeRepository()
        WeekUnknownURLProtocol.body = allWeeksBody
        do {
            _ = try await repository.fetchCurrentWeeklySchedule()
            XCTFail("Week 0 must not become a current-week schedule")
        } catch let error as CurrentScheduleError {
            XCTAssertEqual(error, .weekUnknown)
        }
    }

    func testTimetableRequestWithoutAWeekReturnsEveryCourseForWeekZero() async throws {
        let repository = try makeRepository()
        WeekUnknownURLProtocol.body = allWeeksBody

        let schedule = try await repository.fetchCurrentOrAllWeeksSchedule()

        XCTAssertEqual(schedule.weekIndex, ScheduleWeeks.allWeeks)
        let courses = schedule.days.flatMap(\.courses)
        XCTAssertEqual(courses.map(\.id), ["w1", "w2", "w3"])
        XCTAssertEqual(courses.first(where: { $0.id == "w3" })?.weekIndices, Array(9...16))
        XCTAssertEqual(courses.first(where: { $0.id == "w2" })?.dayOfWeek, 3)
        XCTAssertEqual(courses.first(where: { $0.id == "w2" })?.startSection, 3)
        let url = try XCTUnwrap(WeekUnknownURLProtocol.requestedURLs.first)
        XCTAssertEqual(url.path, "/schedule")
        XCTAssertNil(weekQuery(url))
    }

    func testSharedSlotKeepsServerOrderSoTheFirstListedCourseIsDrawn() async throws {
        let repository = try makeRepository()
        // "Operating Systems" is listed before "Data Structures" in the same slot.
        WeekUnknownURLProtocol.body = #"{"success":true,"data":{"week":0,"scheduleList":[{"id":"w3","scheduleName":"Operating Systems","column":2,"row":2,"scheduleLength":2,"minScheduleWeek":9,"maxScheduleWeek":16},{"id":"w2","scheduleName":"Data Structures","column":2,"row":2,"scheduleLength":2,"minScheduleWeek":1,"maxScheduleWeek":8}]}}"#

        let schedule = try await repository.fetchCurrentOrAllWeeksSchedule()

        XCTAssertEqual(schedule.days.flatMap(\.courses).map(\.id), ["w3", "w2"])
        let layout = ScheduleWeeks.gridLayout(schedule)
        XCTAssertEqual(layout.placed.days.flatMap(\.courses).map(\.id), ["w3"])
        XCTAssertEqual(layout.stacked.map(\.id), ["w2"])
    }

    func testKnownWeekUsesTheSameRequestAndMappingAsBefore() async throws {
        let repository = try makeRepository()
        WeekUnknownURLProtocol.body = knownWeekBody

        let timetable = try await repository.fetchCurrentOrAllWeeksSchedule()
        let home = try await repository.fetchCurrentWeeklySchedule()

        XCTAssertEqual(timetable.weekIndex, 8)
        XCTAssertEqual(home.weekIndex, 8)
        XCTAssertEqual(timetable.days, home.days)
        XCTAssertEqual(WeekUnknownURLProtocol.requestedURLs.count, 2)
        XCTAssertTrue(WeekUnknownURLProtocol.requestedURLs.allSatisfy { weekQuery($0) == nil })
    }

    func testExplicitWeekIsRequestedAndNeverReplacedByZero() async throws {
        let repository = try makeRepository()
        WeekUnknownURLProtocol.body = #"{"success":true,"data":{"week":0,"scheduleList":[]}}"#

        let schedule = try await repository.fetchWeeklySchedule(weekIndex: 3)

        XCTAssertEqual(schedule.weekIndex, 3)
        let url = try XCTUnwrap(WeekUnknownURLProtocol.requestedURLs.first)
        XCTAssertEqual(weekQuery(url), "3")

        WeekUnknownURLProtocol.body = #"{"success":true,"data":{"week":5,"scheduleList":[]}}"#
        let known = try await repository.fetchWeeklySchedule(weekIndex: 5)
        XCTAssertEqual(known.weekIndex, 5)
    }
}

private final class WeekUnknownURLProtocol: URLProtocol {
    static var body = ""
    static var statusCode = 200
    static var requestedURLs: [URL] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: Self.statusCode, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        Self.requestedURLs.append(url)
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(Self.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
