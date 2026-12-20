#if DEBUG
import Foundation

@MainActor
final class MockAuthRepository: AuthRepository {
    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    private let validUsername = "gdeiassistant"
    private let validPassword = "gdeiassistant"

    func login(request: LoginRequest) async throws -> LoginResponse {
        try await Task.sleep(nanoseconds: 500_000_000)

        let username = request.username.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = request.password.trimmingCharacters(in: .whitespacesAndNewlines)

        let isAllWeeksAccount = username == MockAllWeeksAccount.username
        guard username == validUsername || isAllWeeksAccount, password == validPassword else {
            throw NetworkError.server(code: 40001, message: localizedString("auth.invalidCredentials"))
        }

        MockAllWeeksAccount.isSignedIn = isAllWeeksAccount
        return MockFactory.makeLoginResponse(username: username)
    }

    func logout() async throws {
        try await Task.sleep(nanoseconds: 200_000_000)
        MockAllWeeksAccount.isSignedIn = false
    }

    func fetchProfile() async throws -> UserProfile {
        try await Task.sleep(nanoseconds: 350_000_000)
        return MockFactory.makeUserProfile()
    }
}
#endif
