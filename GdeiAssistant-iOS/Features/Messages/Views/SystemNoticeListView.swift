import SwiftUI

struct SystemNoticeListView: View {
    @StateObject private var viewModel: SystemNoticeListViewModel

    init(viewModel: SystemNoticeListViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if (viewModel.isLoading || viewModel.isLoadingMore) && viewModel.items.isEmpty {
                DSLoadingView(text: localizedString("messages.systemNoticeLoading"))
            } else if let errorMessage = viewModel.errorMessage, viewModel.items.isEmpty {
                DSErrorStateView(message: errorMessage) {
                    Task { await viewModel.refresh() }
                }
            } else if viewModel.items.isEmpty {
                DSEmptyStateView(
                    icon: "megaphone",
                    category: .messages,
                    title: localizedString("messages.noSystemNoticeEmpty"),
                    message: localizedString("messages.noSystemNoticeMessage"),
                    actionTitle: viewModel.canLoadMore ? localizedString("common.retry") : nil,
                    action: viewModel.canLoadMore ? { Task { await viewModel.loadNextPage() } } : nil
                )
            } else {
                List {
                    ForEach(viewModel.items) { item in
                        NavigationLink {
                            AnnouncementDetailView(
                                navigationTitleText: localizedString("messages.systemNoticeSection"),
                                announcementID: item.targetID ?? item.id,
                                fallbackTitle: item.title,
                                fallbackContent: item.message,
                                fallbackCreatedAt: item.createdAt
                            )
                        } label: {
                            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                                Text(item.title)
                                    .font(.headline)
                                    .foregroundStyle(DSColor.title)
                                Text(item.message)
                                    .font(.subheadline)
                                    .foregroundStyle(DSColor.subtitle)
                                    .lineLimit(3)
                                Text(item.createdAt)
                                    .font(.caption)
                                    .foregroundStyle(DSColor.subtitle)
                            }
                            .padding(.vertical, DSSpacing.xs)
                        }
                        .buttonStyle(.plain)
                        .task {
                            await viewModel.loadMoreIfNeeded(currentItem: item)
                        }
                    }

                    if viewModel.isLoadingMore {
                        loadingMoreRow
                    } else if let loadMoreErrorMessage = viewModel.loadMoreErrorMessage {
                        loadMoreErrorRow(message: loadMoreErrorMessage) {
                            if let lastItem = viewModel.items.last {
                                Task { await viewModel.loadMoreIfNeeded(currentItem: lastItem) }
                            }
                        }
                    }
                }
                .dsListBackground()
                .listStyle(.insetGrouped)
                .refreshable {
                    await viewModel.refresh()
                }
            }
        }
        .navigationTitle(localizedString("messages.systemNoticeSection"))
        .task {
            await viewModel.loadIfNeeded()
        }
    }

    private var loadingMoreRow: some View {
        HStack {
            Spacer()
            ProgressView()
                .padding(.vertical, DSSpacing.xs)
            Spacer()
        }
        .listRowSeparator(.hidden)
    }

    private func loadMoreErrorRow(message: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: DSSpacing.xxs) {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(DSColor.subtitle)
                Text(localizedString("messages.tapRetry"))
                    .font(.caption)
                    .foregroundStyle(DSColor.primary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, DSSpacing.xs)
        }
        .buttonStyle(.plain)
        .listRowSeparator(.hidden)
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
