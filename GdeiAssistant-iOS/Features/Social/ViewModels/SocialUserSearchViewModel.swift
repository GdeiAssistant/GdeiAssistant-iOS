import Foundation
import Combine

@MainActor
final class SocialUserSearchViewModel: ObservableObject {
    @Published var query = ""
    @Published private(set) var users: [SocialUser] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isLoadingMore = false
    @Published private(set) var hasMore = false
    @Published private(set) var hasLoadedOnce = false
    @Published var errorMessage: String?
    @Published var loadMoreErrorMessage: String?

    private let repository: any SocialRepository
    private var nextCursor: String?
    private var searchTask: Task<Void, Never>?
    private var requestSeq: UInt64 = 0

    init(repository: any SocialRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    func search() {
        searchTask?.cancel()
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            await reload()
        }
    }

    func clearSearch() async {
        searchTask?.cancel()
        query = ""
        await reload()
    }

    func reload() async {
        requestSeq &+= 1
        let seq = requestSeq
        let currentQuery = query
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
            let page = try await repository.searchUsers(query: currentQuery, cursor: nil, limit: 20)
            guard seq == requestSeq else { return }
            users = page.items
            nextCursor = page.nextCursor
            hasMore = page.hasMore
            hasLoadedOnce = true
        } catch {
            guard seq == requestSeq else { return }
            if error.isCancellationLike { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.search.failed")
        }
    }

    func loadMoreIfNeeded(currentItem: SocialUser?) async {
        guard hasMore, !isLoadingMore, !isLoading else { return }
        guard let currentItem, currentItem.id == users.last?.id else { return }
        await loadMore()
    }

    func loadMore() async {
        guard hasMore, !isLoadingMore, !isLoading else { return }
        let seq = requestSeq
        let currentQuery = query
        isLoadingMore = true
        loadMoreErrorMessage = nil
        defer {
            if seq == requestSeq {
                isLoadingMore = false
            }
        }
        do {
            let page = try await repository.searchUsers(query: currentQuery, cursor: nextCursor, limit: 20)
            guard seq == requestSeq else { return }
            users = mergeUnique(users, page.items)
            nextCursor = page.nextCursor
            hasMore = page.hasMore
        } catch {
            guard seq == requestSeq else { return }
            if error.isCancellationLike { return }
            loadMoreErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.search.failed")
        }
    }

    private func mergeUnique(_ existing: [SocialUser], _ incoming: [SocialUser]) -> [SocialUser] {
        var seen = Set(existing.map(\.id))
        var result = existing
        for item in incoming where !seen.contains(item.id) {
            seen.insert(item.id)
            result.append(item)
        }
        return result
    }
}
