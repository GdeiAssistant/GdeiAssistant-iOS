#if DEBUG
import Foundation

@MainActor
final class MockAuthRepository: AuthRepository {
    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    func fetchSchools() async throws -> [LoginSchool] {
        MockLoginSchools.catalogue
    }

    func login(request: LoginRequest) async throws -> LoginResponse {
        try await Task.sleep(nanoseconds: 500_000_000)

        let username = request.username.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = request.password.trimmingCharacters(in: .whitespacesAndNewlines)

        let isAllWeeksAccount = username == MockAllWeeksAccount.username
        let validAccount: Bool
        if let id = request.schoolId {
            guard MockLoginSchools.catalogue.contains(where: { $0.id == id }) else {
                throw NetworkError.contract(statusCode: 400, message: "", errorCode: "SCHOOL_NOT_AVAILABLE")
            }
            validAccount = id == MockLoginSchools.second.id && username == MockLoginSchools.username
        } else {
            validAccount = username == MockLoginSchools.defaultUsername || isAllWeeksAccount
        }
        guard validAccount, password == MockLoginSchools.password else {
            throw NetworkError.server(code: 40001, message: localizedString("auth.invalidCredentials"))
        }

        MockAllWeeksAccount.isSignedIn = isAllWeeksAccount || request.schoolId != nil
        return MockFactory.makeLoginResponse(username: username)
    }

    func logout() async throws {
        try await Task.sleep(nanoseconds: 200_000_000)
        MockAllWeeksAccount.isSignedIn = false
    }

    func fetchProfile(school: SchoolAccess = .gdei) async throws -> UserProfile {
        try await Task.sleep(nanoseconds: 350_000_000)
        guard !school.isDefault else { return MockFactory.makeUserProfile() }
        // A restored adapter session also has no server-defined current week.
        MockAllWeeksAccount.isSignedIn = true
        return MockLoginSchools.profile
    }
}
#endif
