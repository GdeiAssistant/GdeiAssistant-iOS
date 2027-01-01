import SwiftUI

struct TopicView: View {
    @StateObject private var viewModel: TopicViewModel
    @EnvironmentObject private var container: AppContainer
    @State private var isPublishPresented = false

    init(viewModel: TopicViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    DSPageHeader()

                    searchBar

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
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                await viewModel.refresh()
            }

            DSPublishFloatingButton(
                systemImage: "plus",
                accessibilityLabel: localizedString("topic.publish"),
                accessibilityIdentifier: "topic.publishEntry"
            ) {
                isPublishPresented = true
            }
        }
        .dsPage(title: localizedString("topic.title"), scene: .topic) {
            await viewModel.refresh()
        }
        .navigationDestination(isPresented: $isPublishPresented) {
            PublishTopicView(
                viewModel: container.makePublishTopicViewModel(),
                listViewModel: viewModel
            )
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(localizedString("topic.mine")) {
                    MyTopicPostsView(viewModel: viewModel)
                }
                .foregroundStyle(DSColor.primary)
            }
        }
        .task {
            await viewModel.loadIfNeeded()
        }
    }

    private var searchBar: some View {
        DSSearchField(
            placeholder: localizedString("topic.searchPlaceholder"),
            text: $viewModel.searchQuery,
            onSubmit: { Task { await viewModel.search() } },
            onClear: { Task { await viewModel.clearSearch() } }
        )
    }

    @ViewBuilder
    private var resultsContent: some View {
        switch viewModel.displayState {
        case .loading:
            DSLoadingView(text: localizedString("topic.loading"))
                .frame(maxWidth: .infinity, minHeight: 200)
        case .error(let message):
            DSErrorStateView(message: message) {
                Task { await viewModel.refresh() }
            }
            .frame(maxWidth: .infinity, minHeight: 200)
        case .empty(let isFiltered):
            if isFiltered {
                DSEmptyStateView(
                    title: localizedString("topic.emptyFilteredTitle"),
                    message: localizedString("topic.emptyFilteredMessage"),
                    actionTitle: localizedString("home.allFunctions.clearSearch"),
                    action: { Task { await viewModel.clearSearch() } }
                )
                .frame(maxWidth: .infinity, minHeight: 200)
            } else {
                DSEmptyStateView(
                    title: localizedString("topic.emptyTitle"),
                    message: localizedString("topic.emptyMessage")
                )
                .frame(maxWidth: .infinity, minHeight: 200)
            }
        case .content:
            LazyVStack(alignment: .leading, spacing: 0) {
                DSHairlineList(viewModel.posts, showsBottomDivider: true) { post in
                    TopicPostRow(post: post, viewModel: viewModel)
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

struct TopicPostRow: View {
    let post: TopicPost
    @ObservedObject var viewModel: TopicViewModel

    var body: some View {
        DSHairlineRow(verticalPadding: 12) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                HStack(spacing: DSSpacing.xs) {
                    SocialAvatarView(authorID: post.authorId, size: 30)
                        .accessibilityHidden(true)

                    if let authorId = post.authorId {
                        NavigationLink {
                            SocialPublicProfileRoute(userID: authorId)
                        } label: {
                            Text(post.authorName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(DSColor.primary)
                                .lineLimit(1)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text(post.authorName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(DSColor.title)
                            .lineLimit(1)
                    }

                    Spacer(minLength: DSSpacing.xs)

                    Text(post.publishedAt)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(DSColor.subtitle)
                        .lineLimit(1)
                }

                NavigationLink {
                    TopicDetailView(viewModel: viewModel, postID: post.id)
                } label: {
                    HStack(alignment: .top, spacing: DSSpacing.sm) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("#\(post.topic)")
                                .font(DSTypography.headlineSerif)
                                .foregroundStyle(DSColor.primary)
                                .lineLimit(1)

                            Text(post.contentPreview)
                                .font(.subheadline)
                                .foregroundStyle(DSColor.title)
                                .lineSpacing(3)
                                .lineLimit(3)
                                .multilineTextAlignment(.leading)

                            HStack(spacing: DSSpacing.md) {
                                Label("\(post.likeCount)", systemImage: post.isLiked ? "hand.thumbsup.fill" : "hand.thumbsup")
                                    .foregroundStyle(post.isLiked ? DSColor.primary : DSColor.subtitle)

                                if post.imageCount > 0 {
                                    Label("\(post.imageCount)", systemImage: "photo.on.rectangle")
                                        .foregroundStyle(DSColor.subtitle)
                                }
                            }
                            .font(.caption.monospacedDigit())
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        if let imageURL = post.firstImageURL {
                            DSRemoteImageView(
                                urlString: imageURL,
                                cornerRadius: DSRadius.control,
                                accessibilityLabel: post.topic
                            )
                            .frame(width: 72, height: 72)
                        }
                    }
                    .padding(.leading, 38)
                    .contentShape(Rectangle())
                }
                .buttonStyle(DSPressableButtonStyle())
            }
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        TopicView(viewModel: TopicViewModel(repository: MockTopicRepository()))
            .environmentObject(AppContainer.preview)
    }
}
#endif
