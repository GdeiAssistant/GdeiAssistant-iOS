import SwiftUI

struct MyTopicPostsView: View {
    @ObservedObject var viewModel: TopicViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: localizedString("topic.title"),
                    title: localizedString("topic.myTopicsTitle")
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
        .navigationTitle(localizedString("topic.myTopicsTitle"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.loadMyPostsIfNeeded()
        }
    }

    @ViewBuilder
    private var resultsContent: some View {
        switch viewModel.myPostsDisplayState {
        case .loading:
            DSLoadingView(text: localizedString("topic.myTopicsLoading"))
                .frame(maxWidth: .infinity, minHeight: 260)
        case .error(let message):
            DSErrorStateView(message: message) {
                Task { await viewModel.loadMyPosts() }
            }
            .frame(maxWidth: .infinity, minHeight: 280)
        case .empty:
            DSEmptyStateView(
                icon: "square.and.pencil",
                category: .community,
                title: localizedString("topic.myTopicsEmptyTitle"),
                message: localizedString("topic.myTopicsEmptyMessage")
            )
            .frame(maxWidth: .infinity, minHeight: 280)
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
