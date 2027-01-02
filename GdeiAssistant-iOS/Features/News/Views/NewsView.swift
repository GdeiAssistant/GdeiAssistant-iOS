import SwiftUI

struct NewsView: View {
    @StateObject private var viewModel: NewsViewModel

    init(viewModel: NewsViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        DSScrollPage {
            if viewModel.isLoading && viewModel.items.isEmpty {
                DSLoadingView(text: localizedString("news.loading"))
            } else if let errorMessage = viewModel.errorMessage, viewModel.items.isEmpty {
                DSErrorStateView(message: errorMessage) {
                    Task { await viewModel.refresh() }
                }
            } else if viewModel.items.isEmpty {
                DSEmptyStateView(
                    title: localizedString("news.emptyTitle"),
                    message: localizedString("news.emptyMsg")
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
                        NewsLink(item: item)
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
        .dsPage(title: localizedString("news.title"), scene: .messages) {
            await viewModel.refresh()
        }
        .task {
            await viewModel.loadIfNeeded()
        }
    }
}

struct NewsLink: View {
    let item: NewsItem

    var body: some View {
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
            MessageRow(title: item.title, message: item.content, date: item.publishDate, label: item.sourceTitle)
        }
        .buttonStyle(.plain)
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
