import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class ExpressViewModelTests: XCTestCase {

    func testSubmitFailsWithEmptyNickname() async {
        let vm = PublishExpressViewModel(repository: MockExpressRepository())
        vm.nickname = ""
        vm.targetName = "小红"
        vm.content = "表白内容"

        let success = await vm.submit()

        XCTAssertFalse(success)
        if case .failure(let message) = vm.submitState {
            XCTAssertTrue(message.contains("昵称"))
        } else {
            XCTFail("Expected failure state")
        }
    }

    func testSubmitFailsWithNicknameOver10Chars() async {
        let vm = PublishExpressViewModel(repository: MockExpressRepository())
        vm.nickname = String(repeating: "a", count: 11)
        vm.targetName = "小红"
        vm.content = "表白内容"

        let success = await vm.submit()

        XCTAssertFalse(success)
        if case .failure(let message) = vm.submitState {
            XCTAssertTrue(message.contains("10"))
        } else {
            XCTFail("Expected failure state")
        }
    }

    func testSubmitFailsWithEmptyTargetName() async {
        let vm = PublishExpressViewModel(repository: MockExpressRepository())
        vm.nickname = "小明"
        vm.targetName = ""
        vm.content = "表白内容"

        let success = await vm.submit()

        XCTAssertFalse(success)
        if case .failure(let message) = vm.submitState {
            XCTAssertTrue(message.contains("名字") || message.contains("TA"))
        } else {
            XCTFail("Expected failure state")
        }
    }

    func testSubmitFailsWithContentOver250Chars() async {
        let vm = PublishExpressViewModel(repository: MockExpressRepository())
        vm.nickname = "小明"
        vm.targetName = "小红"
        vm.content = String(repeating: "x", count: 251)

        let success = await vm.submit()

        XCTAssertFalse(success)
        if case .failure(let message) = vm.submitState {
            XCTAssertTrue(message.contains("250"))
        } else {
            XCTFail("Expected failure state")
        }
    }

    func testSubmitSucceedsWithValidInput() async {
        let vm = PublishExpressViewModel(repository: MockExpressRepository())
        vm.nickname = "小明"
        vm.targetName = "小红"
        vm.content = "你好"

        let success = await vm.submit()

        XCTAssertTrue(success)
    }

    func testErrorStateVsNoResultsRetryBannerAndSilentCancellation() async {
        let stub = ExpressRepositoryStub()
        stub.shouldFail = true
        let vm = ExpressViewModel(repository: stub, pageSize: 2)

        await vm.refresh()
        XCTAssertEqual(vm.displayState, .error(ExpressStubError.unavailable.localizedDescription))
        XCTAssertNotNil(vm.errorMessage)

        stub.shouldFail = false
        stub.postsByStart[0] = []
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .empty)
        XCTAssertNil(vm.errorMessage)

        stub.postsByStart[0] = [Self.makePost(id: "e1")]
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertEqual(vm.posts.map(\.id), ["e1"])

        stub.shouldFail = true
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertEqual(vm.posts.map(\.id), ["e1"])
        XCTAssertEqual(vm.errorMessage, ExpressStubError.unavailable.localizedDescription)

        stub.shouldFail = false
        stub.nextError = CancellationError()
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertNil(vm.errorMessage)

        stub.nextError = URLError(.cancelled)
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertNil(vm.errorMessage)
    }

    func testLatestRequestWinsForStaleSuccessAndStaleFailure() async {
        let stub = ExpressRepositoryStub()
        let stalePost = Self.makePost(id: "stale")
        let freshPost = Self.makePost(id: "fresh")
        stub.suspendFetchAtCall = 1
        stub.postsByStart[0] = [freshPost]

        let vm = ExpressViewModel(repository: stub, pageSize: 2)
        let staleTask = Task { await vm.refresh() }
        await stub.waitForSuspendedCall()

        await vm.refresh()
        XCTAssertEqual(vm.posts.map(\.id), ["fresh"])

        stub.resumeSuspendedCall(returning: [stalePost])
        await staleTask.value
        XCTAssertEqual(vm.posts.map(\.id), ["fresh"])
        XCTAssertNil(vm.errorMessage)

        stub.resetSuspensions()
        stub.suspendFetchAtCall = 1
        let failingStaleTask = Task { await vm.refresh() }
        await stub.waitForSuspendedCall()

        await vm.refresh()
        XCTAssertEqual(vm.posts.map(\.id), ["fresh"])

        stub.resumeSuspendedCall(throwing: ExpressStubError.unavailable)
        await failingStaleTask.value
        XCTAssertEqual(vm.posts.map(\.id), ["fresh"])
        XCTAssertNil(vm.errorMessage)
        XCTAssertFalse(vm.isLoading)
    }

    func testPaginationDedupesAndFailedRefreshRestoresPagingState() async {
        let stub = ExpressRepositoryStub()
        stub.postsByStart[0] = [Self.makePost(id: "e1"), Self.makePost(id: "e2")]
        stub.postsByStart[2] = [Self.makePost(id: "e2"), Self.makePost(id: "e3")]
        stub.postsByStart[4] = [Self.makePost(id: "e4")]

        let vm = ExpressViewModel(repository: stub, pageSize: 2)
        await vm.refresh()
        XCTAssertEqual(vm.posts.map(\.id), ["e1", "e2"])
        XCTAssertTrue(vm.hasMore)

        await vm.loadMore()
        XCTAssertEqual(vm.posts.map(\.id), ["e1", "e2", "e3"])
        XCTAssertTrue(vm.hasMore)

        stub.shouldFail = true
        await vm.refresh()
        XCTAssertEqual(vm.posts.map(\.id), ["e1", "e2", "e3"])
        XCTAssertTrue(vm.hasMore)
        XCTAssertNotNil(vm.errorMessage)

        stub.shouldFail = false
        await vm.loadMore()
        XCTAssertEqual(vm.posts.map(\.id), ["e1", "e2", "e3", "e4"])
        XCTAssertFalse(vm.hasMore)

        stub.myPostsByStart[0] = [Self.makePost(id: "me1"), Self.makePost(id: "me2")]
        stub.myPostsByStart[2] = [Self.makePost(id: "me2"), Self.makePost(id: "me3")]
        await vm.loadMyPosts()
        XCTAssertEqual(vm.myPosts.map(\.id), ["me1", "me2"])
        XCTAssertTrue(vm.hasMoreMyPosts)

        await vm.loadMoreMyPosts()
        XCTAssertEqual(vm.myPosts.map(\.id), ["me1", "me2", "me3"])
    }

    func testAllExpressActionsWiredThroughViewModel() async throws {
        XCTAssertEqual(ExpressGender.allCases.map(\.rawValue), [0, 1, 2])

        let repository = MockExpressRepository()
        let vm = ExpressViewModel(repository: repository)
        await vm.refresh()
        await vm.loadMyPosts()

        let target = try XCTUnwrap(vm.posts.first(where: { $0.canGuess }))
        let initialLikes = target.likeCount
        let initialComments = target.commentCount
        let initialGuesses = target.guessCount

        try await vm.like(postID: target.id)
        try await vm.submitComment(postID: target.id, content: "祝福你们")
        _ = try await vm.guess(postID: target.id, name: "林某某")

        let updatedFeed = try XCTUnwrap(vm.posts.first(where: { $0.id == target.id }))
        XCTAssertTrue(updatedFeed.isLiked)
        XCTAssertEqual(updatedFeed.likeCount, initialLikes + 1)
        XCTAssertEqual(updatedFeed.commentCount, initialComments + 1)
        XCTAssertEqual(updatedFeed.guessCount, initialGuesses + 1)

        if let updatedMine = vm.myPosts.first(where: { $0.id == target.id }) {
            XCTAssertTrue(updatedMine.isLiked)
            XCTAssertEqual(updatedMine.commentCount, initialComments + 1)
        }
    }

    func testPublishInvalidatesMyPostsSoNextVisitReloads() async {
        let stub = ExpressRepositoryStub()
        stub.postsByStart[0] = [Self.makePost(id: "e1")]
        stub.myPostsByStart[0] = [Self.makePost(id: "m1")]
        let vm = ExpressViewModel(repository: stub, pageSize: 5)

        await vm.loadMyPostsIfNeeded()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1"])

        stub.myPostsByStart[0] = [Self.makePost(id: "m2"), Self.makePost(id: "m1")]
        await vm.loadMyPostsIfNeeded()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m1"], "already loaded: no reload without a publish")

        await vm.didPublish()
        await vm.loadMyPostsIfNeeded()
        XCTAssertEqual(vm.myPosts.map(\.id), ["m2", "m1"])
    }

    private static func makePost(id: String) -> ExpressPost {
        ExpressPost(
            id: id,
            nickname: "小明",
            targetName: "小红",
            contentPreview: "表白 \(id)",
            publishTime: "刚刚",
            likeCount: 0,
            commentCount: 0,
            guessCount: 0,
            correctGuessCount: 0,
            isLiked: false,
            canGuess: true,
            selfGender: .male,
            targetGender: .female
        )
    }
}

private enum ExpressStubError: LocalizedError {
    case unavailable

    var errorDescription: String? { "Express network failure" }
}

@MainActor
private final class ExpressRepositoryStub: ExpressRepository {
    var shouldFail = false
    var nextError: Error?
    var postsByStart: [Int: [ExpressPost]] = [:]
    var myPostsByStart: [Int: [ExpressPost]] = [:]
    var suspendFetchAtCall: Int?

    private var fetchCount = 0
    private var suspendedContinuation: CheckedContinuation<[ExpressPost], Error>?
    private var waitContinuation: CheckedContinuation<Void, Never>?

    nonisolated deinit {}

    func resetSuspensions() {
        fetchCount = 0
        suspendFetchAtCall = nil
        suspendedContinuation = nil
        waitContinuation = nil
    }

    func waitForSuspendedCall() async {
        if suspendedContinuation != nil { return }
        await withCheckedContinuation { waitContinuation = $0 }
    }

    func resumeSuspendedCall(returning items: [ExpressPost]) {
        let cont = suspendedContinuation
        suspendedContinuation = nil
        cont?.resume(returning: items)
    }

    func resumeSuspendedCall(throwing error: Error) {
        let cont = suspendedContinuation
        suspendedContinuation = nil
        cont?.resume(throwing: error)
    }

    func fetchPosts(start: Int, size: Int) async throws -> [ExpressPost] {
        fetchCount += 1
        if fetchCount == suspendFetchAtCall {
            return try await withCheckedThrowingContinuation { cont in
                suspendedContinuation = cont
                waitContinuation?.resume()
                waitContinuation = nil
            }
        }
        if let nextError { throw nextError }
        if shouldFail { throw ExpressStubError.unavailable }
        return postsByStart[start] ?? []
    }

    func searchPosts(keyword: String, start: Int, size: Int) async throws -> [ExpressPost] { [] }

    func fetchMyPosts(start: Int, size: Int) async throws -> [ExpressPost] {
        if let nextError { throw nextError }
        if shouldFail { throw ExpressStubError.unavailable }
        return myPostsByStart[start] ?? []
    }

    func fetchDetail(postID: String) async throws -> ExpressPostDetail { throw ExpressStubError.unavailable }
    func fetchComments(postID: String) async throws -> [ExpressCommentItem] { [] }
    func publish(draft: ExpressDraft) async throws {}
    func submitComment(postID: String, content: String) async throws {}
    func like(postID: String) async throws {}
    func guess(postID: String, name: String) async throws -> Bool { false }
}
