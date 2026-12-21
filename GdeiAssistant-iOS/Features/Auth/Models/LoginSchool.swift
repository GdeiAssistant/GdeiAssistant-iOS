import Foundation

struct SchoolAccess: Codable, Equatable {
    let id: String
    let capabilities: Set<String>

    static let gdei = SchoolAccess(id: "gdei", capabilities: ["academic", "card"])
    var isDefault: Bool { id == Self.gdei.id }
    var loginID: String? { isDefault ? nil : id }

    func allows(_ destination: AppDestination) -> Bool {
        if isDefault { return true }
        switch destination {
        case .grade, .schedule:
            return capabilities.contains("academic")
        case .marketplace, .delivery, .lostFound, .secret, .dating, .express, .topic, .photograph:
            return true
        default:
            // Legacy campus services and new destinations require explicit adapter support.
            return false
        }
    }
}

struct LoginSchool: Identifiable, Equatable {
    let access: SchoolAccess
    let name: String
    let experimental: Bool

    var id: String { access.id }
    var displayName: String {
        experimental ? name + " · " + localizedString("login.school.experimental") : name
    }
}
