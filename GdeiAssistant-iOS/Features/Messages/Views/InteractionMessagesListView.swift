import SwiftUI

struct InteractionMessagesListView: View {
    @EnvironmentObject private var container: AppContainer
    @StateObject private var viewModel: InteractionMessageListViewModel

    init(viewModel: InteractionMessageListViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if (viewModel.isLoading || viewModel.isLoadingMore) && viewModel.items.isEmpty {
                DSLoadingView(text: localizedString("messages.interactionLoading"))
            } else if let errorMessage = viewModel.errorMessage, viewModel.items.isEmpty {
                DSErrorStateView(message: errorMessage) {
                    Task { await viewModel.refresh() }
                }
            } else if viewModel.items.isEmpty {
                DSEmptyStateView(
                    icon: "bubble.left.and.bubble.right",
                    category: .messages,
                    title: localizedString("messages.noInteractionEmpty"),
                    message: localizedString("messages.noInteractionMessage"),
                    actionTitle: viewModel.canLoadMore ? localizedString("common.retry") : nil,
                    action: viewModel.canLoadMore ? { Task { await viewModel.loadNextPage() } } : nil
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: DSSpacing.sm) {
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

                        DSHairlineList(viewModel.items) { item in
                            interactionRow(item)
                                .task {
                                    await viewModel.loadMoreIfNeeded(currentItem: item)
                                }
                        }

                        DSPaginationFooter(
                            isLoadingMore: viewModel.isLoadingMore,
                            hasMore: viewModel.canLoadMore
                        ) {
                            Task { await viewModel.loadNextPage() }
                        }
                    }
                    .padding(.horizontal, DSSpacing.lg)
                    .padding(.top, DSSpacing.sm)
                    .padding(.bottom, DSSpacing.xxl)
                }
                .dsScreenBackground()
                .refreshable {
                    await viewModel.refresh()
                }
            }
        }
        .navigationTitle(localizedString("messages.interactionTitle"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if viewModel.interactionUnreadCount > 0 {
                    Button(localizedString("messages.markAllReadButton")) {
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

    @ViewBuilder
    private func interactionRow(_ item: AppNotificationItem) -> some View {
        if item.canNavigate(for: container.sessionState.school ?? .gdei) {
            NavigationLink {
                MessageNavigationDestinationView(item: item)
            } label: {
                interactionContent(item)
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture().onEnded {
                Task { await viewModel.markNotificationRead(notificationID: item.id) }
            })
        } else {
            interactionContent(item)
        }
    }

    private func interactionContent(_ item: AppNotificationItem) -> some View {
        DSHairlineRow {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                    if !item.isRead {
                        Circle()
                            .fill(DSColor.kapok)
                            .frame(width: 8, height: 8)
                    }

                    Text(item.title)
                        .font(.body.weight(item.isRead ? .medium : .semibold))
                        .foregroundStyle(DSColor.title)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Text(item.createdAt)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(DSColor.subtitle)
                        .fixedSize()
                }

                Text(item.message)
                    .font(.subheadline)
                    .foregroundStyle(DSColor.subtitle)
                    .lineLimit(3)

                HStack(spacing: DSSpacing.xs) {
                    if let moduleBadge = item.moduleBadgeText {
                        badge(title: moduleBadge, tint: DSColor.subtitle)
                    }
                    if let actionBadge = item.actionBadgeText {
                        badge(title: actionBadge, tint: DSColor.primary)
                    }
                    if let readBadge = item.readBadgeText {
                        badge(title: readBadge, tint: item.isRead ? DSColor.subtitle : DSColor.kapok)
                    }
                }
            }
        }
    }

    private func badge(title: String, tint: Color) -> some View {
        Text(title)
            .font(.caption2.weight(.medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(tint.opacity(0.12), in: Capsule())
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
