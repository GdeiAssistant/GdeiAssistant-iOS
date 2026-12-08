import Foundation
import Combine

@MainActor
final class NewsViewModel: ObservableObject {
    @Published var items: [NewsItem] = []
    @Published var isLoading = false
    @Published var isLoadingMore = false
    @Published var canLoadMore = true
    @Published var errorMessage: String?
    @Published var loadMoreErrorMessage: String?
    @Published private(set) var hasLoadedOnce = false

    private let repository: any NewsRepository
    private let pageSize = 3
    private var nextStart = 0
    private var requestSeq: UInt64 = 0

    init(repository: any NewsRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    func loadIfNeeded() async {
        guard !hasLoadedOnce, items.isEmpty else { return }
        await refresh()
    }

    func refresh() async {
        requestSeq &+= 1
        let seq = requestSeq
        isLoading = true
        isLoadingMore = false
        errorMessage = nil
        loadMoreErrorMessage = nil
        defer {
            if seq == requestSeq {
                isLoading = false
            }
        }

        do {
            let page = try await repository.fetchNews(start: 0, size: pageSize)
            guard seq == requestSeq else { return }
            items = page
            nextStart = page.count
            canLoadMore = page.count == pageSize
            hasLoadedOnce = true
        } catch {
            guard seq == requestSeq else { return }
            if error.isCancellationLike { return }
            if items.isEmpty {
                canLoadMore = false
            }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("news.loadFailed")
        }
    }

    func loadMoreIfNeeded(currentItem item: NewsItem) async {
        guard items.last?.id == item.id else { return }
        await loadNextPage()
    }

    func loadNextPage() async {
        guard canLoadMore, !isLoading, !isLoadingMore else { return }

        let seq = requestSeq
        isLoadingMore = true
        loadMoreErrorMessage = nil
        defer {
            if seq == requestSeq {
                isLoadingMore = false
            }
        }

        do {
            let page = try await repository.fetchNews(start: nextStart, size: pageSize)
            guard seq == requestSeq else { return }
            var seen = Set(items.map(\.id))
            for item in page where !seen.contains(item.id) {
                seen.insert(item.id)
                items.append(item)
            }
            nextStart += page.count
            canLoadMore = page.count == pageSize
            hasLoadedOnce = true
        } catch {
            guard seq == requestSeq else { return }
            if error.isCancellationLike { return }
            loadMoreErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("news.loadFailed")
        }
    }
}
