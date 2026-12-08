import SwiftUI

struct ExpressView: View {
    @StateObject private var viewModel: ExpressViewModel
    @EnvironmentObject private var container: AppContainer
    @State private var isPublishPresented = false

    init(viewModel: ExpressViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    DSPageHeader(
                        eyebrow: localizedString("express.eyebrow"),
                        title: localizedString("express.title")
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
                systemImage: "pencil",
                accessibilityLabel: localizedString("express.publish"),
                accessibilityIdentifier: "express.publishEntry"
            ) {
                isPublishPresented = true
            }
        }
        .navigationTitle(LocalizedStringKey("express.title"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $isPublishPresented) {
            PublishExpressView(
                viewModel: container.makePublishExpressViewModel(),
                listViewModel: viewModel
            )
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(LocalizedStringKey("express.mine")) {
                    MyExpressPostsView(viewModel: viewModel)
                }
                .foregroundStyle(DSColor.primary)
            }
        }
        .task {
            await viewModel.loadIfNeeded()
        }
    }

    @ViewBuilder
    private var resultsContent: some View {
        switch viewModel.displayState {
        case .loading:
            DSLoadingView(text: localizedString("express.loading"))
                .frame(maxWidth: .infinity, minHeight: 260)
        case .error(let message):
            DSErrorStateView(message: message) {
                Task { await viewModel.refresh() }
            }
            .frame(maxWidth: .infinity, minHeight: 280)
        case .empty:
            DSEmptyStateView(
                icon: "heart.text.square",
                category: .community,
                title: localizedString("express.emptyTitle"),
                message: localizedString("express.emptyMessage")
            )
            .frame(maxWidth: .infinity, minHeight: 280)
        case .content:
            LazyVStack(alignment: .leading, spacing: DSSpacing.sm) {
                ForEach(viewModel.posts) { post in
                    NavigationLink {
                        ExpressDetailView(viewModel: viewModel, postID: post.id)
                    } label: {
                        ExpressPostCard(post: post)
                    }
                    .buttonStyle(DSPressableButtonStyle())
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

struct ExpressPostCard: View {
    let post: ExpressPost

    var body: some View {
        DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 14, cornerRadius: DSRadius.tile, spacing: 10) {
            HStack(spacing: 6) {
                Text(post.nickname)
                    .font(DSTypography.headlineSerif)
                    .foregroundStyle(DSColor.title)
                    .lineLimit(1)

                Image(systemName: "heart.fill")
                    .font(.caption)
                    .foregroundStyle(DSColor.kapok)
                    .accessibilityHidden(true)

                Text(post.targetName)
                    .font(DSTypography.headlineSerif)
                    .foregroundStyle(DSColor.title)
                    .lineLimit(1)

                Spacer(minLength: DSSpacing.xs)

                Text(post.canGuess ? localizedString("express.canGuess") : localizedString("express.cannotGuess"))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(post.canGuess ? DSColor.primaryInk : DSColor.subtitle)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        post.canGuess ? DSColor.primarySoft : DSColor.background,
                        in: Capsule()
                    )
            }

            Text(post.contentPreview)
                .font(DSTypography.pullQuoteSerif)
                .foregroundStyle(DSColor.title)
                .lineSpacing(4)
                .lineLimit(4)
                .multilineTextAlignment(.leading)

            HStack(spacing: DSSpacing.md) {
                Text(post.publishTime)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(DSColor.subtitle)

                Spacer(minLength: 0)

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
        ExpressView(viewModel: ExpressViewModel(repository: MockExpressRepository()))
            .environmentObject(AppContainer.preview)
    }
}
#endif
