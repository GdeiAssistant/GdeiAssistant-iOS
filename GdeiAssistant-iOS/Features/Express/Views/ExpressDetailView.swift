import SwiftUI

struct ExpressDetailView: View {
    @StateObject private var model: ExpressDetailViewModel
    let notificationTargetType: String?
    let notificationTargetSubID: String?
    let notificationID: String?

    init(
        viewModel: ExpressViewModel,
        postID: String,
        notificationTargetType: String? = nil,
        notificationTargetSubID: String? = nil,
        notificationID: String? = nil,
        onPostChanged: ((ExpressPostDetail) -> Void)? = nil
    ) {
        _model = StateObject(wrappedValue: ExpressDetailViewModel(postID: postID, listViewModel: viewModel, onPostChanged: onPostChanged))
        self.notificationTargetType = notificationTargetType
        self.notificationTargetSubID = notificationTargetSubID
        self.notificationID = notificationID
    }

    var body: some View {
        Group {
            if model.isLoading {
                DSScrollPage {
                    DSLoadingView(text: localizedString("express.detail.loading"))
                }
            } else if let errorMessage = model.loadErrorMessage {
                DSScrollPage {
                    DSErrorStateView(message: errorMessage) {
                        Task { await model.load() }
                    }
                }
            } else if let detail = model.detail {
                detailContent(detail)
            }
        }
        .dsPage(title: localizedString("express.detail.title"), scene: .express) {
            await model.load()
        }
        .reportable(.express, targetID: model.postID)
        .task {
            await model.load()
        }
    }

    private func detailContent(_ detail: ExpressPostDetail) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader()

                if let notificationContextText {
                    DSTag(text: notificationContextText)
                }

                bodyCard(detail)

                interactionSection(detail)

                if let refreshError = model.refreshErrorMessage {
                    DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 10, cornerRadius: DSRadius.control) {
                        Text(refreshError)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(DSColor.subtitle)
                        DSButton(
                            title: localizedString("common.retry"),
                            icon: "arrow.clockwise",
                            variant: .secondary,
                            isDisabled: model.isSubmitting,
                            cornerRadius: DSRadius.card
                        ) {
                            Task { await model.retryRefresh() }
                        }
                    }
                }

                if let resultMessage = model.resultMessage {
                    DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 10, cornerRadius: DSRadius.control) {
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
        .scrollDismissesKeyboard(.interactively)
    }

    private func bodyCard(_ detail: ExpressPostDetail) -> some View {
        DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 16, cornerRadius: DSRadius.card, spacing: DSSpacing.sm) {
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
                .font(.body)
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
                isDisabled: model.isLikeDisabled,
                cornerRadius: DSRadius.card
            ) {
                Task { await model.like() }
            }

            if detail.post.canGuess {
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    DSFieldBlock(label: localizedString("express.detail.guessButton")) {
                        TextField(LocalizedStringKey("express.detail.guessPlaceholder"), text: $model.guessName)
                    }

                    DSButton(
                        title: localizedString("express.detail.guessButton"),
                        variant: normalizedNotificationTargetType == "guess" && notificationID != nil ? .primary : .secondary,
                        isLoading: model.isSubmitting,
                        isDisabled: model.isGuessDisabled,
                        cornerRadius: DSRadius.card
                    ) {
                        Task { await model.guess() }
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
                TextField(LocalizedStringKey("express.detail.commentPlaceholder"), text: $model.commentInput, axis: .vertical)
                    .lineLimit(2...4)
            }

            DSButton(
                title: model.isSubmitting
                    ? localizedString("express.detail.submitting")
                    : localizedString("express.detail.sendComment"),
                isLoading: model.isSubmitting,
                isDisabled: model.isSubmitting || !FormValidationSupport.hasText(model.commentInput),
                cornerRadius: DSRadius.card
            ) {
                Task { await model.submitComment() }
            }
        }
    }

    private var commentsSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(
                title: localizedString("express.detail.commentsSection"),
                detail: "\(model.comments.count)"
            )
            .padding(.top, 4)

            if model.comments.isEmpty {
                DSEmptyStateView(
                    title: localizedString("express.detail.noComments"),
                    message: localizedString("express.detail.noCommentsMessage")
                )
                .frame(maxWidth: .infinity, minHeight: 200)
            } else {
                DSHairlineList(model.comments, showsBottomDivider: true) { comment in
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
