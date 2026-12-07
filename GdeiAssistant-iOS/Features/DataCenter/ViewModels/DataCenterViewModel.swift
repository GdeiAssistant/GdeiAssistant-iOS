import Foundation
import Combine

@MainActor
final class ElectricityFeesViewModel: ObservableObject {
    @Published var query = ElectricityQuery()
    @Published var bill: ElectricityBill?
    @Published var isLoading = false
    @Published var errorMessage: String?

    private let repository: any DataCenterRepository

    init(repository: any DataCenterRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var availableYears: [Int] {
        ElectricityQuery.yearOptions
    }

    func submit() async {
        guard FormValidationSupport.hasText(query.name), FormValidationSupport.hasText(query.studentNumber) else {
            errorMessage = localizedString("dataCenter.nameOrIDEmpty")
            bill = nil
            return
        }
        let trimmedNumber = FormValidationSupport.trimmed(query.studentNumber)
        if FormValidationSupport.digitsOnly(trimmedNumber, maxLength: 11) != trimmedNumber || trimmedNumber.count != 11 {
            errorMessage = localizedString("dataCenter.invalidStudentID")
            bill = nil
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            bill = try await repository.queryElectricity(query)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("dataCenter.electricFailed")
        }
    }
}

@MainActor
final class YellowPageViewModel: ObservableObject {
    @Published var categories: [YellowPageCategory] = []
    @Published var searchText = ""
    @Published var selectedCategoryID: String?
    @Published var isLoading = false
    @Published var errorMessage: String?

    private let repository: any DataCenterRepository

    init(repository: any DataCenterRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var isFiltering: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedCategoryID != nil
    }

    var filteredCategories: [YellowPageCategory] {
        Self.filter(
            categories: categories,
            searchText: searchText,
            selectedCategoryID: selectedCategoryID
        )
    }

    func clearFilters() {
        searchText = ""
        selectedCategoryID = nil
    }

    nonisolated static func filter(
        categories: [YellowPageCategory],
        searchText: String,
        selectedCategoryID: String?
    ) -> [YellowPageCategory] {
        let scoped: [YellowPageCategory]
        if let selectedCategoryID {
            scoped = categories.filter { $0.id == selectedCategoryID }
        } else {
            scoped = categories
        }

        let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else {
            return scoped
        }

        return scoped.compactMap { category in
            if category.name.localizedCaseInsensitiveContains(keyword) {
                return category
            }
            let matched = category.items.filter { entry in
                entry.section.localizedCaseInsensitiveContains(keyword)
                    || entry.campus.localizedCaseInsensitiveContains(keyword)
                    || entry.majorPhone.localizedCaseInsensitiveContains(keyword)
                    || entry.minorPhone.localizedCaseInsensitiveContains(keyword)
                    || entry.address.localizedCaseInsensitiveContains(keyword)
                    || entry.email.localizedCaseInsensitiveContains(keyword)
                    || entry.website.localizedCaseInsensitiveContains(keyword)
            }
            guard !matched.isEmpty else { return nil }
            return YellowPageCategory(id: category.id, name: category.name, items: matched)
        }
    }

    func loadIfNeeded() async {
        guard categories.isEmpty else { return }
        await refresh()
    }

    func refresh() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            categories = try await repository.fetchYellowPages()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("dataCenter.yellowPageFailed")
        }
    }
}
