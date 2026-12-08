import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class TopicViewModelTests: XCTestCase {

    func testInitialStateAndSynchronousRelease() {
        let vm = TopicViewModel(repository: MockTopicRepository())
        XCTAssertTrue(vm.posts.isEmpty)
        XCTAssertFalse(vm.isLoading)
        XCTAssertNil(vm.errorMessage)
        XCTAssertEqual(vm.displayState, .empty(isFiltered: false))

        for _ in 0..<20 {
            var candidate: TopicViewModel? = TopicViewModel(repository: MockTopicRepository())
            weak var weakCandidate = candidate
            candidate = nil
            XCTAssertNil(weakCandidate)
        }
    }

    func testErrorStateVsNoResultsRetryBannerAndSilentCancellation() async {
        let stub = TopicRepositoryStub()
        stub.shouldFail = true
        let vm = TopicViewModel(repository: stub, pageSize: 2)

        await vm.refresh()
        XCTAssertEqual(vm.displayState, .error(TopicStubError.unavailable.localizedDescription))
        XCTAssertNotNil(vm.errorMessage)
        XCTAssertFalse(vm.isLoading)

        let post = Self.makePost(id: "t1", topic: "图书馆")
        stub.shouldFail = false
        stub.postsByStart[0] = [post]
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertEqual(vm.posts.map(\.id), ["t1"])
        XCTAssertNil(vm.errorMessage)

        // Failed refresh keeps existing content and exposes errorMessage for the retry banner.
        stub.shouldFail = true
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertEqual(vm.posts.map(\.id), ["t1"])
        XCTAssertEqual(vm.errorMessage, TopicStubError.unavailable.localizedDescription)

        // Cancelled refresh keeps existing content and clears errorMessage.
        stub.shouldFail = false
        stub.nextError = CancellationError()
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertEqual(vm.posts.map(\.id), ["t1"])
        XCTAssertNil(vm.errorMessage)

        stub.nextError = URLError(.cancelled)
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertNil(vm.errorMessage)

        // Empty search result shows filtered empty state, not error.
        stub.nextError = nil
        stub.searchPostsByStart = [:]
        vm.searchQuery = "不存在"
        await vm.search()
        XCTAssertEqual(vm.displayState, .empty(isFiltered: true))
        XCTAssertNil(vm.errorMessage)

        await vm.clearSearch()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertEqual(vm.posts.map(\.id), ["t1"])
    }

    func testPullToRefreshUsesSubmittedSearchNotDraftText() async {
        let stub = TopicRepositoryStub()
        stub.postsByStart[0] = [Self.makePost(id: "all-1", topic: "校园")]
        stub.searchPostsByStart[0] = [Self.makePost(id: "search-1", topic: "Swift")]
        let vm = TopicViewModel(repository: stub, pageSize: 2)

        await vm.refresh()
        XCTAssertEqual(stub.recordedCalls.last, .fetchPosts(start: 0, size: 2))

        vm.searchQuery = "DraftNotSubmitted"
        await vm.refresh()
        XCTAssertEqual(stub.recordedCalls.last, .fetchPosts(start: 0, size: 2))
        XCTAssertEqual(vm.submittedSearchQuery, "")

        vm.searchQuery = "Swift"
        await vm.search()
        XCTAssertEqual(stub.recordedCalls.last, .searchPosts(keyword: "Swift", start: 0, size: 2))
        XCTAssertEqual(vm.submittedSearchQuery, "Swift")

        vm.searchQuery = "AnotherDraft"
        await vm.refresh()
        XCTAssertEqual(stub.recordedCalls.last, .searchPosts(keyword: "Swift", start: 0, size: 2))
    }

    func testLatestRequestWinsForStaleSuccessAndStaleFailure() async {
        let stub = TopicRepositoryStub()
        let stalePost = Self.makePost(id: "stale", topic: "旧话题")
        let freshPost = Self.makePost(id: "fresh", topic: "新话题")
        stub.suspendFetchAtCall = 1
        stub.searchPostsByStart[0] = [freshPost]

        let vm = TopicViewModel(repository: stub, pageSize: 2)

        let staleTask = Task { await vm.refresh() }
        await stub.waitForSuspendedCall()

        vm.searchQuery = "新"
        await vm.search()
        XCTAssertEqual(vm.posts.map(\.id), ["fresh"])
        XCTAssertFalse(vm.isLoading)

        // Stale success must be ignored.
        stub.resumeSuspendedCall(returning: [stalePost])
        await staleTask.value
        XCTAssertEqual(vm.posts.map(\.id), ["fresh"])
        XCTAssertNil(vm.errorMessage)

        // Stale failure must also be ignored.
        stub.resetCallTracking()
        stub.suspendSearchAtCall = 1
        stub.postsByStart[0] = [freshPost]
        vm.searchQuery = "慢请求"
        let failingStaleTask = Task { await vm.search() }
        await stub.waitForSuspendedCall()

        await vm.clearSearch()
        XCTAssertEqual(vm.posts.map(\.id), ["fresh"])
        XCTAssertNil(vm.errorMessage)

        stub.resumeSuspendedCall(throwing: TopicStubError.unavailable)
        await failingStaleTask.value
        XCTAssertEqual(vm.posts.map(\.id), ["fresh"])
        XCTAssertNil(vm.errorMessage)
        XCTAssertFalse(vm.isLoading)
    }

    func testPaginationDedupesAndFailedRefreshRestoresPagingState() async {
        let stub = TopicRepositoryStub()
        stub.postsByStart[0] = [Self.makePost(id: "t1", topic: "A"), Self.makePost(id: "t2", topic: "B")]
        stub.postsByStart[2] = [Self.makePost(id: "t2", topic: "B"), Self.makePost(id: "t3", topic: "C")]
        stub.postsByStart[4] = [Self.makePost(id: "t4", topic: "D")]

        let vm = TopicViewModel(repository: stub, pageSize: 2)
        await vm.refresh()
        XCTAssertEqual(vm.posts.map(\.id), ["t1", "t2"])
        XCTAssertTrue(vm.hasMore)

        await vm.loadMore()
        XCTAssertEqual(vm.posts.map(\.id), ["t1", "t2", "t3"])
        XCTAssertTrue(vm.hasMore)

        // Failed refresh must keep items and previous paging cursor/hasMore.
        stub.shouldFail = true
        await vm.refresh()
        XCTAssertEqual(vm.posts.map(\.id), ["t1", "t2", "t3"])
        XCTAssertTrue(vm.hasMore)
        XCTAssertNotNil(vm.errorMessage)

        // Subsequent loadMore continues from start=4 and marks end of list.
        stub.shouldFail = false
        await vm.loadMore()
        XCTAssertEqual(stub.recordedCalls.last, .fetchPosts(start: 4, size: 2))
        XCTAssertEqual(vm.posts.map(\.id), ["t1", "t2", "t3", "t4"])
        XCTAssertFalse(vm.hasMore)

        // My posts pagination dedupe and failed refresh restoration.
        stub.myPostsByStart[0] = [Self.makePost(id: "m1", topic: "M1"), Self.makePost(id: "m2", topic: "M2")]
        stub.myPostsByStart[2] = [Self.makePost(id: "m2", topic: "M2"), Self.makePost(id: "m3", topic: "M3")]
        stub.myPostsByStart[4] = [Self.makePost(id: "m4", topic: "M4")]

        await vm.loadMyPosts()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1", "m2"])
        XCTAssertTrue(vm.hasMoreMyPosts)

        await vm.loadMoreMyPosts()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1", "m2", "m3"])
        XCTAssertTrue(vm.hasMoreMyPosts)

        stub.shouldFail = true
        await vm.loadMyPosts()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1", "m2", "m3"])
        XCTAssertTrue(vm.hasMoreMyPosts)
        XCTAssertNotNil(vm.myPostsErrorMessage)

        stub.shouldFail = false
        await vm.loadMoreMyPosts()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1", "m2", "m3", "m4"])
        XCTAssertFalse(vm.hasMoreMyPosts)
    }

    func testAllTopicActionsAndPublishValidationWired() async throws {
        let repository = MockTopicRepository()
        let publishVM = PublishTopicViewModel(repository: repository)

        publishVM.topic = ""
        publishVM.content = "内容"
        var submitted = await publishVM.submit()
        XCTAssertFalse(submitted)
        XCTAssertNotNil(publishVM.failureMessage)

        publishVM.topic = String(repeating: "话", count: 16)
        submitted = await publishVM.submit()
        XCTAssertFalse(submitted)

        publishVM.topic = "期末周"
        publishVM.content = String(repeating: "a", count: 251)
        submitted = await publishVM.submit()
        XCTAssertFalse(submitted)

        publishVM.content = "图书馆四楼靠窗还有位置吗？"
        for index in 0..<10 {
            publishVM.addImage(UploadImageAsset(fileName: "p\(index).jpg", mimeType: "image/jpeg", data: Data([1, 2])))
        }
        XCTAssertEqual(publishVM.images.count, 9)

        submitted = await publishVM.submit()

        XCTAssertTrue(submitted)

        let listVM = TopicViewModel(repository: repository)
        await listVM.refresh()
        await listVM.loadMyPosts()
        let created = try XCTUnwrap(listVM.posts.first { $0.topic == "期末周" })
        let detail = try await listVM.fetchDetail(postID: created.id)
        XCTAssertEqual(detail.post.topic, "期末周")

        try await listVM.like(postID: created.id)
        XCTAssertTrue(listVM.posts.first(where: { $0.id == created.id })?.isLiked == true)
        XCTAssertTrue(listVM.myPosts.first(where: { $0.id == created.id })?.isLiked == true)
    }

    func testPaginationFailureBannerRetriesFailedPageKeepingLoadedPages() async {
        let stub = TopicRepositoryStub()
        stub.postsByStart[0] = [Self.makePost(id: "t1", topic: "A"), Self.makePost(id: "t2", topic: "B")]
        stub.postsByStart[2] = [Self.makePost(id: "t3", topic: "C"), Self.makePost(id: "t4", topic: "D")]
        stub.postsByStart[4] = [Self.makePost(id: "t5", topic: "E")]
        let vm = TopicViewModel(repository: stub, pageSize: 2)

        await vm.refresh()
        await vm.loadMore()
        XCTAssertEqual(vm.posts.map(\.id), ["t1", "t2", "t3", "t4"])

        stub.failFetchStarts = [4]
        await vm.loadMore()
        XCTAssertNotNil(vm.errorMessage)
        XCTAssertEqual(vm.posts.count, 4)

        stub.failFetchStarts = []
        await vm.retryAfterError()
        XCTAssertEqual(vm.posts.map(\.id), ["t1", "t2", "t3", "t4", "t5"])
        XCTAssertNil(vm.errorMessage)
    }

    func testRefreshFailureBannerRetryRefreshesFromStart() async {
        let stub = TopicRepositoryStub()
        stub.postsByStart[0] = [Self.makePost(id: "t1", topic: "A")]
        let vm = TopicViewModel(repository: stub, pageSize: 2)
        await vm.refresh()

        stub.shouldFail = true
        await vm.refresh()
        XCTAssertNotNil(vm.errorMessage)

        stub.shouldFail = false
        stub.postsByStart[0] = [Self.makePost(id: "t9", topic: "Z")]
        await vm.retryAfterError()
        XCTAssertEqual(vm.posts.map(\.id), ["t9"])
        XCTAssertNil(vm.errorMessage)
    }

    func testPublishInvalidatesMyPostsSoNextVisitReloads() async {
        let stub = TopicRepositoryStub()
        stub.postsByStart[0] = [Self.makePost(id: "t1", topic: "A")]
        stub.myPostsByStart[0] = [Self.makePost(id: "m1", topic: "M1")]
        let vm = TopicViewModel(repository: stub, pageSize: 5)

        await vm.loadMyPostsIfNeeded()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1"])

        stub.myPostsByStart[0] = [Self.makePost(id: "m2", topic: "M2"), Self.makePost(id: "m1", topic: "M1")]
        await vm.loadMyPostsIfNeeded()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1"], "already loaded: no reload without a publish")

        await vm.didPublish()
        await vm.loadMyPostsIfNeeded()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m2", "m1"])
    }

    private static func makePost(id: String, topic: String) -> TopicPost {
        TopicPost(
            id: id,
            topic: topic,
            contentPreview: "内容预览 \(id)",
            authorName: "林同学",
            authorId: "user-\(id)",
            publishedAt: "刚刚",
            likeCount: 1,
            imageCount: 0,
            firstImageURL: nil,
            isLiked: false
        )
    }
}

private enum TopicStubError: LocalizedError {
    case unavailable

    var errorDescription: String? { "Topic network failure" }
}

@MainActor
private final class TopicRepositoryStub: TopicRepository {
    enum RecordedCall: Equatable {
        case fetchPosts(start: Int, size: Int)
        case searchPosts(keyword: String, start: Int, size: Int)
        case fetchMyPosts(start: Int, size: Int)
    }

    var shouldFail = false
    var nextError: Error?
    var postsByStart: [Int: [TopicPost]] = [:]
    var searchPostsByStart: [Int: [TopicPost]] = [:]
    var myPostsByStart: [Int: [TopicPost]] = [:]
    var suspendFetchAtCall: Int?
    var suspendSearchAtCall: Int?
    var failFetchStarts: Set<Int> = []
    private(set) var recordedCalls: [RecordedCall] = []

    private var fetchCount = 0
    private var searchCount = 0
    private var suspendedContinuation: CheckedContinuation<[TopicPost], Error>?
    private var waitContinuation: CheckedContinuation<Void, Never>?

    nonisolated deinit {}

    func resetCallTracking() {
        fetchCount = 0
        searchCount = 0
        recordedCalls = []
        suspendFetchAtCall = nil
        suspendSearchAtCall = nil
        suspendedContinuation = nil
        waitContinuation = nil
    }

    func waitForSuspendedCall() async {
        if suspendedContinuation != nil { return }
        await withCheckedContinuation { waitContinuation = $0 }
    }

    func resumeSuspendedCall(returning items: [TopicPost]) {
        let cont = suspendedContinuation
        suspendedContinuation = nil
        cont?.resume(returning: items)
    }

    func resumeSuspendedCall(throwing error: Error) {
        let cont = suspendedContinuation
        suspendedContinuation = nil
        cont?.resume(throwing: error)
    }

    func fetchPosts(start: Int, size: Int) async throws -> [TopicPost] {
        recordedCalls.append(.fetchPosts(start: start, size: size))
        fetchCount += 1
        if fetchCount == suspendFetchAtCall {
            return try await withCheckedThrowingContinuation { cont in
                suspendedContinuation = cont
                waitContinuation?.resume()
                waitContinuation = nil
            }
        }
        if let nextError { throw nextError }
        if shouldFail || failFetchStarts.contains(start) { throw TopicStubError.unavailable }
        return postsByStart[start] ?? []
    }

    func searchPosts(keyword: String, start: Int, size: Int) async throws -> [TopicPost] {
        recordedCalls.append(.searchPosts(keyword: keyword, start: start, size: size))
        searchCount += 1
        if searchCount == suspendSearchAtCall {
            return try await withCheckedThrowingContinuation { cont in
                suspendedContinuation = cont
                waitContinuation?.resume()
                waitContinuation = nil
            }
        }
        if let nextError { throw nextError }
        if shouldFail { throw TopicStubError.unavailable }
        return searchPostsByStart[start] ?? []
    }

    func fetchMyPosts(start: Int, size: Int) async throws -> [TopicPost] {
        recordedCalls.append(.fetchMyPosts(start: start, size: size))
        if let nextError { throw nextError }
        if shouldFail { throw TopicStubError.unavailable }
        return myPostsByStart[start] ?? []
    }

    func fetchDetail(postID: String) async throws -> TopicPostDetail {
        throw TopicStubError.unavailable
    }

    func publish(draft: TopicDraft) async throws {}
    func like(postID: String) async throws {}
}
