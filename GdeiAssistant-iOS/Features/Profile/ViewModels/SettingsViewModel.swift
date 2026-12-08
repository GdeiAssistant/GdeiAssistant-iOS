import Foundation
import Combine

enum SettingsMenuEntry: String, CaseIterable, Identifiable {
    case appearance
    case privacy
    case campusCredential
    case bindPhone
    case bindEmail
    case loginRecord
    case downloadData
    case feedback
    case deleteAccount

    var id: String { rawValue }

    /// The screen each settings row opens; the view renders it through `ProfileScreen.makeView`.
    var screen: ProfileScreen {
        switch self {
        case .appearance: return .appearance
        case .privacy: return .privacySettings
        case .campusCredential: return .campusCredential
        case .bindPhone: return .bindPhone
        case .bindEmail: return .bindEmail
        case .loginRecord: return .loginRecord
        case .downloadData: return .downloadData
        case .feedback: return .feedback
        case .deleteAccount: return .deleteAccount
        }
    }

    static let preferenceEntries: [SettingsMenuEntry] = [.appearance, .privacy]
    static let accountSecurityEntries: [SettingsMenuEntry] = [.campusCredential, .bindPhone, .bindEmail, .loginRecord]
    static let dataEntries: [SettingsMenuEntry] = [.downloadData, .feedback, .deleteAccount]
}

@MainActor
final class SettingsViewModel: ObservableObject {
    @Published var showReloadHint = false

    private let environment: AppEnvironment
    private let preferences: UserPreferences

    init(environment: AppEnvironment, preferences: UserPreferences) {
        self.environment = environment
        self.preferences = preferences
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var isDebug: Bool {
        environment.isDebug
    }

    var allowsRuntimeDebugOptions: Bool {
        environment.allowsRuntimeDebugOptions
    }

    var modeDisplayText: String {
        environment.dataSourceMode.displayName
    }

    var baseURLText: String {
        environment.baseURL.absoluteString
    }

    var networkEnvironmentText: String {
        environment.networkEnvironment.displayName
    }

    var clientTypeText: String {
        environment.clientType
    }

    var useMockData: Bool {
        environment.dataSourceMode == .mock
    }

    var selectedNetworkEnvironment: NetworkEnvironment {
        environment.networkEnvironment
    }

    func updateMockEnabled(_ isEnabled: Bool) {
        guard environment.allowsRuntimeDebugOptions else { return }

        preferences.setUseMockData(isEnabled)
        environment.updateDataSourceMode(isEnabled ? .mock : .remote)
        showReloadHint = true
    }

    func updateNetworkEnvironment(_ environment: NetworkEnvironment) {
        guard self.environment.allowsRuntimeDebugOptions else { return }

        preferences.setNetworkEnvironment(environment)
        self.environment.updateNetworkEnvironment(environment)
        showReloadHint = true
    }
}
