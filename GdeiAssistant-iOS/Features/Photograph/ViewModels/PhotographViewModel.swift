import Foundation
import Combine

private enum PhotographPublishLimits {
    static let contentMaxLength = 50
}

enum PhotographListDisplayState: Equatable {
    case loading
    case error(String)
    case empty
    case content
}

enum MyPhotographFilter: String, CaseIterable, Identifiable {
    case all
    case campus
    case life

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all:
            return localizedString("photograph.all")
        case .campus:
            return PhotographCategory.campus.title
        case .life:
            return PhotographCategory.life.title
        }
    }
}

@MainActor
final class PhotographViewModel: ObservableObject {
    @Published var selectedCategory: PhotographCategory = .campus
    @Published var posts: [PhotographPost] = []
    @Published var isLoading = false
    @Published private(set) var isLoadingMore = false
    @Published private(set) var hasMore = true
    @Published var errorMessage: String?
    @Published private(set) var hasLoadedOnce = false

    @Published private(set) var myPosts: [PhotographPost] = []
    @Published var selectedMyPostsFilter: MyPhotographFilter = .all
    @Published private(set) var isLoadingMyPosts = false
    @Published private(set) var isLoadingMoreMyPosts = false
    @Published private(set) var hasMoreMyPosts = true
    @Published private(set) var myPostsErrorMessage: String?
    @Published private(set) var hasLoadedMyPostsOnce = false

    private let repository: any PhotographRepository
    private let pageSize: Int
    private var nextStart = 0
    private var requestGeneration = 0
    private var nextMyPostsStart = 0
    private var myPostsRequestGeneration = 0
    private var lastFailureWasLoadMore = false
    private var lastMyPostsFailureWasLoadMore = false
    private var myPostsPageTask: Task<Void, Never>?
    private var myPostsPageWasCancelled = false

    init(repository: any PhotographRepository, pageSize: Int = 20) {
        self.repository = repository
        self.pageSize = max(pageSize, 1)
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var displayState: PhotographListDisplayState {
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

    var visibleMyPosts: [PhotographPost] {
        switch selectedMyPostsFilter {
        case .all:
            return myPosts
        case .campus:
            return myPosts.filter { $0.category == .campus }
        case .life:
            return myPosts.filter { $0.category == .life }
        }
    }

    var myPostsDisplayState: PhotographListDisplayState {
        if isLoadingMyPosts && myPosts.isEmpty {
            return .loading
        }
        if let myPostsErrorMessage, myPosts.isEmpty {
            return .error(myPostsErrorMessage)
        }
        if visibleMyPosts.isEmpty {
            // The selected category may simply not be loaded yet: keep the list (with its
            // load-more footer) instead of claiming there are no works.
            return hasMoreMyPosts && !myPosts.isEmpty ? .content : .empty
        }
        return .content
    }

    func loadIfNeeded() async {
        guard !hasLoadedOnce, posts.isEmpty else { return }
        await refresh()
    }

    func selectCategory(_ category: PhotographCategory) async {
        let changed = selectedCategory != category
        selectedCategory = category
        if changed {
            posts = []
            nextStart = 0
            hasMore = true
        }
        await refresh()
    }

    func refresh() async {
        requestGeneration += 1
        let generation = requestGeneration
        let category = selectedCategory
        isLoading = true
        isLoadingMore = false
        errorMessage = nil
        lastFailureWasLoadMore = false

        do {
            let fetched = try await repository.fetchPosts(category: category, start: 0, size: pageSize)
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
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("photograph.loadFailed")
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
        let category = selectedCategory
        let start = nextStart
        isLoadingMore = true
        errorMessage = nil
        lastFailureWasLoadMore = false

        do {
            let fetched = try await repository.fetchPosts(category: category, start: start, size: pageSize)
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
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("photograph.loadFailed")
            lastFailureWasLoadMore = true
            isLoadingMore = false
        }
    }

    func fetchMyPosts() async throws -> [PhotographPost] {
        try await repository.fetchMyPosts(start: 0, size: 50)
    }

    func loadMyPostsIfNeeded() async {
        guard !hasLoadedMyPostsOnce else { return }
        await loadMyPosts()
    }

    /// Marks "my posts" stale so the next visit reloads it; orphans any in-flight my-posts request.
    func invalidateMyPosts() {
        myPostsRequestGeneration += 1
        myPostsPageTask = nil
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
        myPostsPageTask = nil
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
        } catch NetworkError.transport(let inner) where Self.isCancellation(inner) {
            guard generation == myPostsRequestGeneration else { return }
            isLoadingMyPosts = false
        } catch {
            guard generation == myPostsRequestGeneration else { return }
            myPostsErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("photograph.loadFailed")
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

    private nonisolated static func isCancellation(_ error: Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    /// Loads further pages until the selected filter has a match, the list ends, a request
    /// fails, or `maxPages` pages were fetched.
    func loadMoreMyPostsUntilVisible(maxPages: Int = 5) async {
        // Only page on top of a successfully loaded first page; a failed refresh keeps its error and retry.
        guard hasLoadedMyPostsOnce, myPostsErrorMessage == nil else { return }
        var pages = 0
        while visibleMyPosts.isEmpty, hasMoreMyPosts, !myPosts.isEmpty, pages < maxPages, !Task.isCancelled {
            let before = nextMyPostsStart
            await loadMoreMyPosts()
            pages += 1
            // A page cancelled by a superseded run made no progress: retry it instead of stopping.
            if myPostsErrorMessage != nil || isLoadingMyPosts { break }
            if nextMyPostsStart == before && !myPostsPageWasCancelled { break }
        }
    }

    /// Joins a page request already in flight (e.g. started by a superseded auto-paging run)
    /// instead of returning early, so a later caller still observes its result.
    func loadMoreMyPosts() async {
        if let task = myPostsPageTask {
            await task.value
            // Whoever observes the end clears it, so the next call starts a fresh page instead of
            // re-awaiting a finished task.
            if myPostsPageTask == task { myPostsPageTask = nil }
            return
        }
        guard !isLoadingMyPosts, !isLoadingMoreMyPosts, hasMoreMyPosts else { return }
        let task = Task { await self.performLoadMoreMyPosts() }
        myPostsPageTask = task
        await task.value
        if myPostsPageTask == task { myPostsPageTask = nil }
    }

    private func performLoadMoreMyPosts() async {
        let generation = myPostsRequestGeneration
        myPostsPageWasCancelled = false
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
            myPostsPageWasCancelled = true
            isLoadingMoreMyPosts = false
        } catch let error as URLError where error.code == .cancelled {
            guard generation == myPostsRequestGeneration else { return }
            myPostsPageWasCancelled = true
            isLoadingMoreMyPosts = false
        } catch NetworkError.transport(let inner) where Self.isCancellation(inner) {
            guard generation == myPostsRequestGeneration else { return }
            myPostsPageWasCancelled = true
            isLoadingMoreMyPosts = false
        } catch {
            guard generation == myPostsRequestGeneration else { return }
            myPostsErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("photograph.loadFailed")
            lastMyPostsFailureWasLoadMore = true
            isLoadingMoreMyPosts = false
        }
    }

    func fetchDetail(postID: String) async throws -> PhotographPostDetail {
        try await repository.fetchDetail(postID: postID)
    }

    func fetchComments(postID: String) async throws -> [PhotographCommentItem] {
        try await repository.fetchComments(postID: postID)
    }

    func like(postID: String) async throws {
        try await repository.like(postID: postID)
        updatePost(postID: postID) { post in
            PhotographPost(
                id: post.id,
                title: post.title,
                contentPreview: post.contentPreview,
                authorName: post.authorName,
                authorId: post.authorId,
                createdAt: post.createdAt,
                likeCount: post.likeCount + (post.isLiked ? 0 : 1),
                commentCount: post.commentCount,
                photoCount: post.photoCount,
                firstImageURL: post.firstImageURL,
                isLiked: true,
                category: post.category
            )
        }
    }

    func submitComment(postID: String, content: String) async throws {
        try await repository.submitComment(postID: postID, content: content)
        updatePost(postID: postID) { post in
            PhotographPost(
                id: post.id,
                title: post.title,
                contentPreview: post.contentPreview,
                authorName: post.authorName,
                authorId: post.authorId,
                createdAt: post.createdAt,
                likeCount: post.likeCount,
                commentCount: post.commentCount + 1,
                photoCount: post.photoCount,
                firstImageURL: post.firstImageURL,
                isLiked: post.isLiked,
                category: post.category
            )
        }
    }

    func replacePost(_ post: PhotographPost) {
        updatePost(postID: post.id) { _ in post }
    }

    private func updatePost(postID: String, transform: (PhotographPost) -> PhotographPost) {
        if let index = posts.firstIndex(where: { $0.id == postID }) {
            posts[index] = transform(posts[index])
        }
        if let index = myPosts.firstIndex(where: { $0.id == postID }) {
            myPosts[index] = transform(myPosts[index])
        }
    }

    private static func deduplicated(_ items: [PhotographPost]) -> [PhotographPost] {
        appendingUnique(items, to: [])
    }

    private static func appendingUnique(_ incoming: [PhotographPost], to existing: [PhotographPost]) -> [PhotographPost] {
        var seen = Set(existing.map(\.id))
        var result = existing
        for item in incoming where seen.insert(item.id).inserted {
            result.append(item)
        }
        return result
    }
}

@MainActor
final class PublishPhotographViewModel: ObservableObject {
    @Published var title = ""
    @Published var content = ""
    @Published var category: PhotographCategory = .life
    @Published var images: [UploadImageAsset] = []
    @Published var submitState: SubmitState = .idle

    private let repository: any PhotographRepository

    init(repository: any PhotographRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var isFormValid: Bool {
        FormValidationSupport.hasText(title) && !images.isEmpty && images.count <= 4
    }

    var failureMessage: String? {
        if case .failure(let message) = submitState {
            return message
        }
        return nil
    }

    func addImage(_ image: UploadImageAsset) {
        guard images.count < 4 else {
            submitState = .failure(localizedString("photograph.maxImages"))
            return
        }
        images.append(image)
    }

    func removeImage(id: UUID) {
        images.removeAll { $0.id == id }
    }

    func submit() async -> Bool {
        let trimmedTitle = FormValidationSupport.trimmed(title)
        let trimmedContent = FormValidationSupport.trimmed(content)

        if let message = FormValidationSupport.requireText(trimmedTitle, message: localizedString("photograph.titleEmpty")) {
            submitState = .failure(message)
            return false
        }
        if trimmedTitle.count > 25 {
            submitState = .failure(localizedString("photograph.titleTooLong"))
            return false
        }
        if trimmedContent.count > PhotographPublishLimits.contentMaxLength {
            submitState = .failure(localizedString("photograph.contentTooLong"))
            return false
        }
        if images.isEmpty {
            submitState = .failure(localizedString("photograph.noImage"))
            return false
        }

        submitState = .submitting
        do {
            try await repository.publish(
                draft: PhotographDraft(title: trimmedTitle, content: trimmedContent, category: category, images: images)
            )
            submitState = .success(localizedString("photograph.publishSuccess"))
            return true
        } catch {
            submitState = .failure((error as? LocalizedError)?.errorDescription ?? localizedString("photograph.publishFailed"))
            return false
        }
    }
}
