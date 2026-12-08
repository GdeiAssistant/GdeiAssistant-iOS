import Foundation
import Combine

/// What happened on the interaction list; the overview owns the unread count and never trusts a count from here.
enum InteractionReadEvent: Equatable {
    case markedRead(ids: [String])
    case markedAllRead
}

@MainActor
final class InteractionMessageListViewModel: ObservableObject {
    @Published var items: [AppNotificationItem] = []
    @Published var interactionUnreadCount = 0
    @Published var isLoading = false
    @Published var isLoadingMore = false
    @Published var canLoadMore = true
    @Published var errorMessage: String?
    /// Failure of the unread-count request only; page loading never clears it.
    @Published var unreadCountErrorMessage: String?
    @Published var loadMoreErrorMessage: String?
    @Published private(set) var hasLoadedOnce = false

    /// Reports what was marked read, tagged with the account id captured when the action started.
    var onReadStateChange: (@MainActor (_ accountID: String?, _ event: InteractionReadEvent) async -> Void)?
    /// Current account id; actions that finish after it changed are ignored.
    var currentAccountID: (@MainActor () -> String?)?

    private let repository: any MessagesRepository
    private let pageSize = 5
    private var nextStart = 0
    private var requestSeq: UInt64 = 0

    init(repository: any MessagesRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    func loadIfNeeded() async {
        guard !hasLoadedOnce, items.isEmpty else { return }
        await refresh()
    }

    func refresh() async {
        requestSeq &+= 1
        let seq = requestSeq
        isLoading = true
        isLoadingMore = false
        errorMessage = nil
        unreadCountErrorMessage = nil
        loadMoreErrorMessage = nil
        defer {
            if seq == requestSeq {
                isLoading = false
            }
        }

        do {
            async let itemsTask = fetchNextNonEmptyPage(from: 0)
            async let unreadTask = repository.fetchInteractionUnreadCount()

            let page = try await itemsTask
            var unread: Int?
            var unreadFailure: Error?
            do {
                unread = try await unreadTask
            } catch {
                unreadFailure = error
            }
            guard seq == requestSeq else { return }
            items = page.items
            nextStart = page.nextStart
            canLoadMore = page.canLoadMore
            hasLoadedOnce = true
            if let unread {
                interactionUnreadCount = max(0, unread)
            } else if let unreadFailure, !unreadFailure.isCancellationLike {
                // Keep the last known total instead of the first page's count.
                unreadCountErrorMessage = (unreadFailure as? LocalizedError)?.errorDescription
                    ?? localizedString("messages.interactionLoadFailed")
            }
        } catch {
            guard seq == requestSeq else { return }
            if error.isCancellationLike { return }
            if items.isEmpty {
                canLoadMore = false
            }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("messages.interactionLoadFailed")
        }
    }

    func loadMoreIfNeeded(currentItem item: AppNotificationItem) async {
        guard items.last?.id == item.id else { return }
        await loadNextPage()
    }

    func loadNextPage() async {
        guard canLoadMore, !isLoading, !isLoadingMore else { return }

        let seq = requestSeq
        isLoadingMore = true
        errorMessage = nil
        loadMoreErrorMessage = nil
        defer {
            if seq == requestSeq {
                isLoadingMore = false
            }
        }

        do {
            let page = try await fetchNextNonEmptyPage(from: nextStart)
            guard seq == requestSeq else { return }
            var seen = Set(items.map(\.id))
            for item in page.items where !seen.contains(item.id) {
                seen.insert(item.id)
                items.append(item)
            }
            nextStart = page.nextStart
            canLoadMore = page.canLoadMore
            hasLoadedOnce = true
        } catch {
            guard seq == requestSeq else { return }
            if error.isCancellationLike { return }
            let message = (error as? LocalizedError)?.errorDescription ?? localizedString("messages.interactionLoadFailed")
            if items.isEmpty {
                errorMessage = message
            } else {
                loadMoreErrorMessage = message
            }
        }
    }

    private func fetchNextNonEmptyPage(from start: Int) async throws -> (items: [AppNotificationItem], nextStart: Int, canLoadMore: Bool) {
        var cursor = start
        var remainingAttempts = 5

        while remainingAttempts > 0 {
            remainingAttempts -= 1
            let page = try await repository.fetchInteractionBatch(start: cursor, size: pageSize)
            cursor += page.fetchedCount
            let hasMore = page.fetchedCount == pageSize
            if !page.items.isEmpty || !hasMore {
                return (page.items, cursor, hasMore)
            }
        }

        return ([], cursor, true)
    }

    func markNotificationRead(notificationID: String) async {
        guard items.contains(where: { $0.id == notificationID && !$0.isRead }) else {
            return
        }
        let account = currentAccountID?()

        do {
            try await repository.markNotificationRead(notificationID: notificationID)
            guard currentAccountID?() == account else { return }
            requestSeq &+= 1
            isLoading = false
            isLoadingMore = false
            if let index = items.firstIndex(where: { $0.id == notificationID && !$0.isRead }) {
                items[index] = items[index].updatingReadState(true)
                interactionUnreadCount = max(0, interactionUnreadCount - 1)
            }
            await onReadStateChange?(account, .markedRead(ids: [notificationID]))
        } catch {
            if error.isCancellationLike { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("messages.updateStatusFailed")
        }
    }

    func markAllNotificationsRead() async {
        guard interactionUnreadCount > 0 else { return }
        let account = currentAccountID?()

        do {
            try await repository.markAllNotificationsRead()
            guard currentAccountID?() == account else { return }
            requestSeq &+= 1
            isLoading = false
            isLoadingMore = false
            items = items.map { item in
                item.isInteractionItem ? item.updatingReadState(true) : item
            }
            interactionUnreadCount = 0
            errorMessage = nil
            await onReadStateChange?(account, .markedAllRead)
        } catch {
            if error.isCancellationLike { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("messages.updateStatusFailed")
        }
    }
}
