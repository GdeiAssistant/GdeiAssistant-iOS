import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class PhotographViewModelTests: XCTestCase {

    func testInitialStateAndSynchronousRelease() {
        let vm = PhotographViewModel(repository: MockPhotographRepository())
        XCTAssertEqual(vm.selectedCategory, .campus)
        XCTAssertTrue(vm.posts.isEmpty)
        XCTAssertEqual(vm.displayState, .empty)

        for _ in 0..<20 {
            var candidate: PhotographViewModel? = PhotographViewModel(repository: MockPhotographRepository())
            weak var weakCandidate = candidate
            candidate = nil
            XCTAssertNil(weakCandidate)
        }
    }

    func testErrorVsEmptyRetryBannerAndCategorySwitchingLatestWins() async {
        let stub = PhotographRepositoryStub()
        stub.shouldFail = true
        let vm = PhotographViewModel(repository: stub, pageSize: 2)

        await vm.refresh()
        XCTAssertEqual(vm.displayState, .error(PhotographStubError.unavailable.localizedDescription))
        XCTAssertNotNil(vm.errorMessage)

        stub.shouldFail = false
        stub.postsByCategory[.campus] = [0: [Self.makePost(id: "c1", category: .campus)]]
        stub.postsByCategory[.life] = [0: [Self.makePost(id: "l1", category: .life)]]

        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertEqual(vm.posts.map(\.id), ["c1"])

        // Failed refresh keeps existing posts and exposes errorMessage for retry banner.
        stub.shouldFail = true
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertEqual(vm.posts.map(\.id), ["c1"])
        XCTAssertNotNil(vm.errorMessage)

        // Cancelled refresh is silent.
        stub.shouldFail = false
        stub.nextError = CancellationError()
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertNil(vm.errorMessage)
        stub.nextError = nil

        // Fast category switch: stale success is ignored.
        stub.suspendCategory = .campus
        let staleCampusTask = Task { await vm.refresh() }
        await stub.waitForSuspendedCall()

        await vm.selectCategory(.life)
        XCTAssertEqual(vm.selectedCategory, .life)
        XCTAssertEqual(vm.posts.map(\.id), ["l1"])

        stub.resumeSuspendedCall(returning: [Self.makePost(id: "stale-c", category: .campus)])
        await staleCampusTask.value
        XCTAssertEqual(vm.posts.map(\.id), ["l1"])
        XCTAssertNil(vm.errorMessage)

        // Fast category switch: stale failure is ignored.
        stub.suspendCategory = .life
        let failingLifeTask = Task { await vm.refresh() }
        await stub.waitForSuspendedCall()

        await vm.selectCategory(.campus)
        XCTAssertEqual(vm.posts.map(\.id), ["c1"])

        stub.resumeSuspendedCall(throwing: PhotographStubError.unavailable)
        await failingLifeTask.value
        XCTAssertEqual(vm.posts.map(\.id), ["c1"])
        XCTAssertNil(vm.errorMessage)
        XCTAssertFalse(vm.isLoading)
    }

    func testPaginationDedupesAndFailedRefreshRestoresPagingState() async {
        let stub = PhotographRepositoryStub()
        stub.postsByCategory[.campus] = [
            0: [Self.makePost(id: "p1", category: .campus), Self.makePost(id: "p2", category: .campus)],
            2: [Self.makePost(id: "p2", category: .campus), Self.makePost(id: "p3", category: .campus)],
            4: [Self.makePost(id: "p4", category: .campus)]
        ]

        let vm = PhotographViewModel(repository: stub, pageSize: 2)
        await vm.refresh()
        XCTAssertEqual(vm.posts.map(\.id), ["p1", "p2"])
        XCTAssertTrue(vm.hasMore)

        await vm.loadMore()
        XCTAssertEqual(vm.posts.map(\.id), ["p1", "p2", "p3"])
        XCTAssertTrue(vm.hasMore)

        // Failed refresh restores previous items and paging state.
        stub.shouldFail = true
        await vm.refresh()
        XCTAssertEqual(vm.posts.map(\.id), ["p1", "p2", "p3"])
        XCTAssertTrue(vm.hasMore)
        XCTAssertNotNil(vm.errorMessage)

        stub.shouldFail = false
        await vm.loadMore()
        XCTAssertEqual(vm.posts.map(\.id), ["p1", "p2", "p3", "p4"])
        XCTAssertFalse(vm.hasMore)

        // My posts pagination & filter.
        stub.myPostsByStart[0] = [Self.makePost(id: "mc1", category: .campus), Self.makePost(id: "ml1", category: .life)]
        stub.myPostsByStart[2] = [Self.makePost(id: "ml1", category: .life), Self.makePost(id: "mc2", category: .campus)]

        await vm.loadMyPosts()
        XCTAssertEqual(vm.myPosts.map(\.id), ["mc1", "ml1"])
        await vm.loadMoreMyPosts()
        XCTAssertEqual(vm.myPosts.map(\.id), ["mc1", "ml1", "mc2"])

        vm.selectedMyPostsFilter = .campus
        XCTAssertEqual(vm.visibleMyPosts.map(\.id), ["mc1", "mc2"])
        vm.selectedMyPostsFilter = .life
        XCTAssertEqual(vm.visibleMyPosts.map(\.id), ["ml1"])
        vm.selectedMyPostsFilter = .all
        XCTAssertEqual(vm.visibleMyPosts.count, 3)
    }

    func testAllPhotographActionsAndSharedTradeBehaviourPreserved() async throws {
        XCTAssertEqual(PhotographCategory.allCases, [.campus, .life])
        XCTAssertEqual(PhotographCategory.campus.publishType, 2)
        XCTAssertEqual(PhotographCategory.life.publishType, 1)
        XCTAssertEqual(MyPhotographFilter.allCases, [.all, .campus, .life])

        let repository = MockPhotographRepository()
        let publishVM = PublishPhotographViewModel(repository: repository)
        publishVM.title = ""
        var submitted = await publishVM.submit()
        XCTAssertFalse(submitted)
        XCTAssertNotNil(publishVM.failureMessage)

        publishVM.title = String(repeating: "拍", count: 26)
        submitted = await publishVM.submit()
        XCTAssertFalse(submitted)

        publishVM.title = "雨后的北门"
        publishVM.content = String(repeating: "景", count: 51)
        submitted = await publishVM.submit()
        XCTAssertFalse(submitted)

        publishVM.content = "木棉树下"
        submitted = await publishVM.submit()
        XCTAssertFalse(submitted)

        for index in 0..<5 {
            publishVM.addImage(UploadImageAsset(fileName: "img\(index).jpg", mimeType: "image/jpeg", data: Data([0xFF, 0xD8])))
        }
        XCTAssertEqual(publishVM.images.count, 4)
        publishVM.category = .campus
        submitted = await publishVM.submit()
        XCTAssertTrue(submitted)

        let listVM = PhotographViewModel(repository: repository)
        await listVM.refresh()
        await listVM.loadMyPosts()
        let created = try XCTUnwrap(listVM.posts.first(where: { $0.title == "雨后的北门" }))
        let detail = try await listVM.fetchDetail(postID: created.id)
        XCTAssertEqual(detail.post.title, "雨后的北门")

        try await listVM.like(postID: created.id)
        try await listVM.submitComment(postID: created.id, content: "很好看")
        XCTAssertTrue(listVM.posts.first(where: { $0.id == created.id })?.isLiked == true)
        XCTAssertEqual(listVM.posts.first(where: { $0.id == created.id })?.commentCount, 1)
        XCTAssertTrue(listVM.myPosts.first(where: { $0.id == created.id })?.isLiked == true)

        // Shared hub keeps campus-social entries.
        XCTAssertEqual(HomeEntryConfig.campusSocial.map(\.destination), [.topic, .express, .secret, .dating, .photograph])
    }

    func testSharedFeedMapsTradeEntriesToTheirOwnScreens() {
        XCTAssertTrue(HomeEntryConfig.campusLife.map(\.destination).contains(.marketplace))
        XCTAssertTrue(HomeEntryConfig.campusLife.map(\.destination).contains(.lostFound))
        XCTAssertEqual(CommunityFeedScreen(.marketplace), .marketplace)
        XCTAssertEqual(CommunityFeedScreen(.lostFound), .lostFound)
        XCTAssertNotEqual(CommunityFeedScreen(.marketplace), CommunityFeedScreen(.lostFound))
        XCTAssertEqual(CommunityFeedScreen(.photograph), .photograph)
        XCTAssertEqual(CommunityFeedScreen(.secret), .secret)

    }

    func testMyPostsFilterWithUnloadedMatchesKeepsLoadingInsteadOfEmpty() async {
        let stub = PhotographRepositoryStub()
        stub.myPostsByStart[0] = [Self.makePost(id: "c1", category: .campus), Self.makePost(id: "c2", category: .campus)]
        stub.myPostsByStart[2] = [Self.makePost(id: "c3", category: .campus), Self.makePost(id: "c4", category: .campus)]
        stub.myPostsByStart[4] = [Self.makePost(id: "l1", category: .life)]
        let vm = PhotographViewModel(repository: stub, pageSize: 2)

        await vm.loadMyPosts()
        vm.selectedMyPostsFilter = .life
        XCTAssertTrue(vm.visibleMyPosts.isEmpty)
        XCTAssertTrue(vm.hasMoreMyPosts)
        XCTAssertEqual(vm.myPostsDisplayState, .content, "more pages may hold a match: not empty")

        await vm.loadMoreMyPostsUntilVisible()
        XCTAssertEqual(vm.visibleMyPosts.map(\.id), ["l1"])
        XCTAssertEqual(vm.myPostsDisplayState, .content)
    }

    func testMyPostsFilterWithNoMatchAnywhereEndsEmpty() async {
        let stub = PhotographRepositoryStub()
        stub.myPostsByStart[0] = [Self.makePost(id: "c1", category: .campus), Self.makePost(id: "c2", category: .campus)]
        stub.myPostsByStart[2] = [Self.makePost(id: "c3", category: .campus)]
        let vm = PhotographViewModel(repository: stub, pageSize: 2)

        await vm.loadMyPosts()
        vm.selectedMyPostsFilter = .life
        await vm.loadMoreMyPostsUntilVisible()
        XCTAssertFalse(vm.hasMoreMyPosts)
        XCTAssertEqual(vm.myPostsDisplayState, .empty)
    }

    func testPaginationFailureBannerRetriesFailedPageKeepingLoadedPages() async {
        let stub = PhotographRepositoryStub()
        stub.postsByCategory[.campus] = [
            0: [Self.makePost(id: "p1", category: .campus), Self.makePost(id: "p2", category: .campus)],
            2: [Self.makePost(id: "p3", category: .campus), Self.makePost(id: "p4", category: .campus)],
            4: [Self.makePost(id: "p5", category: .campus)]
        ]
        let vm = PhotographViewModel(repository: stub, pageSize: 2)
        await vm.refresh()
        await vm.loadMore()
        XCTAssertEqual(vm.posts.count, 4)

        stub.failStarts = [4]
        await vm.loadMore()
        XCTAssertNotNil(vm.errorMessage)
        XCTAssertEqual(vm.posts.count, 4)

        stub.failStarts = []
        await vm.retryAfterError()
        XCTAssertEqual(vm.posts.map(\.id), ["p1", "p2", "p3", "p4", "p5"])
        XCTAssertNil(vm.errorMessage)
    }

    func testFailedFirstPageRefreshDoesNotAutoPageWithStaleCursor() async {
        let stub = PhotographRepositoryStub()
        stub.myPostsByStart[0] = [Self.makePost(id: "c1", category: .campus), Self.makePost(id: "c2", category: .campus)]
        stub.myPostsByStart[2] = []
        let vm = PhotographViewModel(repository: stub, pageSize: 2)
        await vm.loadMyPosts()
        vm.selectedMyPostsFilter = .life
        vm.invalidateMyPosts()

        stub.myPostsErrorByStart[0] = PhotographStubError.unavailable
        await vm.loadMyPostsIfNeeded()
        XCTAssertNotNil(vm.myPostsErrorMessage)

        let fetchesBefore = stub.fetchedMyPostsStarts.count
        await vm.loadMoreMyPostsUntilVisible()
        XCTAssertEqual(stub.fetchedMyPostsStarts.count, fetchesBefore, "no page request on a stale cursor")
        XCTAssertNotNil(vm.myPostsErrorMessage, "first-page error and retry stay visible")
        XCTAssertNotEqual(vm.myPostsDisplayState, .empty)
    }

    func testCancelledMyPostsPagingIsSilent() async {
        let stub = PhotographRepositoryStub()
        stub.myPostsByStart[0] = [Self.makePost(id: "c1", category: .campus), Self.makePost(id: "c2", category: .campus)]
        let vm = PhotographViewModel(repository: stub, pageSize: 2)
        await vm.loadMyPosts()

        stub.myPostsErrorByStart[2] = NetworkError.transport(URLError(.cancelled))
        await vm.loadMoreMyPosts()
        XCTAssertNil(vm.myPostsErrorMessage)
        XCTAssertFalse(vm.isLoadingMoreMyPosts)

        stub.myPostsErrorByStart[2] = PhotographStubError.unavailable
        await vm.loadMoreMyPosts()
        XCTAssertNotNil(vm.myPostsErrorMessage, "real failures still surface")
    }

    func testFilterChangeWhilePageInFlightStillPagesUntilMatch() async {
        let stub = PhotographRepositoryStub()
        stub.myPostsByStart[0] = [Self.makePost(id: "c1", category: .campus), Self.makePost(id: "c2", category: .campus)]
        stub.myPostsByStart[2] = [Self.makePost(id: "c3", category: .campus), Self.makePost(id: "c4", category: .campus)]
        stub.myPostsByStart[4] = [Self.makePost(id: "l1", category: .life)]
        let vm = PhotographViewModel(repository: stub, pageSize: 2)
        await vm.loadMyPosts()

        vm.selectedMyPostsFilter = .life
        stub.suspendMyPostsStart = 2
        let runA = Task { await vm.loadMoreMyPostsUntilVisible() }
        await stub.waitForSuspendedCall()

        // The filter changes: run A is cancelled while its page is still in flight, run B starts.
        runA.cancel()
        let runB = Task { await vm.loadMoreMyPostsUntilVisible() }
        await Task.yield()
        stub.resumeSuspendedCall(throwing: CancellationError())
        await runA.value
        await runB.value

        XCTAssertEqual(vm.visibleMyPosts.map(\.id), ["l1"], "the new run keeps paging until a match")
        XCTAssertNil(vm.myPostsErrorMessage)
    }

    func testPublishInvalidatesMyPostsSoNextVisitReloads() async {
        let stub = PhotographRepositoryStub()
        stub.myPostsByStart[0] = [Self.makePost(id: "m1", category: .campus)]
        let vm = PhotographViewModel(repository: stub, pageSize: 5)

        await vm.loadMyPostsIfNeeded()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1"])

        stub.myPostsByStart[0] = [Self.makePost(id: "m2", category: .life), Self.makePost(id: "m1", category: .campus)]
        await vm.loadMyPostsIfNeeded()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1"], "already loaded: no reload without a publish")

        await vm.didPublish()
        await vm.loadMyPostsIfNeeded()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m2", "m1"])
    }

    private static func makePost(id: String, category: PhotographCategory) -> PhotographPost {
        PhotographPost(
            id: id,
            title: "作品 \(id)",
            contentPreview: "说明 \(id)",
            authorName: "林同学",
            authorId: "user-\(id)",
            createdAt: "刚刚",
            likeCount: 1,
            commentCount: 0,
            photoCount: 1,
            firstImageURL: "https://example.com/\(id).jpg",
            isLiked: false,
            category: category
        )
    }
}

private enum PhotographStubError: LocalizedError {
    case unavailable

    var errorDescription: String? { "Photograph network failure" }
}

@MainActor
private final class PhotographRepositoryStub: PhotographRepository {
    var shouldFail = false
    var nextError: Error?
    var postsByCategory: [PhotographCategory: [Int: [PhotographPost]]] = [:]
    var myPostsByStart: [Int: [PhotographPost]] = [:]
    var suspendCategory: PhotographCategory?
    var suspendMyPostsStart: Int?
    var failStarts: Set<Int> = []
    var myPostsErrorByStart: [Int: Error] = [:]
    private(set) var fetchedMyPostsStarts: [Int] = []

    private var suspendedContinuation: CheckedContinuation<[PhotographPost], Error>?
    private var waitContinuation: CheckedContinuation<Void, Never>?

    nonisolated deinit {}

    func waitForSuspendedCall() async {
        if suspendedContinuation != nil { return }
        await withCheckedContinuation { waitContinuation = $0 }
    }

    func resumeSuspendedCall(returning items: [PhotographPost]) {
        let cont = suspendedContinuation
        suspendedContinuation = nil
        cont?.resume(returning: items)
    }

    func resumeSuspendedCall(throwing error: Error) {
        let cont = suspendedContinuation
        suspendedContinuation = nil
        cont?.resume(throwing: error)
    }

    func fetchStats() async throws -> PhotographStats {
        PhotographStats(photoCount: 0, commentCount: 0, likeCount: 0)
    }

    func fetchPosts(category: PhotographCategory, start: Int, size: Int) async throws -> [PhotographPost] {
        if suspendCategory == category {
            suspendCategory = nil
            return try await withCheckedThrowingContinuation { cont in
                suspendedContinuation = cont
                waitContinuation?.resume()
                waitContinuation = nil
            }
        }
        if let nextError { throw nextError }
        if shouldFail || failStarts.contains(start) { throw PhotographStubError.unavailable }
        return postsByCategory[category]?[start] ?? []
    }

    func fetchMyPosts(start: Int, size: Int) async throws -> [PhotographPost] {
        fetchedMyPostsStarts.append(start)
        if suspendMyPostsStart == start {
            suspendMyPostsStart = nil
            return try await withCheckedThrowingContinuation { cont in
                suspendedContinuation = cont
                waitContinuation?.resume()
                waitContinuation = nil
            }
        }
        if let error = myPostsErrorByStart[start] { throw error }
        if let nextError { throw nextError }
        if shouldFail { throw PhotographStubError.unavailable }
        return myPostsByStart[start] ?? []
    }

    func fetchDetail(postID: String) async throws -> PhotographPostDetail { throw PhotographStubError.unavailable }
    func fetchComments(postID: String) async throws -> [PhotographCommentItem] { [] }
    func publish(draft: PhotographDraft) async throws {}
    func like(postID: String) async throws {}
    func submitComment(postID: String, content: String) async throws {}
}
