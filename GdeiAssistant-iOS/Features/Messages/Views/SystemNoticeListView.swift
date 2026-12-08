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
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: DSSpacing.sm) {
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

                        DSHairlineList(viewModel.items) { item in
                            NavigationLink {
                                AnnouncementDetailView(
                                    navigationTitleText: localizedString("messages.systemNoticeSection"),
                                    announcementID: item.targetID ?? item.id,
                                    fallbackTitle: item.title,
                                    fallbackContent: item.message,
                                    fallbackCreatedAt: item.createdAt
                                )
                            } label: {
                                DSHairlineRow {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                                            Text(item.title)
                                                .font(.body.weight(.medium))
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
                                    }
                                }
                            }
                            .buttonStyle(.plain)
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
        .navigationTitle(localizedString("messages.systemNoticeSection"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.loadIfNeeded()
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
