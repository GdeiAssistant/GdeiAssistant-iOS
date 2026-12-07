import Foundation

/// Where a home checklist row should navigate when tapped.
enum HomeChecklistRoute: String, Hashable {
    case delivery
    case interaction
    case systemNotice
}

/// Visual status dot colour for a checklist row in the v4 home design.
enum HomeChecklistDotStatus: Equatable {
    case kapok
    case amber
    case jade
}

/// One row of the home checklist. Counts are always real: a missing or failed
/// source contributes nothing, so the section never invents work.
struct HomeChecklistItem: Identifiable, Equatable {
    enum Kind: String, CaseIterable, Equatable {
        case delivery
        case interaction
        case service
        case announcement
    }

    let kind: Kind
    let count: Int

    var id: String { kind.rawValue }

    var titleKey: String {
        switch kind {
        case .delivery: return "home.todoDelivery"
        case .interaction: return "home.todoInteraction"
        case .service: return "home.todoService"
        case .announcement: return "home.todoAnnouncements"
        }
    }

    var tagKey: String {
        switch kind {
        case .delivery: return "home.todoTagDelivery"
        case .interaction, .service: return "home.todoTagMessage"
        case .announcement: return "home.todoTagNotice"
        }
    }

    var countKey: String {
        kind == .delivery ? "home.todoDeliveryMeta" : "home.todoUnread"
    }

    var route: HomeChecklistRoute {
        switch kind {
        case .delivery: return .delivery
        case .interaction: return .interaction
        case .service, .announcement: return .systemNotice
        }
    }

    var dotStatus: HomeChecklistDotStatus {
        switch kind {
        case .delivery: return .jade
        case .interaction: return .kapok
        case .service, .announcement: return .amber
        }
    }

    func title(localize: (String) -> String = { localizedString($0) }) -> String {
        localize(titleKey)
    }

    func tag(localize: (String) -> String = { localizedString($0) }) -> String {
        localize(tagKey)
    }

    func meta(localize: (String) -> String = { localizedString($0) }) -> String {
        String(format: localize(countKey), count)
    }
}

/// Optional counts from independent sources. `nil` means "not available"
/// (not requested or the request failed) and is treated as zero.
struct HomeChecklistInput: Equatable {
    var deliveryPending: Int?
    var interactionUnread: Int?
    var serviceUnread: Int?
    var announcementUnread: Int?

    init(
        deliveryPending: Int? = nil,
        interactionUnread: Int? = nil,
        serviceUnread: Int? = nil,
        announcementUnread: Int? = nil
    ) {
        self.deliveryPending = deliveryPending
        self.interactionUnread = interactionUnread
        self.serviceUnread = serviceUnread
        self.announcementUnread = announcementUnread
    }
}

enum HomeChecklist {
    /// The home checklist shows at most four rows.
    static let maximumItems = 4

    static func items(
        input: HomeChecklistInput,
        localize: (String) -> String = { localizedString($0) }
    ) -> [HomeChecklistItem] {
        let rows: [(HomeChecklistItem.Kind, Int?)] = [
            (.delivery, input.deliveryPending),
            (.interaction, input.interactionUnread),
            (.service, input.serviceUnread),
            (.announcement, input.announcementUnread)
        ]

        return rows.compactMap { row in
            guard let count = validCount(row.1), count > 0 else { return nil }
            return HomeChecklistItem(kind: row.0, count: count)
        }
        .prefix(maximumItems)
        .map { $0 }
    }

    /// Pending parcel errands are orders still waiting (0) or in progress (1),
    /// whether they were published by the reader or accepted by them.
    static func pendingDeliveryCount(in summary: DeliveryMineSummary) -> Int {
        (summary.published + summary.accepted).reduce(into: 0) { count, order in
            if order.state == .pending || order.state == .delivering {
                count += 1
            }
        }
    }

    static func countText(
        for count: Int,
        localize: (String) -> String = { localizedString($0) }
    ) -> String {
        if count == 1 {
            return localize("home.todoCount.one")
        }
        return String(format: localize("home.todoCount"), count)
    }

    private static func validCount(_ value: Int?) -> Int? {
        guard let value, value > 0 else { return nil }
        return value
    }
}
