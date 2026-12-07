#if DEBUG
import Foundation

@MainActor
final class MockMarketplaceRepository: MarketplaceRepository {
    private var items = MockFactory.makeMarketplaceItems()
    private var detailsByID = MockFactory.makeMarketplaceDetailsByID()

    init() {
        seedPersonalItemsIfNeeded()
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    func fetchItems(typeID: Int?) async throws -> [MarketplaceItem] {
        try await Task.sleep(nanoseconds: 220_000_000)
        guard let typeID else {
            return items
        }
        let typeName = MarketplaceRemoteMapper.displayName(forType: typeID)
        return items.filter { item in
            if let itemTypeID = item.typeID {
                return itemTypeID == typeID
            }
            return item.tags.contains(typeName)
        }
    }

    func searchItems(keyword: String, start: Int) async throws -> [MarketplaceItem] {
        try await Task.sleep(nanoseconds: 200_000_000)
        let query = keyword.lowercased()
        return items.filter { $0.title.lowercased().contains(query) || $0.summary.lowercased().contains(query) }
    }

    func fetchItemDetail(itemID: String) async throws -> MarketplaceDetail {
        try await Task.sleep(nanoseconds: 160_000_000)

        guard let detail = detailsByID[itemID] else {
            throw NetworkError.server(code: 404, message: localizedString("marketplace.itemNotFound"))
        }

        var visible = detail
        visible.ownedByCurrentUser = detail.sellerUsername == MockSeedData.demoProfile.username
        return visible
    }

    func fetchMySummary() async throws -> MarketplacePersonalSummary {
        try await Task.sleep(nanoseconds: 180_000_000)
        seedPersonalItemsIfNeeded()
        let doing = detailsByID.values
            .filter { $0.sellerUsername == MockSeedData.demoProfile.username && $0.item.state == .selling }
            .map(\.item)
            .sorted { $0.postedAt > $1.postedAt }
        let sold = detailsByID.values
            .filter { $0.sellerUsername == MockSeedData.demoProfile.username && $0.item.state == .sold }
            .map(\.item)
            .sorted { $0.postedAt > $1.postedAt }
        let off = detailsByID.values
            .filter { $0.sellerUsername == MockSeedData.demoProfile.username && $0.item.state == .offShelf }
            .map(\.item)
            .sorted { $0.postedAt > $1.postedAt }

        return MarketplacePersonalSummary(
            avatarURL: MockSeedData.demoProfile.avatarURL,
            nickname: MockSeedData.demoProfile.nickname,
            introduction: MockSeedData.demoProfile.bio,
            doing: doing,
            sold: sold,
            off: off
        )
    }

    func publishItem(draft: MarketplaceDraft) async throws {
        try await Task.sleep(nanoseconds: 220_000_000)

        guard !draft.images.isEmpty else {
            throw NetworkError.server(code: 400, message: localizedString("marketplace.imageEmpty"))
        }

        let itemID = "market_\(UUID().uuidString)"
        let newItem = MarketplaceItem(
            id: itemID,
            title: draft.title,
            price: draft.price,
            summary: draft.summary,
            sellerName: MockSeedData.demoProfile.nickname,
            sellerAvatarURL: MockSeedData.demoProfile.avatarURL,
            authorId: "user-demo-0001",
            postedAt: "刚刚",
            location: draft.location,
            state: .selling,
            tags: draft.tags,
            previewImageURL: nil,
            typeID: draft.typeID
        )
        let contactHintParts = contactHintParts(qq: draft.qq, phone: draft.phone)
        let newDetail = MarketplaceDetail(
            item: newItem,
            condition: draft.condition,
            description: draft.description,
            contactHint: contactHintParts.joined(separator: " / "),
            qq: draft.qq,
            phone: draft.phone,
            sellerUsername: MockSeedData.demoProfile.username,
            sellerNickname: MockSeedData.demoProfile.nickname,
            sellerCollege: MockSeedData.demoProfile.college,
            sellerMajor: MockSeedData.demoProfile.major,
            sellerGrade: MockSeedData.demoProfile.grade,
            imageURLs: []
        )

        items.insert(newItem, at: 0)
        detailsByID[itemID] = newDetail
    }

    func updateItem(itemID: String, draft: MarketplaceUpdateDraft) async throws {
        guard let detail = detailsByID[itemID] else {
            throw NetworkError.server(code: 404, message: localizedString("marketplace.itemNotFound"))
        }
        let contactHintParts = contactHintParts(qq: draft.qq, phone: draft.phone)
        let category = MarketplaceRemoteMapper.displayName(forType: draft.typeID)
        let updatedItem = detail.item.with(
            title: draft.title,
            price: draft.price,
            summary: RemoteMapperSupport.truncated(draft.description, limit: 28),
            postedAt: "刚刚修改",
            location: draft.location,
            tags: [category],
            typeID: draft.typeID
        )
        detailsByID[itemID] = detail.with(
            item: updatedItem,
            condition: category,
            description: draft.description,
            contactHint: contactHintParts.joined(separator: " / "),
            qq: .some(draft.qq),
            phone: .some(draft.phone)
        )
        syncItem(updatedItem)
    }

    func updateItemState(itemID: String, state: MarketplaceItemState) async throws {
        guard let detail = detailsByID[itemID] else {
            throw NetworkError.server(code: 404, message: localizedString("marketplace.itemNotFound"))
        }

        let updatedItem = detail.item.with(state: state)
        detailsByID[itemID] = detail.with(item: updatedItem)
        syncItem(updatedItem)
    }

    private func syncItem(_ item: MarketplaceItem) {
        items.removeAll { $0.id == item.id }
        if item.state == .selling {
            items.insert(item, at: 0)
        }
    }

    private func contactHintParts(qq: String, phone: String?) -> [String] {
        [
            qq.isEmpty ? nil : localizedString("marketplace.contactQQPrefix") + qq,
            phone.flatMap { value in
                value.isEmpty ? nil : localizedString("marketplace.contactPhonePrefix") + value
            }
        ].compactMap { $0 }
    }

    private func seedPersonalItemsIfNeeded() {
        guard detailsByID["market_personal_off_001"] == nil else { return }

        let offShelfItem = MarketplaceItem(
            id: "market_personal_off_001",
            title: "英语四级真题集",
            price: 16,
            summary: "课后整理的真题册，先临时下架整理中。",
            sellerName: MockSeedData.demoProfile.nickname,
            sellerAvatarURL: MockSeedData.demoProfile.avatarURL,
            authorId: "user-demo-0001",
            postedAt: "昨天 21:10",
            location: "海珠校区教学楼",
            state: .offShelf,
            tags: ["图书教材"],
            previewImageURL: "https://example.com/market/cet-preview.png",
            typeID: 8
        )
        let soldItem = MarketplaceItem(
            id: "market_personal_sold_001",
            title: "宿舍收纳置物架",
            price: 22,
            summary: "已完成交易，保留在个人中心记录。",
            sellerName: MockSeedData.demoProfile.nickname,
            sellerAvatarURL: MockSeedData.demoProfile.avatarURL,
            authorId: "user-demo-0001",
            postedAt: "前天 16:42",
            location: "南苑宿舍区",
            state: .sold,
            tags: ["生活娱乐"],
            previewImageURL: "https://example.com/market/rack-preview.png",
            typeID: 10
        )

        detailsByID[offShelfItem.id] = MarketplaceDetail(
            item: offShelfItem,
            condition: "图书教材",
            description: "四六级复习资料整理完成后会重新上架，当前先在个人中心保留记录。",
            contactHint: localizedString("marketplace.contactQQPrefix") + "231245678",
            qq: "231245678",
            phone: nil,
            sellerUsername: MockSeedData.demoProfile.username,
            sellerNickname: MockSeedData.demoProfile.nickname,
            sellerCollege: MockSeedData.demoProfile.college,
            sellerMajor: MockSeedData.demoProfile.major,
            sellerGrade: MockSeedData.demoProfile.grade,
            imageURLs: ["https://example.com/market/cet-1.png"]
        )
        detailsByID[soldItem.id] = MarketplaceDetail(
            item: soldItem,
            condition: "生活娱乐",
            description: "已与同学完成交易，这里仅保留成交记录。",
            contactHint: localizedString("marketplace.contactQQPrefix") + "231245678",
            qq: "231245678",
            phone: nil,
            sellerUsername: MockSeedData.demoProfile.username,
            sellerNickname: MockSeedData.demoProfile.nickname,
            sellerCollege: MockSeedData.demoProfile.college,
            sellerMajor: MockSeedData.demoProfile.major,
            sellerGrade: MockSeedData.demoProfile.grade,
            imageURLs: ["https://example.com/market/rack-1.png"]
        )
    }
}
#endif
