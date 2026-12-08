import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class ExpressDetailViewModelTests: XCTestCase {

    func testLikeSucceedsButRefreshFailsKeepsLikedAndDoesNotResend() async {
        let (model, repo) = await makeLoadedModel()
        repo.failDetailFetch = true

        await model.like()

        XCTAssertEqual(repo.likeCalls, 1)
        XCTAssertTrue(model.likeConfirmed)
        XCTAssertTrue(model.isLikeDisabled)
        XCTAssertEqual(model.detail?.post.isLiked, true)
        XCTAssertNotNil(model.refreshErrorMessage)
        XCTAssertNotEqual(model.resultMessage, localizedString("express.detail.likeFailed"))

        await model.like()
        XCTAssertEqual(repo.likeCalls, 1, "a confirmed like is never sent twice")

        repo.failDetailFetch = false
        await model.retryRefresh()
        XCTAssertNil(model.refreshErrorMessage)
        XCTAssertEqual(repo.likeCalls, 1, "refresh retry does not re-send the like")
    }

    func testGuessSucceedsButRefreshFailsKeepsResultAndDoesNotResend() async {
        let (model, repo) = await makeLoadedModel()
        repo.failDetailFetch = true
        model.guessName = "小红"

        await model.guess()

        XCTAssertEqual(repo.guessCalls, 1)
        XCTAssertEqual(model.resultMessage, localizedString("express.detail.guessCorrect"))
        XCTAssertNotNil(model.refreshErrorMessage)
        XCTAssertTrue(model.guessAwaitingRefresh)

        model.guessName = "小红"
        XCTAssertTrue(model.isGuessDisabled)
        await model.guess()
        XCTAssertEqual(repo.guessCalls, 1, "no second guess while the confirmed one is unreconciled")

        repo.failDetailFetch = false
        await model.retryRefresh()
        XCTAssertNil(model.refreshErrorMessage)
        XCTAssertFalse(model.guessAwaitingRefresh)
        XCTAssertEqual(repo.guessCalls, 1)
    }

    func testCommentSucceedsButRefreshFailsKeepsSentStateAndDoesNotResend() async {
        let (model, repo) = await makeLoadedModel()
        repo.failDetailFetch = true
        model.commentInput = "你好"

        await model.submitComment()

        XCTAssertEqual(repo.commentCalls, 1)
        XCTAssertEqual(model.commentInput, "")
        XCTAssertEqual(model.resultMessage, localizedString("express.detail.commentSent"))
        XCTAssertNotNil(model.refreshErrorMessage)

        await model.submitComment()
        XCTAssertEqual(repo.commentCalls, 1, "emptied composer cannot resend the comment")

        repo.failDetailFetch = false
        repo.commentsAfterSend = [ExpressCommentItem(id: "c1", authorName: "我", content: "你好", publishTime: "刚刚")]
        await model.retryRefresh()
        XCTAssertNil(model.refreshErrorMessage)
        XCTAssertEqual(model.comments.map(\.id), ["c1"], "retry refreshes comments too")
        XCTAssertEqual(repo.commentCalls, 1)
    }

    func testOwedCommentsRefreshIsNotDroppedByALaterDetailOnlyRefresh() async {
        let (model, repo) = await makeLoadedModel()
        repo.failCommentsFetch = true
        model.commentInput = "你好"

        await model.submitComment()
        XCTAssertEqual(repo.commentCalls, 1)
        XCTAssertNotNil(model.refreshErrorMessage)

        // A later like refreshes successfully; the owed comments refresh must run too.
        repo.failCommentsFetch = false
        repo.commentsAfterSend = [ExpressCommentItem(id: "c1", authorName: "我", content: "你好", publishTime: "刚刚")]
        await model.like()

        XCTAssertNil(model.refreshErrorMessage)
        XCTAssertEqual(model.comments.map(\.id), ["c1"])
    }

    func testMutationFailureStillReportsFailureAndAllowsRetry() async {
        let (model, repo) = await makeLoadedModel()
        repo.failMutations = true

        await model.like()
        XCTAssertFalse(model.likeConfirmed)
        XCTAssertNil(model.refreshErrorMessage)
        XCTAssertFalse(model.isLikeDisabled)
        XCTAssertEqual(model.resultMessage, localizedString("express.detail.likeFailed"))
    }

    private func makeLoadedModel() async -> (ExpressDetailViewModel, ExpressDetailRepositoryStub) {
        let repo = ExpressDetailRepositoryStub()
        let list = ExpressViewModel(repository: repo)
        let model = ExpressDetailViewModel(postID: "p1", listViewModel: list)
        await model.load()
        return (model, repo)
    }
}

private enum ExpressDetailStubError: Error {
    case failed
}

@MainActor
private final class ExpressDetailRepositoryStub: ExpressRepository {
    var failDetailFetch = false
    var failCommentsFetch = false
    var failMutations = false
    var commentsAfterSend: [ExpressCommentItem] = []
    private(set) var likeCalls = 0
    private(set) var guessCalls = 0
    private(set) var commentCalls = 0

    nonisolated deinit {}

    private let post = ExpressPost(
        id: "p1", nickname: "小明", targetName: "小红", contentPreview: "内容", publishTime: "刚刚",
        likeCount: 1, commentCount: 0, guessCount: 0, correctGuessCount: 0,
        isLiked: false, canGuess: true, selfGender: .male, targetGender: .female
    )

    func fetchPosts(start: Int, size: Int) async throws -> [ExpressPost] { [] }
    func searchPosts(keyword: String, start: Int, size: Int) async throws -> [ExpressPost] { [] }
    func fetchMyPosts(start: Int, size: Int) async throws -> [ExpressPost] { [] }

    func fetchDetail(postID: String) async throws -> ExpressPostDetail {
        if failDetailFetch { throw ExpressDetailStubError.failed }
        return ExpressPostDetail(post: post, realName: nil, content: "内容")
    }

    func fetchComments(postID: String) async throws -> [ExpressCommentItem] {
        if failCommentsFetch { throw ExpressDetailStubError.failed }
        return commentsAfterSend
    }

    func publish(draft: ExpressDraft) async throws {}

    func submitComment(postID: String, content: String) async throws {
        if failMutations { throw ExpressDetailStubError.failed }
        commentCalls += 1
    }

    func like(postID: String) async throws {
        if failMutations { throw ExpressDetailStubError.failed }
        likeCalls += 1
    }

    func guess(postID: String, name: String) async throws -> Bool {
        if failMutations { throw ExpressDetailStubError.failed }
        guessCalls += 1
        return true
    }
}
