import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class HomeNextClassTests: XCTestCase {
    private func beijingDate(_ iso8601: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: iso8601))
    }

    private func course(
        _ id: String,
        name: String,
        day: Int = 1,
        startSection: Int,
        endSection: Int,
        weeks: [Int] = Array(1...16)
    ) -> CourseItem {
        CourseItem(
            id: id,
            courseName: name,
            teacherName: "王老师",
            location: "教学楼 A301",
            dayOfWeek: day,
            startSection: startSection,
            endSection: endSection,
            weekIndices: weeks
        )
    }

    private var seedSectionTimes: SectionTimes {
        MockFactory.makeSectionTimes()
    }

    func testHomeTodayCoursesKeepOnlyTodaysCoursesRunningThisWeek() throws {
        // 2026-12-07 is a Monday; 08:00 Beijing = 00:00Z.
        let monday = try beijingDate("2026-12-07T00:00:00Z")
        let mathsThisWeek = course("maths", name: "高等数学", day: 1, startSection: 3, endSection: 4, weeks: [8])
        let electiveOtherWeek = course("elective", name: "选修课", day: 1, startSection: 1, endSection: 2, weeks: [9])
        let tuesday = course("tuesday", name: "大学英语", day: 2, startSection: 1, endSection: 2, weeks: [8])
        let schedule = WeeklySchedule(
            weekIndex: 8,
            termName: "Synthetic",
            days: [
                CourseDaySection(dayOfWeek: 1, dayTitle: "Mon", dateText: "", courses: [electiveOtherWeek, mathsThisWeek]),
                CourseDaySection(dayOfWeek: 2, dayTitle: "Tue", dateText: "", courses: [tuesday])
            ]
        )

        let today = HomeViewModel.todayCourses(in: schedule, on: monday)
        XCTAssertEqual(today.map(\.id), ["maths"])

        let next = SectionTimesSelection.selectNextClass(courses: today, sectionTimes: seedSectionTimes, now: monday)
        guard case .next(let nextCourse, _, _, _) = next else {
            return XCTFail("expected .next, got \(next)")
        }
        XCTAssertEqual(nextCourse.id, "maths")

        let fallback = SectionTimesSelection.selectNextClass(courses: today, sectionTimes: nil, now: monday)
        guard case .fallbackFirst(let fallbackCourse, _) = fallback else {
            return XCTFail("expected .fallbackFirst, got \(fallback)")
        }
        XCTAssertEqual(fallbackCourse.id, "maths")
    }

    func testSelectNextClassBeforeFirstCourse() throws {
        // 2026-12-07 08:00 Beijing = 00:00Z
        let beforeFirst = try beijingDate("2026-12-07T00:00:00Z")
        // 2026-12-07 09:30 Beijing = 01:30Z (during period 1-2 which ends 10:00)
        let duringFirst = try beijingDate("2026-12-07T01:30:00Z")
        let expectedEnd = try beijingDate("2026-12-07T02:00:00Z")

        let first = course("math", name: "高等数学", startSection: 1, endSection: 2)
        let second = course("mobile", name: "移动应用开发", startSection: 5, endSection: 6)

        for instant in [beforeFirst, duringFirst] {
            let selection = SectionTimesSelection.selectNextClass(
                courses: [second, first],
                sectionTimes: seedSectionTimes,
                now: instant
            )
            XCTAssertEqual(
                selection,
                .next(
                    course: first,
                    startTimeText: "08:30",
                    remaining: [second],
                    nextEvaluationDate: expectedEnd
                )
            )
        }
    }

    func testSelectNextClassBetweenCourses() throws {
        // 10:00 Beijing = exact end of first course; 12:00 Beijing = lunch break.
        let atFirstEnd = try beijingDate("2026-12-07T02:00:00Z")
        let between = try beijingDate("2026-12-07T04:00:00Z")
        let expectedSecondEnd = try beijingDate("2026-12-07T08:00:00Z")

        let first = course("math", name: "高等数学", startSection: 1, endSection: 2)
        let second = course("mobile", name: "移动应用开发", startSection: 5, endSection: 6)

        for instant in [atFirstEnd, between] {
            let selection = SectionTimesSelection.selectNextClass(
                courses: [first, second],
                sectionTimes: seedSectionTimes,
                now: instant
            )
            XCTAssertEqual(
                selection,
                .next(
                    course: second,
                    startTimeText: "14:30",
                    remaining: [],
                    nextEvaluationDate: expectedSecondEnd
                )
            )
        }
    }

    func testSelectNextClassAfterLastCourse() throws {
        // 16:00 Beijing = exact end of period 6; 21:00 Beijing = evening.
        let atLastEnd = try beijingDate("2026-12-07T08:00:00Z")
        let afterLast = try beijingDate("2026-12-07T13:00:00Z")

        let first = course("math", name: "高等数学", startSection: 1, endSection: 2)
        let second = course("mobile", name: "移动应用开发", startSection: 5, endSection: 6)

        for instant in [atLastEnd, afterLast] {
            let selection = SectionTimesSelection.selectNextClass(
                courses: [first, second],
                sectionTimes: seedSectionTimes,
                now: instant
            )
            XCTAssertEqual(selection, .allEnded)
        }
    }

    func testSelectNextClassUnknownPeriodFallsBackToFirstCourse() throws {
        let now = try beijingDate("2026-12-07T04:00:00Z")
        let first = course("math", name: "高等数学", startSection: 1, endSection: 2)
        let unknown = course("late", name: "晚间实践", startSection: 11, endSection: 12)

        let selection = SectionTimesSelection.selectNextClass(
            courses: [first, unknown],
            sectionTimes: seedSectionTimes,
            now: now
        )
        XCTAssertEqual(selection, .fallbackFirst(course: first, remaining: [unknown]))

        let missingDefaultCampus = SectionTimes(
            version: "2026.12.07",
            effectiveFrom: "2026-09-01",
            reference: true,
            timeZone: "Asia/Shanghai",
            defaultCampus: "unknown",
            campuses: seedSectionTimes.campuses
        )
        let campusFallback = SectionTimesSelection.selectNextClass(
            courses: [first],
            sectionTimes: missingDefaultCampus,
            now: now
        )
        XCTAssertEqual(campusFallback, .fallbackFirst(course: first, remaining: []))
    }

    func testSelectNextClassMissingMiddlePeriodFallsBackToFirstCourse() throws {
        // 12:00 Beijing is after period 3 ends (11:00), so without middle-period validation
        // this would falsely return .allEnded instead of falling back to today's first course.
        let afterCourse = try beijingDate("2026-12-07T04:00:00Z")
        let threePeriodCourse = course("lab", name: "综合实验", startSection: 1, endSection: 3)
        let missingMiddle = SectionTimes(
            version: "2026.12.07",
            effectiveFrom: "2026-09-01",
            reference: true,
            timeZone: "Asia/Shanghai",
            defaultCampus: "haizhu",
            campuses: [
                CampusSectionTimes(
                    id: "haizhu",
                    name: "海珠校区",
                    periods: [
                        SectionPeriodTime(number: 1, start: "08:30", end: "09:10"),
                        SectionPeriodTime(number: 3, start: "10:20", end: "11:00")
                    ]
                )
            ]
        )

        let selection = SectionTimesSelection.selectNextClass(
            courses: [threePeriodCourse],
            sectionTimes: missingMiddle,
            now: afterCourse
        )
        XCTAssertEqual(selection, .fallbackFirst(course: threePeriodCourse, remaining: []))

        let blankMiddleEnd = SectionTimes(
            version: "2026.12.07",
            effectiveFrom: "2026-09-01",
            reference: true,
            timeZone: "Asia/Shanghai",
            defaultCampus: "haizhu",
            campuses: [
                CampusSectionTimes(
                    id: "haizhu",
                    name: "海珠校区",
                    periods: [
                        SectionPeriodTime(number: 1, start: "08:30", end: "09:10"),
                        SectionPeriodTime(number: 2, start: "09:20", end: ""),
                        SectionPeriodTime(number: 3, start: "10:20", end: "11:00")
                    ]
                )
            ]
        )
        let blankEndSelection = SectionTimesSelection.selectNextClass(
            courses: [threePeriodCourse],
            sectionTimes: blankMiddleEnd,
            now: afterCourse
        )
        XCTAssertEqual(blankEndSelection, .fallbackFirst(course: threePeriodCourse, remaining: []))
    }

    func testSelectNextClassOverlappingCoursesEvaluatesAtEarliestUpcomingEnd() throws {
        // Course A spans 1-4 (ends 11:50); overlapping Course B spans 2-3 (ends 11:00).
        let at0900 = try beijingDate("2026-12-07T01:00:00Z")
        let at1100 = try beijingDate("2026-12-07T03:00:00Z")
        let at1150 = try beijingDate("2026-12-07T03:50:00Z")

        let longCourse = course("long", name: "综合实践", startSection: 1, endSection: 4)
        let shortOverlap = course("short", name: "专题研讨", startSection: 2, endSection: 3)

        let beforeShortEnds = SectionTimesSelection.selectNextClass(
            courses: [shortOverlap, longCourse],
            sectionTimes: seedSectionTimes,
            now: at0900
        )
        XCTAssertEqual(
            beforeShortEnds,
            .next(
                course: longCourse,
                startTimeText: "08:30",
                remaining: [shortOverlap],
                nextEvaluationDate: at1100
            )
        )

        let afterShortEnds = SectionTimesSelection.selectNextClass(
            courses: [shortOverlap, longCourse],
            sectionTimes: seedSectionTimes,
            now: at1100
        )
        XCTAssertEqual(
            afterShortEnds,
            .next(
                course: longCourse,
                startTimeText: "08:30",
                remaining: [],
                nextEvaluationDate: at1150
            )
        )

        let afterBothEnd = SectionTimesSelection.selectNextClass(
            courses: [shortOverlap, longCourse],
            sectionTimes: seedSectionTimes,
            now: at1150
        )
        XCTAssertEqual(afterBothEnd, .allEnded)
    }

    func testSelectNextClassNilSectionTimesFallsBackToFirstCourse() throws {
        let now = try beijingDate("2026-12-07T13:00:00Z")
        let first = course("math", name: "高等数学", startSection: 1, endSection: 2)
        let second = course("mobile", name: "移动应用开发", startSection: 5, endSection: 6)

        let selection = SectionTimesSelection.selectNextClass(
            courses: [first, second],
            sectionTimes: nil,
            now: now
        )
        XCTAssertEqual(selection, .fallbackFirst(course: first, remaining: [second]))
    }

    func testSelectNextClassNoCourses() throws {
        let now = try beijingDate("2026-12-07T01:00:00Z")
        let selection = SectionTimesSelection.selectNextClass(
            courses: [],
            sectionTimes: seedSectionTimes,
            now: now
        )
        XCTAssertEqual(selection, .noCourses)
    }

    func testHomeViewModelFallsBackWhenSectionTimesEndpointFails() async throws {
        let afternoon = try beijingDate("2026-12-07T05:00:00Z")
        let first = course("math", name: "高等数学", startSection: 1, endSection: 2)
        let second = course("mobile", name: "移动应用开发", startSection: 5, endSection: 6)
        let schedule = WeeklySchedule(
            weekIndex: 6,
            termName: "Synthetic",
            days: [CourseDaySection(dayOfWeek: 1, dayTitle: "周一", dateText: "", courses: [first, second])]
        )
        let repository = HomeNextClassScheduleStub(schedule: schedule, sectionTimes: nil)
        let viewModel = HomeViewModel(scheduleRepository: repository, now: { afternoon })

        await viewModel.loadIfNeeded()

        XCTAssertNil(viewModel.sectionTimes)
        XCTAssertEqual(viewModel.nextClassSelection, .fallbackFirst(course: first, remaining: [second]))
        XCTAssertEqual(repository.sectionTimesRequests, 1)
    }

    func testHomeViewModelCachesSectionTimesAndSchedulesSingleReevaluationWhileVisible() async throws {
        // 2026-12-07 Monday: 09:00 Beijing -> period 1-2 ends 10:00; period 5-6 ends 16:00.
        let at0900 = try beijingDate("2026-12-07T01:00:00Z")
        let at1000 = try beijingDate("2026-12-07T02:00:00Z")
        let at1700 = try beijingDate("2026-12-07T09:00:00Z")
        let expectedSecondEnd = try beijingDate("2026-12-07T08:00:00Z")

        let first = course("math", name: "高等数学", startSection: 1, endSection: 2)
        let second = course("mobile", name: "移动应用开发", startSection: 5, endSection: 6)
        let schedule = WeeklySchedule(
            weekIndex: 6,
            termName: "Synthetic",
            days: [CourseDaySection(dayOfWeek: 1, dayTitle: "周一", dateText: "", courses: [first, second])]
        )

        let clock = HomeNextClassClock(date: at0900)
        let sleeper = HomeNextClassSleeper()
        let repository = HomeNextClassScheduleStub(schedule: schedule, sectionTimes: seedSectionTimes)
        let viewModel = HomeViewModel(
            scheduleRepository: repository,
            now: { clock.date },
            sleep: { delay in
                try await sleeper.sleep(delay)
            }
        )

        viewModel.handleAppear()
        await viewModel.loadIfNeeded()
        await sleeper.waitForSleepCount(1)

        XCTAssertEqual(repository.sectionTimesRequests, 1)
        XCTAssertEqual(sleeper.recordedDelays.count, 1)
        XCTAssertEqual(sleeper.recordedDelays[0], 3600, accuracy: 1)
        XCTAssertEqual(
            viewModel.nextClassSelection,
            .next(course: first, startTimeText: "08:30", remaining: [second], nextEvaluationDate: at1000)
        )

        // Calling loadIfNeeded again uses session cache without re-fetching section times
        // and keeps the existing pending timer without recreating it.
        await viewModel.loadIfNeeded()
        await Task.yield()
        XCTAssertEqual(repository.sectionTimesRequests, 1)
        XCTAssertEqual(sleeper.recordedDelays.count, 1)
        XCTAssertFalse(sleeper.latestWasCancelled)

        // Advance clock to 10:00 and fire the scheduled re-evaluation.
        let countBeforeFire = sleeper.recordedDelays.count
        clock.date = at1000
        sleeper.resumeLatest()
        await sleeper.waitForSleepCount(countBeforeFire + 1)

        XCTAssertEqual(
            viewModel.nextClassSelection,
            .next(course: second, startTimeText: "14:30", remaining: [], nextEvaluationDate: expectedSecondEnd)
        )
        XCTAssertEqual(try XCTUnwrap(sleeper.recordedDelays.last), 21600, accuracy: 1)

        // Leaving the Home screen cancels the pending timer.
        viewModel.handleDisappear()
        await Task.yield()
        XCTAssertTrue(sleeper.latestWasCancelled)

        // Returning at 17:00 immediately re-evaluates to allEnded without scheduling another timer.
        clock.date = at1700
        viewModel.handleAppear()
        XCTAssertEqual(viewModel.nextClassSelection, .allEnded)
        XCTAssertEqual(sleeper.recordedDelays.count, countBeforeFire + 1)
    }

    func testHomeViewModelReevaluatesWhenSectionTimesReturnsAfterClassEnds() async throws {
        // Schedule loads at 09:59:59, then section-times returns at 10:00:01 (after period 1-2 ended at 10:00).
        let at095959 = try beijingDate("2026-12-07T01:59:59Z")
        let at100001 = try beijingDate("2026-12-07T02:00:01Z")
        let expectedSecondEnd = try beijingDate("2026-12-07T08:00:00Z")

        let first = course("math", name: "高等数学", startSection: 1, endSection: 2)
        let second = course("mobile", name: "移动应用开发", startSection: 5, endSection: 6)
        let schedule = WeeklySchedule(
            weekIndex: 6,
            termName: "Synthetic",
            days: [CourseDaySection(dayOfWeek: 1, dayTitle: "周一", dateText: "", courses: [first, second])]
        )

        let clock = HomeNextClassClock(date: at095959)
        let sleeper = HomeNextClassSleeper()
        let repository = HomeNextClassScheduleStub(
            schedule: schedule,
            sectionTimes: seedSectionTimes,
            onFetchSectionTimes: {
                clock.date = at100001
            }
        )
        let viewModel = HomeViewModel(
            scheduleRepository: repository,
            now: { clock.date },
            sleep: { delay in
                try await sleeper.sleep(delay)
            }
        )

        viewModel.handleAppear()
        await viewModel.loadIfNeeded()
        await sleeper.waitForSleepCount(1)

        XCTAssertEqual(
            viewModel.nextClassSelection,
            .next(course: second, startTimeText: "14:30", remaining: [], nextEvaluationDate: expectedSecondEnd)
        )
        XCTAssertEqual(sleeper.recordedDelays.count, 1)
        XCTAssertEqual(sleeper.recordedDelays[0], 21599, accuracy: 1)
    }

    func testHomeViewModelRetriesFailedSectionTimesOnNextAppear() async throws {
        // 12:00 Beijing: period 1-2 ended, period 5-6 ends 16:00.
        let at1200 = try beijingDate("2026-12-07T04:00:00Z")
        let expectedSecondEnd = try beijingDate("2026-12-07T08:00:00Z")

        let first = course("math", name: "高等数学", startSection: 1, endSection: 2)
        let second = course("mobile", name: "移动应用开发", startSection: 5, endSection: 6)
        let schedule = WeeklySchedule(
            weekIndex: 6,
            termName: "Synthetic",
            days: [CourseDaySection(dayOfWeek: 1, dayTitle: "周一", dateText: "", courses: [first, second])]
        )

        let sleeper = HomeNextClassSleeper()
        let repository = HomeNextClassScheduleStub(schedule: schedule, sectionTimes: nil)
        let viewModel = HomeViewModel(
            scheduleRepository: repository,
            now: { at1200 },
            sleep: { delay in
                try await sleeper.sleep(delay)
            }
        )

        // First appear offline: fails and falls back to today's first course.
        viewModel.handleAppear()
        await viewModel.loadIfNeeded()
        XCTAssertEqual(repository.sectionTimesRequests, 1)
        XCTAssertNil(viewModel.sectionTimes)
        XCTAssertEqual(viewModel.nextClassSelection, .fallbackFirst(course: first, remaining: [second]))

        // Leave Home and restore network; next appear retries and switches to next class.
        viewModel.handleDisappear()
        repository.sectionTimes = seedSectionTimes
        viewModel.handleAppear()
        await viewModel.loadIfNeeded()
        await sleeper.waitForSleepCount(1)

        XCTAssertEqual(repository.sectionTimesRequests, 2)
        XCTAssertNotNil(viewModel.sectionTimes)
        XCTAssertEqual(
            viewModel.nextClassSelection,
            .next(course: second, startTimeText: "14:30", remaining: [], nextEvaluationDate: expectedSecondEnd)
        )
        XCTAssertEqual(sleeper.recordedDelays[0], 14400, accuracy: 1)
    }

    func testMockSectionTimesMatchesBackendSeedValues() async throws {
        let sectionTimes = try await MockScheduleRepository().fetchSectionTimes()
        XCTAssertEqual(sectionTimes.version, "2026.12.07")
        XCTAssertEqual(sectionTimes.effectiveFrom, "2026-09-01")
        XCTAssertTrue(sectionTimes.reference)
        XCTAssertEqual(sectionTimes.timeZone, "Asia/Shanghai")
        XCTAssertEqual(sectionTimes.defaultCampus, "haizhu")
        XCTAssertEqual(sectionTimes.campuses.count, 2)
        XCTAssertEqual(sectionTimes.campuses[0].id, "haizhu")
        XCTAssertEqual(sectionTimes.campuses[0].periods.count, 10)
        XCTAssertEqual(sectionTimes.period(for: 1, campusID: "haizhu")?.start, "08:30")
        XCTAssertEqual(sectionTimes.period(for: 5, campusID: "haizhu")?.start, "14:30")
        XCTAssertEqual(sectionTimes.period(for: 5, campusID: "huadu")?.start, "14:00")
        XCTAssertEqual(sectionTimes.period(for: 10, campusID: "huadu")?.end, "20:30")
    }

    func testRemoteSectionTimesDecodesEndpointContract() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SectionTimesURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            SectionTimesURLProtocol.body = ""
            SectionTimesURLProtocol.statusCode = 200
            SectionTimesURLProtocol.requestCount = 0
            SectionTimesURLProtocol.requestedURL = nil
        }

        let environment = AppEnvironment(
            networkEnvironment: .prod,
            dataSourceMode: .remote,
            isDebug: false,
            clientType: "IOS"
        )
        environment.baseURL = try XCTUnwrap(URL(string: "https://synthetic.example"))
        let apiClient = APIClient(
            environment: environment,
            session: session,
            tokenProvider: { nil },
            onUnauthorized: {}
        )
        let repository = RemoteScheduleRepository(apiClient: apiClient)
        SectionTimesURLProtocol.body = """
        {"success":true,"data":{"version":"2026.12.07","effectiveFrom":"2026-09-01","reference":true,"timeZone":"Asia/Shanghai","defaultCampus":"haizhu","campuses":[{"id":"haizhu","name":"海珠校区","periods":[{"number":1,"start":"08:30","end":"09:10"}]}]}}
        """

        let result = try await repository.fetchSectionTimes()
        XCTAssertEqual(SectionTimesURLProtocol.requestedURL?.path, "/schedule/section-times")
        XCTAssertEqual(SectionTimesURLProtocol.requestCount, 1)
        XCTAssertEqual(result.defaultCampus, "haizhu")
        XCTAssertEqual(result.period(for: 1)?.end, "09:10")
    }

    func testRemoteScheduleRepositoryCachesSectionTimesForSessionAndRetriesAfterFailure() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SectionTimesURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            SectionTimesURLProtocol.body = ""
            SectionTimesURLProtocol.statusCode = 200
            SectionTimesURLProtocol.requestCount = 0
            SectionTimesURLProtocol.requestedURL = nil
        }

        let environment = AppEnvironment(
            networkEnvironment: .prod,
            dataSourceMode: .remote,
            isDebug: false,
            clientType: "IOS"
        )
        environment.baseURL = try XCTUnwrap(URL(string: "https://synthetic.example"))
        let apiClient = APIClient(
            environment: environment,
            session: session,
            tokenProvider: { nil },
            onUnauthorized: {}
        )
        let repository = RemoteScheduleRepository(apiClient: apiClient)

        // First call fails and must not populate the session cache.
        SectionTimesURLProtocol.statusCode = 500
        SectionTimesURLProtocol.body = #"{"success":false,"message":"unavailable"}"#
        do {
            _ = try await repository.fetchSectionTimes()
            XCTFail("Expected fetchSectionTimes to throw on HTTP 500")
        } catch {
            XCTAssertNil(repository.cachedSectionTimes)
        }
        XCTAssertEqual(SectionTimesURLProtocol.requestCount, 1)

        // Retry after recovery succeeds and caches the response for the session.
        SectionTimesURLProtocol.statusCode = 200
        SectionTimesURLProtocol.body = """
        {"success":true,"data":{"version":"2026.12.07","effectiveFrom":"2026-09-01","reference":true,"timeZone":"Asia/Shanghai","defaultCampus":"haizhu","campuses":[{"id":"haizhu","name":"海珠校区","periods":[{"number":1,"start":"08:30","end":"09:10"}]}]}}
        """
        let fetched = try await repository.fetchSectionTimes()
        XCTAssertEqual(SectionTimesURLProtocol.requestCount, 2)
        XCTAssertEqual(repository.cachedSectionTimes, fetched)

        // Subsequent calls and fresh ScheduleViewModels reuse the session cache without hitting the network.
        let cachedAgain = try await repository.fetchSectionTimes()
        XCTAssertEqual(cachedAgain, fetched)
        XCTAssertEqual(SectionTimesURLProtocol.requestCount, 2)

        let scheduleViewModel = ScheduleViewModel(repository: repository)
        XCTAssertEqual(scheduleViewModel.sectionTimes, fetched)

        // Clearing the cache on session end allows fetching again in a new session.
        repository.clearSectionTimesCache()
        XCTAssertNil(repository.cachedSectionTimes)
        _ = try await repository.fetchSectionTimes()
        XCTAssertEqual(SectionTimesURLProtocol.requestCount, 3)
    }
}

private final class HomeNextClassClock {
    var date: Date
    init(date: Date) { self.date = date }
}

@MainActor
private final class HomeNextClassSleeper {
    private(set) var recordedDelays: [TimeInterval] = []
    private(set) var latestWasCancelled = false
    private var continuations: [UUID: CheckedContinuation<Void, Error>] = [:]
    private var cancelledTokens: Set<UUID> = []
    private var latestToken: UUID?
    private var sleepCountWaiters: [(target: Int, continuation: CheckedContinuation<Void, Never>)] = []

    nonisolated deinit {}

    func sleep(_ delay: TimeInterval) async throws {
        let token = UUID()
        recordedDelays.append(delay)
        latestToken = token
        latestWasCancelled = false
        notifyWaiters()

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                if Task.isCancelled || self.cancelledTokens.remove(token) != nil {
                    if self.latestToken == token {
                        self.latestWasCancelled = true
                    }
                    continuation.resume(throwing: CancellationError())
                } else {
                    self.continuations[token] = continuation
                }
            }
        } onCancel: {
            Task { @MainActor in
                if self.latestToken == token {
                    self.latestWasCancelled = true
                }
                if let cont = self.continuations.removeValue(forKey: token) {
                    cont.resume(throwing: CancellationError())
                } else {
                    self.cancelledTokens.insert(token)
                }
            }
        }
    }

    func resumeLatest() {
        guard let token = latestToken,
              let cont = continuations.removeValue(forKey: token) else {
            return
        }
        cont.resume()
    }

    func waitForSleepCount(_ count: Int) async {
        if recordedDelays.count >= count { return }
        await withCheckedContinuation { continuation in
            sleepCountWaiters.append((target: count, continuation: continuation))
        }
    }

    private func notifyWaiters() {
        var remaining: [(target: Int, continuation: CheckedContinuation<Void, Never>)] = []
        for waiter in sleepCountWaiters {
            if recordedDelays.count >= waiter.target {
                waiter.continuation.resume()
            } else {
                remaining.append(waiter)
            }
        }
        sleepCountWaiters = remaining
    }
}

@MainActor
private final class HomeNextClassScheduleStub: ScheduleRepository {
    let schedule: WeeklySchedule
    var sectionTimes: SectionTimes?
    let onFetchSectionTimes: (() -> Void)?
    private(set) var sectionTimesRequests = 0

    init(
        schedule: WeeklySchedule,
        sectionTimes: SectionTimes?,
        onFetchSectionTimes: (() -> Void)? = nil
    ) {
        self.schedule = schedule
        self.sectionTimes = sectionTimes
        self.onFetchSectionTimes = onFetchSectionTimes
    }

    nonisolated deinit {}

    func fetchWeeklySchedule(weekIndex: Int?) async throws -> WeeklySchedule {
        schedule
    }

    func fetchCurrentWeeklySchedule() async throws -> WeeklySchedule {
        schedule
    }

    func fetchSectionTimes() async throws -> SectionTimes {
        sectionTimesRequests += 1
        onFetchSectionTimes?()
        guard let sectionTimes else {
            throw ScheduleSectionTimesError.unavailable
        }
        return sectionTimes
    }
}

private final class SectionTimesURLProtocol: URLProtocol {
    static var body = ""
    static var statusCode = 200
    static var requestCount = 0
    static var requestedURL: URL?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.requestCount += 1
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: Self.statusCode, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        Self.requestedURL = url
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(Self.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
