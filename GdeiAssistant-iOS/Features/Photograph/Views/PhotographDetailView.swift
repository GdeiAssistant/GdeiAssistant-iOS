import SwiftUI

struct PhotographDetailView: View {
    @ObservedObject var viewModel: PhotographViewModel
    let postID: String
    let notificationTargetType: String?
    let notificationTargetSubID: String?
    let notificationID: String?
    var onPostChanged: ((PhotographPostDetail) -> Void)? = nil

    @State private var detail: PhotographPostDetail?
    @State private var comments: [PhotographCommentItem] = []
    @State private var commentInput = ""
    @State private var selectedImageIndex = 0
    @State private var isLoading = true
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var resultMessage: String?
    @State private var previewImageItem: DSRemotePreviewImageItem?

    @ScaledMetric(relativeTo: .title3) private var titleSize: CGFloat = 22

    init(
        viewModel: PhotographViewModel,
        postID: String,
        notificationTargetType: String? = nil,
        notificationTargetSubID: String? = nil,
        notificationID: String? = nil,
        onPostChanged: ((PhotographPostDetail) -> Void)? = nil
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
                DSLoadingView(text: localizedString("photograph.detailLoading"))
            } else if let errorMessage {
                DSErrorStateView(message: errorMessage) {
                    Task { await loadData() }
                }
            } else if let detail {
                detailContent(detail)
            }
        }
        .navigationTitle(localizedString("photograph.detailTitle"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $previewImageItem) { imageItem in
            DSRemoteImagePreviewSheet(urlString: imageItem.urlString)
        }
        .task {
            await loadData()
        }
    }

    private func detailContent(_ detail: PhotographPostDetail) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !detail.imageURLs.isEmpty {
                    imageGallery(detail.imageURLs)
                }

                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    if let notificationContextText {
                        DSTag(text: notificationContextText)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text(detail.post.title)
                            .font(DSTypography.serif(titleSize, weight: .semibold))
                            .foregroundStyle(DSColor.title)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("\(detail.post.category.title) · \(detail.post.createdAt)")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(DSColor.subtitle)
                    }

                    Text(detail.content)
                        .font(.body)
                        .foregroundStyle(DSColor.title)
                        .lineSpacing(5)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    DSHairlineDivider()

                    authorRow(detail.post)

                    HStack(spacing: DSSpacing.lg) {
                        statItem(localizedString("photograph.photoSection"), value: detail.imageURLs.count)
                        statItem(localizedString("photograph.comment"), value: max(detail.post.commentCount, comments.count))
                        statItem(localizedString("photograph.like"), value: detail.post.likeCount)
                    }

                    DSButton(
                        title: detail.post.isLiked
                            ? localizedString("photograph.liked")
                            : localizedString("photograph.likeItem"),
                        icon: detail.post.isLiked ? "heart.fill" : "heart",
                        variant: detail.post.isLiked ? .secondary : .primary,
                        isDisabled: detail.post.isLiked || isSubmitting,
                        cornerRadius: DSRadius.tile
                    ) {
                        Task { await like() }
                    }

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
        }
        .background(DSColor.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
    }

    private func imageGallery(_ imageURLs: [String]) -> some View {
        TabView(selection: $selectedImageIndex) {
            ForEach(Array(imageURLs.enumerated()), id: \.offset) { index, url in
                Button {
                    previewImageItem = DSRemotePreviewImageItem(urlString: url)
                } label: {
                    DSRemoteImageView(urlString: url, cornerRadius: 0)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .buttonStyle(.plain)
                .tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: imageURLs.count > 1 ? .automatic : .never))
        .frame(height: 280)
        .background(DSColor.surface)
    }

    private func authorRow(_ post: PhotographPost) -> some View {
        let initial = post.authorName.trimmingCharacters(in: .whitespacesAndNewlines).first.map(String.init) ?? "#"
        return HStack(spacing: DSSpacing.sm) {
            Text(initial)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DSColor.primaryInk)
                .frame(width: 38, height: 38)
                .background(DSColor.primarySoft, in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                if let authorId = post.authorId {
                    NavigationLink {
                        SocialPublicProfileRoute(userID: authorId)
                    } label: {
                        HStack(spacing: 4) {
                            Text("\(localizedString("photograph.publisher"))\(post.authorName)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(DSColor.primary)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(DSColor.primary)
                        }
                    }
                    .buttonStyle(.plain)
                } else {
                    Text("\(localizedString("photograph.publisher"))\(post.authorName)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DSColor.title)
                }

                Text("\(localizedString("photograph.categoryLabel"))\(post.category.title) · \(localizedString("photograph.publishedAt"))\(post.createdAt)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(DSColor.subtitle)
            }

            Spacer(minLength: 0)
        }
    }

    private var commentComposer: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            DSSectionTitle(title: localizedString("photograph.comment"))
                .padding(.top, 4)

            DSFieldBlock(label: localizedString("photograph.comment")) {
                TextField(localizedString("photograph.commentPlaceholder"), text: $commentInput, axis: .vertical)
                    .lineLimit(2...4)
            }

            DSButton(
                title: isSubmitting
                    ? localizedString("photograph.submitting")
                    : localizedString("photograph.sendComment"),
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
                title: localizedString("photograph.comment"),
                detail: "\(comments.count)"
            )
            .padding(.top, 4)

            if comments.isEmpty {
                DSEmptyStateView(
                    icon: "bubble.left",
                    category: .community,
                    title: localizedString("photograph.noComments"),
                    message: localizedString("photograph.beFirstComment")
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
                                Text(comment.createdAt)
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

    private func statItem(_ title: String, value: Int) -> some View {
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

    private func loadData() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let loadedDetail = try await viewModel.fetchDetail(postID: postID)
            detail = loadedDetail
            comments = loadedDetail.comments

            if comments.isEmpty {
                comments = try await viewModel.fetchComments(postID: postID)
            }
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("photograph.detailLoadFailed")
        }
    }

    private func like() async {
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            try await viewModel.like(postID: postID)
            try await refreshDetailAndNotifyParent()
        } catch {
            resultMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("photograph.likeFailed")
        }
    }

    private func submitComment() async {
        guard FormValidationSupport.hasText(commentInput) else { return }
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            try await viewModel.submitComment(postID: postID, content: FormValidationSupport.trimmed(commentInput))
            commentInput = ""
            try await refreshDetailAndNotifyParent()
            resultMessage = localizedString("photograph.commentSent")
        } catch {
            resultMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("photograph.commentFailed")
        }
    }

    private func refreshDetailAndNotifyParent() async throws {
        let latestDetail = try await viewModel.fetchDetail(postID: postID)
        detail = latestDetail
        comments = latestDetail.comments.isEmpty ? (try await viewModel.fetchComments(postID: postID)) : latestDetail.comments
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
            return localizedString("photograph.fromInteractionComment")
        case "like":
            return localizedString("photograph.fromInteractionLike")
        default:
            return localizedString("photograph.fromInteraction")
        }
    }
}
