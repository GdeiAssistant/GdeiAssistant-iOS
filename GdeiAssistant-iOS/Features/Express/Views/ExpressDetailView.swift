import SwiftUI

struct ExpressDetailView: View {
    @ObservedObject var viewModel: ExpressViewModel
    let postID: String
    let notificationTargetType: String?
    let notificationTargetSubID: String?
    let notificationID: String?
    var onPostChanged: ((ExpressPostDetail) -> Void)? = nil

    @State private var detail: ExpressPostDetail?
    @State private var comments: [ExpressCommentItem] = []
    @State private var commentInput = ""
    @State private var guessName = ""
    @State private var resultMessage: String?
    @State private var isLoading = true
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    init(
        viewModel: ExpressViewModel,
        postID: String,
        notificationTargetType: String? = nil,
        notificationTargetSubID: String? = nil,
        notificationID: String? = nil,
        onPostChanged: ((ExpressPostDetail) -> Void)? = nil
    ) {
        _viewModel = ObservedObject(wrappedValue: viewModel)
        self.postID = postID
        self.notificationTargetType = notificationTargetType
        self.notificationTargetSubID = notificationTargetSubID
        self.notificationID = notificationID
        self.onPostChanged = onPostChanged
    }

    var body: some View {
        Group {
            if isLoading {
                DSLoadingView(text: localizedString("express.detail.loading"))
            } else if let errorMessage {
                DSErrorStateView(message: errorMessage) {
                    Task { await loadDetail() }
                }
            } else if let detail {
                detailContent(detail)
            }
        }
        .navigationTitle(LocalizedStringKey("express.detail.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadDetail()
        }
    }

    private func detailContent(_ detail: ExpressPostDetail) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                if let notificationContextText {
                    DSTag(text: notificationContextText)
                }

                bodyCard(detail)

                interactionSection(detail)

                if let resultMessage {
                    DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 10, cornerRadius: DSRadius.field) {
                        Text(resultMessage)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(DSColor.primary)
                    }
                }

                commentComposer

                commentsSection
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.md)
        }
        .background(DSColor.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
    }

    private func bodyCard(_ detail: ExpressPostDetail) -> some View {
        DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 16, cornerRadius: DSRadius.surfaceCard, spacing: DSSpacing.sm) {
            HStack(spacing: 6) {
                Text(detail.post.nickname)
                    .font(DSTypography.title3Serif)
                    .foregroundStyle(DSColor.title)

                Image(systemName: "heart.fill")
                    .font(.caption)
                    .foregroundStyle(DSColor.kapok)
                    .accessibilityHidden(true)

                Text(detail.post.targetName)
                    .font(DSTypography.title3Serif)
                    .foregroundStyle(DSColor.title)

                Spacer(minLength: DSSpacing.xs)

                Text(detail.post.publishTime)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(DSColor.subtitle)
            }

            Text(detail.content)
                .font(DSTypography.pullQuoteSerif)
                .foregroundStyle(DSColor.title)
                .lineSpacing(6)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let realName = detail.realName, detail.post.canGuess {
                Text(localizedString("express.detail.realName") + realName)
                    .font(.caption)
                    .foregroundStyle(DSColor.subtitle)
            }

            DSHairlineDivider()

            HStack(spacing: DSSpacing.md) {
                statItem(title: localizedString("express.detail.likes"), value: detail.post.likeCount)
                statItem(title: localizedString("express.detail.comments"), value: detail.post.commentCount)
                if detail.post.canGuess {
                    statItem(title: localizedString("express.detail.correctGuess"), value: detail.post.correctGuessCount)
                }
            }
        }
    }

    private func interactionSection(_ detail: ExpressPostDetail) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            DSButton(
                title: detail.post.isLiked
                    ? localizedString("express.detail.liked")
                    : localizedString("express.detail.like"),
                icon: detail.post.isLiked ? "heart.fill" : "heart",
                variant: detail.post.isLiked ? .secondary : .primary,
                isDisabled: detail.post.isLiked || isSubmitting,
                cornerRadius: DSRadius.tile
            ) {
                Task { await like() }
            }

            if detail.post.canGuess {
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    DSFieldBlock(label: localizedString("express.detail.guessButton")) {
                        TextField(LocalizedStringKey("express.detail.guessPlaceholder"), text: $guessName)
                    }

                    DSButton(
                        title: localizedString("express.detail.guessButton"),
                        variant: normalizedNotificationTargetType == "guess" && notificationID != nil ? .primary : .secondary,
                        isLoading: isSubmitting,
                        isDisabled: isSubmitting || !FormValidationSupport.hasText(guessName),
                        cornerRadius: DSRadius.tile
                    ) {
                        Task { await guess() }
                    }
                }
            }
        }
    }

    private var commentComposer: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            DSSectionTitle(title: localizedString("express.detail.interactionSection"))
                .padding(.top, 4)

            DSFieldBlock(label: localizedString("express.detail.commentsSection")) {
                TextField(LocalizedStringKey("express.detail.commentPlaceholder"), text: $commentInput, axis: .vertical)
                    .lineLimit(2...4)
            }

            DSButton(
                title: isSubmitting
                    ? localizedString("express.detail.submitting")
                    : localizedString("express.detail.sendComment"),
                isLoading: isSubmitting,
                isDisabled: isSubmitting || !FormValidationSupport.hasText(commentInput),
                cornerRadius: DSRadius.tile
            ) {
                Task { await submitComment() }
            }
        }
    }

    private var commentsSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(
                title: localizedString("express.detail.commentsSection"),
                detail: "\(comments.count)"
            )
            .padding(.top, 4)

            if comments.isEmpty {
                DSEmptyStateView(
                    icon: "bubble.left",
                    category: .community,
                    title: localizedString("express.detail.noComments"),
                    message: localizedString("express.detail.noCommentsMessage")
                )
                .frame(maxWidth: .infinity, minHeight: 200)
            } else {
                DSHairlineList(comments, showsBottomDivider: true) { comment in
                    DSHairlineRow(verticalPadding: 11) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(comment.authorName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(DSColor.title)
                                Spacer()
                                Text(comment.publishTime)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(DSColor.subtitle)
                            }
                            Text(comment.content)
                                .font(.subheadline)
                                .foregroundStyle(DSColor.title)
                        }
                    }
                }
            }
        }
    }

    private func statItem(title: String, value: Int) -> some View {
        VStack(spacing: 2) {
            Text("\(value)")
                .font(DSTypography.headlineSerif)
                .monospacedDigit()
                .foregroundStyle(DSColor.title)
            Text(title)
                .font(.caption)
                .foregroundStyle(DSColor.subtitle)
        }
        .frame(maxWidth: .infinity)
    }

    private func loadDetail() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            async let detailTask = viewModel.fetchDetail(postID: postID)
            async let commentsTask = viewModel.fetchComments(postID: postID)
            detail = try await detailTask
            comments = try await commentsTask
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("express.detail.loadFailed")
        }
    }

    private func submitComment() async {
        guard FormValidationSupport.hasText(commentInput) else { return }
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            try await viewModel.submitComment(postID: postID, content: FormValidationSupport.trimmed(commentInput))
            commentInput = ""
            resultMessage = localizedString("express.detail.commentSent")
            comments = try await viewModel.fetchComments(postID: postID)
            try await refreshDetailAndNotifyParent()
        } catch {
            resultMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("express.detail.commentFailed")
        }
    }

    private func like() async {
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            try await viewModel.like(postID: postID)
            try await refreshDetailAndNotifyParent()
        } catch {
            resultMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("express.detail.likeFailed")
        }
    }

    private func guess() async {
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            let matched = try await viewModel.guess(postID: postID, name: FormValidationSupport.trimmed(guessName))
            resultMessage = matched ? localizedString("express.detail.guessCorrect") : localizedString("express.detail.guessWrong")
            try await refreshDetailAndNotifyParent()
            guessName = ""
        } catch {
            resultMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("express.detail.submitFailed")
        }
    }

    private func refreshDetailAndNotifyParent() async throws {
        let latestDetail = try await viewModel.fetchDetail(postID: postID)
        detail = latestDetail
        viewModel.replacePost(latestDetail.post)
        onPostChanged?(latestDetail)
    }

    private var normalizedNotificationTargetType: String? {
        RemoteMapperSupport.sanitizedText(notificationTargetType)
    }

    private var notificationContextText: String? {
        guard notificationID != nil else { return nil }
        switch normalizedNotificationTargetType {
        case "comment":
            return localizedString("express.notification.comment")
        case "like":
            return localizedString("express.notification.like")
        case "guess":
            return localizedString("express.notification.guess")
        default:
            return localizedString("express.notification.generic")
        }
    }
}
