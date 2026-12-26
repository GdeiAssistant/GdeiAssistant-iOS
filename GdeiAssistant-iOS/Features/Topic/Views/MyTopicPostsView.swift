import SwiftUI

struct MyTopicPostsView: View {
    @ObservedObject var viewModel: TopicViewModel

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
        .dsPage(title: localizedString("topic.myTopicsTitle"), scene: .topic)
        .task {
            await viewModel.loadMyPostsIfNeeded()
        }
    }

    @ViewBuilder
    private var resultsContent: some View {
        switch viewModel.myPostsDisplayState {
        case .loading:
            DSLoadingView(text: localizedString("topic.myTopicsLoading"))
                .frame(maxWidth: .infinity, minHeight: 200)
        case .error(let message):
            DSErrorStateView(message: message) {
                Task { await viewModel.loadMyPosts() }
            }
            .frame(maxWidth: .infinity, minHeight: 200)
        case .empty:
            DSEmptyStateView(
                title: localizedString("topic.myTopicsEmptyTitle"),
                message: localizedString("topic.myTopicsEmptyMessage")
            )
            .frame(maxWidth: .infinity, minHeight: 200)
        case .content:
            LazyVStack(alignment: .leading, spacing: 0) {
                DSHairlineList(viewModel.myPosts, showsBottomDivider: true) { post in
                    TopicPostRow(post: post, viewModel: viewModel)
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
