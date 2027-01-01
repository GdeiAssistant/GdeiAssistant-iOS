import SwiftUI

struct SystemNoticeListView: View {
    @StateObject private var viewModel: SystemNoticeListViewModel

    init(viewModel: SystemNoticeListViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        DSScrollPage {
            if (viewModel.isLoading || viewModel.isLoadingMore) && viewModel.items.isEmpty {
                DSLoadingView(text: localizedString("messages.systemNoticeLoading"))
            } else if let errorMessage = viewModel.errorMessage, viewModel.items.isEmpty {
                DSErrorStateView(message: errorMessage) {
                    Task { await viewModel.refresh() }
                }
            } else if viewModel.items.isEmpty {
                DSEmptyStateView(
                    title: localizedString("messages.noSystemNoticeEmpty"),
                    message: localizedString("messages.noSystemNoticeMessage"),
                    actionTitle: viewModel.canLoadMore ? localizedString("common.retry") : nil,
                    action: viewModel.canLoadMore ? { Task { await viewModel.loadNextPage() } } : nil
                )
            } else {
                if let bannerMessage = viewModel.errorMessage ?? viewModel.loadMoreErrorMessage {
                    DSInlineRetryBanner(message: bannerMessage) {
                        Task {
                            if viewModel.loadMoreErrorMessage != nil {
                                await viewModel.loadNextPage()
                            } else {
                                await viewModel.refresh()
                            }
                        }
                    }
                }

                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(viewModel.items) { item in
                        SystemNoticeLink(item: item)
                            .task {
                                await viewModel.loadMoreIfNeeded(currentItem: item)
                            }
                        DSHairlineDivider()
                    }

                    DSPaginationFooter(
                        isLoadingMore: viewModel.isLoadingMore,
                        hasMore: viewModel.canLoadMore
                    ) {
                        Task { await viewModel.loadNextPage() }
                    }
                }
            }
        }
        .refreshable {
            await viewModel.refresh()
        }
        .dsPage(title: localizedString("messages.systemNoticeSection"), scene: .messages) {
            await viewModel.refresh()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if viewModel.unreadCount > 0 {
                    Button(localizedString("messages.markAllRead")) {
                        Task { await viewModel.markAllRead() }
                    }
                }
            }
        }
        .task {
            await viewModel.loadIfNeeded()
        }
        .onAppear {
            Task { await viewModel.refreshUnreadCount() }
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        SystemNoticeListView(
            viewModel: SystemNoticeListViewModel(repository: MockMessagesRepository())
        )
        .environmentObject(AppContainer.preview)
    }
}
#endif
