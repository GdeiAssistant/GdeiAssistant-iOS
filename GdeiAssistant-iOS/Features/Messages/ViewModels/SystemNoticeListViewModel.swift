import Foundation
import Combine

@MainActor
final class SystemNoticeListViewModel: ObservableObject {
    @Published var items: [AppNotificationItem] = []
    @Published var isLoading = false
    @Published var isLoadingMore = false
    @Published var canLoadMore = true
    @Published var errorMessage: String?
    @Published var loadMoreErrorMessage: String?
    @Published private(set) var hasLoadedOnce = false
    @Published private(set) var unreadCount = 0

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

    /// Runs on every appearance: reading an announcement changes the count.
    func refreshUnreadCount() async {
        if let count = try? await repository.fetchAnnouncementUnreadCount() {
            unreadCount = count
        }
    }

    func markAllRead() async {
        do {
            try await repository.markAllAnnouncementsRead()
            unreadCount = 0
        } catch {
            if error.isCancellationLike { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("messages.updateStatusFailed")
        }
    }

    func refresh() async {
        requestSeq &+= 1
        let seq = requestSeq
        isLoading = true
        isLoadingMore = false
        errorMessage = nil
        loadMoreErrorMessage = nil
        defer {
            if seq == requestSeq {
                isLoading = false
            }
        }

        do {
            let page = try await fetchNextNonEmptyPage(from: 0)
            guard seq == requestSeq else { return }
            items = page.items
            nextStart = page.nextStart
            canLoadMore = page.canLoadMore
            hasLoadedOnce = true
        } catch {
            guard seq == requestSeq else { return }
            if error.isCancellationLike { return }
            if items.isEmpty {
                canLoadMore = false
            }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("messages.systemNoticeLoadFailed")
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
            let message = (error as? LocalizedError)?.errorDescription ?? localizedString("messages.systemNoticeLoadFailed")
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
            let page = try await repository.fetchAnnouncementBatch(start: cursor, size: pageSize)
            cursor += page.fetchedCount
            let hasMore = page.fetchedCount == pageSize
            if !page.items.isEmpty || !hasMore {
                return (page.items, cursor, hasMore)
            }
        }

        return ([], cursor, true)
    }
}
