import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class SecretViewModelTests: XCTestCase {

    func testInitialStateAndSynchronousRelease() {
        let vm = SecretViewModel(repository: MockSecretRepository())
        XCTAssertTrue(vm.posts.isEmpty)
        XCTAssertFalse(vm.isLoading)
        XCTAssertNil(vm.errorMessage)
        XCTAssertEqual(vm.displayState, .empty)

        for _ in 0..<20 {
            var candidate: SecretViewModel? = SecretViewModel(repository: MockSecretRepository())
            weak var weakCandidate = candidate
            candidate = nil
            XCTAssertNil(weakCandidate)
        }
    }

    func testErrorStateVsEmptyRetryBannerAndSilentCancellation() async {
        let stub = SecretRepositoryStub()
        stub.shouldFail = true
        let vm = SecretViewModel(repository: stub, pageSize: 2)

        await vm.refresh()
        XCTAssertEqual(vm.displayState, .error(SecretStubError.unavailable.localizedDescription))
        XCTAssertNotNil(vm.errorMessage)

        stub.shouldFail = false
        stub.postsToReturn = []
        stub.myPostsByStart[0] = []
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .empty)
        XCTAssertEqual(vm.myPostsDisplayState, .empty)

        stub.postsToReturn = [Self.makePost(id: "s1")]
        stub.myPostsByStart[0] = [Self.makePost(id: "s1")]
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertEqual(vm.myPostsDisplayState, .content)

        // Failed refresh preserves shown posts and shows retry banner.
        stub.shouldFail = true
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertEqual(vm.posts.map(\.id), ["s1"])
        XCTAssertEqual(vm.errorMessage, SecretStubError.unavailable.localizedDescription)

        // Cancelled refresh is silent.
        stub.shouldFail = false
        stub.nextError = CancellationError()
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertNil(vm.errorMessage)

        stub.nextError = URLError(.cancelled)
        await vm.loadMyPosts()
        XCTAssertEqual(vm.myPostsDisplayState, .content)
        XCTAssertNil(vm.myPostsErrorMessage)
    }

    func testLatestRequestWinsForStaleSuccessAndStaleFailure() async {
        let stub = SecretRepositoryStub()
        let stalePost = Self.makePost(id: "stale")
        let freshPost = Self.makePost(id: "fresh")
        stub.suspendFetchPostsAtCall = 1
        stub.postsToReturn = [freshPost]
        stub.myPostsByStart[0] = [freshPost]

        let vm = SecretViewModel(repository: stub, pageSize: 2)
        let staleTask = Task { await vm.refresh() }
        await stub.waitForSuspendedFetchPosts()

        await vm.refresh()
        XCTAssertEqual(vm.posts.map(\.id), ["fresh"])

        stub.resumeSuspendedFetchPosts(returning: [stalePost])
        await staleTask.value
        XCTAssertEqual(vm.posts.map(\.id), ["fresh"])
        XCTAssertNil(vm.errorMessage)

        stub.resetSuspensions()
        stub.suspendFetchPostsAtCall = 1
        let failingStaleTask = Task { await vm.refresh() }
        await stub.waitForSuspendedFetchPosts()

        await vm.refresh()
        XCTAssertEqual(vm.posts.map(\.id), ["fresh"])

        stub.resumeSuspendedFetchPosts(throwing: SecretStubError.unavailable)
        await failingStaleTask.value
        XCTAssertEqual(vm.posts.map(\.id), ["fresh"])
        XCTAssertNil(vm.errorMessage)
        XCTAssertFalse(vm.isLoading)
    }

    func testMyPostsPaginationDedupesAndFailedRefreshRestoresPagingState() async {
        let stub = SecretRepositoryStub()
        stub.myPostsByStart[0] = [Self.makePost(id: "m1"), Self.makePost(id: "m2")]
        stub.myPostsByStart[2] = [Self.makePost(id: "m2"), Self.makePost(id: "m3")]
        stub.myPostsByStart[4] = [Self.makePost(id: "m4")]

        let vm = SecretViewModel(repository: stub, pageSize: 2)
        await vm.loadMyPosts()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1", "m2"])
        XCTAssertTrue(vm.hasMoreMyPosts)

        await vm.loadMoreMyPosts()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1", "m2", "m3"])
        XCTAssertTrue(vm.hasMoreMyPosts)

        // Failed refresh keeps myPosts and previous paging state.
        stub.shouldFail = true
        await vm.loadMyPosts()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1", "m2", "m3"])
        XCTAssertTrue(vm.hasMoreMyPosts)
        XCTAssertNotNil(vm.myPostsErrorMessage)

        // Continuing pagination resumes from start=4.
        stub.shouldFail = false
        await vm.loadMoreMyPosts()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1", "m2", "m3", "m4"])
        XCTAssertFalse(vm.hasMoreMyPosts)
    }

    func testOverlappingHomeRefreshDoesNotLeaveMyPostsLoadingStuck() async {
        let stub = SecretRepositoryStub()
        stub.postsToReturn = [Self.makePost(id: "s1")]
        stub.myPostsByStart[0] = [Self.makePost(id: "m1"), Self.makePost(id: "m2")]
        stub.myPostsByStart[2] = [Self.makePost(id: "m3")]
        stub.suspendFetchMyPostsAtCall = 1

        let vm = SecretViewModel(repository: stub, pageSize: 2)
        // Slow "my posts" reload starts first...
        let slowMine = Task { await vm.loadMyPosts() }
        await stub.waitForSuspendedFetchMyPosts()
        XCTAssertTrue(vm.isLoadingMyPosts)

        // ...then the home refresh overlaps and orphans it.
        await vm.refresh()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1", "m2"])

        stub.resumeSuspendedFetchMyPosts(returning: [Self.makePost(id: "stale")])
        await slowMine.value
        XCTAssertFalse(vm.isLoadingMyPosts)
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1", "m2"])

        // Pagination must not be blocked by a stale loading flag.
        await vm.loadMoreMyPosts()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1", "m2", "m3"])
    }

    func testMyPostsLoadMoreDuringHomeRefreshDoesNotSkipPage() async {
        let stub = SecretRepositoryStub()
        stub.postsToReturn = [Self.makePost(id: "s1")]
        stub.myPostsByStart[0] = [Self.makePost(id: "m1"), Self.makePost(id: "m2")]
        stub.myPostsByStart[2] = [Self.makePost(id: "m3"), Self.makePost(id: "m4")]
        stub.myPostsByStart[4] = [Self.makePost(id: "m5"), Self.makePost(id: "m6")]
        // Calls: 1 loadMyPosts, 2 first loadMore, 3 refresh, 4 loadMore while refresh is pending.
        stub.suspendFetchPostsAtCall = 1
        stub.suspendFetchMyPostsAtCall = 4

        let vm = SecretViewModel(repository: stub, pageSize: 2)
        await vm.loadMyPosts()
        await vm.loadMoreMyPosts()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1", "m2", "m3", "m4"])

        let refresh = Task { await vm.refresh() }
        await stub.waitForSuspendedFetchPosts()
        let more = Task { await vm.loadMoreMyPosts() }
        for _ in 0..<20 { await Task.yield() }

        stub.resumeSuspendedFetchPosts(returning: [Self.makePost(id: "s1")])
        await refresh.value
        stub.resumeSuspendedFetchMyPosts(returning: [Self.makePost(id: "m5"), Self.makePost(id: "m6")])
        await more.value
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1", "m2"])

        stub.suspendFetchMyPostsAtCall = nil
        await vm.loadMoreMyPosts()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1", "m2", "m3", "m4"])
    }

    func testCommentsRetryKeepsLoadedBodyWhenRetryFails() async {
        let stub = SecretRepositoryStub()
        let vm = SecretViewModel(repository: stub)
        let post = Self.makePost(id: "p1")
        let degraded = SecretPostDetail(post: post, content: "body", comments: [], commentsLoadFailed: true)

        stub.detailResult = .failure(SecretStubError.unavailable)
        let afterFailure = await vm.retryComments(for: degraded)
        XCTAssertEqual(afterFailure, degraded)
        XCTAssertTrue(afterFailure.commentsLoadFailed)
        XCTAssertEqual(afterFailure.content, "body")

        let healthy = SecretPostDetail(post: post, content: "body", comments: [], commentsLoadFailed: false)
        stub.detailResult = .success(healthy)
        let afterSuccess = await vm.retryComments(for: degraded)
        XCTAssertFalse(afterSuccess.commentsLoadFailed)
    }

    func testMyPostsBannerRetryRetriesFailedPage() async {
        let stub = SecretRepositoryStub()
        stub.myPostsByStart[0] = [Self.makePost(id: "m1"), Self.makePost(id: "m2")]
        stub.myPostsByStart[2] = [Self.makePost(id: "m3")]
        let vm = SecretViewModel(repository: stub, pageSize: 2)
        await vm.loadMyPosts()

        stub.shouldFail = true
        await vm.loadMoreMyPosts()
        XCTAssertNotNil(vm.myPostsErrorMessage)

        stub.shouldFail = false
        await vm.retryMyPostsAfterError()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1", "m2", "m3"])
    }

    func testAllSecretActionsAndPublishValidationWired() async throws {
        XCTAssertEqual(SecretRemoteMapper.themeIDs, Array(1...12))

        let publishVM = PublishSecretViewModel()
        publishVM.mode = .text
        publishVM.content = "  "
        XCTAssertNil(publishVM.buildDraft())
        XCTAssertNotNil(publishVM.failureMessage)

        publishVM.content = String(repeating: "树", count: 101)
        XCTAssertNil(publishVM.buildDraft())

        publishVM.content = "今天北门的木棉开了。"
        publishVM.selectedThemeID = 5
        publishVM.deleteAfter24Hours = true
        let textDraft = try XCTUnwrap(publishVM.buildDraft())
        XCTAssertEqual(textDraft.themeID, 5)
        XCTAssertTrue(textDraft.timerEnabled)
        XCTAssertEqual(textDraft.mode, .text)

        publishVM.mode = .voice
        XCTAssertNil(publishVM.buildDraft(voice: nil))
        let voiceDraft = try XCTUnwrap(publishVM.buildDraft(voice: SecretVoiceDraft(fileData: Data([0x01]), fileName: "v.m4a", mimeType: "audio/m4a")))
        XCTAssertEqual(voiceDraft.mode, .voice)

        let repository = MockSecretRepository()
        let vm = SecretViewModel(repository: repository)
        try await vm.publish(draft: textDraft)
        let published = try XCTUnwrap(vm.posts.first(where: { $0.themeID == 5 }))
        XCTAssertTrue(vm.myPosts.contains(where: { $0.id == published.id }))

        let likedDetail = try await vm.setLike(postID: published.id, liked: true)
        XCTAssertTrue(likedDetail.post.isLiked)
        XCTAssertTrue(vm.posts.first(where: { $0.id == published.id })?.isLiked == true)
        XCTAssertTrue(vm.myPosts.first(where: { $0.id == published.id })?.isLiked == true)

        let commentedDetail = try await vm.submitComment(postID: published.id, content: "很美")
        XCTAssertEqual(commentedDetail.post.commentCount, 1)
        XCTAssertEqual(vm.myPosts.first(where: { $0.id == published.id })?.commentCount, 1)
    }

    private static func makePost(id: String) -> SecretPost {
        SecretPost(
            id: id,
            username: "匿名同学",
            themeID: 1,
            title: "树洞 \(id)",
            summary: "今天在图书馆复习 \(id)",
            createdAt: "刚刚",
            likeCount: 0,
            commentCount: 0,
            isLiked: false,
            type: 0,
            timer: 0,
            state: 0,
            voiceURL: nil
        )
    }
}

private enum SecretStubError: LocalizedError {
    case unavailable

    var errorDescription: String? { "Secret network failure" }
}

@MainActor
private final class SecretRepositoryStub: SecretRepository {
    var shouldFail = false
    var nextError: Error?
    var postsToReturn: [SecretPost] = []
    var myPostsByStart: [Int: [SecretPost]] = [:]
    var suspendFetchPostsAtCall: Int?
    var suspendFetchMyPostsAtCall: Int?

    private var fetchPostsCount = 0
    private var fetchMyPostsCount = 0
    private var suspendedFetchMyPosts: CheckedContinuation<[SecretPost], Error>?
    private var waitFetchMyPosts: CheckedContinuation<Void, Never>?
    private var suspendedFetchPosts: CheckedContinuation<[SecretPost], Error>?
    private var waitFetchPosts: CheckedContinuation<Void, Never>?

    nonisolated deinit {}

    func resetSuspensions() {
        fetchPostsCount = 0
        suspendFetchPostsAtCall = nil
        suspendedFetchPosts = nil
        waitFetchPosts = nil
    }

    func waitForSuspendedFetchMyPosts() async {
        if suspendedFetchMyPosts != nil { return }
        await withCheckedContinuation { waitFetchMyPosts = $0 }
    }

    func resumeSuspendedFetchMyPosts(returning items: [SecretPost]) {
        let cont = suspendedFetchMyPosts
        suspendedFetchMyPosts = nil
        cont?.resume(returning: items)
    }

    func waitForSuspendedFetchPosts() async {
        if suspendedFetchPosts != nil { return }
        await withCheckedContinuation { waitFetchPosts = $0 }
    }

    func resumeSuspendedFetchPosts(returning items: [SecretPost]) {
        let cont = suspendedFetchPosts
        suspendedFetchPosts = nil
        cont?.resume(returning: items)
    }

    func resumeSuspendedFetchPosts(throwing error: Error) {
        let cont = suspendedFetchPosts
        suspendedFetchPosts = nil
        cont?.resume(throwing: error)
    }

    func fetchPosts() async throws -> [SecretPost] {
        fetchPostsCount += 1
        if fetchPostsCount == suspendFetchPostsAtCall {
            return try await withCheckedThrowingContinuation { cont in
                suspendedFetchPosts = cont
                waitFetchPosts?.resume()
                waitFetchPosts = nil
            }
        }
        if let nextError { throw nextError }
        if shouldFail { throw SecretStubError.unavailable }
        return postsToReturn
    }

    func fetchMyPosts(start: Int, size: Int) async throws -> [SecretPost] {
        fetchMyPostsCount += 1
        if fetchMyPostsCount == suspendFetchMyPostsAtCall {
            return try await withCheckedThrowingContinuation { cont in
                suspendedFetchMyPosts = cont
                waitFetchMyPosts?.resume()
                waitFetchMyPosts = nil
            }
        }
        if let nextError { throw nextError }
        if shouldFail { throw SecretStubError.unavailable }
        return myPostsByStart[start] ?? []
    }

    var detailResult: Result<SecretPostDetail, Error>?

    func fetchDetail(postID: String) async throws -> SecretPostDetail {
        if let detailResult { return try detailResult.get() }
        throw SecretStubError.unavailable
    }
    func publish(draft: SecretDraft) async throws {}
    func submitComment(postID: String, content: String) async throws {}
    func setLike(postID: String, liked: Bool) async throws {}
}
