import SwiftUI

struct MyPhotographPostsView: View {
    @ObservedObject var viewModel: PhotographViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader()

                DSUnderlineTabs(
                    tabs: MyPhotographFilter.allCases,
                    selected: $viewModel.selectedMyPostsFilter,
                    title: { $0.title }
                )

                if let errorMessage = viewModel.myPostsErrorMessage, !viewModel.myPosts.isEmpty {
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
            await viewModel.loadMoreMyPostsUntilVisible()
        }
        .dsPage(title: localizedString("photograph.myTitle"), scene: .photograph)
        .task(id: viewModel.selectedMyPostsFilter) {
            await viewModel.loadMyPostsIfNeeded()
            await viewModel.loadMoreMyPostsUntilVisible()
        }
    }

    @ViewBuilder
    private var resultsContent: some View {
        switch viewModel.myPostsDisplayState {
        case .loading:
            DSLoadingView(text: localizedString("photograph.myLoading"))
                .frame(maxWidth: .infinity, minHeight: 200)
        case .error(let message):
            DSErrorStateView(message: message) {
                Task { await viewModel.loadMyPosts() }
            }
            .frame(maxWidth: .infinity, minHeight: 200)
        case .empty:
            DSEmptyStateView(
                title: localizedString("photograph.myEmpty"),
                message: viewModel.selectedMyPostsFilter == .all
                    ? localizedString("photograph.myEmptyMsg")
                    : localizedString("photograph.myEmptyFilteredMessage")
            )
            .frame(maxWidth: .infinity, minHeight: 200)
        case .content:
            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(viewModel.visibleMyPosts) { post in
                    PhotographPostCard(post: post, viewModel: viewModel)
                        .onAppear {
                            if post.id == viewModel.visibleMyPosts.last?.id {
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
