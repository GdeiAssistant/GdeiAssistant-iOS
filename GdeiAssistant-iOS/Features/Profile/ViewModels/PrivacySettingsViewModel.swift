import Foundation
import Combine

@MainActor
final class PrivacySettingsViewModel: ObservableObject {
    @Published var settings = PrivacySettings.default
    /// Saving submits every field, so nothing can be changed before the real settings arrive.
    @Published private(set) var hasLoaded = false
    @Published var isLoading = false
    @Published var isSaving = false
    @Published var errorMessage: String?
    @Published var successMessage: String?

    private let repository: any AccountCenterRepository

    init(repository: any AccountCenterRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            settings = try await repository.fetchPrivacySettings()
            hasLoaded = true
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("privacy.loadFailed")
        }
    }

    func update(_ mutation: (inout PrivacySettings) -> Void) async {
        guard hasLoaded else { return }
        var next = settings
        mutation(&next)
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        do {
            settings = try await repository.updatePrivacySettings(next)
            successMessage = localizedString("privacy.updateSuccess")
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("privacy.updateFailed")
        }
    }
}
