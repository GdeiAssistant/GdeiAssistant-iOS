import Foundation
import Combine

/// Sections of the messages page; each filter tab shows a fixed subset.
enum MessagesSection: Hashable {
    case directMessages
    case festival
    case news
    case systemNotices
    case interaction
}

enum MessagesFilterTab: String, CaseIterable, Identifiable, Hashable {
    case all
    case notices
    case interaction
    case directMessages

    var id: String { rawValue }

    /// The single mapping from tab to visible sections; the view switches on it.
    var sections: [MessagesSection] {
        switch self {
        case .all:
            return [.directMessages, .festival, .news, .systemNotices, .interaction]
        case .notices:
            return [.festival, .news, .systemNotices]
        case .interaction:
            return [.interaction]
        case .directMessages:
            return [.directMessages]
        }
    }

    func shows(_ section: MessagesSection) -> Bool {
        sections.contains(section)
    }

    var title: String {
        switch self {
        case .all:
            return localizedString("messages.tab.all")
        case .notices:
            return localizedString("messages.tab.notices")
        case .interaction:
            return localizedString("messages.tab.interaction")
        case .directMessages:
            return localizedString("messages.tab.directMessages")
        }
    }
}

@MainActor
final class MessagesViewModel: ObservableObject {
    @Published var selectedTab: MessagesFilterTab = .all
    @Published var newsItems: [NewsItem] = []
    @Published var systemNoticeItems: [AppNotificationItem] = []
    @Published var interactionNoticeItems: [AppNotificationItem] = []

    @Published var isNewsLoading = false
    @Published var isSystemLoading = false
    @Published var isInteractionLoading = false
    @Published var isDirectMessageLoading = false

    @Published var newsErrorMessage: String?
    @Published var systemErrorMessage: String?
    @Published var interactionErrorMessage: String?
    @Published var directMessageErrorMessage: String?

    @Published var interactionUnreadCount = 0
    @Published var directMessageUnreadCount = 0
    @Published var festival: Festival?
    @Published private(set) var hasLoadedOnce = false
    /// True once the news / announcement / festival sections were requested at least once.
    /// The home prefetch only loads unread counts, so it must not count as "sections loaded".
    private(set) var hasLoadedNoticeSections = false

    /// Account the overview currently serves; set by the host view when the session changes.
    var currentAccountID: String?
    let school: SchoolAccess

    var visibleSections: [MessagesSection] {
        selectedTab.sections.filter { $0 != .news || school.allows(.news) }
    }

    private var newsRepository: any NewsRepository
    private var messagesRepository: any MessagesRepository
    private var socialRepository: (any SocialRepository)?
    private let overviewLimit = 3
    private var repositoryGeneration: UInt64 = 0
    private var newsRequestSeq: UInt64 = 0
    private var systemRequestSeq: UInt64 = 0
    private var interactionRequestSeq: UInt64 = 0
    private var festivalRequestSeq: UInt64 = 0
    private var directMessageRequestSeq: UInt64 = 0

    init(
        school: SchoolAccess = .gdei,
        newsRepository: any NewsRepository,
        messagesRepository: any MessagesRepository,
        socialRepository: (any SocialRepository)? = nil
    ) {
        self.school = school
        self.newsRepository = newsRepository
        self.messagesRepository = messagesRepository
        self.socialRepository = socialRepository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    func updateRepositories(
        newsRepository: any NewsRepository,
        messagesRepository: any MessagesRepository,
        socialRepository: (any SocialRepository)? = nil
    ) {
        self.newsRepository = newsRepository
        self.messagesRepository = messagesRepository
        if let socialRepository {
            self.socialRepository = socialRepository
        }
        clearSessionState()
    }

    func clearSessionState() {
        repositoryGeneration &+= 1
        newsRequestSeq &+= 1
        systemRequestSeq &+= 1
        interactionRequestSeq &+= 1
        festivalRequestSeq &+= 1
        directMessageRequestSeq &+= 1
        isNewsLoading = false
        isSystemLoading = false
        isInteractionLoading = false
        isDirectMessageLoading = false
        newsItems = []
        systemNoticeItems = []
        interactionNoticeItems = []
        newsErrorMessage = nil
        systemErrorMessage = nil
        interactionErrorMessage = nil
        directMessageErrorMessage = nil
        interactionUnreadCount = 0
        directMessageUnreadCount = 0
        festival = nil
        hasLoadedOnce = false
        hasLoadedNoticeSections = false
    }

    var totalUnreadCount: Int {
        max(0, interactionUnreadCount) + max(0, directMessageUnreadCount)
    }

    var isInitialLoading: Bool {
        if hasAnyContent {
            return false
        }
        return isNewsLoading || isSystemLoading || isInteractionLoading
    }

    var hasAnyError: Bool {
        newsErrorMessage != nil || systemErrorMessage != nil || interactionErrorMessage != nil
    }

    var primaryErrorMessage: String {
        newsErrorMessage
            ?? systemErrorMessage
            ?? interactionErrorMessage
            ?? directMessageErrorMessage
            ?? localizedString("messages.loadFailed")
    }

    var hasAnyContent: Bool {
        !newsItems.isEmpty || !systemNoticeItems.isEmpty || !interactionNoticeItems.isEmpty
    }

    func loadIfNeeded() async {
        guard !hasLoadedNoticeSections else { return }
        let generation = repositoryGeneration
        let needsInteractionSections = !hasLoadedOnce
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.refreshNews() }
            group.addTask { await self.refreshSystemNotices() }
            group.addTask { await self.refreshFestival() }
            if needsInteractionSections {
                group.addTask { await self.refreshInteractionItems() }
                group.addTask { await self.refreshDirectMessageUnread() }
            }
        }
        if generation == repositoryGeneration, !Task.isCancelled {
            hasLoadedNoticeSections = true
        }
    }

    func refresh() async {
        let generation = repositoryGeneration
        defer {
            if generation == repositoryGeneration, !Task.isCancelled {
                hasLoadedNoticeSections = true
            }
        }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.refreshNews() }
            group.addTask { await self.refreshSystemNotices() }
            group.addTask { await self.refreshInteractionItems() }
            group.addTask { await self.refreshFestival() }
            group.addTask { await self.refreshDirectMessageUnread() }
        }
    }

    func refreshUnreadCounts() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.refreshInteractionItems() }
            group.addTask { await self.refreshDirectMessageUnread() }
        }
    }

    func refreshNews() async {
        guard school.allows(.news) else { return }
        let generation = repositoryGeneration
        newsRequestSeq &+= 1
        let seq = newsRequestSeq
        isNewsLoading = true
        newsErrorMessage = nil
        defer {
            if generation == repositoryGeneration && seq == newsRequestSeq {
                isNewsLoading = false
            }
        }

        do {
            let items = try await newsRepository.fetchNews(start: 0, size: overviewLimit)
            guard generation == repositoryGeneration && seq == newsRequestSeq else { return }
            newsItems = items
            hasLoadedOnce = true
        } catch {
            guard generation == repositoryGeneration && seq == newsRequestSeq else { return }
            if error.isCancellationLike { return }
            newsErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("messages.newsLoadFailed")
        }
    }

    func refreshSystemNotices() async {
        let generation = repositoryGeneration
        systemRequestSeq &+= 1
        let seq = systemRequestSeq
        isSystemLoading = true
        systemErrorMessage = nil
        defer {
            if generation == repositoryGeneration && seq == systemRequestSeq {
                isSystemLoading = false
            }
        }

        do {
            let items = try await messagesRepository.fetchAnnouncementPage(start: 0, size: overviewLimit)
            guard generation == repositoryGeneration && seq == systemRequestSeq else { return }
            systemNoticeItems = items
            hasLoadedOnce = true
        } catch {
            guard generation == repositoryGeneration && seq == systemRequestSeq else { return }
            if error.isCancellationLike { return }
            systemErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("messages.systemNoticeLoadFailed")
        }
    }

    func refreshInteractionItems() async {
        let generation = repositoryGeneration
        interactionRequestSeq &+= 1
        let seq = interactionRequestSeq
        isInteractionLoading = true
        interactionErrorMessage = nil
        defer {
            if generation == repositoryGeneration && seq == interactionRequestSeq {
                isInteractionLoading = false
            }
        }

        do {
            async let itemsTask = messagesRepository.fetchInteractionNotifications(start: 0, size: overviewLimit)
            async let unreadTask = messagesRepository.fetchInteractionUnreadCount()

            let items = try await itemsTask
            var unread: Int?
            var unreadFailure: Error?
            do {
                unread = try await unreadTask
            } catch {
                unreadFailure = error
            }
            guard generation == repositoryGeneration && seq == interactionRequestSeq else { return }
            interactionNoticeItems = items
            hasLoadedOnce = true
            if let unread {
                interactionUnreadCount = max(0, unread)
            } else if let unreadFailure, !unreadFailure.isCancellationLike {
                // Keep the last known total; the preview only holds a few items.
                interactionErrorMessage = (unreadFailure as? LocalizedError)?.errorDescription
                    ?? localizedString("messages.interactionLoadFailed")
            }
        } catch {
            guard generation == repositoryGeneration && seq == interactionRequestSeq else { return }
            if error.isCancellationLike { return }
            interactionErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("messages.interactionLoadFailed")
        }
    }

    func refreshDirectMessageUnread() async {
        guard let socialRepository else { return }
        let generation = repositoryGeneration
        directMessageRequestSeq &+= 1
        let seq = directMessageRequestSeq
        isDirectMessageLoading = true
        directMessageErrorMessage = nil
        defer {
            if generation == repositoryGeneration && seq == directMessageRequestSeq {
                isDirectMessageLoading = false
            }
        }

        do {
            let unread = try await socialRepository.fetchUnreadCount()
            guard generation == repositoryGeneration && seq == directMessageRequestSeq else { return }
            directMessageUnreadCount = max(0, unread.total)
        } catch {
            guard generation == repositoryGeneration && seq == directMessageRequestSeq else { return }
            if error.isCancellationLike { return }
            directMessageErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.conversations.loadFailed")
        }
    }

    func refreshFestival() async {
        let generation = repositoryGeneration
        festivalRequestSeq &+= 1
        let seq = festivalRequestSeq
        let loadedFestival = try? await messagesRepository.fetchFestival()
        guard generation == repositoryGeneration && seq == festivalRequestSeq else { return }
        festival = loadedFestival
    }

    func markNotificationRead(notificationID: String) async {
        guard interactionNoticeItems.contains(where: { $0.id == notificationID && !$0.isRead }) else {
            return
        }
        let generation = repositoryGeneration

        do {
            try await messagesRepository.markNotificationRead(notificationID: notificationID)
            guard generation == repositoryGeneration else { return }
            // Invalidate any in-flight interaction list/unread fetch started before this mutation.
            interactionRequestSeq &+= 1
            isInteractionLoading = false
            if let index = interactionNoticeItems.firstIndex(where: { $0.id == notificationID && !$0.isRead }) {
                interactionNoticeItems[index] = interactionNoticeItems[index].updatingReadState(true)
                interactionUnreadCount = max(0, interactionUnreadCount - 1)
            }
        } catch {
            guard generation == repositoryGeneration, !error.isCancellationLike else { return }
            interactionErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("messages.updateStatusFailed")
        }
    }

    /// Builds an interaction list wired to this overview; the only place the callback is assigned.
    func makeInteractionListViewModel(
        using make: () -> InteractionMessageListViewModel
    ) -> InteractionMessageListViewModel {
        let list = make()
        list.currentAccountID = { [weak self] in self?.currentAccountID }
        list.onReadStateChange = { [weak self] accountID, event in
            await self?.applyInteractionReadEvent(event, accountID: accountID)
        }
        return list
    }

    /// Applies a read-state change made on the interaction list page. The overview owns the count:
    /// events from another account are ignored, and a single read re-fetches the authoritative total.
    func applyInteractionReadEvent(_ event: InteractionReadEvent, accountID: String?) async {
        guard accountID == currentAccountID else { return }
        let generation = repositoryGeneration
        // Invalidate in-flight overview requests so they cannot write back old state.
        interactionRequestSeq &+= 1
        let seq = interactionRequestSeq
        isInteractionLoading = false

        switch event {
        case .markedAllRead:
            interactionNoticeItems = interactionNoticeItems.map { item in
                item.isInteractionItem ? item.updatingReadState(true) : item
            }
            interactionUnreadCount = 0
            interactionErrorMessage = nil
        case .markedRead(let ids):
            let readIDs = Set(ids)
            interactionNoticeItems = interactionNoticeItems.map { item in
                readIDs.contains(item.id) ? item.updatingReadState(true) : item
            }
            // Keep the last known total if the re-fetch fails.
            if let unread = try? await messagesRepository.fetchInteractionUnreadCount(),
               generation == repositoryGeneration, seq == interactionRequestSeq {
                interactionUnreadCount = max(0, unread)
            }
        }
    }

    func markAllInteractionNotificationsRead() async {
        guard interactionUnreadCount > 0 else { return }
        let generation = repositoryGeneration

        do {
            try await messagesRepository.markAllNotificationsRead()
            guard generation == repositoryGeneration else { return }
            // Invalidate any in-flight interaction list/unread requests so they cannot restore unread state.
            interactionRequestSeq &+= 1
            isInteractionLoading = false
            interactionNoticeItems = interactionNoticeItems.map { item in
                item.isInteractionItem ? item.updatingReadState(true) : item
            }
            interactionUnreadCount = 0
            interactionErrorMessage = nil
        } catch {
            guard generation == repositoryGeneration, !error.isCancellationLike else { return }
            interactionErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("messages.updateStatusFailed")
        }
    }
}
