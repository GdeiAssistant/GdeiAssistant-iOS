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
    private var requestSeq: UInt64 = 0

    init(repository: any AccountCenterRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    func load() async {
        // A save in flight owns the settings: a reload now could only show the pre-save values.
        guard !isSaving else { return }
        requestSeq &+= 1
        let seq = requestSeq
        isLoading = true
        errorMessage = nil
        defer {
            if seq == requestSeq {
                isLoading = false
            }
        }

        do {
            let fetched = try await repository.fetchPrivacySettings()
            guard seq == requestSeq else { return }
            settings = fetched
            hasLoaded = true
        } catch {
            guard seq == requestSeq, !error.isCancellationLike else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("privacy.loadFailed")
        }
    }

    func update(_ mutation: (inout PrivacySettings) -> Void) async {
        guard hasLoaded else { return }
        requestSeq &+= 1
        let seq = requestSeq
        var next = settings
        mutation(&next)
        isLoading = false
        isSaving = true
        errorMessage = nil
        defer {
            if seq == requestSeq {
                isSaving = false
            }
        }

        do {
            let updated = try await repository.updatePrivacySettings(next)
            guard seq == requestSeq else { return }
            settings = updated
            successMessage = localizedString("privacy.updateSuccess")
        } catch {
            guard seq == requestSeq, !error.isCancellationLike else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("privacy.updateFailed")
        }
    }
}
