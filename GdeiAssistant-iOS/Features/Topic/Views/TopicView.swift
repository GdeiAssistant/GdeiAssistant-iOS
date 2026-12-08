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
                    DSPageHeader(
                        eyebrow: localizedString("topic.eyebrow"),
                        title: localizedString("topic.title")
                    )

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
            .background(DSColor.background.ignoresSafeArea())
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
        .navigationTitle(localizedString("topic.title"))
        .navigationBarTitleDisplayMode(.inline)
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
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline)
                .foregroundStyle(DSColor.subtitle)
                .accessibilityHidden(true)

            TextField(localizedString("topic.searchPlaceholder"), text: $viewModel.searchQuery)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit {
                    Task { await viewModel.search() }
                }

            if !viewModel.searchQuery.isEmpty {
                Button {
                    Task { await viewModel.clearSearch() }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(localizedString("home.allFunctions.clearSearch"))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(
            DSColor.surface,
            in: RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                .strokeBorder(DSColor.border, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var resultsContent: some View {
        switch viewModel.displayState {
        case .loading:
            DSLoadingView(text: localizedString("topic.loading"))
                .frame(maxWidth: .infinity, minHeight: 260)
        case .error(let message):
            DSErrorStateView(message: message) {
                Task { await viewModel.refresh() }
            }
            .frame(maxWidth: .infinity, minHeight: 280)
        case .empty(let isFiltered):
            if isFiltered {
                DSEmptyStateView(
                    icon: "number",
                    category: .noResults,
                    title: localizedString("topic.emptyFilteredTitle"),
                    message: localizedString("topic.emptyFilteredMessage"),
                    actionTitle: localizedString("home.allFunctions.clearSearch"),
                    action: { Task { await viewModel.clearSearch() } }
                )
                .frame(maxWidth: .infinity, minHeight: 280)
            } else {
                DSEmptyStateView(
                    icon: "number",
                    category: .community,
                    title: localizedString("topic.emptyTitle"),
                    message: localizedString("topic.emptyMessage")
                )
                .frame(maxWidth: .infinity, minHeight: 280)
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
                    authorBadge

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

    private var authorBadge: some View {
        let initial = post.authorName.trimmingCharacters(in: .whitespacesAndNewlines).first.map(String.init) ?? "#"
        return Text(initial)
            .font(.caption.weight(.semibold))
            .foregroundStyle(DSColor.primaryInk)
            .frame(width: 30, height: 30)
            .background(DSColor.primarySoft, in: Circle())
            .accessibilityHidden(true)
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
