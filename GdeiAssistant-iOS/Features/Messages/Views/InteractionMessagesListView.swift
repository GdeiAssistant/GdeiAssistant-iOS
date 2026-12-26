import SwiftUI

struct InteractionMessagesListView: View {
    @EnvironmentObject private var container: AppContainer
    @StateObject private var viewModel: InteractionMessageListViewModel

    init(viewModel: InteractionMessageListViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        DSScrollPage {
            if (viewModel.isLoading || viewModel.isLoadingMore) && viewModel.items.isEmpty {
                DSLoadingView(text: localizedString("messages.interactionLoading"))
            } else if let errorMessage = viewModel.errorMessage, viewModel.items.isEmpty {
                DSErrorStateView(message: errorMessage) {
                    Task { await viewModel.refresh() }
                }
            } else if viewModel.items.isEmpty {
                DSEmptyStateView(
                    title: localizedString("messages.noInteractionEmpty"),
                    message: localizedString("messages.noInteractionMessage"),
                    actionTitle: viewModel.canLoadMore ? localizedString("common.retry") : nil,
                    action: viewModel.canLoadMore ? { Task { await viewModel.loadNextPage() } } : nil
                )
            } else {
                if let bannerMessage = viewModel.errorMessage ?? viewModel.loadMoreErrorMessage ?? viewModel.unreadCountErrorMessage {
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
                        InteractionMessageLink(item: item, school: container.sessionState.school ?? .gdei) {
                            await viewModel.markNotificationRead(notificationID: item.id)
                        }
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
        .dsPage(title: localizedString("messages.interactionTitle"), scene: .messages)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if viewModel.interactionUnreadCount > 0 {
                    Button(localizedString("messages.markAllRead")) {
                        Task { await viewModel.markAllNotificationsRead() }
                    }
                    .foregroundStyle(DSColor.primary)
                }
            }
        }
        .task {
            await viewModel.loadIfNeeded()
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        InteractionMessagesListView(
            viewModel: InteractionMessageListViewModel(repository: MockMessagesRepository())
        )
        .environmentObject(AppContainer.preview)
    }
}
#endif
