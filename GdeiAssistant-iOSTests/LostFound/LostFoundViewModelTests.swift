import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class LostFoundViewModelTests: XCTestCase {

    func testInitialStateAndSynchronousReleaseWithoutCrash() {
        let vm = LostFoundViewModel(repository: MockLostFoundRepository())
        XCTAssertTrue(vm.items.isEmpty)
        XCTAssertFalse(vm.isLoading)
        XCTAssertNil(vm.errorMessage)
        XCTAssertEqual(vm.selectedLostTypeFilter, .all)
        XCTAssertNil(vm.selectedItemTypeID)
        XCTAssertTrue(vm.searchQuery.isEmpty)

        for _ in 0..<20 {
            var instance: LostFoundViewModel? = LostFoundViewModel(repository: MockLostFoundRepository())
            weak var weakInstance = instance
            instance = nil
            XCTAssertNil(weakInstance)
        }
    }

    func testCategoriesLostTypesAndStatesMatchBackendRanges() {
        let vm = LostFoundViewModel(repository: MockLostFoundRepository())

        XCTAssertEqual(vm.itemTypeOptions.map(\.id), Array(0...11))
        XCTAssertEqual(vm.itemTypeOptions.count, 12)
        XCTAssertTrue(vm.itemTypeOptions.allSatisfy { !$0.title.isEmpty })

        XCTAssertEqual(vm.lostTypeOptions, [.lost, .found])
        XCTAssertEqual(vm.lostTypeOptions.map(\.remoteValue), [0, 1])
        XCTAssertEqual(LostFoundListFilter.allCases, [.all, .lost, .found])

        let publishVM = PublishLostFoundViewModel()
        XCTAssertEqual(publishVM.itemTypeOptions.count, 12)
        XCTAssertEqual(publishVM.itemTypeOptions, vm.itemTypeOptions.map(\.title))

        XCTAssertEqual(LostFoundItemState.active.rawValue, 0)
        XCTAssertEqual(LostFoundItemState.resolved.rawValue, 1)
        XCTAssertEqual(LostFoundItemState.systemDeleted.rawValue, 2)
        XCTAssertEqual(LostFoundItemState.unknown.rawValue, -1)

        XCTAssertEqual(LostFoundProfileTab.allCases, [.lost, .found, .didFound])
        XCTAssertEqual(LostFoundProfileView.actions(for: .lost), [.edit, .markFound])
        XCTAssertEqual(LostFoundProfileView.actions(for: .found), [.edit, .markFound])
        XCTAssertEqual(LostFoundProfileView.actions(for: .didFound), [])
    }

    func testFiltersByLostTypeItemTypeAndSearchQuery() async {
        let stub = LostFoundRepositoryStub()
        stub.itemsToReturn = [
            Self.makeItem(id: "lf-1", title: "校园卡一张", type: .lost, itemTypeID: 1, location: "图书馆三楼"),
            Self.makeItem(id: "lf-2", title: "黑色折叠伞", type: .found, itemTypeID: 7, location: "第二教学楼"),
            Self.makeItem(id: "lf-3", title: "宿舍钥匙一串", type: .found, itemTypeID: 5, location: "体育馆看台")
        ]
        let vm = LostFoundViewModel(repository: stub)
        await vm.refresh()

        XCTAssertEqual(vm.filteredItems.map(\.id), ["lf-1", "lf-2", "lf-3"])
        XCTAssertEqual(vm.displayState, .content)

        vm.selectedLostTypeFilter = .lost
        XCTAssertEqual(vm.filteredItems.map(\.id), ["lf-1"])

        vm.selectedLostTypeFilter = .found
        XCTAssertEqual(vm.filteredItems.map(\.id), ["lf-2", "lf-3"])

        vm.selectedItemTypeID = 5
        XCTAssertEqual(vm.filteredItems.map(\.id), ["lf-3"])

        vm.selectedLostTypeFilter = .all
        vm.selectedItemTypeID = nil
        vm.searchQuery = "图书馆"
        XCTAssertEqual(vm.filteredItems.map(\.id), ["lf-1"])

        vm.searchQuery = "不存在的物品"
        XCTAssertTrue(vm.filteredItems.isEmpty)
        XCTAssertEqual(vm.displayState, .empty(isFiltered: true))

        vm.clearFilters()
        XCTAssertEqual(vm.filteredItems.count, 3)
        XCTAssertEqual(vm.displayState, .content)
    }

    func testFailedLoadShowsErrorStateNeverNoResultsAndCanRecover() async {
        let stub = LostFoundRepositoryStub()
        stub.shouldFail = true
        let vm = LostFoundViewModel(repository: stub)
        vm.selectedLostTypeFilter = .lost
        vm.searchQuery = "校园卡"

        await vm.refresh()
        XCTAssertEqual(vm.displayState, .error(LostFoundStubError.unavailable.localizedDescription))
        XCTAssertNotNil(vm.errorMessage)
        XCTAssertFalse(vm.isLoading)

        stub.shouldFail = false
        stub.itemsToReturn = []
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .empty(isFiltered: true))
        XCTAssertNil(vm.errorMessage)

        vm.clearFilters()
        XCTAssertEqual(vm.displayState, .empty(isFiltered: false))

        stub.itemsToReturn = [Self.makeItem(id: "lf-ok", title: "校园卡", type: .lost, itemTypeID: 1, location: "一饭")]
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertEqual(vm.filteredItems.map(\.id), ["lf-ok"])

        // When items are already loaded, filtering to an unmatched category and failing refresh
        // must show the error state with retry rather than "no matching items".
        vm.selectedItemTypeID = 5
        XCTAssertTrue(vm.filteredItems.isEmpty)
        XCTAssertEqual(vm.displayState, .empty(isFiltered: true))

        stub.shouldFail = true
        await vm.refresh()
        XCTAssertFalse(vm.items.isEmpty)
        XCTAssertTrue(vm.filteredItems.isEmpty)
        XCTAssertEqual(vm.displayState, .error(LostFoundStubError.unavailable.localizedDescription))

        stub.shouldFail = false
        stub.itemsToReturn = [Self.makeItem(id: "lf-key", title: "钥匙", type: .lost, itemTypeID: 5, location: "南苑")]
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertEqual(vm.filteredItems.map(\.id), ["lf-key"])
        XCTAssertNil(vm.errorMessage)
    }

    func testSearchMatchesFullDescriptionBeyondTruncatedSummary() async throws {
        let prefix = String(repeating: "在图书馆三楼自习室桌面附近遗失物品请同学帮忙留意一下", count: 3)
        let tailKeyword = "BLUEKEYCHAIN99"
        let longDescription = "\(prefix)\(tailKeyword)"
        XCTAssertGreaterThan(prefix.count, 56)

        let payload = """
        {
          "id": 101,
          "name": "蓝色钥匙扣",
          "description": "\(longDescription)",
          "location": "图书馆",
          "itemType": 5,
          "lostType": 0,
          "state": 0
        }
        """
        let dto = try JSONDecoder().decode(LostFoundItemDTO.self, from: Data(payload.utf8))
        let mapped = LostFoundRemoteMapper.mapItems(lostItems: [dto], foundItems: [])
        let item = try XCTUnwrap(mapped.first)

        XCTAssertLessThan(item.summary.count, longDescription.count)
        XCTAssertFalse(item.summary.contains(tailKeyword))
        XCTAssertEqual(item.fullDescription, longDescription)

        let stub = LostFoundRepositoryStub()
        stub.itemsToReturn = mapped
        let vm = LostFoundViewModel(repository: stub)
        await vm.refresh()

        vm.searchQuery = tailKeyword
        XCTAssertEqual(vm.filteredItems.map(\.id), ["101"])
        XCTAssertEqual(vm.displayState, .content)

        let mockVM = LostFoundViewModel(repository: MockLostFoundRepository())
        let publishVM = PublishLostFoundViewModel()
        publishVM.selectedType = .lost
        publishVM.selectedItemTypeID = 5
        publishVM.title = "长描述测试"
        publishVM.location = "教学楼"
        let mockTail = "TAILTOKEN88"
        publishVM.descriptionText = "\(String(repeating: "描述正文内容测试", count: 8))\(mockTail)"
        publishVM.qq = "123456"
        publishVM.addImage(UploadImageAsset(fileName: "a.jpg", mimeType: "image/jpeg", data: Data([0xFF, 0xD8, 0xFF])))
        let draft = try XCTUnwrap(publishVM.buildDraft())
        try await mockVM.publish(draft: draft)

        mockVM.searchQuery = mockTail
        XCTAssertTrue(mockVM.filteredItems.contains { $0.title == "长描述测试" })
    }

    func testFetchDetailForEditingOnlyReturnsLatestRequestedRecord() async throws {
        let stub = LostFoundRepositoryStub()
        let detailA = Self.makeDetail(id: "lf-a", title: "Post A")
        let detailB = Self.makeDetail(id: "lf-b", title: "Post B")
        stub.detailsByID = ["lf-a": detailA, "lf-b": detailB]
        stub.suspendDetailForItemID = "lf-a"

        let vm = LostFoundViewModel(repository: stub)

        let taskA = Task { try await vm.fetchDetailForEditing(itemID: "lf-a") }
        await stub.waitForSuspendedDetail(itemID: "lf-a")

        let resultB = try await vm.fetchDetailForEditing(itemID: "lf-b")
        XCTAssertEqual(resultB?.id, "lf-b")

        stub.resumeSuspendedDetail(itemID: "lf-a", returning: detailA)
        let resultA = try await taskA.value
        XCTAssertNil(resultA)

        stub.suspendDetailForItemID = "lf-a"
        let failingTaskA = Task { try await vm.fetchDetailForEditing(itemID: "lf-a") }
        await stub.waitForSuspendedDetail(itemID: "lf-a")

        let secondResultB = try await vm.fetchDetailForEditing(itemID: "lf-b")
        XCTAssertEqual(secondResultB?.id, "lf-b")

        stub.resumeSuspendedDetail(itemID: "lf-a", throwing: LostFoundStubError.unavailable)
        let staleFailureResult = try await failingTaskA.value
        XCTAssertNil(staleFailureResult)

        stub.suspendDetailForItemID = "lf-a"
        let cancelledTaskA = Task { try await vm.fetchDetailForEditing(itemID: "lf-a") }
        await stub.waitForSuspendedDetail(itemID: "lf-a")
        vm.cancelPendingEditRequest()
        stub.resumeSuspendedDetail(itemID: "lf-a", returning: detailA)
        let cancelledResult = try await cancelledTaskA.value
        XCTAssertNil(cancelledResult)
    }

    func testLatestRequestWinsWhenRefreshOverlapsInFlightLoad() async {
        let stub = LostFoundRepositoryStub()
        let staleItem = Self.makeItem(id: "stale", title: "旧数据", type: .lost, itemTypeID: 0, location: "南区")
        let freshItem = Self.makeItem(id: "fresh", title: "新数据", type: .found, itemTypeID: 1, location: "北区")
        stub.suspendFetchAtCall = 1
        stub.itemsToReturn = [freshItem]

        let vm = LostFoundViewModel(repository: stub)

        let firstTask = Task { await vm.refresh() }
        await stub.waitForSuspendedCall()

        await vm.refresh()
        XCTAssertEqual(vm.items.map(\.id), ["fresh"])
        XCTAssertFalse(vm.isLoading)

        stub.resumeSuspendedCall(returning: [staleItem])
        await firstTask.value

        XCTAssertEqual(vm.items.map(\.id), ["fresh"])
        XCTAssertNil(vm.errorMessage)
        XCTAssertFalse(vm.isLoading)

        stub.resetCallTracking()
        stub.suspendFetchAtCall = 1
        let newerItem = Self.makeItem(id: "newer", title: "最新数据", type: .found, itemTypeID: 4, location: "图书馆")
        stub.itemsToReturn = [newerItem]

        let failingStaleTask = Task { await vm.refresh() }
        await stub.waitForSuspendedCall()

        await vm.refresh()
        XCTAssertEqual(vm.items.map(\.id), ["newer"])

        stub.resumeSuspendedCall(throwing: LostFoundStubError.unavailable)
        await failingStaleTask.value

        XCTAssertEqual(vm.items.map(\.id), ["newer"])
        XCTAssertNil(vm.errorMessage)
        XCTAssertFalse(vm.isLoading)
    }

    func testAllLostFoundActionsPersistThroughViewModel() async throws {
        let repository = MockLostFoundRepository()
        let vm = LostFoundViewModel(repository: repository)
        await vm.loadIfNeeded()

        let publishVM = PublishLostFoundViewModel()
        publishVM.selectedType = .found
        publishVM.selectedItemTypeID = 1
        publishVM.title = "捡到一张校园卡"
        publishVM.location = "图书馆三楼自习区"
        publishVM.descriptionText = "蓝色卡套，已交至前台"
        publishVM.wechat = "gdei_helper"
        publishVM.addImage(UploadImageAsset(fileName: "card.jpg", mimeType: "image/jpeg", data: Data([0xFF, 0xD8, 0xFF])))

        let draft = try XCTUnwrap(publishVM.buildDraft())
        try await vm.publish(draft: draft)
        let published = try XCTUnwrap(vm.items.first { $0.title == "捡到一张校园卡" })
        XCTAssertEqual(published.type, .found)
        XCTAssertEqual(published.itemTypeID, 1)

        let detail = try await vm.fetchDetail(itemID: published.id)
        XCTAssertEqual(detail.wechat, "gdei_helper")

        let editVM = EditLostFoundViewModel(detail: detail)
        editVM.selectedType = .lost
        editVM.selectedItemTypeID = 5
        editVM.title = "寻物：宿舍钥匙"
        let updateDraft = try XCTUnwrap(editVM.buildDraft())
        try await vm.update(itemID: published.id, draft: updateDraft)

        let edited = try await vm.fetchDetail(itemID: published.id)
        XCTAssertEqual(edited.item.type, .lost)
        XCTAssertEqual(edited.item.itemTypeID, 5)
        XCTAssertEqual(edited.item.title, "寻物：宿舍钥匙")

        var summary = try await vm.fetchMySummary()
        XCTAssertTrue(summary.lost.contains { $0.id == published.id })

        try await vm.markDidFound(itemID: published.id)
        summary = try await vm.fetchMySummary()
        XCTAssertTrue(summary.didFound.contains { $0.id == published.id })
        XCTAssertFalse(vm.items.contains { $0.id == published.id })
    }

    func testCancelledSummaryRefreshKeepsCachedSummaryAndSetsNoError() async {
        let stub = LostFoundRepositoryStub()
        let summary = LostFoundPersonalSummary(
            avatarURL: nil,
            nickname: "Owner",
            introduction: "Intro",
            lost: [Self.makeItem(id: "l1", title: "Card", type: .lost, itemTypeID: 1, location: "图书馆")],
            found: [],
            didFound: []
        )
        stub.summaryToReturn = summary
        let vm = LostFoundViewModel(repository: stub)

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

        stub.summaryError = LostFoundStubError.unavailable
        await vm.loadMySummary()
        XCTAssertEqual(vm.mySummaryErrorMessage, LostFoundStubError.unavailable.localizedDescription)
        XCTAssertFalse(vm.isLoadingMySummary)
    }

    private static func makeItem(
        id: String,
        title: String,
        type: LostFoundType,
        itemTypeID: Int,
        location: String
    ) -> LostFoundItem {
        LostFoundItem(
            id: id,
            title: title,
            type: type,
            itemTypeID: itemTypeID,
            summary: "详细描述",
            location: location,
            createdAt: "今天 10:12",
            state: .active,
            previewImageURL: nil
        )
    }

    private static func makeDetail(id: String, title: String) -> LostFoundDetail {
        LostFoundDetail(
            item: makeItem(id: id, title: title, type: .lost, itemTypeID: 1, location: "图书馆"),
            description: "完整失物描述",
            contactHint: "QQ: 123456",
            qq: "123456",
            wechat: nil,
            phone: nil,
            statusText: "寻找中",
            ownerUsername: "demo",
            ownerNickname: "Demo",
            ownerAvatarURL: nil,
            authorId: nil,
            imageURLs: []
        )
    }
}

private enum LostFoundStubError: LocalizedError {
    case unavailable

    var errorDescription: String? {
        "Lost & Found network failure"
    }
}

@MainActor
private final class LostFoundRepositoryStub: LostFoundRepository {
    var shouldFail = false
    var summaryToReturn: LostFoundPersonalSummary?
    var summaryError: Error?
    var itemsToReturn: [LostFoundItem] = []
    var detailsByID: [String: LostFoundDetail] = [:]
    var suspendFetchAtCall: Int?
    var suspendDetailForItemID: String?

    private var fetchCallCount = 0
    private var suspendedContinuation: CheckedContinuation<[LostFoundItem], Error>?
    private var waitContinuation: CheckedContinuation<Void, Never>?
    private var detailContinuations: [String: CheckedContinuation<LostFoundDetail, Error>] = [:]
    private var detailWaitContinuations: [String: CheckedContinuation<Void, Never>] = [:]

    nonisolated deinit {}

    func resetCallTracking() {
        fetchCallCount = 0
        suspendFetchAtCall = nil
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

    func resumeSuspendedCall(returning items: [LostFoundItem]) {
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

    func resumeSuspendedDetail(itemID: String, returning detail: LostFoundDetail) {
        let continuation = detailContinuations.removeValue(forKey: itemID)
        continuation?.resume(returning: detail)
    }

    func resumeSuspendedDetail(itemID: String, throwing error: Error) {
        let continuation = detailContinuations.removeValue(forKey: itemID)
        continuation?.resume(throwing: error)
    }

    func fetchItems() async throws -> [LostFoundItem] {
        fetchCallCount += 1
        if fetchCallCount == suspendFetchAtCall {
            return try await withCheckedThrowingContinuation { continuation in
                suspendedContinuation = continuation
                waitContinuation?.resume()
                waitContinuation = nil
            }
        }
        if shouldFail { throw LostFoundStubError.unavailable }
        return itemsToReturn
    }

    func fetchDetail(itemID: String) async throws -> LostFoundDetail {
        if suspendDetailForItemID == itemID {
            suspendDetailForItemID = nil
            return try await withCheckedThrowingContinuation { continuation in
                detailContinuations[itemID] = continuation
                detailWaitContinuations.removeValue(forKey: itemID)?.resume()
            }
        }
        if shouldFail { throw LostFoundStubError.unavailable }
        if let detail = detailsByID[itemID] {
            return detail
        }
        throw LostFoundStubError.unavailable
    }

    func fetchMySummary() async throws -> LostFoundPersonalSummary {
        if let summaryError { throw summaryError }
        if let summaryToReturn { return summaryToReturn }
        throw LostFoundStubError.unavailable
    }

    func publish(draft: LostFoundDraft) async throws {}
    func update(itemID: String, draft: LostFoundUpdateDraft) async throws {}
    func markDidFound(itemID: String) async throws {}
}
