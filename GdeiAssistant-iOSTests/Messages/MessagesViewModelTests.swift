import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class MessagesViewModelTests: XCTestCase {
    func testMessagesTabsShowTheirOwnSections() {
        XCTAssertEqual(MessagesFilterTab.allCases, [.all, .notices, .interaction, .directMessages])
        for tab in MessagesFilterTab.allCases {
            XCTAssertFalse(tab.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        // The view renders `tab.sections`, so dropping or swapping a section fails here.
        XCTAssertEqual(MessagesFilterTab.all.sections, [.directMessages, .festival, .news, .systemNotices, .interaction])
        XCTAssertEqual(MessagesFilterTab.notices.sections, [.festival, .news, .systemNotices])
        XCTAssertEqual(MessagesFilterTab.interaction.sections, [.interaction])
        XCTAssertEqual(MessagesFilterTab.directMessages.sections, [.directMessages])
    }

    func testFirstOpenAfterHomeUnreadPrefetchStillLoadsNoticeSections() async {
        let newsStub = MessagesNewsStubRepository()
        let messagesStub = MessagesPhase4StubRepository()
        newsStub.newsItems = [Self.makeNews(id: "n1")]
        messagesStub.announcements = [Self.makeNotice(id: "a1")]
        let vm = MessagesViewModel(newsRepository: newsStub, messagesRepository: messagesStub)
        TestLifetimeRetainer.retain(vm)

        // Home prefetch loads only unread counts; empty interactions still mark hasLoadedOnce.
        await vm.refreshUnreadCounts()
        XCTAssertTrue(vm.hasLoadedOnce)
        XCTAssertTrue(vm.newsItems.isEmpty)

        await vm.loadIfNeeded()
        XCTAssertEqual(vm.newsItems.map(\.id), ["n1"])
        XCTAssertEqual(vm.systemNoticeItems.map(\.id), ["a1"])

        // A second appearance does not reload the sections.
        newsStub.newsItems = [Self.makeNews(id: "n2")]
        await vm.loadIfNeeded()
        XCTAssertEqual(vm.newsItems.map(\.id), ["n1"])
    }

    func testInteractionListMarkAllReadUpdatesSharedBadgeAndInvalidatesOverviewRequests() async {
        let messagesStub = MessagesPhase4StubRepository()
        messagesStub.interactions = [
            Self.makeInteraction(id: "i1", isRead: false),
            Self.makeInteraction(id: "i2", isRead: false)
        ]
        messagesStub.unreadCount = 2
        let overview = MessagesViewModel(newsRepository: MessagesNewsStubRepository(), messagesRepository: messagesStub)
        overview.currentAccountID = "account-a"
        // Same factory the Messages view uses; removing its callback assignment fails this test.
        let list = overview.makeInteractionListViewModel { InteractionMessageListViewModel(repository: messagesStub) }
        TestLifetimeRetainer.retain(overview)
        TestLifetimeRetainer.retain(list)

        await overview.refreshInteractionItems()
        await list.refresh()
        XCTAssertEqual(overview.totalUnreadCount, 2)

        messagesStub.suspendNextInteractionFetch = true
        let inFlightOverview = Task { await overview.refreshInteractionItems() }
        await messagesStub.waitForSuspendedInteractionFetch()

        await list.markAllNotificationsRead()
        XCTAssertEqual(overview.interactionUnreadCount, 0, "Tab badge source must follow the list's mark-all-read")
        XCTAssertEqual(overview.totalUnreadCount, 0)

        messagesStub.resumeSuspendedInteractionFetch(returning: [
            Self.makeInteraction(id: "i1", isRead: false),
            Self.makeInteraction(id: "i2", isRead: false)
        ])
        await inFlightOverview.value
        XCTAssertEqual(overview.interactionUnreadCount, 0, "In-flight overview must not write back the old count")
        XCTAssertTrue(overview.interactionNoticeItems.allSatisfy(\.isRead))
    }

    func testUnreadCountFailureKeepsLastKnownTotalAndSurfacesRetry() async {
        let messagesStub = MessagesPhase4StubRepository()
        messagesStub.interactions = [Self.makeInteraction(id: "i1", isRead: false)]
        messagesStub.unreadCount = 12
        let overview = MessagesViewModel(newsRepository: MessagesNewsStubRepository(), messagesRepository: messagesStub)
        let list = InteractionMessageListViewModel(repository: messagesStub)
        TestLifetimeRetainer.retain(overview)
        TestLifetimeRetainer.retain(list)

        await overview.refreshInteractionItems()
        await list.refresh()
        XCTAssertEqual(overview.interactionUnreadCount, 12)
        XCTAssertEqual(list.interactionUnreadCount, 12)

        messagesStub.unreadCountError = MessagesPhase4StubError.unavailable
        await overview.refreshInteractionItems()
        XCTAssertEqual(overview.interactionUnreadCount, 12, "Preview count must not replace the known total")
        XCTAssertNotNil(overview.interactionErrorMessage)
        XCTAssertEqual(overview.interactionNoticeItems.map(\.id), ["i1"])

        await list.refresh()
        XCTAssertEqual(list.interactionUnreadCount, 12)
        XCTAssertNotNil(list.unreadCountErrorMessage)
        XCTAssertEqual(list.items.map(\.id), ["i1"])

        messagesStub.unreadCountError = nil
        await overview.refreshInteractionItems()
        XCTAssertNil(overview.interactionErrorMessage)
    }

    func testReadEventFromAnotherAccountIsIgnored() async {
        let messagesStub = MessagesPhase4StubRepository()
        messagesStub.interactions = [Self.makeInteraction(id: "i1", isRead: false)]
        messagesStub.unreadCount = 3
        let overview = MessagesViewModel(newsRepository: MessagesNewsStubRepository(), messagesRepository: messagesStub)
        TestLifetimeRetainer.retain(overview)
        overview.currentAccountID = "account-b"
        await overview.refreshInteractionItems()

        await overview.applyInteractionReadEvent(.markedAllRead, accountID: "account-a")
        XCTAssertEqual(overview.interactionUnreadCount, 3, "Account A's event must not change account B")
        XCTAssertFalse(overview.interactionNoticeItems[0].isRead)
    }

    func testHomeEntryInteractionListReportsMarkAllReadToSharedOverview() async {
        let messagesStub = MessagesPhase4StubRepository()
        messagesStub.interactions = [Self.makeInteraction(id: "i1", isRead: false)]
        messagesStub.unreadCount = 1
        let overview = MessagesViewModel(newsRepository: MessagesNewsStubRepository(), messagesRepository: messagesStub)
        overview.currentAccountID = "account-a"
        // HomeView builds its list exactly like this, on the MainTabView-owned overview.
        let list = overview.makeInteractionListViewModel { InteractionMessageListViewModel(repository: messagesStub) }
        TestLifetimeRetainer.retain(overview)
        TestLifetimeRetainer.retain(list)

        await overview.refreshUnreadCounts()
        XCTAssertEqual(overview.totalUnreadCount, 1)
        await list.refresh()
        await list.markAllNotificationsRead()
        XCTAssertEqual(overview.totalUnreadCount, 0, "Tab badge must clear without switching tabs")
    }

    func testListMarkAllCompletingAfterAccountSwitchDoesNotTouchNewAccount() async {
        let messagesStub = MessagesPhase4StubRepository()
        messagesStub.interactions = [Self.makeInteraction(id: "i1", isRead: false)]
        messagesStub.unreadCount = 1
        let overview = MessagesViewModel(newsRepository: MessagesNewsStubRepository(), messagesRepository: messagesStub)
        overview.currentAccountID = "account-a"
        let list = overview.makeInteractionListViewModel { InteractionMessageListViewModel(repository: messagesStub) }
        TestLifetimeRetainer.retain(overview)
        TestLifetimeRetainer.retain(list)
        await list.refresh()

        messagesStub.suspendNextMarkAll = true
        let markAll = Task { await list.markAllNotificationsRead() }
        await messagesStub.waitForSuspendedMarkAll()

        // Session switches to account B while A's request is in flight.
        overview.currentAccountID = "account-b"
        overview.clearSessionState()
        messagesStub.unreadCount = 5
        await overview.refreshInteractionItems()
        XCTAssertEqual(overview.interactionUnreadCount, 5)

        messagesStub.resumeSuspendedMarkAll()
        await markAll.value
        XCTAssertEqual(overview.interactionUnreadCount, 5, "Late completion for account A must not zero account B")
        XCTAssertFalse(overview.interactionNoticeItems.allSatisfy(\.isRead))
        XCTAssertEqual(list.interactionUnreadCount, 1, "The stale list must ignore the completion too")
    }

    func testListReadAfterCountFailureRefetchesAuthoritativeTotalAndNeverDoubleCounts() async {
        let messagesStub = MessagesPhase4StubRepository()
        messagesStub.interactions = [
            Self.makeInteraction(id: "i1", isRead: false),
            Self.makeInteraction(id: "i2", isRead: false)
        ]
        messagesStub.unreadCount = 12
        let overview = MessagesViewModel(newsRepository: MessagesNewsStubRepository(), messagesRepository: messagesStub)
        overview.currentAccountID = "account-a"
        let list = overview.makeInteractionListViewModel { InteractionMessageListViewModel(repository: messagesStub) }
        TestLifetimeRetainer.retain(overview)
        TestLifetimeRetainer.retain(list)
        await overview.refreshInteractionItems()
        XCTAssertEqual(overview.interactionUnreadCount, 12)

        // The list's own count request fails, so its local count is unknown (0).
        messagesStub.unreadCountError = MessagesPhase4StubError.unavailable
        await list.refresh()
        messagesStub.unreadCountError = nil
        XCTAssertEqual(list.interactionUnreadCount, 0)

        await list.markNotificationRead(notificationID: "i1")
        XCTAssertEqual(overview.interactionUnreadCount, 11, "Shared badge comes from the server, not the list's unknown count")
        XCTAssertTrue(overview.interactionNoticeItems.first { $0.id == "i1" }?.isRead ?? false)

        // The same id read again from the overview preview must not decrement a second time.
        await overview.markNotificationRead(notificationID: "i1")
        XCTAssertEqual(overview.interactionUnreadCount, 11)

        // A failed re-fetch keeps the last known total.
        messagesStub.unreadCountError = MessagesPhase4StubError.unavailable
        await list.markNotificationRead(notificationID: "i2")
        XCTAssertEqual(overview.interactionUnreadCount, 11)
    }

    func testLoadingNextPageKeepsUnreadCountRetryError() async {
        let messagesStub = MessagesPhase4StubRepository()
        messagesStub.interactions = (1...5).map { Self.makeInteraction(id: "i\($0)", isRead: false) }
        messagesStub.unreadCountError = MessagesPhase4StubError.unavailable
        let list = InteractionMessageListViewModel(repository: messagesStub)
        TestLifetimeRetainer.retain(list)

        await list.refresh()
        XCTAssertTrue(list.canLoadMore)
        XCTAssertNotNil(list.unreadCountErrorMessage)

        await list.loadNextPage()
        XCTAssertNotNil(list.unreadCountErrorMessage, "Paging must not clear the count retry prompt")
    }

    func testMessagesErrorVsEmptyFailedRefreshKeepsContentAndIgnoresCancellation() async {
        let newsStub = MessagesNewsStubRepository()
        let messagesStub = MessagesPhase4StubRepository()
        let socialStub = MessagesSocialUnreadStubRepository()

        newsStub.nextError = MessagesPhase4StubError.unavailable
        messagesStub.announcementError = MessagesPhase4StubError.unavailable
        messagesStub.interactionError = MessagesPhase4StubError.unavailable
        socialStub.unreadError = MessagesPhase4StubError.unavailable

        let vm = MessagesViewModel(
            newsRepository: newsStub,
            messagesRepository: messagesStub,
            socialRepository: socialStub
        )
        TestLifetimeRetainer.retain(vm)

        await vm.refresh()
        XCTAssertFalse(vm.hasAnyContent)
        XCTAssertTrue(vm.hasAnyError)
        XCTAssertNotNil(vm.newsErrorMessage)
        XCTAssertNotNil(vm.systemErrorMessage)
        XCTAssertNotNil(vm.interactionErrorMessage)
        XCTAssertNotNil(vm.directMessageErrorMessage)
        XCTAssertEqual(vm.totalUnreadCount, 0)

        // Successful refresh populates content and unread counts.
        newsStub.nextError = nil
        messagesStub.announcementError = nil
        messagesStub.interactionError = nil
        socialStub.unreadError = nil
        newsStub.newsItems = [Self.makeNews(id: "n1")]
        messagesStub.announcements = [Self.makeNotice(id: "a1")]
        messagesStub.interactions = [Self.makeInteraction(id: "i1", isRead: false)]
        messagesStub.unreadCount = 2
        socialStub.unreadTotal = 3

        await vm.refresh()
        XCTAssertTrue(vm.hasAnyContent)
        XCTAssertFalse(vm.hasAnyError)
        XCTAssertEqual(vm.newsItems.map(\.id), ["n1"])
        XCTAssertEqual(vm.systemNoticeItems.map(\.id), ["a1"])
        XCTAssertEqual(vm.interactionNoticeItems.map(\.id), ["i1"])
        XCTAssertEqual(vm.interactionUnreadCount, 2)
        XCTAssertEqual(vm.directMessageUnreadCount, 3)
        XCTAssertEqual(vm.totalUnreadCount, 5)

        // Failed refresh keeps existing content and exposes error messages for retry banners.
        newsStub.nextError = MessagesPhase4StubError.unavailable
        messagesStub.announcementError = MessagesPhase4StubError.unavailable
        messagesStub.interactionError = MessagesPhase4StubError.unavailable
        socialStub.unreadError = MessagesPhase4StubError.unavailable

        await vm.refresh()
        XCTAssertEqual(vm.newsItems.map(\.id), ["n1"])
        XCTAssertEqual(vm.systemNoticeItems.map(\.id), ["a1"])
        XCTAssertEqual(vm.interactionNoticeItems.map(\.id), ["i1"])
        XCTAssertEqual(vm.interactionUnreadCount, 2)
        XCTAssertEqual(vm.directMessageUnreadCount, 3)
        XCTAssertNotNil(vm.newsErrorMessage)
        XCTAssertNotNil(vm.systemErrorMessage)
        XCTAssertNotNil(vm.interactionErrorMessage)
        XCTAssertNotNil(vm.directMessageErrorMessage)

        // Cancellation does not wipe content or set error message.
        newsStub.nextError = CancellationError()
        messagesStub.announcementError = URLError(.cancelled)
        messagesStub.interactionError = CancellationError()
        socialStub.unreadError = CancellationError()

        await vm.refresh()
        XCTAssertEqual(vm.newsItems.map(\.id), ["n1"])
        XCTAssertEqual(vm.systemNoticeItems.map(\.id), ["a1"])
        XCTAssertEqual(vm.interactionNoticeItems.map(\.id), ["i1"])
        XCTAssertNil(vm.newsErrorMessage)
        XCTAssertNil(vm.systemErrorMessage)
        XCTAssertNil(vm.interactionErrorMessage)
        XCTAssertNil(vm.directMessageErrorMessage)
    }

    func testMessagesLatestRequestWinsForStaleSuccessAndStaleFailure() async {
        let newsStub = MessagesNewsStubRepository()
        let messagesStub = MessagesPhase4StubRepository()
        let vm = MessagesViewModel(newsRepository: newsStub, messagesRepository: messagesStub)
        TestLifetimeRetainer.retain(vm)

        // Stale success must be ignored.
        newsStub.suspendNextCall = true
        let staleTask = Task { await vm.refreshNews() }
        await newsStub.waitForSuspendedCall()

        newsStub.suspendNextCall = false
        newsStub.newsItems = [Self.makeNews(id: "fresh-news")]
        await vm.refreshNews()
        XCTAssertEqual(vm.newsItems.map(\.id), ["fresh-news"])

        newsStub.resumeSuspendedCall(returning: [Self.makeNews(id: "stale-news")])
        await staleTask.value
        XCTAssertEqual(vm.newsItems.map(\.id), ["fresh-news"])
        XCTAssertNil(vm.newsErrorMessage)

        // Stale failure must also be ignored.
        newsStub.suspendNextCall = true
        let staleFailingTask = Task { await vm.refreshNews() }
        await newsStub.waitForSuspendedCall()

        newsStub.suspendNextCall = false
        newsStub.newsItems = [Self.makeNews(id: "newer-news")]
        await vm.refreshNews()
        XCTAssertEqual(vm.newsItems.map(\.id), ["newer-news"])
        XCTAssertNil(vm.newsErrorMessage)

        newsStub.resumeSuspendedCall(throwing: MessagesPhase4StubError.unavailable)
        await staleFailingTask.value
        XCTAssertEqual(vm.newsItems.map(\.id), ["newer-news"])
        XCTAssertNil(vm.newsErrorMessage)
        XCTAssertFalse(vm.isNewsLoading)
    }

    func testMarkAllReadInvalidatesInFlightInteractionListAndUnreadCount() async {
        let messagesStub = MessagesPhase4StubRepository()
        messagesStub.interactions = [
            Self.makeInteraction(id: "i1", isRead: false),
            Self.makeInteraction(id: "i2", isRead: false)
        ]
        messagesStub.unreadCount = 2
        let vm = MessagesViewModel(newsRepository: MessagesNewsStubRepository(), messagesRepository: messagesStub)
        TestLifetimeRetainer.retain(vm)

        await vm.refreshInteractionItems()
        XCTAssertEqual(vm.interactionUnreadCount, 2)

        // Start a refresh that suspends before resolving with stale unread state.
        messagesStub.suspendNextInteractionFetch = true
        let inFlightRefresh = Task { await vm.refreshInteractionItems() }
        await messagesStub.waitForSuspendedInteractionFetch()

        // Mark all read succeeds while refresh is still in flight.
        await vm.markAllInteractionNotificationsRead()
        XCTAssertEqual(vm.interactionUnreadCount, 0)
        XCTAssertTrue(vm.interactionNoticeItems.allSatisfy(\.isRead))

        // Late completion of the pre-mutation refresh cannot restore unread count or items.
        messagesStub.resumeSuspendedInteractionFetch(returning: [
            Self.makeInteraction(id: "i1", isRead: false),
            Self.makeInteraction(id: "i2", isRead: false)
        ])
        await inFlightRefresh.value

        XCTAssertEqual(vm.interactionUnreadCount, 0)
        XCTAssertTrue(vm.interactionNoticeItems.allSatisfy(\.isRead))
    }

    func testInteractionListMarkAllReadInvalidatesInFlightRefreshAndKeepsContentOnFailure() async {
        let messagesStub = MessagesPhase4StubRepository()
        messagesStub.interactions = [Self.makeInteraction(id: "i1", isRead: false)]
        messagesStub.unreadCount = 4
        let vm = InteractionMessageListViewModel(repository: messagesStub)
        TestLifetimeRetainer.retain(vm)

        await vm.refresh()
        XCTAssertEqual(vm.items.map(\.id), ["i1"])
        XCTAssertEqual(vm.interactionUnreadCount, 4)

        // Failed refresh preserves loaded items and sets errorMessage for retry banner.
        messagesStub.interactionError = MessagesPhase4StubError.unavailable
        await vm.refresh()
        XCTAssertEqual(vm.items.map(\.id), ["i1"])
        XCTAssertEqual(vm.interactionUnreadCount, 4)
        XCTAssertNotNil(vm.errorMessage)

        // Mark all read invalidates in-flight refresh.
        messagesStub.interactionError = nil
        messagesStub.suspendNextInteractionFetch = true
        let staleRefresh = Task { await vm.refresh() }
        await messagesStub.waitForSuspendedInteractionFetch()

        await vm.markAllNotificationsRead()
        XCTAssertEqual(vm.interactionUnreadCount, 0)
        XCTAssertTrue(vm.items.allSatisfy(\.isRead))

        messagesStub.resumeSuspendedInteractionFetch(returning: [Self.makeInteraction(id: "i1", isRead: false)])
        await staleRefresh.value
        XCTAssertEqual(vm.interactionUnreadCount, 0)
        XCTAssertTrue(vm.items.allSatisfy(\.isRead))
    }

    func testSystemNoticeListLatestRequestWinsAndFailedRefreshKeepsItems() async {
        let messagesStub = MessagesPhase4StubRepository()
        messagesStub.announcements = [Self.makeNotice(id: "a1")]
        let vm = SystemNoticeListViewModel(repository: messagesStub)
        TestLifetimeRetainer.retain(vm)

        await vm.refresh()
        XCTAssertEqual(vm.items.map(\.id), ["a1"])

        messagesStub.announcementError = MessagesPhase4StubError.unavailable
        await vm.refresh()
        XCTAssertEqual(vm.items.map(\.id), ["a1"])
        XCTAssertNotNil(vm.errorMessage)

        messagesStub.announcementError = nil
        messagesStub.suspendNextAnnouncementFetch = true
        let staleTask = Task { await vm.refresh() }
        await messagesStub.waitForSuspendedAnnouncementFetch()

        messagesStub.suspendNextAnnouncementFetch = false
        messagesStub.announcements = [Self.makeNotice(id: "fresh-a")]
        await vm.refresh()
        XCTAssertEqual(vm.items.map(\.id), ["fresh-a"])

        messagesStub.resumeSuspendedAnnouncementFetch(throwing: MessagesPhase4StubError.unavailable)
        await staleTask.value
        XCTAssertEqual(vm.items.map(\.id), ["fresh-a"])
        XCTAssertNil(vm.errorMessage)
    }

    func testClearSessionStateResetsBadgesAndCachedItems() async {
        let newsStub = MessagesNewsStubRepository()
        let messagesStub = MessagesPhase4StubRepository()
        let socialStub = MessagesSocialUnreadStubRepository()
        newsStub.newsItems = [Self.makeNews(id: "n1")]
        messagesStub.announcements = [Self.makeNotice(id: "a1")]
        messagesStub.interactions = [Self.makeInteraction(id: "i1", isRead: false)]
        messagesStub.unreadCount = 2
        socialStub.unreadTotal = 4

        let vm = MessagesViewModel(
            newsRepository: newsStub,
            messagesRepository: messagesStub,
            socialRepository: socialStub
        )
        TestLifetimeRetainer.retain(vm)

        await vm.refresh()
        XCTAssertEqual(vm.totalUnreadCount, 6)
        XCTAssertTrue(vm.hasAnyContent)

        vm.clearSessionState()
        XCTAssertEqual(vm.interactionUnreadCount, 0)
        XCTAssertEqual(vm.directMessageUnreadCount, 0)
        XCTAssertEqual(vm.totalUnreadCount, 0)
        XCTAssertTrue(vm.newsItems.isEmpty)
        XCTAssertTrue(vm.systemNoticeItems.isEmpty)
        XCTAssertTrue(vm.interactionNoticeItems.isEmpty)
        XCTAssertFalse(vm.hasLoadedOnce)
    }

    private static func makeNews(id: String) -> NewsItem {
        NewsItem(id: id, type: 1, title: "Title \(id)", publishDate: "2026-12-06", content: "Body \(id)", sourceURL: nil)
    }

    private static func makeNotice(id: String) -> AppNotificationItem {
        AppNotificationItem(
            id: id,
            category: .system,
            module: nil,
            title: "Notice \(id)",
            message: "Message \(id)",
            createdAt: "2026-12-06",
            isRead: false,
            destination: .announcement,
            targetType: nil,
            targetID: id,
            targetSubID: nil
        )
    }

    private static func makeInteraction(id: String, isRead: Bool) -> AppNotificationItem {
        AppNotificationItem(
            id: id,
            category: .comment,
            module: "topic",
            title: "Interaction \(id)",
            message: "Reply \(id)",
            createdAt: "2026-12-06",
            isRead: isRead,
            destination: .topic,
            targetType: "comment",
            targetID: id,
            targetSubID: nil
        )
    }
}

private enum MessagesPhase4StubError: LocalizedError {
    case unavailable

    var errorDescription: String? { "Service unavailable" }
}

@MainActor
private final class MessagesNewsStubRepository: NewsRepository {
    var newsItems: [NewsItem] = []
    var nextError: Error?
    var suspendNextCall = false
    private var continuation: CheckedContinuation<[NewsItem], Error>?
    private var startedContinuation: CheckedContinuation<Void, Never>?

    nonisolated deinit {}

    func fetchNews(start: Int, size: Int) async throws -> [NewsItem] {
        if suspendNextCall {
            return try await withCheckedThrowingContinuation { cont in
                continuation = cont
                startedContinuation?.resume()
                startedContinuation = nil
            }
        }
        if let nextError { throw nextError }
        return newsItems
    }

    func fetchNewsDetail(id: String) async throws -> NewsItem {
        newsItems.first(where: { $0.id == id }) ?? NewsItem(id: id, type: 1, title: id, publishDate: "now", content: id, sourceURL: nil)
    }

    func waitForSuspendedCall() async {
        if continuation != nil { return }
        await withCheckedContinuation { startedContinuation = $0 }
    }

    func resumeSuspendedCall(returning items: [NewsItem]) {
        continuation?.resume(returning: items)
        continuation = nil
    }

    func resumeSuspendedCall(throwing error: Error) {
        continuation?.resume(throwing: error)
        continuation = nil
    }
}

@MainActor
private final class MessagesPhase4StubRepository: MessagesRepository {
    var announcements: [AppNotificationItem] = []
    var interactions: [AppNotificationItem] = []
    var unreadCount = 0
    var announcementError: Error?
    var interactionError: Error?
    var unreadCountError: Error?
    var suspendNextInteractionFetch = false
    var suspendNextAnnouncementFetch = false
    var suspendNextMarkAll = false

    private var markAllContinuation: CheckedContinuation<Void, Never>?
    private var markAllStarted: CheckedContinuation<Void, Never>?
    private var interactionContinuation: CheckedContinuation<[AppNotificationItem], Error>?
    private var interactionStarted: CheckedContinuation<Void, Never>?
    private var announcementContinuation: CheckedContinuation<[AppNotificationItem], Error>?
    private var announcementStarted: CheckedContinuation<Void, Never>?

    nonisolated deinit {}

    func fetchAnnouncementPage(start: Int, size: Int) async throws -> [AppNotificationItem] {
        if suspendNextAnnouncementFetch {
            return try await withCheckedThrowingContinuation { cont in
                announcementContinuation = cont
                announcementStarted?.resume()
                announcementStarted = nil
            }
        }
        if let announcementError { throw announcementError }
        return announcements
    }

    func fetchInteractionNotifications(start: Int, size: Int) async throws -> [AppNotificationItem] {
        if suspendNextInteractionFetch {
            return try await withCheckedThrowingContinuation { cont in
                interactionContinuation = cont
                interactionStarted?.resume()
                interactionStarted = nil
            }
        }
        if let interactionError { throw interactionError }
        return interactions
    }

    func fetchInteractionUnreadCount() async throws -> Int {
        if let unreadCountError { throw unreadCountError }
        if let interactionError { throw interactionError }
        return unreadCount
    }

    func fetchAnnouncementDetail(id: String) async throws -> AnnouncementDetailItem {
        AnnouncementDetailItem(id: id, title: id, content: id, createdAt: "now")
    }

    func fetchFestival() async throws -> Festival? { nil }
    func markNotificationRead(notificationID: String) async throws {
        if interactions.contains(where: { $0.id == notificationID && !$0.isRead }) {
            unreadCount = max(0, unreadCount - 1)
        }
    }

    func markAllNotificationsRead() async throws {
        if suspendNextMarkAll {
            suspendNextMarkAll = false
            await withCheckedContinuation { cont in
                markAllContinuation = cont
                markAllStarted?.resume()
                markAllStarted = nil
            }
        }
        unreadCount = 0
    }

    func waitForSuspendedMarkAll() async {
        if markAllContinuation != nil { return }
        await withCheckedContinuation { markAllStarted = $0 }
    }

    func resumeSuspendedMarkAll() {
        markAllContinuation?.resume()
        markAllContinuation = nil
    }

    func waitForSuspendedInteractionFetch() async {
        if interactionContinuation != nil { return }
        await withCheckedContinuation { interactionStarted = $0 }
    }

    func resumeSuspendedInteractionFetch(returning items: [AppNotificationItem]) {
        interactionContinuation?.resume(returning: items)
        interactionContinuation = nil
    }

    func waitForSuspendedAnnouncementFetch() async {
        if announcementContinuation != nil { return }
        await withCheckedContinuation { announcementStarted = $0 }
    }

    func resumeSuspendedAnnouncementFetch(throwing error: Error) {
        announcementContinuation?.resume(throwing: error)
        announcementContinuation = nil
    }
}

@MainActor
private final class MessagesSocialUnreadStubRepository: SocialRepository {
    var unreadTotal = 0
    var unreadError: Error?

    nonisolated deinit {}

    func fetchUnreadCount() async throws -> SocialUnreadCount {
        if let unreadError { throw unreadError }
        return SocialUnreadCount(total: unreadTotal)
    }

    func fetchMe() async throws -> SocialUser { throw MessagesPhase4StubError.unavailable }
    func searchUsers(query: String, cursor: String?, limit: Int) async throws -> SocialPage<SocialUser> {
        SocialPage(items: [], nextCursor: nil, hasMore: false)
    }
    func fetchUser(id: String) async throws -> SocialUser { throw MessagesPhase4StubError.unavailable }
    func fetchRelationships(userID: String, kind: SocialRelationshipKind, cursor: String?, limit: Int) async throws -> SocialPage<SocialUser> {
        SocialPage(items: [], nextCursor: nil, hasMore: false)
    }
    func follow(userID: String) async throws -> SocialUser { throw MessagesPhase4StubError.unavailable }
    func unfollow(userID: String) async throws -> SocialUser { throw MessagesPhase4StubError.unavailable }
    func block(userID: String) async throws -> SocialBlockState { SocialBlockState(blocked: true) }
    func unblock(userID: String) async throws -> SocialBlockState { SocialBlockState(blocked: false) }
    func fetchBlocks(cursor: String?, limit: Int) async throws -> SocialPage<SocialUser> {
        SocialPage(items: [], nextCursor: nil, hasMore: false)
    }
    func fetchPrivacy() async throws -> DirectMessagePrivacy { DirectMessagePrivacy(dmPolicy: .mutual) }
    func updatePrivacy(_ policy: DirectMessagePolicy) async throws -> DirectMessagePrivacy {
        DirectMessagePrivacy(dmPolicy: policy)
    }
    func createConversation(peerID: String) async throws -> ConversationSummary { throw MessagesPhase4StubError.unavailable }
    func fetchConversations(cursor: String?, limit: Int) async throws -> SocialPage<ConversationSummary> {
        SocialPage(items: [], nextCursor: nil, hasMore: false)
    }
    func fetchConversation(id: String) async throws -> ConversationSummary { throw MessagesPhase4StubError.unavailable }
    func fetchMessages(conversationID: String, beforeSeq: String?, afterSeq: String?, limit: Int) async throws -> SocialPage<ChatMessage> {
        SocialPage(items: [], nextCursor: nil, hasMore: false)
    }
    func sendMessage(conversationID: String, clientMessageID: String, content: String) async throws -> ChatMessage {
        throw MessagesPhase4StubError.unavailable
    }
    func sendImageMessage(conversationID: String, clientMessageID: String, imageData: Data, fileName: String, mimeType: String) async throws -> ChatMessage {
        throw MessagesPhase4StubError.unavailable
    }
    func markRead(conversationID: String, lastReadSeq: String) async throws -> ConversationReadState {
        ConversationReadState(lastReadSeq: lastReadSeq, unreadCount: 0)
    }
}
