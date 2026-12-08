import SwiftUI

struct MyExpressPostsView: View {
    @ObservedObject var viewModel: ExpressViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: localizedString("express.title"),
                    title: localizedString("express.mine")
                )

                if let errorMessage = viewModel.myPostsErrorMessage, viewModel.myPostsDisplayState == .content {
                    DSInlineRetryBanner(message: errorMessage) {
                        Task { await viewModel.retryMyPostsAfterError() }
                    }
                }

                resultsContent
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .refreshable {
            await viewModel.loadMyPosts()
        }
        .navigationTitle(LocalizedStringKey("express.mine"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.loadMyPostsIfNeeded()
        }
    }

    @ViewBuilder
    private var resultsContent: some View {
        switch viewModel.myPostsDisplayState {
        case .loading:
            DSLoadingView(text: localizedString("express.myPosts.loading"))
                .frame(maxWidth: .infinity, minHeight: 260)
        case .error(let message):
            DSErrorStateView(message: message) {
                Task { await viewModel.loadMyPosts() }
            }
            .frame(maxWidth: .infinity, minHeight: 280)
        case .empty:
            DSEmptyStateView(
                icon: "heart.slash",
                category: .community,
                title: localizedString("express.myPosts.emptyTitle"),
                message: localizedString("express.myPosts.emptyMessage")
            )
            .frame(maxWidth: .infinity, minHeight: 280)
        case .content:
            LazyVStack(alignment: .leading, spacing: DSSpacing.sm) {
                ForEach(viewModel.myPosts) { post in
                    NavigationLink {
                        ExpressDetailView(viewModel: viewModel, postID: post.id) { detail in
                            viewModel.replacePost(detail.post)
                        }
                    } label: {
                        ExpressPostCard(post: post)
                    }
                    .buttonStyle(DSPressableButtonStyle())
                    .onAppear {
                        if post.id == viewModel.myPosts.last?.id {
                            Task { await viewModel.loadMoreMyPosts() }
                        }
                    }
                }

                DSPaginationFooter(
                    isLoadingMore: viewModel.isLoadingMoreMyPosts,
                    hasMore: viewModel.hasMoreMyPosts
                ) {
                    Task { await viewModel.loadMoreMyPosts() }
                }
            }
        }
    }
}
