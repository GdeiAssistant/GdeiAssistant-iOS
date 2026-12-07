import Foundation
import Combine

enum MarketplaceListDisplayState: Equatable {
    case loading
    case error(String)
    case empty(isFiltered: Bool)
    case content
}

@MainActor
final class MarketplaceViewModel: ObservableObject {
    @Published var items: [MarketplaceItem] = []
    @Published var selectedTypeID: Int?
    @Published var searchQuery = ""
    @Published private(set) var submittedSearchQuery = ""
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var hasLoadedOnce = false
    @Published private(set) var mySummary: MarketplacePersonalSummary?
    @Published private(set) var isLoadingMySummary = false
    @Published private(set) var mySummaryErrorMessage: String?

    private let repository: any MarketplaceRepository
    private var requestGeneration = 0
    private var requestedEditItemID: String?
    private var editRequestGeneration = 0

    init(repository: any MarketplaceRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var typeOptions: [(id: Int, title: String)] {
        MarketplaceRemoteMapper.itemTypes.enumerated().map { (id: $0.offset, title: $0.element) }
    }

    var isFiltering: Bool {
        !submittedSearchQuery.isEmpty || selectedTypeID != nil
    }

    var displayState: MarketplaceListDisplayState {
        if isLoading && items.isEmpty {
            return .loading
        }
        if let errorMessage, items.isEmpty {
            return .error(errorMessage)
        }
        if items.isEmpty {
            return .empty(isFiltered: isFiltering)
        }
        return .content
    }

    func loadIfNeeded() async {
        guard !hasLoadedOnce, items.isEmpty else { return }
        await refresh()
    }

    func refresh() async {
        requestGeneration += 1
        let generation = requestGeneration
        let activeKeyword = submittedSearchQuery
        let targetTypeID = selectedTypeID

        isLoading = true
        errorMessage = nil

        do {
            let fetched: [MarketplaceItem]
            if !activeKeyword.isEmpty {
                fetched = try await repository.searchItems(keyword: activeKeyword, start: 0)
            } else {
                fetched = try await repository.fetchItems(typeID: targetTypeID)
            }
            guard generation == requestGeneration else { return }
            items = fetched
            hasLoadedOnce = true
            isLoading = false
        } catch is CancellationError {
            guard generation == requestGeneration else { return }
            isLoading = false
        } catch {
            guard generation == requestGeneration else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("marketplace.listLoadFailed")
            isLoading = false
        }
    }

    func selectType(_ typeID: Int?) async {
        let changed = selectedTypeID != typeID || !submittedSearchQuery.isEmpty
        selectedTypeID = typeID
        submittedSearchQuery = ""
        if !searchQuery.isEmpty {
            searchQuery = ""
        }
        if changed {
            items = []
        }
        await refresh()
    }

    func search() async {
        submittedSearchQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        selectedTypeID = nil
        items = []
        await refresh()
    }

    func clearSearch() async {
        let hadSubmittedSearch = !submittedSearchQuery.isEmpty
        searchQuery = ""
        submittedSearchQuery = ""
        if hadSubmittedSearch {
            items = []
            await refresh()
        }
    }

    func clearFilters() async {
        searchQuery = ""
        submittedSearchQuery = ""
        selectedTypeID = nil
        items = []
        await refresh()
    }

    func fetchDetail(itemID: String) async throws -> MarketplaceDetail {
        try await repository.fetchItemDetail(itemID: itemID)
    }

    func fetchDetailForEditing(itemID: String) async throws -> MarketplaceDetail? {
        editRequestGeneration += 1
        let generation = editRequestGeneration
        requestedEditItemID = itemID

        do {
            let detail = try await repository.fetchItemDetail(itemID: itemID)
            guard generation == editRequestGeneration, requestedEditItemID == itemID else {
                return nil
            }
            return detail
        } catch is CancellationError {
            return nil
        } catch {
            guard generation == editRequestGeneration, requestedEditItemID == itemID else {
                return nil
            }
            throw error
        }
    }

    func cancelPendingEditRequest() {
        editRequestGeneration += 1
        requestedEditItemID = nil
    }

    func fetchMySummary() async throws -> MarketplacePersonalSummary {
        try await repository.fetchMySummary()
    }

    /// Loads the profile summary for the "my posts" screen. A cancelled load
    /// (for example when pull-to-refresh is torn down) is a silent no-op that
    /// keeps the cached summary and sets no error.
    func loadMySummary() async {
        isLoadingMySummary = true
        mySummaryErrorMessage = nil
        defer { isLoadingMySummary = false }

        do {
            mySummary = try await repository.fetchMySummary()
        } catch is CancellationError {
            return
        } catch let error as URLError where error.code == .cancelled {
            return
        } catch {
            mySummaryErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("marketplace.profileLoadFailed")
        }
    }

    func publish(draft: MarketplaceDraft) async throws {
        try await repository.publishItem(draft: draft)
        await refresh()
    }

    func update(itemID: String, draft: MarketplaceUpdateDraft) async throws {
        try await repository.updateItem(itemID: itemID, draft: draft)
        await refresh()
    }

    func updateState(itemID: String, state: MarketplaceItemState) async throws {
        try await repository.updateItemState(itemID: itemID, state: state)
        await refresh()
    }
}
