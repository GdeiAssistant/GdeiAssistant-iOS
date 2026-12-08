import SwiftUI

struct TopicDetailView: View {
    @ObservedObject var viewModel: TopicViewModel
    let postID: String
    let notificationTargetType: String?
    let notificationTargetSubID: String?
    let notificationID: String?

    @State private var detail: TopicPostDetail?
    @State private var selectedImageIndex = 0
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var actionErrorMessage: String?
    @State private var isLiking = false
    @State private var previewImageItem: DSRemotePreviewImageItem?

    @ScaledMetric(relativeTo: .title3) private var titleSize: CGFloat = 22

    init(
        viewModel: TopicViewModel,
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
                DSLoadingView(text: localizedString("topic.detailLoading"))
            } else if let errorMessage {
                DSErrorStateView(message: errorMessage) {
                    Task { await loadDetail() }
                }
            } else if let detail {
                detailContent(detail)
            }
        }
        .navigationTitle(localizedString("topic.detailTitle"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $previewImageItem) { imageItem in
            DSRemoteImagePreviewSheet(urlString: imageItem.urlString)
        }
        .task {
            await loadDetail()
        }
    }

    private func detailContent(_ detail: TopicPostDetail) -> some View {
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
                        Text("#\(detail.post.topic)")
                            .font(DSTypography.serif(titleSize, weight: .semibold))
                            .foregroundStyle(DSColor.primary)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(detail.post.publishedAt)
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(DSColor.subtitle)
                    }

                    Text(detail.content)
                        .font(.body)
                        .lineSpacing(5)
                        .foregroundStyle(DSColor.title)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    DSHairlineDivider()

                    authorRow(detail.post)

                    HStack(spacing: DSSpacing.lg) {
                        statItem(title: localizedString("topic.likes"), value: detail.post.likeCount)
                        statItem(title: localizedString("topic.images"), value: detail.imageURLs.count)
                        Spacer(minLength: 0)
                    }

                    if let actionErrorMessage {
                        DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 10, cornerRadius: DSRadius.field) {
                            Text(actionErrorMessage)
                                .font(.footnote)
                                .foregroundStyle(DSColor.danger)
                        }
                    }

                    DSButton(
                        title: isLiking
                            ? localizedString("topic.likeProcessing")
                            : (detail.post.isLiked ? localizedString("topic.liked") : localizedString("topic.like")),
                        icon: detail.post.isLiked ? "hand.thumbsup.fill" : "hand.thumbsup",
                        isLoading: isLiking,
                        isDisabled: isLiking || detail.post.isLiked,
                        cornerRadius: DSRadius.tile
                    ) {
                        Task { await like() }
                    }
                }
                .padding(.horizontal, DSSpacing.lg)
                .padding(.vertical, DSSpacing.md)
            }
        }
        .background(DSColor.background.ignoresSafeArea())
    }

    private func imageGallery(_ imageURLs: [String]) -> some View {
        ZStack(alignment: .bottomTrailing) {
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

            Text(String(format: localizedString("topic.imageCounter"), min(selectedImageIndex + 1, imageURLs.count), imageURLs.count))
                .font(.caption.monospacedDigit())
                .foregroundStyle(DSColor.title)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(DSColor.background.opacity(0.86), in: Capsule())
                .padding(DSSpacing.sm)
        }
    }

    private func authorRow(_ post: TopicPost) -> some View {
        let initial = post.authorName.trimmingCharacters(in: .whitespacesAndNewlines).first.map(String.init) ?? "#"
        return HStack(spacing: DSSpacing.sm) {
            Text(initial)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DSColor.primaryInk)
                .frame(width: 38, height: 38)
                .background(DSColor.primarySoft, in: Circle())
                .accessibilityHidden(true)

            if let authorId = post.authorId {
                NavigationLink {
                    SocialPublicProfileRoute(userID: authorId)
                } label: {
                    HStack(spacing: 4) {
                        Text(post.authorName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(DSColor.primary)
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(DSColor.primary)
                    }
                }
                .buttonStyle(.plain)
            } else {
                Text(post.authorName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DSColor.title)
            }

            Spacer(minLength: 0)
        }
    }

    private func statItem(title: String, value: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xxs) {
            Text("\(value)")
                .font(DSTypography.headlineSerif)
                .monospacedDigit()
                .foregroundStyle(DSColor.title)
            Text(title)
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)
        }
        .accessibilityElement(children: .combine)
    }

    private func loadDetail() async {
        isLoading = true
        errorMessage = nil
        actionErrorMessage = nil
        defer { isLoading = false }

        do {
            detail = try await viewModel.fetchDetail(postID: postID)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("topic.detailLoadFailed")
        }
    }

    private func like() async {
        guard !isLiking else { return }
        isLiking = true
        actionErrorMessage = nil
        defer { isLiking = false }

        do {
            try await viewModel.like(postID: postID)
            if let refreshed = try? await viewModel.fetchDetail(postID: postID) {
                detail = refreshed
            } else if let current = detail {
                detail = TopicPostDetail(
                    post: TopicPost(
                        id: current.post.id,
                        topic: current.post.topic,
                        contentPreview: current.post.contentPreview,
                        authorName: current.post.authorName,
                        authorId: current.post.authorId,
                        publishedAt: current.post.publishedAt,
                        likeCount: current.post.likeCount + (current.post.isLiked ? 0 : 1),
                        imageCount: current.post.imageCount,
                        firstImageURL: current.post.firstImageURL,
                        isLiked: true
                    ),
                    content: current.content,
                    imageURLs: current.imageURLs
                )
            }
        } catch {
            actionErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("topic.likeFailed")
        }
    }

    private var notificationContextText: String? {
        guard notificationID != nil else { return nil }
        return isLikeNotification ? localizedString("topic.notificationLike") : localizedString("topic.notificationGeneric")
    }

    private var isLikeNotification: Bool {
        RemoteMapperSupport.sanitizedText(notificationTargetType) == "like" && notificationID != nil
    }
}
