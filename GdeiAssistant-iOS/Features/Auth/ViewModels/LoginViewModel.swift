import Foundation
import Combine

@MainActor
final class LoginViewModel: ObservableObject {
    @Published var username = ""
    @Published var password = ""
    @Published var isPasswordSecure = true
    @Published var campusCredentialConsentChecked = false
    @Published var isLoading = false
    @Published var errorMessage: String?

    @Published private(set) var schools: [LoginSchool] = []
    @Published private(set) var selectedSchool: LoginSchool?
    @Published private(set) var showImportHint = false

    private var loadedMode: DataSourceMode?
    private var catalogueGeneration = 0
    private let authManager: AuthManager

    init(authManager: AuthManager) {
        self.authManager = authManager
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var currentDataSourceMode: DataSourceMode {
        authManager.currentDataSourceMode
    }

    var shouldShowMockHint: Bool {
        currentDataSourceMode == .mock
    }

    var requiresCampusCredentialConsent: Bool {
        currentDataSourceMode == .remote
    }

    var showsSchoolPicker: Bool { schools.count > 1 }

    func loadSchools() async {
        let mode = currentDataSourceMode
        guard loadedMode != mode else { return }
        loadedMode = nil
        catalogueGeneration += 1
        let generation = catalogueGeneration
        schools = []
        selectSchool(nil)
        let list = (try? await authManager.fetchSchools()) ?? []
        guard !Task.isCancelled, generation == catalogueGeneration, mode == currentDataSourceMode else { return }
        loadedMode = mode
        guard list.count > 1, let primary = list.first(where: { $0.access.isDefault }) else { return }
        schools = list
        selectedSchool = primary
    }

    func selectSchool(_ school: LoginSchool?) {
        guard school == nil || (showsSchoolPicker && schools.contains(where: { $0 == school })) else { return }
        selectedSchool = school
        showImportHint = false
        errorMessage = nil
    }

    private func refreshRejectedSchool() async {
        catalogueGeneration += 1
        loadedMode = currentDataSourceMode
        password = ""
        selectSchool(nil)
        let refreshed = (try? await authManager.fetchSchools()) ?? []
        if refreshed.contains(where: { $0.access.isDefault }) {
            schools = refreshed
        }
        errorMessage = showsSchoolPicker
            ? localizedString("login.school.reselect")
            : localizedString("login.school.removed")
    }

    var canSubmit: Bool {
        (!showsSchoolPicker || (selectedSchool != nil && loadedMode == currentDataSourceMode)) &&
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !isLoading
    }

    func login() async {
        guard !isLoading else { return }
        showImportHint = false
        guard canSubmit else {
            errorMessage = localizedString("login.formEmpty")
            return
        }

        guard !requiresCampusCredentialConsent || campusCredentialConsentChecked else {
            errorMessage = localizedString("login.campusCredentialConsentRequired")
            return
        }

        let school = selectedSchool
        isLoading = true
        errorMessage = nil

        defer { isLoading = false }

        do {
            let consentMetadata = requiresCampusCredentialConsent ? CampusCredentialConsentMetadata() : nil
            _ = try await authManager.login(
                username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                password: password,
                school: school?.access ?? .gdei,
                consentMetadata: consentMetadata
            )
        } catch let error as NetworkError where error.errorCode == "SCHOOL_NOT_AVAILABLE" {
            await refreshRejectedSchool()
        } catch {
            showImportHint = school?.experimental == true && selectedSchool == school
                && (error as? NetworkError)?.isLoginServiceFailure == true
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("login.failed")
        }
    }
}
