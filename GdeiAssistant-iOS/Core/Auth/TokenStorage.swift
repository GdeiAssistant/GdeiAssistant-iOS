import Foundation

protocol TokenStorage {
    func saveToken(_ token: String) throws
    func loadToken() throws -> String?
    func deleteToken() throws
}

final class InMemoryTokenStorage: TokenStorage {
    private var token: String?

    func saveToken(_ token: String) throws {
        self.token = token
    }

    func loadToken() throws -> String? {
        token
    }

    func deleteToken() throws {
        token = nil
    }
}

/// Keep the school and bearer in one Keychain item. Existing bare JWTs belong to GDEI.
struct StoredSession: Codable {
    let token: String
    let school: SchoolAccess

    func encoded() throws -> String {
        if school.isDefault { return token }
        return String(decoding: try JSONEncoder().encode(self), as: UTF8.self)
    }

    static func decode(_ value: String) throws -> StoredSession {
        guard value.hasPrefix("{") else { return StoredSession(token: value, school: .gdei) }
        return try JSONDecoder().decode(StoredSession.self, from: Data(value.utf8))
    }
}
