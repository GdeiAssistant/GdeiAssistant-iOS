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
                DSEmptyStateView(icon: "newspaper", category: .messages, title: localizedString("news.emptyTitle"), message: localizedString("news.emptyMsg"))
            } else {
                List {
                    ForEach(viewModel.items) { item in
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
                            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                                Text(item.sourceTitle)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(DSColor.primary)
                                Text(item.title)
                                    .font(.headline)
                                    .foregroundStyle(DSColor.title)
                                Text(item.content)
                                    .font(.subheadline)
                                    .foregroundStyle(DSColor.subtitle)
                                    .lineLimit(3)
                                Text(item.publishDate)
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
        .navigationTitle(localizedString("news.title"))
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
                Text(localizedString("news.retry"))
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
        NewsView(viewModel: NewsViewModel(repository: MockNewsRepository()))
            .environmentObject(AppContainer.preview)
    }
}
#endif
