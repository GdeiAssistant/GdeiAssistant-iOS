import SwiftUI

struct NewsView: View {
    @StateObject private var viewModel: NewsViewModel

    init(viewModel: NewsViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if viewModel.isLoading && viewModel.items.isEmpty {
                DSLoadingView(text: localizedString("news.loading"))
            } else if let errorMessage = viewModel.errorMessage, viewModel.items.isEmpty {
                DSErrorStateView(message: errorMessage) {
                    Task { await viewModel.refresh() }
                }
            } else if viewModel.items.isEmpty {
                DSEmptyStateView(
                    icon: "newspaper",
                    category: .messages,
                    title: localizedString("news.emptyTitle"),
                    message: localizedString("news.emptyMsg")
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
                                NewsDetailView(
                                    newsID: item.id,
                                    fallbackTitle: item.title,
                                    fallbackContent: item.content,
                                    fallbackPublishDate: item.publishDate,
                                    fallbackType: item.type,
                                    fallbackSourceURL: item.sourceURL
                                )
                            } label: {
                                DSHairlineRow {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                                            Text(item.sourceTitle)
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(DSColor.primary)
                                            Spacer(minLength: DSSpacing.xs)
                                            Text(item.publishDate)
                                                .font(.caption.monospacedDigit())
                                                .foregroundStyle(DSColor.subtitle)
                                        }
                                        Text(item.title)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(DSColor.title)
                                        Text(item.content)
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
        .navigationTitle(localizedString("news.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.loadIfNeeded()
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        NewsView(viewModel: NewsViewModel(repository: MockNewsRepository()))
            .environmentObject(AppContainer.preview)
    }
}
#endif
