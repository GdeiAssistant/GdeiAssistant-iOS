import Foundation

enum LostFoundType: String, Codable, CaseIterable {
    case lost
    case found

    nonisolated var displayName: String {
        switch self {
        case .lost:
            return localizedString("lostFound.type.lost")
        case .found:
            return localizedString("lostFound.type.found")
        }
    }

    nonisolated var remoteValue: Int {
        switch self {
        case .lost:
            return 0
        case .found:
            return 1
        }
    }
}

enum LostFoundItemState: Int, Codable, Hashable {
    case unknown = -1
    case active = 0
    case resolved = 1
    case systemDeleted = 2

    var title: String {
        switch self {
        case .active:
            return localizedString("lostFound.state.active")
        case .resolved:
            return localizedString("lostFound.state.resolved")
        case .unknown:
            return localizedString("common.notProvided")
        case .systemDeleted:
            return localizedString("lostFound.state.systemDeleted")
        }
    }
}

enum LostFoundListFilter: String, CaseIterable, Identifiable, Hashable {
    case all
    case lost
    case found

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all:
            return localizedString("lostFound.filter.all")
        case .lost:
            return LostFoundType.lost.displayName
        case .found:
            return LostFoundType.found.displayName
        }
    }

    var lostType: LostFoundType? {
        switch self {
        case .all:
            return nil
        case .lost:
            return .lost
        case .found:
            return .found
        }
    }
}

struct LostFoundItem: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let type: LostFoundType
    let itemTypeID: Int
    let summary: String
    let location: String
    let createdAt: String
    let state: LostFoundItemState
    let previewImageURL: String?
    var fullDescription: String? = nil

    func itemTypeDisplayName() -> String {
        LostFoundRemoteMapper.displayName(forItemType: itemTypeID)
    }
}

struct LostFoundDetail: Codable, Identifiable, Hashable {
    var id: String { item.id }

    let item: LostFoundItem
    let description: String
    let contactHint: String
    let qq: String?
    let wechat: String?
    let phone: String?
    let statusText: String
    let ownerUsername: String?
    let ownerNickname: String?
    let ownerAvatarURL: String?
    /// Public social UUID of the publisher when backend provides it.
    let authorId: String?
    let imageURLs: [String]
}

struct LostFoundPersonalSummary: Codable, Hashable {
    let avatarURL: String?
    let nickname: String
    let introduction: String
    let lost: [LostFoundItem]
    let found: [LostFoundItem]
    let didFound: [LostFoundItem]
}

struct LostFoundDraft: Codable {
    let title: String
    let type: LostFoundType
    let itemTypeID: Int
    let summary: String
    let description: String
    let location: String
    let contactHint: String
    let qq: String?
    let wechat: String?
    let phone: String?
    let images: [UploadImageAsset]
}

struct LostFoundUpdateDraft: Codable {
    let title: String
    let type: LostFoundType
    let itemTypeID: Int
    let description: String
    let location: String
    let qq: String?
    let wechat: String?
    let phone: String?
}
