import Foundation
import Combine

enum TopicListDisplayState: Equatable {
    case loading
    case error(String)
    case empty(isFiltered: Bool)
    case content
}

enum TopicMyPostsDisplayState: Equatable {
    case loading
    case error(String)
    case empty
    case content
}

@MainActor
final class TopicViewModel: ObservableObject {
    @Published var posts: [TopicPost] = []
    @Published var searchQuery = ""
    @Published private(set) var submittedSearchQuery = ""
    @Published var isLoading = false
    @Published private(set) var isLoadingMore = false
    @Published private(set) var hasMore = true
    @Published var errorMessage: String?
    @Published private(set) var hasLoadedOnce = false

    @Published private(set) var myPosts: [TopicPost] = []
    @Published private(set) var isLoadingMyPosts = false
    @Published private(set) var isLoadingMoreMyPosts = false
    @Published private(set) var hasMoreMyPosts = true
    @Published private(set) var myPostsErrorMessage: String?
    @Published private(set) var hasLoadedMyPostsOnce = false

    private let repository: any TopicRepository
    private let pageSize: Int
    private var nextStart = 0
    private var requestGeneration = 0
    private var nextMyPostsStart = 0
    private var myPostsRequestGeneration = 0
    private var lastFailureWasLoadMore = false
    private var lastMyPostsFailureWasLoadMore = false

    init(repository: any TopicRepository, pageSize: Int = 20) {
        self.repository = repository
        self.pageSize = max(pageSize, 1)
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var isFiltering: Bool {
        !submittedSearchQuery.isEmpty
    }

    var displayState: TopicListDisplayState {
        if isLoading && posts.isEmpty {
            return .loading
        }
        if let errorMessage, posts.isEmpty {
            return .error(errorMessage)
        }
        if posts.isEmpty {
            return .empty(isFiltered: isFiltering)
        }
        return .content
    }

    var myPostsDisplayState: TopicMyPostsDisplayState {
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
        let activeKeyword = submittedSearchQuery
        isLoading = true
        isLoadingMore = false
        errorMessage = nil
        lastFailureWasLoadMore = false

        do {
            let fetched: [TopicPost]
            if !activeKeyword.isEmpty {
                fetched = try await repository.searchPosts(keyword: activeKeyword, start: 0, size: pageSize)
            } else {
                fetched = try await repository.fetchPosts(start: 0, size: pageSize)
            }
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
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("topic.vm.loadFailed")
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
        let activeKeyword = submittedSearchQuery
        let start = nextStart
        isLoadingMore = true
        errorMessage = nil
        lastFailureWasLoadMore = false

        do {
            let fetched: [TopicPost]
            if !activeKeyword.isEmpty {
                fetched = try await repository.searchPosts(keyword: activeKeyword, start: start, size: pageSize)
            } else {
                fetched = try await repository.fetchPosts(start: start, size: pageSize)
            }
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
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("topic.vm.loadFailed")
            lastFailureWasLoadMore = true
            isLoadingMore = false
        }
    }

    func search() async {
        submittedSearchQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        posts = []
        nextStart = 0
        hasMore = true
        await refresh()
    }

    func clearSearch() async {
        let hadSubmittedSearch = !submittedSearchQuery.isEmpty
        searchQuery = ""
        submittedSearchQuery = ""
        if hadSubmittedSearch {
            posts = []
            nextStart = 0
            hasMore = true
            await refresh()
        }
    }

    func fetchMyPosts() async throws -> [TopicPost] {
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
            myPostsErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("topic.myTopicsLoadFailed")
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
            myPostsErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("topic.myTopicsLoadFailed")
            lastMyPostsFailureWasLoadMore = true
            isLoadingMoreMyPosts = false
        }
    }

    func fetchDetail(postID: String) async throws -> TopicPostDetail {
        try await repository.fetchDetail(postID: postID)
    }

    func like(postID: String) async throws {
        try await repository.like(postID: postID)
        updatePost(postID: postID) { post in
            TopicPost(
                id: post.id,
                topic: post.topic,
                contentPreview: post.contentPreview,
                authorName: post.authorName,
                authorId: post.authorId,
                publishedAt: post.publishedAt,
                likeCount: post.likeCount + (post.isLiked ? 0 : 1),
                imageCount: post.imageCount,
                firstImageURL: post.firstImageURL,
                isLiked: true
            )
        }
    }

    private func updatePost(postID: String, transform: (TopicPost) -> TopicPost) {
        if let index = posts.firstIndex(where: { $0.id == postID }) {
            posts[index] = transform(posts[index])
        }
        if let index = myPosts.firstIndex(where: { $0.id == postID }) {
            myPosts[index] = transform(myPosts[index])
        }
    }

    private static func deduplicated(_ items: [TopicPost]) -> [TopicPost] {
        appendingUnique(items, to: [])
    }

    private static func appendingUnique(_ incoming: [TopicPost], to existing: [TopicPost]) -> [TopicPost] {
        var seen = Set(existing.map(\.id))
        var result = existing
        for item in incoming where seen.insert(item.id).inserted {
            result.append(item)
        }
        return result
    }
}

@MainActor
final class PublishTopicViewModel: ObservableObject {
    @Published var topic = ""
    @Published var content = ""
    @Published var images: [UploadImageAsset] = []
    @Published var submitState: SubmitState = .idle

    private let repository: any TopicRepository

    init(repository: any TopicRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var isFormValid: Bool {
        FormValidationSupport.hasText(topic) && FormValidationSupport.hasText(content) && content.count <= 250 && images.count <= 9
    }

    var failureMessage: String? {
        if case .failure(let message) = submitState {
            return message
        }
        return nil
    }

    func addImage(_ image: UploadImageAsset) {
        guard images.count < 9 else {
            submitState = .failure(localizedString("topic.vm.maxImages"))
            return
        }
        images.append(image)
    }

    func removeImage(id: UUID) {
        images.removeAll { $0.id == id }
    }

    func submit() async -> Bool {
        let trimmedTopic = FormValidationSupport.trimmed(topic)
        let trimmedContent = FormValidationSupport.trimmed(content)

        if let message = FormValidationSupport.requireText(trimmedTopic, message: localizedString("topic.vm.enterTag")) {
            submitState = .failure(message)
            return false
        }
        if trimmedTopic.count > 15 {
            submitState = .failure(localizedString("topic.vm.tagTooLong"))
            return false
        }
        if let message = FormValidationSupport.requireText(trimmedContent, message: localizedString("topic.vm.enterContent")) {
            submitState = .failure(message)
            return false
        }
        if trimmedContent.count > 250 {
            submitState = .failure(localizedString("topic.vm.contentTooLong"))
            return false
        }

        submitState = .submitting
        do {
            try await repository.publish(
                draft: TopicDraft(topic: trimmedTopic, content: trimmedContent, images: images)
            )
            submitState = .success(localizedString("topic.vm.publishSuccess"))
            return true
        } catch {
            submitState = .failure((error as? LocalizedError)?.errorDescription ?? localizedString("topic.vm.publishFailed"))
            return false
        }
    }
}
