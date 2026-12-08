import Foundation
import Combine

enum SecretListDisplayState: Equatable {
    case loading
    case error(String)
    case empty
    case content
}

@MainActor
final class SecretViewModel: ObservableObject {
    @Published var posts: [SecretPost] = []
    @Published var myPosts: [SecretPost] = []
    @Published var isLoading = false
    @Published private(set) var isLoadingMyPosts = false
    @Published var isLoadingMoreMyPosts = false
    @Published var hasMoreMyPosts = true
    @Published var errorMessage: String?
    @Published private(set) var myPostsErrorMessage: String?
    @Published private(set) var hasLoadedOnce = false
    @Published private(set) var hasLoadedMyPostsOnce = false

    private let repository: any SecretRepository
    private let pageSize: Int
    private var requestGeneration = 0
    private var myPostsRequestGeneration = 0
    private var lastMyPostsFailureWasLoadMore = false
    private var nextMyPostsStart = 0

    init(repository: any SecretRepository, pageSize: Int = 20) {
        self.repository = repository
        self.pageSize = max(pageSize, 1)
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var displayState: SecretListDisplayState {
        if isLoading && posts.isEmpty {
            return .loading
        }
        if let errorMessage, posts.isEmpty {
            return .error(errorMessage)
        }
        if posts.isEmpty {
            return .empty
        }
        return .content
    }

    var myPostsDisplayState: SecretListDisplayState {
        if (isLoadingMyPosts || isLoading) && myPosts.isEmpty {
            return .loading
        }
        if let myPostsErrorMessage, myPosts.isEmpty {
            return .error(myPostsErrorMessage)
        }
        if myPosts.isEmpty {
            return .empty
        }
        return .content
    }

    func loadIfNeeded() async {
        guard !hasLoadedOnce, posts.isEmpty else { return }
        await refresh()
    }

    func refresh() async {
        requestGeneration += 1
        myPostsRequestGeneration += 1
        let generation = requestGeneration
        let myGeneration = myPostsRequestGeneration
        isLoading = true
        // Bumping the generation orphans any in-flight my-posts request, which
        // returns early without clearing its flags; clear them here instead.
        isLoadingMyPosts = false
        isLoadingMoreMyPosts = false
        errorMessage = nil

        do {
            async let postsTask = repository.fetchPosts()
            async let myPostsTask = repository.fetchMyPosts(start: 0, size: pageSize)
            let fetchedPosts = try await postsTask
            let myPostsResult = try await myPostsTask
            guard generation == requestGeneration else { return }
            posts = Self.deduplicated(fetchedPosts)
            hasLoadedOnce = true
            isLoading = false
            if myGeneration == myPostsRequestGeneration {
                myPosts = Self.deduplicated(myPostsResult)
                nextMyPostsStart = myPostsResult.count
                hasMoreMyPosts = myPostsResult.count >= pageSize
                hasLoadedMyPostsOnce = true
                myPostsErrorMessage = nil
            }
        } catch is CancellationError {
            guard generation == requestGeneration else { return }
            isLoading = false
        } catch let error as URLError where error.code == .cancelled {
            guard generation == requestGeneration else { return }
            isLoading = false
        } catch {
            guard generation == requestGeneration else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("secret.loadFailed")
            isLoading = false
        }
    }

    func loadMyPostsIfNeeded() async {
        guard !hasLoadedMyPostsOnce, myPosts.isEmpty else { return }
        await loadMyPosts()
    }

    func loadMyPosts() async {
        myPostsRequestGeneration += 1
        let generation = myPostsRequestGeneration
        isLoadingMyPosts = true
        isLoadingMoreMyPosts = false
        myPostsErrorMessage = nil
        lastMyPostsFailureWasLoadMore = false

        do {
            let fetched = try await repository.fetchMyPosts(start: 0, size: pageSize)
            guard generation == myPostsRequestGeneration else { return }
            myPosts = Self.deduplicated(fetched)
            nextMyPostsStart = fetched.count
            hasMoreMyPosts = fetched.count >= pageSize
            hasLoadedMyPostsOnce = true
            isLoadingMyPosts = false
        } catch is CancellationError {
            guard generation == myPostsRequestGeneration else { return }
            isLoadingMyPosts = false
        } catch let error as URLError where error.code == .cancelled {
            guard generation == myPostsRequestGeneration else { return }
            isLoadingMyPosts = false
        } catch {
            guard generation == myPostsRequestGeneration else { return }
            myPostsErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("secret.loadFailed")
            isLoadingMyPosts = false
        }
    }

    /// Retry for the my-posts inline error banner: re-request the failed next page, or reload when the reload failed.
    func retryMyPostsAfterError() async {
        if lastMyPostsFailureWasLoadMore {
            await loadMoreMyPosts()
        } else {
            await loadMyPosts()
        }
    }

    func loadMoreMyPosts() async {
        // A pending home refresh also reloads my-posts and shares this generation; paging now would skip a page.
        guard !isLoading, !isLoadingMyPosts, !isLoadingMoreMyPosts, hasMoreMyPosts else { return }
        let generation = myPostsRequestGeneration
        let start = nextMyPostsStart
        isLoadingMoreMyPosts = true
        myPostsErrorMessage = nil
        lastMyPostsFailureWasLoadMore = false

        do {
            let newPosts = try await repository.fetchMyPosts(start: start, size: pageSize)
            guard generation == myPostsRequestGeneration else { return }
            myPosts = Self.appendingUnique(newPosts, to: myPosts)
            nextMyPostsStart = start + newPosts.count
            hasMoreMyPosts = newPosts.count >= pageSize
            isLoadingMoreMyPosts = false
        } catch is CancellationError {
            guard generation == myPostsRequestGeneration else { return }
            isLoadingMoreMyPosts = false
        } catch let error as URLError where error.code == .cancelled {
            guard generation == myPostsRequestGeneration else { return }
            isLoadingMoreMyPosts = false
        } catch {
            guard generation == myPostsRequestGeneration else { return }
            myPostsErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("secret.loadMoreFailed")
            lastMyPostsFailureWasLoadMore = true
            isLoadingMoreMyPosts = false
        }
    }

    func fetchDetail(postID: String) async throws -> SecretPostDetail {
        try await repository.fetchDetail(postID: postID)
    }

    /// Comments-banner retry: refetch, but never lose the already loaded body.
    /// Returns the fresh detail on success, or `current` unchanged (banner stays) on failure.
    func retryComments(for current: SecretPostDetail) async -> SecretPostDetail {
        do {
            return try await repository.fetchDetail(postID: current.post.id)
        } catch {
            return current
        }
    }

    func publish(draft: SecretDraft) async throws {
        try await repository.publish(draft: draft)
        await refresh()
    }

    func submitComment(postID: String, content: String) async throws -> SecretPostDetail {
        try await repository.submitComment(postID: postID, content: content)
        let detail = try await repository.fetchDetail(postID: postID)
        syncPost(detail.post)
        return detail
    }

    func setLike(postID: String, liked: Bool) async throws -> SecretPostDetail {
        try await repository.setLike(postID: postID, liked: liked)
        let detail = try await repository.fetchDetail(postID: postID)
        syncPost(detail.post)
        return detail
    }

    private func syncPost(_ post: SecretPost) {
        if let index = posts.firstIndex(where: { $0.id == post.id }) {
            posts[index] = post
        }
        if let index = myPosts.firstIndex(where: { $0.id == post.id }) {
            myPosts[index] = post
        }
    }

    private static func deduplicated(_ items: [SecretPost]) -> [SecretPost] {
        appendingUnique(items, to: [])
    }

    private static func appendingUnique(_ incoming: [SecretPost], to existing: [SecretPost]) -> [SecretPost] {
        var seen = Set(existing.map(\.id))
        var result = existing
        for item in incoming where seen.insert(item.id).inserted {
            result.append(item)
        }
        return result
    }
}
