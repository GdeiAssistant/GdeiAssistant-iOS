import Foundation
import Combine

enum ExpressListDisplayState: Equatable {
    case loading
    case error(String)
    case empty
    case content
}

@MainActor
final class ExpressViewModel: ObservableObject {
    @Published var posts: [ExpressPost] = []
    @Published var isLoading = false
    @Published private(set) var isLoadingMore = false
    @Published private(set) var hasMore = true
    @Published var errorMessage: String?
    @Published private(set) var hasLoadedOnce = false

    @Published private(set) var myPosts: [ExpressPost] = []
    @Published private(set) var isLoadingMyPosts = false
    @Published private(set) var isLoadingMoreMyPosts = false
    @Published private(set) var hasMoreMyPosts = true
    @Published private(set) var myPostsErrorMessage: String?
    @Published private(set) var hasLoadedMyPostsOnce = false

    private let repository: any ExpressRepository
    private let pageSize: Int
    private var nextStart = 0
    private var requestGeneration = 0
    private var nextMyPostsStart = 0
    private var myPostsRequestGeneration = 0
    private var lastFailureWasLoadMore = false
    private var lastMyPostsFailureWasLoadMore = false

    init(repository: any ExpressRepository, pageSize: Int = 20) {
        self.repository = repository
        self.pageSize = max(pageSize, 1)
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var displayState: ExpressListDisplayState {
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

    var myPostsDisplayState: ExpressListDisplayState {
        if isLoadingMyPosts && myPosts.isEmpty {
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
        let generation = requestGeneration
        isLoading = true
        isLoadingMore = false
        errorMessage = nil
        lastFailureWasLoadMore = false

        do {
            let fetched = try await repository.fetchPosts(start: 0, size: pageSize)
            guard generation == requestGeneration else { return }
            posts = Self.deduplicated(fetched)
            nextStart = fetched.count
            hasMore = fetched.count >= pageSize
            hasLoadedOnce = true
            isLoading = false
        } catch is CancellationError {
            guard generation == requestGeneration else { return }
            isLoading = false
        } catch let error as URLError where error.code == .cancelled {
            guard generation == requestGeneration else { return }
            isLoading = false
        } catch {
            guard generation == requestGeneration else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("express.vm.loadFailed")
            isLoading = false
        }
    }

    /// Retry for the inline error banner: re-request the failed next page, or refresh when the refresh failed.
    func retryAfterError() async {
        if lastFailureWasLoadMore {
            await loadMore()
        } else {
            await refresh()
        }
    }

    func loadMore() async {
        guard !isLoading, !isLoadingMore, hasMore else { return }
        let generation = requestGeneration
        let start = nextStart
        isLoadingMore = true
        errorMessage = nil
        lastFailureWasLoadMore = false

        do {
            let fetched = try await repository.fetchPosts(start: start, size: pageSize)
            guard generation == requestGeneration else { return }
            posts = Self.appendingUnique(fetched, to: posts)
            nextStart = start + fetched.count
            hasMore = fetched.count >= pageSize
            isLoadingMore = false
        } catch is CancellationError {
            guard generation == requestGeneration else { return }
            isLoadingMore = false
        } catch let error as URLError where error.code == .cancelled {
            guard generation == requestGeneration else { return }
            isLoadingMore = false
        } catch {
            guard generation == requestGeneration else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("express.vm.loadFailed")
            lastFailureWasLoadMore = true
            isLoadingMore = false
        }
    }

    func fetchMyPosts() async throws -> [ExpressPost] {
        try await repository.fetchMyPosts(start: 0, size: 50)
    }

    func loadMyPostsIfNeeded() async {
        guard !hasLoadedMyPostsOnce else { return }
        await loadMyPosts()
    }

    /// Marks "my posts" stale so the next visit reloads it; orphans any in-flight my-posts request.
    func invalidateMyPosts() {
        myPostsRequestGeneration += 1
        isLoadingMyPosts = false
        isLoadingMoreMyPosts = false
        hasLoadedMyPostsOnce = false
    }

    /// Call after a successful publish: refresh the public list and invalidate "my posts".
    func didPublish() async {
        invalidateMyPosts()
        await refresh()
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
            myPostsErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("express.myPosts.loadFailed")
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
        guard !isLoadingMyPosts, !isLoadingMoreMyPosts, hasMoreMyPosts else { return }
        let generation = myPostsRequestGeneration
        let start = nextMyPostsStart
        isLoadingMoreMyPosts = true
        myPostsErrorMessage = nil
        lastMyPostsFailureWasLoadMore = false

        do {
            let fetched = try await repository.fetchMyPosts(start: start, size: pageSize)
            guard generation == myPostsRequestGeneration else { return }
            myPosts = Self.appendingUnique(fetched, to: myPosts)
            nextMyPostsStart = start + fetched.count
            hasMoreMyPosts = fetched.count >= pageSize
            isLoadingMoreMyPosts = false
        } catch is CancellationError {
            guard generation == myPostsRequestGeneration else { return }
            isLoadingMoreMyPosts = false
        } catch let error as URLError where error.code == .cancelled {
            guard generation == myPostsRequestGeneration else { return }
            isLoadingMoreMyPosts = false
        } catch {
            guard generation == myPostsRequestGeneration else { return }
            myPostsErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("express.myPosts.loadFailed")
            lastMyPostsFailureWasLoadMore = true
            isLoadingMoreMyPosts = false
        }
    }

    func fetchDetail(postID: String) async throws -> ExpressPostDetail {
        try await repository.fetchDetail(postID: postID)
    }

    func fetchComments(postID: String) async throws -> [ExpressCommentItem] {
        try await repository.fetchComments(postID: postID)
    }

    func submitComment(postID: String, content: String) async throws {
        try await repository.submitComment(postID: postID, content: content)
        updatePost(postID: postID) { post in
            post.with(commentCount: post.commentCount + 1)
        }
    }

    func like(postID: String) async throws {
        try await repository.like(postID: postID)
        updatePost(postID: postID) { post in
            post.with(likeCount: post.likeCount + (post.isLiked ? 0 : 1), isLiked: true)
        }
    }

    func guess(postID: String, name: String) async throws -> Bool {
        let matched = try await repository.guess(postID: postID, name: name)
        updatePost(postID: postID) { post in
            post.with(
                guessCount: post.guessCount + 1,
                correctGuessCount: post.correctGuessCount + (matched ? 1 : 0)
            )
        }
        return matched
    }

    func replacePost(_ post: ExpressPost) {
        updatePost(postID: post.id) { _ in post }
    }

    private func updatePost(postID: String, transform: (ExpressPost) -> ExpressPost) {
        if let index = posts.firstIndex(where: { $0.id == postID }) {
            posts[index] = transform(posts[index])
        }
        if let index = myPosts.firstIndex(where: { $0.id == postID }) {
            myPosts[index] = transform(myPosts[index])
        }
    }

    private static func deduplicated(_ items: [ExpressPost]) -> [ExpressPost] {
        appendingUnique(items, to: [])
    }

    private static func appendingUnique(_ incoming: [ExpressPost], to existing: [ExpressPost]) -> [ExpressPost] {
        var seen = Set(existing.map(\.id))
        var result = existing
        for item in incoming where seen.insert(item.id).inserted {
            result.append(item)
        }
        return result
    }
}

@MainActor
final class PublishExpressViewModel: ObservableObject {
    @Published var nickname = ""
    @Published var realName = ""
    @Published var selfGender: ExpressGender = .secret
    @Published var targetName = ""
    @Published var targetGender: ExpressGender = .secret
    @Published var content = ""
    @Published var submitState: SubmitState = .idle

    private let repository: any ExpressRepository

    init(repository: any ExpressRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var isFormValid: Bool {
        FormValidationSupport.hasText(nickname) &&
        FormValidationSupport.hasText(targetName) &&
        FormValidationSupport.hasText(content)
    }

    func submit() async -> Bool {
        let trimmedNickname = FormValidationSupport.trimmed(nickname)
        let trimmedRealName = FormValidationSupport.trimmed(realName)
        let trimmedTargetName = FormValidationSupport.trimmed(targetName)
        let trimmedContent = FormValidationSupport.trimmed(content)

        if let message = FormValidationSupport.requireText(trimmedNickname, message: localizedString("express.vm.enterNickname")) {
            submitState = .failure(message)
            return false
        }
        if trimmedNickname.count > 10 {
            submitState = .failure(localizedString("express.vm.nicknameTooLong"))
            return false
        }
        if trimmedRealName.count > 10 {
            submitState = .failure(localizedString("express.vm.realNameTooLong"))
            return false
        }
        if let message = FormValidationSupport.requireText(trimmedTargetName, message: localizedString("express.vm.enterTargetName")) {
            submitState = .failure(message)
            return false
        }
        if trimmedTargetName.count > 10 {
            submitState = .failure(localizedString("express.vm.targetNameTooLong"))
            return false
        }
        if let message = FormValidationSupport.requireText(trimmedContent, message: localizedString("express.vm.enterContent")) {
            submitState = .failure(message)
            return false
        }
        if trimmedContent.count > 250 {
            submitState = .failure(localizedString("express.vm.contentTooLong"))
            return false
        }

        submitState = .submitting
        do {
            try await repository.publish(
                draft: ExpressDraft(
                    nickname: trimmedNickname,
                    realName: trimmedRealName.isEmpty ? nil : trimmedRealName,
                    selfGender: selfGender,
                    targetName: trimmedTargetName,
                    content: trimmedContent,
                    targetGender: targetGender
                )
            )
            submitState = .success(localizedString("express.vm.publishSuccess"))
            return true
        } catch {
            submitState = .failure((error as? LocalizedError)?.errorDescription ?? localizedString("express.vm.publishFailed"))
            return false
        }
    }
}
