import Foundation
import Combine

@MainActor
final class SocialBlockListViewModel: ObservableObject {
    @Published private(set) var users: [SocialUser] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isLoadingMore = false
    @Published private(set) var hasMore = false
    @Published private(set) var hasLoadedOnce = false
    @Published var errorMessage: String?
    @Published var loadMoreErrorMessage: String?

    private let repository: any SocialRepository
    private var nextCursor: String?
    private var requestSeq: UInt64 = 0

    init(repository: any SocialRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    func reload() async {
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
            let page = try await repository.fetchBlocks(cursor: nil, limit: 20)
            guard seq == requestSeq else { return }
            users = page.items
            nextCursor = page.nextCursor
            hasMore = page.hasMore
            hasLoadedOnce = true
        } catch {
            guard seq == requestSeq else { return }
            if error.isCancellationLike { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.blockList.loadFailed")
        }
    }

    func unblock(_ user: SocialUser) async {
        do {
            _ = try await repository.unblock(userID: user.id)
            requestSeq &+= 1
            isLoading = false
            isLoadingMore = false
            users.removeAll { $0.id == user.id }
            errorMessage = nil
        } catch {
            if error.isCancellationLike { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.action.failed")
        }
    }

    func loadMore() async {
        guard hasMore, !isLoading, !isLoadingMore else { return }
        let seq = requestSeq
        isLoadingMore = true
        loadMoreErrorMessage = nil
        defer {
            if seq == requestSeq {
                isLoadingMore = false
            }
        }
        do {
            let page = try await repository.fetchBlocks(cursor: nextCursor, limit: 20)
            guard seq == requestSeq else { return }
            var seen = Set(users.map(\.id))
            for item in page.items where !seen.contains(item.id) {
                seen.insert(item.id)
                users.append(item)
            }
            nextCursor = page.nextCursor
            hasMore = page.hasMore
        } catch {
            guard seq == requestSeq else { return }
            if error.isCancellationLike { return }
            loadMoreErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.blockList.loadFailed")
        }
    }
}
