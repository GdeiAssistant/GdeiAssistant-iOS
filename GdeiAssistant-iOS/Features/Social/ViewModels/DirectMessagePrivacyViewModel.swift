import Foundation
import Combine

@MainActor
final class DirectMessagePrivacyViewModel: ObservableObject {
    @Published var policy: DirectMessagePolicy = .mutual
    @Published private(set) var hasLoaded = false
    @Published private(set) var isLoading = false
    @Published private(set) var isSaving = false
    @Published var errorMessage: String?
    @Published var successMessage: String?

    private let repository: any SocialRepository
    private var requestSeq: UInt64 = 0

    init(repository: any SocialRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    func load() async {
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
            let privacy = try await repository.fetchPrivacy()
            guard seq == requestSeq else { return }
            policy = privacy.dmPolicy
            hasLoaded = true
        } catch {
            guard seq == requestSeq else { return }
            if error.isCancellationLike { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.dmPolicy.loadFailed")
        }
    }

    func update(_ next: DirectMessagePolicy) async {
        // Saving DM privacy invalidates any in-flight queries so stale loads cannot overwrite it.
        requestSeq &+= 1
        let seq = requestSeq
        isLoading = false
        isSaving = true
        errorMessage = nil
        defer {
            if seq == requestSeq {
                isSaving = false
            }
        }
        do {
            let updated = try await repository.updatePrivacy(next)
            guard seq == requestSeq else { return }
            policy = updated.dmPolicy
            hasLoaded = true
            successMessage = localizedString("social.dmPolicy.updateSuccess")
        } catch {
            guard seq == requestSeq else { return }
            if error.isCancellationLike { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.dmPolicy.updateFailed")
        }
    }
}
