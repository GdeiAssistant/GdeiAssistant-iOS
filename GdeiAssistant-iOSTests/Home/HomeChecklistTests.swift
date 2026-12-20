import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class HomeChecklistTests: XCTestCase {
    private func localize(_ key: String) -> String {
        switch key {
        case "home.todoDelivery": return "快递代取"
        case "home.todoInteraction": return "互动消息"
        case "home.todoService": return "服务通知"
        case "home.todoAnnouncements": return "通知公告"
        case "home.todoDeliveryMeta": return "%d 单待完成"
        case "home.todoUnread": return "%d 条未读"
        default: return key
        }
    }

    private func order(_ id: String, state: DeliveryOrderState) -> DeliveryOrder {
        DeliveryOrder(
            orderID: id,
            displayName: "user",
            name: "代取",
            pickupCode: "0000",
            contactPhone: "000",
            price: 1,
            company: "驿站",
            address: "教学楼",
            state: state,
            remarks: "",
            orderTime: "刚刚"
        )
    }

    func testNoSourcesMeansNoRows() {
        XCTAssertTrue(HomeChecklist.items(input: HomeChecklistInput(), localize: localize).isEmpty)
    }

    func testZeroAndInvalidCountsAreHidden() {
        let input = HomeChecklistInput(
            deliveryPending: 0,
            interactionUnread: -3,
            serviceUnread: nil,
            announcementUnread: 0
        )
        XCTAssertTrue(HomeChecklist.items(input: input, localize: localize).isEmpty)
    }

    func testRowsKeepWebOrderAndCapAtFour() {
        let input = HomeChecklistInput(
            deliveryPending: 2,
            interactionUnread: 5,
            serviceUnread: 1,
            announcementUnread: 3
        )
        let items = HomeChecklist.items(input: input, localize: localize)
        XCTAssertEqual(items.map(\.kind), [.delivery, .interaction, .service, .announcement])
        XCTAssertEqual(items.map(\.count), [2, 5, 1, 3])
        XCTAssertEqual(items.first?.title(localize: localize), "快递代取")
        XCTAssertEqual(items.first?.tag(localize: localize), "home.todoTagDelivery")
    }

    func testMetaUsesTheRealCount() {
        let input = HomeChecklistInput(deliveryPending: 2, interactionUnread: 7)
        let items = HomeChecklist.items(input: input, localize: localize)
        XCTAssertEqual(items[0].meta(localize: localize), "2 单待完成")
        XCTAssertEqual(items[1].meta(localize: localize), "7 条未读")
        XCTAssertEqual(items[0].route, .delivery)
        XCTAssertEqual(items[1].route, .interaction)
    }

    func testPendingDeliveryCountsWaitingAndInProgressOnly() {
        let summary = DeliveryMineSummary(
            published: [
                order("waiting", state: .pending),
                order("done", state: .completed)
            ],
            accepted: [
                order("delivering", state: .delivering),
                order("unknown", state: .unknown)
            ]
        )
        XCTAssertEqual(HomeChecklist.pendingDeliveryCount(in: summary), 2)
    }

    func testDotStatusMatchesChecklistKind() {
        let input = HomeChecklistInput(
            deliveryPending: 1,
            interactionUnread: 2,
            serviceUnread: 3,
            announcementUnread: 4
        )
        let items = HomeChecklist.items(input: input, localize: localize)
        XCTAssertEqual(items.map(\.dotStatus), [.jade, .kapok, .amber, .amber])
    }

    private func withSelectedLocale(_ locale: String, body: () throws -> Void) rethrows {
        let defaults = UserDefaults.standard
        let key = AppConstants.UserDefaultsKeys.selectedLocale
        let previous = defaults.object(forKey: key)
        defaults.set(locale, forKey: key)
        defer {
            if let previous {
                defaults.set(previous, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }
        try body()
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
            teacherName: "Teacher",
            location: "教学楼 D202",
            dayOfWeek: day,
            startSection: startSection,
            endSection: endSection,
            weekIndices: weeks
        )
    }

    func testGreetingLineUsesFormalCopyAndBeijingTime() throws {
        // UTC hours (00:30, 06:00, 12:00) fall in different greeting buckets than
        // Beijing hours (08:30, 14:00, 20:00), so a UTC default would fail every check.
        let morning = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-07T00:30:00Z"))
        let afternoon = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-07T06:00:00Z"))
        let evening = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-07T12:00:00Z"))

        withSelectedLocale("zh-CN") {
            XCTAssertEqual(
                HomeViewModel.greetingLine(
                    on: morning,
                    displayName: "林知远",
                    courseCount: 2
                ),
                "早上好，林知远。今日有 2 节课。"
            )
            XCTAssertEqual(
                HomeViewModel.greetingLine(
                    on: morning,
                    displayName: "林知远",
                    courseCount: 1
                ),
                "早上好，林知远。今日有 1 节课。"
            )
            XCTAssertEqual(
                HomeViewModel.greetingLine(
                    on: afternoon,
                    displayName: " ",
                    courseCount: 0
                ),
                "下午好。今日无课。"
            )
            XCTAssertEqual(
                HomeViewModel.greetingLine(
                    on: evening,
                    displayName: "林知远",
                    courseCount: nil
                ),
                "晚上好，林知远。"
            )
        }
    }

    func testEnglishPluralsForGreetingAndChecklistCount() throws {
        let morning = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-07T00:30:00Z"))

        withSelectedLocale("en") {
            XCTAssertEqual(
                HomeViewModel.greetingLine(
                    on: morning,
                    displayName: "Lin",
                    courseCount: 1
                ),
                "Good morning, Lin. 1 class today."
            )
            XCTAssertEqual(
                HomeViewModel.greetingLine(
                    on: morning,
                    displayName: "Lin",
                    courseCount: 2
                ),
                "Good morning, Lin. 2 classes today."
            )
            XCTAssertEqual(
                HomeViewModel.greetingLine(
                    on: morning,
                    displayName: " ",
                    courseCount: 0
                ),
                "Good morning. No classes today."
            )
            XCTAssertEqual(HomeChecklist.countText(for: 1), "1 item")
            XCTAssertEqual(HomeChecklist.countText(for: 3), "3 items")
        }
    }

    func testHongKongLocaleKeepsColloquialCantoneseCopy() throws {
        let morning = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-07T00:30:00Z"))
        let afternoon = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-07T06:00:00Z"))

        withSelectedLocale("zh-HK") {
            XCTAssertEqual(
                HomeViewModel.greetingLine(
                    on: morning,
                    displayName: "林知遠",
                    courseCount: 2
                ),
                "早晨，林知遠。今日有 2 堂。"
            )
            XCTAssertEqual(
                HomeViewModel.greetingLine(
                    on: afternoon,
                    displayName: " ",
                    courseCount: 0
                ),
                "午安。今日冇堂。"
            )
            XCTAssertEqual(localizedString("home.firstClassTitle"), "今日第一堂")
            XCTAssertEqual(localizedString("home.remainingCourses"), "其餘課堂")
            XCTAssertEqual(localizedString("home.scheduleAction"), "睇課表")
        }
    }

    func testFirstCourseAndRemainingCoursesPreserveSectionOrderRegardlessOfClock() throws {
        // 2026-12-07 is a Monday in Beijing time.
        let at0900Beijing = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-07T01:00:00Z"))
        let at1300Beijing = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-07T05:00:00Z"))
        let at2100Beijing = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-07T13:00:00Z"))

        let morningCourse = course("math", name: "高等数学", startSection: 1, endSection: 2)
        let afternoonCourse = course("mobile", name: "移动应用开发", startSection: 7, endSection: 8)
        let eveningCourse = course("pe", name: "体育", startSection: 9, endSection: 10)
        let tuesdayCourse = course("english", name: "大学英语", day: 2, startSection: 3, endSection: 4)
        let otherWeekCourse = course("otherWeek", name: "选修课", day: 1, startSection: 1, endSection: 2, weeks: [7])
        let schedule = WeeklySchedule(
            weekIndex: 6,
            termName: "Synthetic",
            days: [
                CourseDaySection(
                    dayOfWeek: 1,
                    dayTitle: "周一",
                    dateText: "",
                    courses: [eveningCourse, otherWeekCourse, afternoonCourse, morningCourse]
                ),
                CourseDaySection(
                    dayOfWeek: 2,
                    dayTitle: "周二",
                    dateText: "",
                    courses: [tuesdayCourse]
                )
            ]
        )

        // The card always shows today's first course and the rest in section order,
        // without filtering by the current time of day.
        for instant in [at0900Beijing, at1300Beijing, at2100Beijing] {
            let courses = HomeViewModel.todayCourses(in: schedule, on: instant)
            XCTAssertEqual(courses.first?.id, "math")
            XCTAssertEqual(Array(courses.dropFirst()).map(\.id), ["mobile", "pe"])
            XCTAssertEqual(courses.count, 3)
        }
    }

    func testResumeOnNextMorningReselectsCoursesAndRefreshesScheduleOnWeekChange() async throws {
        // 2026-12-07 Monday, 2026-12-08 Tuesday (same week), 2026-12-14 next Monday (new week).
        let monday = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-07T01:00:00Z"))
        let tuesday = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-08T01:00:00Z"))
        let nextMonday = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-14T01:00:00Z"))

        let week6Schedule = WeeklySchedule(
            weekIndex: 6,
            termName: "Synthetic",
            days: [
                CourseDaySection(
                    dayOfWeek: 1,
                    dayTitle: "周一",
                    dateText: "",
                    courses: [course("math", name: "高等数学", day: 1, startSection: 1, endSection: 2, weeks: [6])]
                ),
                CourseDaySection(
                    dayOfWeek: 2,
                    dayTitle: "周二",
                    dateText: "",
                    courses: [
                        course("algo", name: "算法设计", day: 2, startSection: 5, endSection: 6, weeks: [6]),
                        course("english", name: "大学英语", day: 2, startSection: 3, endSection: 4, weeks: [6])
                    ]
                )
            ]
        )
        let week7Schedule = WeeklySchedule(
            weekIndex: 7,
            termName: "Synthetic",
            days: [
                CourseDaySection(
                    dayOfWeek: 1,
                    dayTitle: "周一",
                    dateText: "",
                    courses: [course("physics", name: "大学物理", day: 1, startSection: 1, endSection: 2, weeks: [7])]
                )
            ]
        )

        let clock = HomeChecklistTestClock(date: monday)
        let scheduleRepository = HomeChecklistScheduleStub(schedules: [week6Schedule, week7Schedule])
        let viewModel = HomeViewModel(
            scheduleRepository: scheduleRepository,
            messagesRepository: nil,
            deliveryRepository: nil,
            now: { clock.date }
        )

        await viewModel.loadIfNeeded()
        XCTAssertEqual(scheduleRepository.currentRequests, 1)
        XCTAssertEqual(viewModel.todayDate, monday)
        XCTAssertEqual(viewModel.todayCourses.map(\.id), ["math"])

        // Resuming the next morning in the same week re-selects Tuesday's courses without refetching.
        clock.date = tuesday
        await viewModel.loadIfNeeded()
        XCTAssertEqual(scheduleRepository.currentRequests, 1)
        XCTAssertEqual(viewModel.todayDate, tuesday)
        XCTAssertEqual(viewModel.todayCourses.map(\.id), ["english", "algo"])

        // Resuming in a new week refreshes the timetable and selects the new week's courses.
        clock.date = nextMonday
        await viewModel.loadIfNeeded()
        XCTAssertEqual(scheduleRepository.currentRequests, 2)
        XCTAssertEqual(viewModel.todayDate, nextMonday)
        XCTAssertEqual(viewModel.currentSchedule?.weekIndex, 7)
        XCTAssertEqual(viewModel.todayCourses.map(\.id), ["physics"])
    }

    func testLogoutAndExpiryIsolateHomeAndProfileAcrossLogins() async throws {
        for expires in [false, true] {
            let container = AppContainer.testing
            TestLifetimeRetainer.retain(container)
            let auth = AuthRepositorySpy()
            let manager = container.authManager
            manager.configure(repository: auth, dataSourceModeProvider: { .remote })
            try await manager.login(username: auth.profile.username, password: "test")
            let profile = container.makeProfileViewModel()
            let home = container.makeHomeViewModel()
            let messages = HomeChecklistMessagesStub(unreadCount: 2)
            home.updateRepositories(
                scheduleRepository: HomeChecklistScheduleStub(), messagesRepository: messages, deliveryRepository: nil
            )
            await home.loadIfNeeded()
            XCTAssertNotNil(home.currentSchedule)
            XCTAssertEqual(home.checklistItems.first?.count, 2)
            XCTAssertEqual(profile.displayProfile, auth.profile)
            profile.nickname = "Unpublished draft"
            messages.suspendRequests = [2]
            let pending = Task { await home.refreshChecklist() }
            await messages.waitForSuspendedRequest(2)

            if expires { manager.handleUnauthorized() } else { await manager.logout() }
            XCTAssertNil(profile.displayProfile)
            XCTAssertTrue(profile.nickname.isEmpty)
            XCTAssertNil(home.currentSchedule)
            XCTAssertTrue(home.checklistItems.isEmpty)

            auth.loginResponse = LoginResponse(token: "second-token")
            auth.profile = MockLoginSchools.profile
            let school = MockLoginSchools.second.access
            try await manager.login(username: auth.profile.username, password: "test", school: school)
            messages.resumeSuspendedRequest(2, returning: 9)
            await pending.value
            await home.loadIfNeeded()
            XCTAssertNil(home.currentSchedule)
            XCTAssertTrue(home.checklistItems.isEmpty)
            XCTAssertEqual(profile.displayProfile, auth.profile)
            XCTAssertEqual(profile.nickname, auth.profile.nickname)
            XCTAssertEqual(container.makeProfileViewModel().displayProfile, auth.profile)
            let nextHome = container.makeHomeViewModel()
            XCTAssertEqual(nextHome.school, school)
            XCTAssertNil(nextHome.currentSchedule)
            XCTAssertTrue(nextHome.checklistItems.isEmpty)
        }
    }

    func testChecklistRefreshesOnReappearAfterMarkingMessagesRead() async throws {
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-07T01:00:00Z"))
        let scheduleRepository = HomeChecklistScheduleStub()
        let messagesRepository = HomeChecklistMessagesStub(unreadCount: 2)
        let viewModel = HomeViewModel(
            scheduleRepository: scheduleRepository,
            messagesRepository: messagesRepository,
            deliveryRepository: nil,
            now: { now }
        )

        await viewModel.loadIfNeeded()
        XCTAssertEqual(viewModel.checklistItems, [HomeChecklistItem(kind: .interaction, count: 2)])
        XCTAssertEqual(messagesRepository.unreadRequests, 1)

        try await messagesRepository.markAllNotificationsRead()
        await viewModel.loadIfNeeded()

        XCTAssertTrue(viewModel.checklistItems.isEmpty)
        XCTAssertEqual(messagesRepository.unreadRequests, 2)
        XCTAssertEqual(scheduleRepository.currentRequests, 1)
    }

    func testOverlappingChecklistRefreshCancelsStaleLoadAndKeepsLatestState() async throws {
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-07T01:00:00Z"))
        let scheduleRepository = HomeChecklistScheduleStub()
        let messagesRepository = HomeChecklistMessagesStub(unreadCount: 2)
        messagesRepository.suspendRequests = [1]
        let viewModel = HomeViewModel(
            scheduleRepository: scheduleRepository,
            messagesRepository: messagesRepository,
            deliveryRepository: nil,
            now: { now }
        )

        // Foreground resume starts an unread query that has not finished yet.
        let staleResumeLoad = Task { await viewModel.loadIfNeeded() }
        await messagesRepository.waitForSuspendedRequest(1)
        XCTAssertTrue(viewModel.isChecklistLoading)

        // User opens Messages, marks everything read, and returns to Home while load 1 is in flight.
        try await messagesRepository.markAllNotificationsRead()
        await viewModel.loadIfNeeded()
        XCTAssertEqual(messagesRepository.unreadRequests, 2)
        XCTAssertTrue(viewModel.checklistItems.isEmpty)
        XCTAssertFalse(viewModel.isChecklistLoading)

        // The stale response (2 unread) arrives later and must be discarded.
        messagesRepository.resumeSuspendedRequest(1, returning: 2)
        await staleResumeLoad.value
        XCTAssertTrue(messagesRepository.cancelledRequests.contains(1))
        XCTAssertTrue(viewModel.checklistItems.isEmpty)
        XCTAssertFalse(viewModel.isChecklistLoading)
    }

    func testStaleChecklistResponseFinishingBeforeNewerRefreshDoesNotOverwriteOrClearLoading() async throws {
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-07T01:00:00Z"))
        let scheduleRepository = HomeChecklistScheduleStub()
        let messagesRepository = HomeChecklistMessagesStub(unreadCount: 2)
        messagesRepository.suspendRequests = [1, 2]
        let viewModel = HomeViewModel(
            scheduleRepository: scheduleRepository,
            messagesRepository: messagesRepository,
            deliveryRepository: nil,
            now: { now }
        )

        let first = Task { await viewModel.loadChecklistIfNeeded() }
        await messagesRepository.waitForSuspendedRequest(1)
        XCTAssertTrue(viewModel.isChecklistLoading)

        let second = Task { await viewModel.loadChecklistIfNeeded() }
        await messagesRepository.waitForSuspendedRequest(2)
        XCTAssertEqual(messagesRepository.unreadRequests, 2)

        // Stale request 1 resolves while request 2 is still running.
        messagesRepository.resumeSuspendedRequest(1, returning: 2)
        await first.value
        XCTAssertTrue(messagesRepository.cancelledRequests.contains(1))
        XCTAssertTrue(viewModel.checklistItems.isEmpty)
        XCTAssertTrue(viewModel.isChecklistLoading)

        // Newer request 2 resolves with the latest count.
        messagesRepository.resumeSuspendedRequest(2, returning: 1)
        await second.value
        XCTAssertEqual(viewModel.checklistItems, [HomeChecklistItem(kind: .interaction, count: 1)])
        XCTAssertFalse(viewModel.isChecklistLoading)
    }

    func testHomeTileEntriesPreserveAuditedCommonServicesOrder() {
        XCTAssertEqual(
            Array(HomeEntryConfig.homeTileEntries.prefix(4).map(\.destination)),
            [.card, .grade, .library, .delivery]
        )
        XCTAssertEqual(HomeEntryConfig.homeTileEntries.count, 6)
        XCTAssertFalse(HomeEntryConfig.homeTileEntries.contains { $0.destination == .express })
    }
}

private final class HomeChecklistTestClock {
    var date: Date

    init(date: Date) {
        self.date = date
    }
}

@MainActor
private final class HomeChecklistScheduleStub: ScheduleRepository {
    var currentRequests = 0
    private let schedules: [WeeklySchedule]

    init(schedules: [WeeklySchedule] = [WeeklySchedule(weekIndex: 6, termName: "Synthetic", days: [])]) {
        self.schedules = schedules
    }

    nonisolated deinit {}

    func fetchWeeklySchedule(weekIndex: Int?) async throws -> WeeklySchedule {
        WeeklySchedule(weekIndex: weekIndex ?? 6, termName: "Synthetic", days: [])
    }

    func fetchCurrentWeeklySchedule() async throws -> WeeklySchedule {
        currentRequests += 1
        let index = min(currentRequests - 1, max(schedules.count - 1, 0))
        return schedules[index]
    }
}

@MainActor
private final class HomeChecklistMessagesStub: MessagesRepository {
    var unreadCount: Int
    var unreadRequests = 0
    var suspendRequests: Set<Int> = []
    private(set) var cancelledRequests: Set<Int> = []
    private var suspendedContinuations: [Int: CheckedContinuation<Int, Error>] = [:]
    private var requestStartedContinuations: [Int: CheckedContinuation<Void, Never>] = [:]

    init(unreadCount: Int) {
        self.unreadCount = unreadCount
    }

    nonisolated deinit {}

    func fetchAnnouncementPage(start: Int, size: Int) async throws -> [AppNotificationItem] { [] }

    func fetchInteractionNotifications(start: Int, size: Int) async throws -> [AppNotificationItem] { [] }

    func fetchInteractionUnreadCount() async throws -> Int {
        unreadRequests += 1
        let requestNumber = unreadRequests
        if suspendRequests.contains(requestNumber) {
            let value = try await withCheckedThrowingContinuation { continuation in
                suspendedContinuations[requestNumber] = continuation
                requestStartedContinuations.removeValue(forKey: requestNumber)?.resume()
            }
            if Task.isCancelled {
                cancelledRequests.insert(requestNumber)
            }
            return value
        }
        return unreadCount
    }

    func fetchAnnouncementDetail(id: String) async throws -> AnnouncementDetailItem {
        throw CancellationError()
    }

    func fetchFestival() async throws -> Festival? { nil }

    func markNotificationRead(notificationID: String) async throws {
        unreadCount = max(0, unreadCount - 1)
    }

    func markAllNotificationsRead() async throws {
        unreadCount = 0
    }

    func waitForSuspendedRequest(_ requestNumber: Int) async {
        if suspendedContinuations[requestNumber] != nil { return }
        await withCheckedContinuation { requestStartedContinuations[requestNumber] = $0 }
    }

    func resumeSuspendedRequest(_ requestNumber: Int, returning value: Int) {
        suspendedContinuations.removeValue(forKey: requestNumber)?.resume(returning: value)
    }
}
