import SwiftUI
import AVFoundation

struct SecretDetailView: View {
    @ObservedObject var viewModel: SecretViewModel
    let postID: String
    let notificationTargetType: String?
    let notificationTargetSubID: String?
    let notificationID: String?

    @State private var detail: SecretPostDetail?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var actionErrorMessage: String?
    @State private var commentText = ""
    @State private var isSubmittingComment = false
    @State private var isSubmittingLike = false
    @State private var isRetryingComments = false

    init(
        viewModel: SecretViewModel,
        postID: String,
        notificationTargetType: String? = nil,
        notificationTargetSubID: String? = nil,
        notificationID: String? = nil
    ) {
        _viewModel = ObservedObject(wrappedValue: viewModel)
        self.postID = postID
        self.notificationTargetType = notificationTargetType
        self.notificationTargetSubID = notificationTargetSubID
        self.notificationID = notificationID
    }

    var body: some View {
        Group {
            if isLoading {
                DSLoadingView(text: localizedString("secret.detailLoading"))
            } else if let errorMessage {
                DSErrorStateView(message: errorMessage) {
                    Task { await loadDetail() }
                }
            } else if let detail {
                detailContent(detail)
            }
        }
        .navigationTitle(localizedString("secret.anonymousDetail"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadDetail()
        }
    }

    private func detailContent(_ detail: SecretPostDetail) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                if let notificationContextText {
                    DSTag(text: notificationContextText)
                }

                themedDetailCard(detail)

                if let actionErrorMessage {
                    DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 10, cornerRadius: DSRadius.field) {
                        Text(actionErrorMessage)
                            .font(.footnote)
                            .foregroundStyle(DSColor.danger)
                    }
                }

                commentSection(detail)
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.md)
        }
        .background(DSColor.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder
    private func themedDetailCard(_ detail: SecretPostDetail) -> some View {
        let theme = DSSecretPalette.palette(for: detail.post.themeID)
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            HStack {
                Text(detail.post.isVoice ? localizedString("secret.voiceTitle") : localizedString("secret.textTitle"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.textColor.opacity(0.85))
                Spacer()
                Text(detail.post.stateText)
                    .font(.caption)
                    .foregroundStyle(theme.textColor.opacity(0.85))
            }

            if detail.post.isVoice, let voiceURL = detail.post.voiceURL {
                SecretVoicePlayer(urlString: voiceURL, foregroundColor: theme.textColor)
            }

            Text(detail.content)
                .font(DSTypography.pullQuoteSerif)
                .foregroundStyle(theme.textColor)
                .lineSpacing(6)
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 4) {
                Text("\(localizedString("secret.publisher"))\(detail.post.username)")
                Text("\(localizedString("secret.contentType"))\(detail.post.isVoice ? localizedString("secret.voiceTitle") : localizedString("secret.textTitle"))")
                if let timerText = detail.post.timerText {
                    Text(timerText)
                        .monospacedDigit()
                }
            }
            .font(.caption)
            .foregroundStyle(theme.textColor.opacity(0.8))

            DSHairlineDivider(color: theme.borderColor)

            HStack(spacing: DSSpacing.md) {
                Button {
                    Task { await toggleLike(detail.post) }
                } label: {
                    Label(
                        "\(detail.post.likeCount)",
                        systemImage: detail.post.isLiked ? "heart.fill" : "heart"
                    )
                    .monospacedDigit()
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.textColor)
                .disabled(isSubmittingLike)

                Label("\(detail.post.commentCount)", systemImage: "bubble.left")
                    .monospacedDigit()
                    .foregroundStyle(theme.textColor)

                Spacer(minLength: 0)

                Text(detail.post.createdAt)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(theme.textColor.opacity(0.8))
            }
            .font(.subheadline)
            .padding(.horizontal, isLikeHighlighted ? DSSpacing.sm : 0)
            .padding(.vertical, isLikeHighlighted ? DSSpacing.xs : 0)
            .background(isLikeHighlighted ? theme.textColor.opacity(0.14) : Color.clear, in: DSRadius.controlShape)
        }
        .padding(DSSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            theme.background,
            in: RoundedRectangle(cornerRadius: DSRadius.surfaceCard, style: .continuous)
        )
    }

    private func commentSection(_ detail: SecretPostDetail) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            DSSectionTitle(
                title: localizedString("secret.comment"),
                detail: "\(detail.comments.count)"
            )
            .padding(.top, 4)

            HStack(alignment: .bottom, spacing: DSSpacing.xs) {
                TextField(localizedString("secret.commentPlaceholder"), text: $commentText, axis: .vertical)
                    .lineLimit(1...4)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(
                        DSColor.surface,
                        in: RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                            .strokeBorder(DSColor.border, lineWidth: 1)
                    )

                DSButton(
                    title: localizedString("secret.send"),
                    variant: .primary,
                    isLoading: isSubmittingComment,
                    isDisabled: commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                    cornerRadius: DSRadius.field
                ) {
                    Task { await submitComment() }
                }
                .frame(width: 88)
            }

            if detail.commentsLoadFailed {
                DSInlineRetryBanner(message: localizedString("secret.commentsLoadFailed")) {
                    Task { await retryComments(detail) }
                }
            } else if detail.comments.isEmpty {
                Text(localizedString("secret.emptyComments"))
                    .font(.subheadline)
                    .foregroundStyle(DSColor.subtitle)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            } else {
                DSHairlineList(detail.comments, showsBottomDivider: true) { comment in
                    DSHairlineRow(verticalPadding: 11) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(comment.authorName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(DSColor.title)
                                Spacer()
                                Text(comment.createdAt)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(DSColor.subtitle)
                            }
                            Text(comment.content)
                                .font(.body)
                                .foregroundStyle(DSColor.title)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func loadDetail() async {
        isLoading = true
        errorMessage = nil
        actionErrorMessage = nil

        defer { isLoading = false }

        do {
            detail = try await viewModel.fetchDetail(postID: postID)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("secret.detailLoadFailed")
        }
    }

    private func retryComments(_ current: SecretPostDetail) async {
        guard !isRetryingComments else { return }
        isRetryingComments = true
        defer { isRetryingComments = false }
        detail = await viewModel.retryComments(for: current)
    }

    private func submitComment() async {
        let trimmedContent = commentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedContent.isEmpty else {
            actionErrorMessage = localizedString("secret.commentEmpty")
            return
        }
        guard trimmedContent.count <= 50 else {
            actionErrorMessage = localizedString("secret.commentTooLong")
            return
        }

        isSubmittingComment = true
        actionErrorMessage = nil
        defer { isSubmittingComment = false }

        do {
            detail = try await viewModel.submitComment(postID: postID, content: trimmedContent)
            commentText = ""
        } catch {
            actionErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("secret.commentFailed")
        }
    }

    private func toggleLike(_ post: SecretPost) async {
        isSubmittingLike = true
        actionErrorMessage = nil
        defer { isSubmittingLike = false }

        do {
            detail = try await viewModel.setLike(postID: postID, liked: !post.isLiked)
        } catch {
            actionErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("secret.likeFailed")
        }
    }

    private var normalizedNotificationTargetType: String? {
        RemoteMapperSupport.sanitizedText(notificationTargetType)
    }

    private var notificationContextText: String? {
        guard notificationID != nil else { return nil }
        switch normalizedNotificationTargetType {
        case "comment":
            return localizedString("secret.fromInteractionComment")
        case "like":
            return localizedString("secret.fromInteractionLike")
        default:
            return localizedString("secret.fromInteraction")
        }
    }

    private var isLikeHighlighted: Bool {
        normalizedNotificationTargetType == "like" && notificationID != nil
    }
}

private struct SecretVoicePlayer: View {
    let urlString: String
    let foregroundColor: Color

    @State private var player: AVPlayer?
    @State private var isPlaying = false

    var body: some View {
        Button {
            toggle()
        } label: {
            HStack(spacing: DSSpacing.sm) {
                Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.title3)
                Text(isPlaying ? localizedString("secret.pauseVoice") : localizedString("secret.playVoice"))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Image(systemName: "waveform")
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, DSSpacing.sm)
            .padding(.vertical, DSSpacing.sm)
            .background(foregroundColor.opacity(0.12))
            .clipShape(DSRadius.controlShape)
        }
        .buttonStyle(.plain)
        .onDisappear {
            player?.pause()
            player = nil
            isPlaying = false
        }
    }

    private func toggle() {
        guard let url = URL(string: urlString) else { return }
        if player == nil {
            player = AVPlayer(url: url)
        }
        guard let player else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            player.play()
            isPlaying = true
        }
    }
}
