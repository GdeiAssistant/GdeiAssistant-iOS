import SwiftUI

struct MyExpressPostsView: View {
    @ObservedObject var viewModel: ExpressViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader()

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
        .refreshable {
            await viewModel.loadMyPosts()
        }
        .dsPage(title: localizedString("express.mine"), scene: .express)
        .task {
            await viewModel.loadMyPostsIfNeeded()
        }
    }

    @ViewBuilder
    private var resultsContent: some View {
        switch viewModel.myPostsDisplayState {
        case .loading:
            DSLoadingView(text: localizedString("express.myPosts.loading"))
                .frame(maxWidth: .infinity, minHeight: 200)
        case .error(let message):
            DSErrorStateView(message: message) {
                Task { await viewModel.loadMyPosts() }
            }
            .frame(maxWidth: .infinity, minHeight: 200)
        case .empty:
            DSEmptyStateView(
                title: localizedString("express.myPosts.emptyTitle"),
                message: localizedString("express.myPosts.emptyMessage")
            )
            .frame(maxWidth: .infinity, minHeight: 200)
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
