import Foundation
import Combine

/// Detail-screen state for one Express post. A confirmed mutation (like, guess, comment) is
/// recorded before the follow-up refresh runs, so a refresh failure never reads as a mutation
/// failure and never re-enables a repeat.
@MainActor
final class ExpressDetailViewModel: ObservableObject {
    @Published private(set) var detail: ExpressPostDetail?
    @Published private(set) var comments: [ExpressCommentItem] = []
    @Published private(set) var isLoading = true
    @Published private(set) var isSubmitting = false
    @Published private(set) var loadErrorMessage: String?
    @Published private(set) var resultMessage: String?
    /// Set when a mutation succeeded but the follow-up refresh failed; `retryRefresh()` clears it.
    @Published private(set) var refreshErrorMessage: String?
    @Published private(set) var likeConfirmed = false
    @Published private(set) var guessAwaitingRefresh = false
    @Published var commentInput = ""
    @Published var guessName = ""

    private let postID: String
    private let listViewModel: ExpressViewModel
    private let onPostChanged: ((ExpressPostDetail) -> Void)?
    private var pendingRefreshIncludesComments = false

    init(postID: String, listViewModel: ExpressViewModel, onPostChanged: ((ExpressPostDetail) -> Void)? = nil) {
        self.postID = postID
        self.listViewModel = listViewModel
        self.onPostChanged = onPostChanged
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var isLikeDisabled: Bool {
        likeConfirmed || detail?.post.isLiked == true || isSubmitting
    }

    var isGuessDisabled: Bool {
        isSubmitting || guessAwaitingRefresh || !FormValidationSupport.hasText(guessName)
    }

    func load() async {
        isLoading = true
        loadErrorMessage = nil
        defer { isLoading = false }

        do {
            async let detailTask = listViewModel.fetchDetail(postID: postID)
            async let commentsTask = listViewModel.fetchComments(postID: postID)
            detail = try await detailTask
            comments = try await commentsTask
        } catch {
            loadErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("express.detail.loadFailed")
        }
    }

    func submitComment() async {
        guard !isSubmitting, FormValidationSupport.hasText(commentInput) else { return }
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            try await listViewModel.submitComment(postID: postID, content: FormValidationSupport.trimmed(commentInput))
        } catch {
            resultMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("express.detail.commentFailed")
            return
        }
        commentInput = ""
        resultMessage = localizedString("express.detail.commentSent")
        await refresh(includeComments: true)
    }

    func like() async {
        guard !isLikeDisabled else { return }
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            try await listViewModel.like(postID: postID)
        } catch {
            resultMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("express.detail.likeFailed")
            return
        }
        likeConfirmed = true
        if let current = detail {
            detail = ExpressPostDetail(
                post: current.post.with(likeCount: current.post.likeCount + (current.post.isLiked ? 0 : 1), isLiked: true),
                realName: current.realName,
                content: current.content
            )
        }
        await refresh(includeComments: false)
    }

    func guess() async {
        guard !isSubmitting, !guessAwaitingRefresh, FormValidationSupport.hasText(guessName) else { return }
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            let matched = try await listViewModel.guess(postID: postID, name: FormValidationSupport.trimmed(guessName))
            resultMessage = matched ? localizedString("express.detail.guessCorrect") : localizedString("express.detail.guessWrong")
        } catch {
            resultMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("express.detail.submitFailed")
            return
        }
        guessName = ""
        guessAwaitingRefresh = true
        await refresh(includeComments: false)
    }

    /// Refresh-only retry after a confirmed mutation; never re-sends the mutation.
    func retryRefresh() async {
        guard refreshErrorMessage != nil, !isSubmitting else { return }
        isSubmitting = true
        defer { isSubmitting = false }
        await refresh(includeComments: pendingRefreshIncludesComments)
    }

    private func refresh(includeComments requested: Bool) async {
        // A comments refresh that failed earlier is still owed, whatever this refresh asked for.
        let includeComments = requested || pendingRefreshIncludesComments
        refreshErrorMessage = nil
        do {
            if includeComments {
                comments = try await listViewModel.fetchComments(postID: postID)
            }
            let latest = try await listViewModel.fetchDetail(postID: postID)
            detail = latest
            listViewModel.replacePost(latest.post)
            onPostChanged?(latest)
            guessAwaitingRefresh = false
            pendingRefreshIncludesComments = false
        } catch {
            pendingRefreshIncludesComments = pendingRefreshIncludesComments || includeComments
            refreshErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("express.detail.loadFailed")
        }
    }
}
