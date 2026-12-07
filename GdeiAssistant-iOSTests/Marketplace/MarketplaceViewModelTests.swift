import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class MarketplaceViewModelTests: XCTestCase {

    /// Sync construction used to crash the runner with
    /// `malloc: pointer being freed was not allocated` under
    /// `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` (iOS 26.2 MainActor
    /// isolated-deinit back-deployment, swiftlang/swift#87316). The root
    /// fix is `nonisolated deinit` on `MarketplaceViewModel` and
    /// `MockMarketplaceRepository`; this sync case stays as a regression probe.
    func testInitialStateIsEmpty() {
        let vm = MarketplaceViewModel(repository: MockMarketplaceRepository())

        XCTAssertTrue(vm.items.isEmpty)
        XCTAssertFalse(vm.isLoading)
        XCTAssertNil(vm.errorMessage)
    }

    func testViewModelAndMockRepositoryReleaseSynchronouslyWithoutCrash() {
        for _ in 0..<20 {
            var vm: MarketplaceViewModel? = MarketplaceViewModel(
                repository: MockMarketplaceRepository()
            )
            weak var weakVM = vm
            vm = nil
            XCTAssertNil(weakVM)
        }
    }

    func testLoadIfNeededPopulatesItems() async {
        let vm = MarketplaceViewModel(repository: MockMarketplaceRepository())

        await vm.loadIfNeeded()

        XCTAssertFalse(vm.items.isEmpty)
        XCTAssertFalse(vm.isLoading)
    }

    func testLoadIfNeededSkipsWhenAlreadyLoaded() async {
        let vm = MarketplaceViewModel(repository: MockMarketplaceRepository())

        await vm.loadIfNeeded()
        let countAfterFirst = vm.items.count

        await vm.loadIfNeeded()
        XCTAssertEqual(vm.items.count, countAfterFirst)
    }

    func testEditMarketplaceViewModelReadsRawContactsAndTypeIDWithoutPrefixParsing() throws {
        let detail = MarketplaceDetail(
            item: MarketplaceItem(
                id: "market_edit_1",
                title: "二手耳机",
                price: 120,
                summary: "九成新",
                sellerName: "小明",
                sellerAvatarURL: nil,
                authorId: nil,
                postedAt: "刚刚",
                location: "海珠校区",
                state: .selling,
                tags: [],
                previewImageURL: nil,
                typeID: 4
            ),
            condition: "数码",
            description: "功能正常",
            contactHint: "已移除前缀解析",
            qq: "987654",
            phone: "13900139000",
            sellerUsername: nil,
            sellerNickname: nil,
            sellerCollege: nil,
            sellerMajor: nil,
            sellerGrade: nil,
            imageURLs: [],
            ownedByCurrentUser: true
        )

        let editVM = EditMarketplaceViewModel(detail: detail)

        XCTAssertEqual(editVM.selectedTypeID, 4)
        XCTAssertEqual(editVM.qq, "987654")
        XCTAssertEqual(editVM.phone, "13900139000")
        XCTAssertTrue(editVM.isFormValid)

        let draft = try XCTUnwrap(editVM.buildDraft())
        XCTAssertEqual(draft.typeID, 4)
        XCTAssertEqual(draft.qq, "987654")
        XCTAssertEqual(draft.phone, "13900139000")

        editVM.qq = "  "
        XCTAssertFalse(editVM.isFormValid)
        XCTAssertNil(editVM.buildDraft())
        XCTAssertNotNil(editVM.failureMessage)
    }

    func testCategoryOptionsAndStatesMatchBackendRanges() {
        let vm = MarketplaceViewModel(repository: MockMarketplaceRepository())

        XCTAssertEqual(vm.typeOptions.map(\.id), Array(0...11))
        XCTAssertEqual(vm.typeOptions.count, 12)
        XCTAssertTrue(vm.typeOptions.allSatisfy { !$0.title.isEmpty })

        let publishVM = PublishMarketplaceViewModel()
        XCTAssertEqual(publishVM.typeOptions.count, 12)
        XCTAssertEqual(publishVM.typeOptions, vm.typeOptions.map(\.title))

        XCTAssertEqual(MarketplaceItemState.offShelf.rawValue, 0)
        XCTAssertEqual(MarketplaceItemState.selling.rawValue, 1)
        XCTAssertEqual(MarketplaceItemState.sold.rawValue, 2)
        XCTAssertEqual(MarketplaceItemState.systemDeleted.rawValue, 3)
        XCTAssertEqual(MarketplaceItemState.unknown.rawValue, -1)

        XCTAssertEqual(MarketplaceProfileTab.allCases, [.doing, .sold, .off])
        XCTAssertEqual(MarketplaceProfileAction.allCases, [.edit, .offShelf, .sold, .putBack])
        XCTAssertEqual(MarketplaceProfileView.actions(for: .doing), [.edit, .offShelf, .sold])
        XCTAssertEqual(MarketplaceProfileView.actions(for: .sold), [])
        XCTAssertEqual(MarketplaceProfileView.actions(for: .off), [.edit, .putBack])
        XCTAssertNil(MarketplaceProfileView.targetState(for: .edit))
        XCTAssertEqual(MarketplaceProfileView.targetState(for: .offShelf), .offShelf)
        XCTAssertEqual(MarketplaceProfileView.targetState(for: .sold), .sold)
        XCTAssertEqual(MarketplaceProfileView.targetState(for: .putBack), .selling)
    }

    func testFailedRequestsShowErrorStateNeverNoResultsAndRecover() async {
        let stub = MarketplaceRepositoryStub()
        stub.shouldFail = true
        let vm = MarketplaceViewModel(repository: stub)

        await vm.refresh()
        XCTAssertEqual(vm.displayState, .error(MarketplaceStubError.unavailable.localizedDescription))
        XCTAssertNotNil(vm.errorMessage)
        XCTAssertFalse(vm.isLoading)

        stub.shouldFail = false
        stub.itemsToReturn = [Self.makeItem(id: "m1", title: "Desk Lamp", typeID: 5)]
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertNil(vm.errorMessage)

        stub.shouldFail = true
        await vm.selectType(4)
        XCTAssertEqual(vm.displayState, .error(MarketplaceStubError.unavailable.localizedDescription))
        XCTAssertTrue(vm.items.isEmpty)

        vm.searchQuery = "lamp"
        await vm.search()
        XCTAssertEqual(vm.displayState, .error(MarketplaceStubError.unavailable.localizedDescription))

        stub.shouldFail = false
        stub.itemsToReturn = []
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .empty(isFiltered: true))
        XCTAssertNil(vm.errorMessage)

        stub.itemsToReturn = [Self.makeItem(id: "m2", title: "Textbook", typeID: 8)]
        await vm.clearFilters()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertEqual(vm.items.map(\.id), ["m2"])
    }

    func testLatestRequestWinsAcrossFastCategoryAndSearchSwitching() async {
        let stub = MarketplaceRepositoryStub()
        let staleItem = Self.makeItem(id: "stale-cat1", title: "Phone", typeID: 1)
        let freshItem = Self.makeItem(id: "fresh-cat2", title: "Laptop", typeID: 2)
        stub.suspendFetchAtCall = 1
        stub.itemsToReturn = [freshItem]

        let vm = MarketplaceViewModel(repository: stub)

        let firstTask = Task { await vm.selectType(1) }
        await stub.waitForSuspendedCall()

        await vm.selectType(2)
        XCTAssertEqual(vm.items.map(\.id), ["fresh-cat2"])
        XCTAssertFalse(vm.isLoading)

        stub.resumeSuspendedCall(returning: [staleItem])
        await firstTask.value

        XCTAssertEqual(stub.recordedCalls, [.fetchItems(typeID: 1), .fetchItems(typeID: 2)])
        XCTAssertEqual(vm.items.map(\.id), ["fresh-cat2"])
        XCTAssertNil(vm.errorMessage)
        XCTAssertFalse(vm.isLoading)

        stub.resetCallTracking()
        stub.suspendSearchAtCall = 1
        let categoryResult = Self.makeItem(id: "fresh-cat8", title: "Book", typeID: 8)
        let wrongSearchResult = Self.makeItem(id: "wrong-search", title: "Wrong Search", typeID: 4)
        stub.itemsToReturn = [categoryResult]
        stub.searchItemsToReturn = [wrongSearchResult]

        vm.searchQuery = "stale-query"
        let staleSearchTask = Task { await vm.search() }
        await stub.waitForSuspendedCall()

        await vm.selectType(8)
        XCTAssertEqual(
            stub.recordedCalls,
            [.searchItems(keyword: "stale-query", start: 0), .fetchItems(typeID: 8)]
        )
        XCTAssertEqual(vm.items.map(\.id), ["fresh-cat8"])
        XCTAssertTrue(vm.submittedSearchQuery.isEmpty)
        XCTAssertTrue(vm.searchQuery.isEmpty)
        XCTAssertEqual(vm.selectedTypeID, 8)

        stub.resumeSuspendedCall(throwing: MarketplaceStubError.unavailable)
        await staleSearchTask.value

        XCTAssertEqual(vm.items.map(\.id), ["fresh-cat8"])
        XCTAssertNil(vm.errorMessage)
        XCTAssertFalse(vm.isLoading)
    }

    func testPullToRefreshUsesAppliedCategoryAndSubmittedSearchNotDraftText() async {
        let stub = MarketplaceRepositoryStub()
        let bookItem = Self.makeItem(id: "book-8", title: "Textbook", typeID: 8)
        let tabletItem = Self.makeItem(id: "ipad-4", title: "iPad", typeID: 4)
        stub.itemsToReturn = [bookItem]
        stub.searchItemsToReturn = [tabletItem]

        let vm = MarketplaceViewModel(repository: stub)
        await vm.selectType(8)
        XCTAssertEqual(stub.recordedCalls, [.fetchItems(typeID: 8)])

        vm.searchQuery = "iPad"
        await vm.refresh()
        XCTAssertEqual(stub.recordedCalls, [.fetchItems(typeID: 8), .fetchItems(typeID: 8)])
        XCTAssertEqual(vm.selectedTypeID, 8)
        XCTAssertEqual(vm.submittedSearchQuery, "")
        XCTAssertEqual(vm.searchQuery, "iPad")
        XCTAssertEqual(vm.items.map(\.id), ["book-8"])

        await vm.search()
        XCTAssertEqual(stub.recordedCalls.last, .searchItems(keyword: "iPad", start: 0))
        XCTAssertNil(vm.selectedTypeID)
        XCTAssertEqual(vm.submittedSearchQuery, "iPad")
        XCTAssertEqual(vm.items.map(\.id), ["ipad-4"])

        vm.searchQuery = "MacBook"
        let callsBeforeRefresh = stub.recordedCalls.count
        await vm.refresh()
        XCTAssertEqual(stub.recordedCalls.count, callsBeforeRefresh + 1)
        XCTAssertEqual(stub.recordedCalls.last, .searchItems(keyword: "iPad", start: 0))
        XCTAssertEqual(vm.submittedSearchQuery, "iPad")

        let mockVM = MarketplaceViewModel(repository: MockMarketplaceRepository())
        await mockVM.selectType(8)
        XCTAssertFalse(mockVM.items.isEmpty)
        XCTAssertTrue(mockVM.items.allSatisfy { $0.typeID == 8 })

        mockVM.searchQuery = "iPad"
        await mockVM.refresh()
        XCTAssertEqual(mockVM.selectedTypeID, 8)
        XCTAssertTrue(mockVM.items.allSatisfy { $0.typeID == 8 })
    }

    func testFetchDetailForEditingOnlyReturnsLatestRequestedRecord() async throws {
        let stub = MarketplaceRepositoryStub()
        let detailA = Self.makeDetail(id: "item-a", title: "Item A", typeID: 1)
        let detailB = Self.makeDetail(id: "item-b", title: "Item B", typeID: 2)
        stub.detailsByID = ["item-a": detailA, "item-b": detailB]
        stub.suspendDetailForItemID = "item-a"

        let vm = MarketplaceViewModel(repository: stub)

        let taskA = Task { try await vm.fetchDetailForEditing(itemID: "item-a") }
        await stub.waitForSuspendedDetail(itemID: "item-a")

        let resultB = try await vm.fetchDetailForEditing(itemID: "item-b")
        XCTAssertEqual(resultB?.id, "item-b")

        stub.resumeSuspendedDetail(itemID: "item-a", returning: detailA)
        let resultA = try await taskA.value
        XCTAssertNil(resultA)

        stub.suspendDetailForItemID = "item-a"
        let failingTaskA = Task { try await vm.fetchDetailForEditing(itemID: "item-a") }
        await stub.waitForSuspendedDetail(itemID: "item-a")

        let secondResultB = try await vm.fetchDetailForEditing(itemID: "item-b")
        XCTAssertEqual(secondResultB?.id, "item-b")

        stub.resumeSuspendedDetail(itemID: "item-a", throwing: MarketplaceStubError.unavailable)
        let staleFailureResult = try await failingTaskA.value
        XCTAssertNil(staleFailureResult)

        stub.suspendDetailForItemID = "item-a"
        let cancelledTaskA = Task { try await vm.fetchDetailForEditing(itemID: "item-a") }
        await stub.waitForSuspendedDetail(itemID: "item-a")
        vm.cancelPendingEditRequest()
        stub.resumeSuspendedDetail(itemID: "item-a", returning: detailA)
        let cancelledResult = try await cancelledTaskA.value
        XCTAssertNil(cancelledResult)
    }

    func testMockRepositoryCategoryFilterDoesNotLetTagsOverrideTypeID() async throws {
        let repository = MockMarketplaceRepository()
        let vm = MarketplaceViewModel(repository: repository)

        let phoneCategory = MarketplaceRemoteMapper.displayName(forType: 1)
        let bookCategory = MarketplaceRemoteMapper.displayName(forType: 8)
        let draft = MarketplaceDraft(
            title: "测试手机",
            price: 999,
            summary: "自用手机，附送保护壳",
            condition: phoneCategory,
            description: "自用手机，附送保护壳",
            location: "海珠校区",
            tags: [phoneCategory, bookCategory],
            typeID: 1,
            qq: "12345678",
            phone: nil,
            images: [UploadImageAsset(fileName: "phone.jpg", mimeType: "image/jpeg", data: Data([0xFF, 0xD8, 0xFF]))]
        )
        try await vm.publish(draft: draft)

        await vm.selectType(8)
        XCTAssertFalse(vm.items.contains { $0.title == "测试手机" })

        await vm.selectType(1)
        XCTAssertTrue(vm.items.contains { $0.title == "测试手机" })
    }

    func testAllMarketplaceActionsPersistThroughViewModel() async throws {
        let repository = MockMarketplaceRepository()
        let vm = MarketplaceViewModel(repository: repository)
        await vm.loadIfNeeded()

        let publishVM = PublishMarketplaceViewModel()
        publishVM.title = "机械键盘"
        publishVM.priceText = "128"
        publishVM.descriptionText = "九成新青轴键盘，宿舍自取"
        publishVM.selectedTypeID = 3
        publishVM.location = "海珠校区北苑"
        publishVM.qq = "12345678"
        publishVM.phone = "13800138000"
        publishVM.addImage(UploadImageAsset(fileName: "kb.jpg", mimeType: "image/jpeg", data: Data([0xFF, 0xD8, 0xFF])))

        let draft = try XCTUnwrap(publishVM.buildDraft())
        try await vm.publish(draft: draft)
        let published = try XCTUnwrap(vm.items.first { $0.title == "机械键盘" })
        XCTAssertEqual(published.typeID, 3)

        let detail = try await vm.fetchDetail(itemID: published.id)
        XCTAssertTrue(detail.ownedByCurrentUser)
        XCTAssertEqual(detail.qq, "12345678")

        let editVM = EditMarketplaceViewModel(detail: detail)
        editVM.title = "机械键盘（降价）"
        editVM.selectedTypeID = 4
        let updateDraft = try XCTUnwrap(editVM.buildDraft())
        try await vm.update(itemID: published.id, draft: updateDraft)

        let edited = try await vm.fetchDetail(itemID: published.id)
        XCTAssertEqual(edited.item.title, "机械键盘（降价）")
        XCTAssertEqual(edited.item.typeID, 4)

        XCTAssertTrue(MarketplaceProfileView.actions(for: .doing).contains(.offShelf))
        let offShelfState = try XCTUnwrap(MarketplaceProfileView.targetState(for: .offShelf))
        try await vm.updateState(itemID: published.id, state: offShelfState)
        var summary = try await vm.fetchMySummary()
        XCTAssertTrue(summary.off.contains { $0.id == published.id })

        XCTAssertTrue(MarketplaceProfileView.actions(for: .off).contains(.putBack))
        let putBackState = try XCTUnwrap(MarketplaceProfileView.targetState(for: .putBack))
        try await vm.updateState(itemID: published.id, state: putBackState)
        summary = try await vm.fetchMySummary()
        XCTAssertTrue(summary.doing.contains { $0.id == published.id })

        XCTAssertTrue(MarketplaceProfileView.actions(for: .doing).contains(.sold))
        let soldState = try XCTUnwrap(MarketplaceProfileView.targetState(for: .sold))
        try await vm.updateState(itemID: published.id, state: soldState)
        summary = try await vm.fetchMySummary()
        XCTAssertTrue(summary.sold.contains { $0.id == published.id })
    }

    func testCancelledSummaryRefreshKeepsCachedSummaryAndSetsNoError() async {
        let stub = MarketplaceRepositoryStub()
        let summary = MarketplacePersonalSummary(
            avatarURL: nil,
            nickname: "Seller",
            introduction: "Intro",
            doing: [Self.makeItem(id: "d1", title: "Lamp", typeID: 5)],
            sold: [],
            off: []
        )
        stub.summaryToReturn = summary
        let vm = MarketplaceViewModel(repository: stub)

        await vm.loadMySummary()
        XCTAssertEqual(vm.mySummary, summary)
        XCTAssertNil(vm.mySummaryErrorMessage)
        XCTAssertFalse(vm.isLoadingMySummary)

        stub.summaryToReturn = nil
        stub.summaryError = CancellationError()
        await vm.loadMySummary()
        XCTAssertEqual(vm.mySummary, summary)
        XCTAssertNil(vm.mySummaryErrorMessage)
        XCTAssertFalse(vm.isLoadingMySummary)

        stub.summaryError = URLError(.cancelled)
        await vm.loadMySummary()
        XCTAssertEqual(vm.mySummary, summary)
        XCTAssertNil(vm.mySummaryErrorMessage)

        stub.summaryError = MarketplaceStubError.unavailable
        await vm.loadMySummary()
        XCTAssertEqual(vm.mySummaryErrorMessage, MarketplaceStubError.unavailable.localizedDescription)
        XCTAssertFalse(vm.isLoadingMySummary)
    }

    private static func makeDetail(id: String, title: String, typeID: Int) -> MarketplaceDetail {
        MarketplaceDetail(
            item: makeItem(id: id, title: title, typeID: typeID),
            condition: "九成新",
            description: "Detail description",
            contactHint: "QQ: 123456",
            qq: "123456",
            phone: nil,
            sellerUsername: "demo",
            sellerNickname: "Seller",
            sellerCollege: nil,
            sellerMajor: nil,
            sellerGrade: nil,
            imageURLs: [],
            ownedByCurrentUser: true
        )
    }

    private static func makeItem(id: String, title: String, typeID: Int) -> MarketplaceItem {
        MarketplaceItem(
            id: id,
            title: title,
            price: 35,
            summary: "Summary",
            sellerName: "Seller",
            sellerAvatarURL: nil,
            authorId: nil,
            postedAt: "刚刚",
            location: "北区5栋",
            state: .selling,
            tags: [],
            previewImageURL: nil,
            typeID: typeID
        )
    }
}

private enum MarketplaceStubError: LocalizedError {
    case unavailable

    var errorDescription: String? {
        "Marketplace network failure"
    }
}

@MainActor
private final class MarketplaceRepositoryStub: MarketplaceRepository {
    enum RecordedCall: Equatable {
        case fetchItems(typeID: Int?)
        case searchItems(keyword: String, start: Int)
        case fetchItemDetail(itemID: String)
    }

    var shouldFail = false
    var summaryToReturn: MarketplacePersonalSummary?
    var summaryError: Error?
    var itemsToReturn: [MarketplaceItem] = []
    var searchItemsToReturn: [MarketplaceItem]?
    var detailsByID: [String: MarketplaceDetail] = [:]
    var suspendFetchAtCall: Int?
    var suspendSearchAtCall: Int?
    var suspendDetailForItemID: String?
    private(set) var recordedCalls: [RecordedCall] = []

    private var fetchCallCount = 0
    private var searchCallCount = 0
    private var suspendedContinuation: CheckedContinuation<[MarketplaceItem], Error>?
    private var waitContinuation: CheckedContinuation<Void, Never>?
    private var detailContinuations: [String: CheckedContinuation<MarketplaceDetail, Error>] = [:]
    private var detailWaitContinuations: [String: CheckedContinuation<Void, Never>] = [:]

    nonisolated deinit {}

    func resetCallTracking() {
        fetchCallCount = 0
        searchCallCount = 0
        recordedCalls = []
        searchItemsToReturn = nil
        suspendFetchAtCall = nil
        suspendSearchAtCall = nil
        suspendDetailForItemID = nil
        suspendedContinuation = nil
        waitContinuation = nil
        detailContinuations = [:]
        detailWaitContinuations = [:]
    }

    func waitForSuspendedCall() async {
        if suspendedContinuation != nil { return }
        await withCheckedContinuation { waitContinuation = $0 }
    }

    func resumeSuspendedCall(returning items: [MarketplaceItem]) {
        let continuation = suspendedContinuation
        suspendedContinuation = nil
        continuation?.resume(returning: items)
    }

    func resumeSuspendedCall(throwing error: Error) {
        let continuation = suspendedContinuation
        suspendedContinuation = nil
        continuation?.resume(throwing: error)
    }

    func waitForSuspendedDetail(itemID: String) async {
        if detailContinuations[itemID] != nil { return }
        await withCheckedContinuation { detailWaitContinuations[itemID] = $0 }
    }

    func resumeSuspendedDetail(itemID: String, returning detail: MarketplaceDetail) {
        let continuation = detailContinuations.removeValue(forKey: itemID)
        continuation?.resume(returning: detail)
    }

    func resumeSuspendedDetail(itemID: String, throwing error: Error) {
        let continuation = detailContinuations.removeValue(forKey: itemID)
        continuation?.resume(throwing: error)
    }

    func fetchItems(typeID: Int?) async throws -> [MarketplaceItem] {
        recordedCalls.append(.fetchItems(typeID: typeID))
        fetchCallCount += 1
        if fetchCallCount == suspendFetchAtCall {
            return try await withCheckedThrowingContinuation { continuation in
                suspendedContinuation = continuation
                waitContinuation?.resume()
                waitContinuation = nil
            }
        }
        if shouldFail { throw MarketplaceStubError.unavailable }
        return itemsToReturn
    }

    func searchItems(keyword: String, start: Int) async throws -> [MarketplaceItem] {
        recordedCalls.append(.searchItems(keyword: keyword, start: start))
        searchCallCount += 1
        if searchCallCount == suspendSearchAtCall {
            return try await withCheckedThrowingContinuation { continuation in
                suspendedContinuation = continuation
                waitContinuation?.resume()
                waitContinuation = nil
            }
        }
        if shouldFail { throw MarketplaceStubError.unavailable }
        return searchItemsToReturn ?? itemsToReturn
    }

    func fetchItemDetail(itemID: String) async throws -> MarketplaceDetail {
        recordedCalls.append(.fetchItemDetail(itemID: itemID))
        if suspendDetailForItemID == itemID {
            suspendDetailForItemID = nil
            return try await withCheckedThrowingContinuation { continuation in
                detailContinuations[itemID] = continuation
                detailWaitContinuations.removeValue(forKey: itemID)?.resume()
            }
        }
        if shouldFail { throw MarketplaceStubError.unavailable }
        if let detail = detailsByID[itemID] {
            return detail
        }
        throw MarketplaceStubError.unavailable
    }

    func fetchMySummary() async throws -> MarketplacePersonalSummary {
        if let summaryError { throw summaryError }
        if let summaryToReturn { return summaryToReturn }
        throw MarketplaceStubError.unavailable
    }

    func publishItem(draft: MarketplaceDraft) async throws {}
    func updateItem(itemID: String, draft: MarketplaceUpdateDraft) async throws {}
    func updateItemState(itemID: String, state: MarketplaceItemState) async throws {}
}
