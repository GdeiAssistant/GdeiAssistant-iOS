import Foundation

/// Module codes of the moderation queue.
enum ReportModule: String {
    case topic
    case secret
    case express
    case marketplace
    case lostFound = "lostandfound"
    case photograph
    case delivery
    case dating
    /// An account; the target is its public id.
    case social
}

enum ReportReason: String, CaseIterable, Identifiable {
    case spam
    case abuse
    case sexual
    case fraud
    case privacy
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .spam: return localizedString("report.reason.spam")
        case .abuse: return localizedString("report.reason.abuse")
        case .sexual: return localizedString("report.reason.sexual")
        case .fraud: return localizedString("report.reason.fraud")
        case .privacy: return localizedString("report.reason.privacy")
        case .other: return localizedString("report.reason.other")
        }
    }
}

struct ContentReport: Encodable, Equatable {
    static let detailLimit = 300

    let module: String
    let targetId: String
    let reason: String
    let detail: String

    init(module: ReportModule, targetID: String, reason: ReportReason, detail: String) {
        self.module = module.rawValue
        self.targetId = targetID
        self.reason = reason.rawValue
        self.detail = String(detail.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.detailLimit))
    }
}
