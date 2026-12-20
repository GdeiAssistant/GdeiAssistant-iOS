import Foundation
import Combine

enum AuthManagerError: LocalizedError {
    case repositoryNotConfigured

    var errorDescription: String? {
        switch self {
        case .repositoryNotConfigured:
            return localizedString("auth.repositoryNotConfigured")
        }
    }
}

@MainActor
final class AuthManager: ObservableObject {
    private let tokenStorage: TokenStorage
    private let sessionState: SessionState

    private var authRepository: (any AuthRepository)?
    private var dataSourceModeProvider: (() -> DataSourceMode)?
    private var onSessionEnded: (() -> Void)?
    private var cachedSession: StoredSession?

    init(tokenStorage: TokenStorage, sessionState: SessionState) {
        self.tokenStorage = tokenStorage
        self.sessionState = sessionState
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    func configure(
        repository: any AuthRepository,
        dataSourceModeProvider: @escaping () -> DataSourceMode,
        onSessionEnded: (() -> Void)? = nil
    ) {
        authRepository = repository
        self.dataSourceModeProvider = dataSourceModeProvider
        self.onSessionEnded = onSessionEnded
    }

    var currentDataSourceMode: DataSourceMode {
        dataSourceModeProvider?() ?? .remote
    }

    var hasNonDefaultSchool: Bool {
        currentSession()?.school.isDefault == false
    }

    func currentToken() -> String? {
        currentSession()?.token
    }

    private func currentSession() -> StoredSession? {
        if let cachedSession { return cachedSession }
        guard let value = try? tokenStorage.loadToken() else { return nil }
        cachedSession = try? StoredSession.decode(value)
        return cachedSession
    }

    func fetchSchools() async throws -> [LoginSchool] {
        guard let authRepository else { throw AuthManagerError.repositoryNotConfigured }
        return try await authRepository.fetchSchools()
    }

    func restoreSession() async {
        sessionState.beginRestoringSession()
        defer { sessionState.isRestoringSession = false }

        guard let session = currentSession(), !session.token.isEmpty else {
            sessionState.markLoggedOut()
            return
        }

        guard let repository = authRepository else {
            sessionState.markLoggedOut()
            return
        }

        do {
            let profile = try await repository.fetchProfile(school: session.school)
            guard cachedSession?.token == session.token else { return }
            sessionState.markLoggedIn(user: profile, school: session.school)
        } catch {
            guard cachedSession?.token == session.token else { return }
            if case NetworkError.unauthorized = error {
                handleUnauthorized()
            } else {
                sessionState.markLoggedOut(
                    message: (error as? LocalizedError)?.errorDescription ?? localizedString("auth.restoreFailed")
                )
            }
        }
    }

    @discardableResult
    func login(
        username: String,
        password: String,
        school: SchoolAccess = .gdei,
        consentMetadata: CampusCredentialConsentMetadata? = nil
    ) async throws -> UserProfile {
        guard let repository = authRepository else {
            throw AuthManagerError.repositoryNotConfigured
        }

        let request = LoginRequest(
            username: username, password: password, school: school, consentMetadata: consentMetadata
        )
        let response = try await repository.login(request: request)
        let session = StoredSession(token: response.token, school: school)
        try tokenStorage.saveToken(session.encoded())
        cachedSession = session

        do {
            let profile = try await repository.fetchProfile(school: school)
            guard cachedSession?.token == session.token else { throw CancellationError() }
            sessionState.markLoggedIn(user: profile, school: school)
            return profile
        } catch {
            if cachedSession?.token == session.token { clearToken() }
            throw error
        }
    }

    func logout() async {
        if let repository = authRepository {
            try? await repository.logout()
        }
        clearToken()
        sessionState.markLoggedOut()
    }

    func clearToken() {
        try? tokenStorage.deleteToken()
        cachedSession = nil
        onSessionEnded?()
    }

    func handleUnauthorized() {
        clearToken()
        sessionState.markLoggedOut(message: localizedString("auth.sessionExpired"))
    }
}
