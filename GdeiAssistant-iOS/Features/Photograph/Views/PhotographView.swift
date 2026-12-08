import SwiftUI

struct PhotographView: View {
    @StateObject private var viewModel: PhotographViewModel
    @EnvironmentObject private var container: AppContainer
    @State private var isPublishPresented = false

    init(viewModel: PhotographViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    DSPageHeader(
                        eyebrow: localizedString("photograph.eyebrow"),
                        title: localizedString("photograph.title")
                    )

                    DSUnderlineTabs(
                        tabs: PhotographCategory.allCases,
                        selected: categoryBinding,
                        title: { $0.title }
                    )

                    if let errorMessage = viewModel.errorMessage, viewModel.displayState == .content {
                        DSInlineRetryBanner(message: errorMessage) {
                            Task { await viewModel.retryAfterError() }
                        }
                    }

                    resultsContent
                }
                .padding(.horizontal, DSSpacing.lg)
                .padding(.top, DSSpacing.sm)
                .padding(.bottom, 88)
            }
            .background(DSColor.background.ignoresSafeArea())
            .refreshable {
                await viewModel.refresh()
            }

            DSPublishFloatingButton(
                systemImage: "camera",
                accessibilityLabel: localizedString("photograph.publish"),
                accessibilityIdentifier: "photograph.publishEntry"
            ) {
                isPublishPresented = true
            }
        }
        .navigationTitle(localizedString("photograph.title"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $isPublishPresented) {
            PublishPhotographView(
                viewModel: container.makePublishPhotographViewModel(),
                listViewModel: viewModel
            )
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(localizedString("photograph.mine")) {
                    MyPhotographPostsView(viewModel: viewModel)
                }
                .foregroundStyle(DSColor.primary)
            }
        }
        .task {
            await viewModel.loadIfNeeded()
        }
    }

    private var categoryBinding: Binding<PhotographCategory> {
        Binding(
            get: { viewModel.selectedCategory },
            set: { newCategory in
                Task { await viewModel.selectCategory(newCategory) }
            }
        )
    }

    @ViewBuilder
    private var resultsContent: some View {
        switch viewModel.displayState {
        case .loading:
            DSLoadingView(text: localizedString("photograph.loading"))
                .frame(maxWidth: .infinity, minHeight: 260)
        case .error(let message):
            DSErrorStateView(message: message) {
                Task { await viewModel.refresh() }
            }
            .frame(maxWidth: .infinity, minHeight: 280)
        case .empty:
            DSEmptyStateView(
                icon: "camera",
                category: .community,
                title: localizedString("photograph.noWorks"),
                message: localizedString("photograph.emptyCategoryMessage")
            )
            .frame(maxWidth: .infinity, minHeight: 280)
        case .content:
            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(viewModel.posts) { post in
                    PhotographPostCard(post: post, viewModel: viewModel)
                        .onAppear {
                            if post.id == viewModel.posts.last?.id {
                                Task { await viewModel.loadMore() }
                            }
                        }
                }

                DSPaginationFooter(
                    isLoadingMore: viewModel.isLoadingMore,
                    hasMore: viewModel.hasMore
                ) {
                    Task { await viewModel.loadMore() }
                }
            }
        }
    }
}

struct PhotographPostCard: View {
    let post: PhotographPost
    @ObservedObject var viewModel: PhotographViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            NavigationLink {
                PhotographDetailView(viewModel: viewModel, postID: post.id) { detail in
                    viewModel.replacePost(detail.post)
                }
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    ZStack(alignment: .bottomTrailing) {
                        DSRemoteImageView(
                            urlString: post.firstImageURL,
                            cornerRadius: DSRadius.control,
                            accessibilityLabel: post.title
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 220)

                        if post.photoCount > 1 {
                            Label("\(post.photoCount)", systemImage: "photo.on.rectangle")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(DSColor.title)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(DSColor.background.opacity(0.86), in: Capsule())
                                .padding(DSSpacing.xs)
                        }
                    }

                    HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                        Text(post.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(DSColor.title)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        Text(post.createdAt)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(DSColor.tertiaryText)
                            .lineLimit(1)
                    }

                    if !post.contentPreview.isEmpty {
                        Text(post.contentPreview)
                            .font(.caption)
                            .foregroundStyle(DSColor.subtitle)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(DSPressableButtonStyle())

            HStack(spacing: DSSpacing.sm) {
                if let authorId = post.authorId {
                    NavigationLink {
                        SocialPublicProfileRoute(userID: authorId)
                    } label: {
                        Text(post.authorName)
                            .font(.caption)
                            .foregroundStyle(DSColor.primary)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(post.authorName)
                        .font(.caption)
                        .foregroundStyle(DSColor.subtitle)
                        .lineLimit(1)
                }

                Text(post.category.title)
                    .font(.caption2)
                    .foregroundStyle(DSColor.tertiaryText)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Label("\(post.likeCount)", systemImage: post.isLiked ? "heart.fill" : "heart")
                    .foregroundStyle(post.isLiked ? DSColor.kapok : DSColor.subtitle)

                Label("\(post.commentCount)", systemImage: "bubble.left")
                    .foregroundStyle(DSColor.subtitle)
            }
            .font(.caption.monospacedDigit())
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        PhotographView(viewModel: PhotographViewModel(repository: MockPhotographRepository()))
            .environmentObject(AppContainer.preview)
    }
}
#endif
