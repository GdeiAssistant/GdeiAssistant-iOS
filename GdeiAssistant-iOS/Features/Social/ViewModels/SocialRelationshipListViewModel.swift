import Foundation
import Combine

@MainActor
final class SocialRelationshipListViewModel: ObservableObject {
    @Published private(set) var users: [SocialUser] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isLoadingMore = false
    @Published private(set) var hasMore = false
    @Published private(set) var hasLoadedOnce = false
    @Published var errorMessage: String?
    @Published var loadMoreErrorMessage: String?

    let userID: String
    let kind: SocialRelationshipKind
    private let repository: any SocialRepository
    private var nextCursor: String?
    private var requestSeq: UInt64 = 0

    init(userID: String, kind: SocialRelationshipKind, repository: any SocialRepository) {
        self.userID = userID
        self.kind = kind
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
            let page = try await repository.fetchRelationships(
                userID: userID,
                kind: kind,
                cursor: nil,
                limit: 20
            )
            guard seq == requestSeq else { return }
            users = page.items
            nextCursor = page.nextCursor
            hasMore = page.hasMore
            hasLoadedOnce = true
        } catch {
            guard seq == requestSeq else { return }
            if error.isCancellationLike { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.list.loadFailed")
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
            let page = try await repository.fetchRelationships(
                userID: userID,
                kind: kind,
                cursor: nextCursor,
                limit: 20
            )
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
            loadMoreErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.list.loadFailed")
        }
    }
}
