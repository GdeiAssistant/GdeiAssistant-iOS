import Foundation
import Combine

enum LostFoundListDisplayState: Equatable {
    case loading
    case error(String)
    case empty(isFiltered: Bool)
    case content
}

@MainActor
final class LostFoundViewModel: ObservableObject {
    @Published var items: [LostFoundItem] = []
    @Published var selectedLostTypeFilter: LostFoundListFilter = .all
    @Published var selectedItemTypeID: Int?
    @Published var searchQuery = ""
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var hasLoadedOnce = false
    @Published private(set) var mySummary: LostFoundPersonalSummary?
    @Published private(set) var isLoadingMySummary = false
    @Published private(set) var mySummaryErrorMessage: String?

    private let repository: any LostFoundRepository
    private var requestGeneration = 0
    private var requestedEditItemID: String?
    private var editRequestGeneration = 0

    init(repository: any LostFoundRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var itemTypeOptions: [(id: Int, title: String)] {
        LostFoundRemoteMapper.itemTypes.enumerated().map { (id: $0.offset, title: $0.element) }
    }

    var lostTypeOptions: [LostFoundType] {
        LostFoundType.allCases
    }

    var isFiltering: Bool {
        selectedLostTypeFilter != .all
            || selectedItemTypeID != nil
            || !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var filteredItems: [LostFoundItem] {
        Self.filter(
            items: items,
            lostType: selectedLostTypeFilter.lostType,
            itemTypeID: selectedItemTypeID,
            searchQuery: searchQuery
        )
    }

    var displayState: LostFoundListDisplayState {
        if isLoading && filteredItems.isEmpty {
            return .loading
        }
        if let errorMessage, filteredItems.isEmpty {
            return .error(errorMessage)
        }
        if filteredItems.isEmpty {
            return .empty(isFiltered: isFiltering)
        }
        return .content
    }

    static func filter(
        items: [LostFoundItem],
        lostType: LostFoundType?,
        itemTypeID: Int?,
        searchQuery: String
    ) -> [LostFoundItem] {
        let keyword = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return items.filter { item in
            if let lostType, item.type != lostType {
                return false
            }
            if let itemTypeID, item.itemTypeID != itemTypeID {
                return false
            }
            if !keyword.isEmpty {
                let typeLabel = LostFoundRemoteMapper.displayName(forItemType: item.itemTypeID)
                let matches = item.title.localizedCaseInsensitiveContains(keyword)
                    || item.summary.localizedCaseInsensitiveContains(keyword)
                    || (item.fullDescription?.localizedCaseInsensitiveContains(keyword) ?? false)
                    || item.location.localizedCaseInsensitiveContains(keyword)
                    || typeLabel.localizedCaseInsensitiveContains(keyword)
                if !matches {
                    return false
                }
            }
            return true
        }
    }

    func clearSearch() {
        searchQuery = ""
    }

    func clearFilters() {
        selectedLostTypeFilter = .all
        selectedItemTypeID = nil
        searchQuery = ""
    }

    func loadIfNeeded() async {
        guard !hasLoadedOnce, items.isEmpty else { return }
        await refresh()
    }

    func refresh() async {
        requestGeneration += 1
        let generation = requestGeneration
        isLoading = true
        errorMessage = nil

        do {
            let fetched = try await repository.fetchItems()
            guard generation == requestGeneration else { return }
            items = fetched
            hasLoadedOnce = true
            isLoading = false
        } catch is CancellationError {
            guard generation == requestGeneration else { return }
            isLoading = false
        } catch {
            guard generation == requestGeneration else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("lostFound.vm.loadFailed")
            isLoading = false
        }
    }

    func fetchDetail(itemID: String) async throws -> LostFoundDetail {
        try await repository.fetchDetail(itemID: itemID)
    }

    func fetchDetailForEditing(itemID: String) async throws -> LostFoundDetail? {
        editRequestGeneration += 1
        let generation = editRequestGeneration
        requestedEditItemID = itemID

        do {
            let detail = try await repository.fetchDetail(itemID: itemID)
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

    func fetchMySummary() async throws -> LostFoundPersonalSummary {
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
            mySummaryErrorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("lostFound.profileLoadFailed")
        }
    }

    func publish(draft: LostFoundDraft) async throws {
        try await repository.publish(draft: draft)
        await refresh()
    }

    func update(itemID: String, draft: LostFoundUpdateDraft) async throws {
        try await repository.update(itemID: itemID, draft: draft)
        await refresh()
    }

    func markDidFound(itemID: String) async throws {
        try await repository.markDidFound(itemID: itemID)
        await refresh()
    }
}
