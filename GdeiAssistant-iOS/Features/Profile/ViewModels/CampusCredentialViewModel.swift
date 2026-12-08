import Foundation
import Combine

@MainActor
final class CampusCredentialViewModel: ObservableObject {
    @Published var status = CampusCredentialStatus.empty
    @Published var isLoading = false
    @Published var isActionRunning = false
    @Published var noticeMessage: String?
    @Published var errorMessage: String?
    @Published private(set) var hasLoadedOnce = false

    private let repository: any AccountCenterRepository
    private var requestSeq: UInt64 = 0

    init(repository: any AccountCenterRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var canRunAction: Bool {
        !isLoading && !isActionRunning
    }

    func load() async {
        guard !isLoading && !isActionRunning else { return }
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
            let fetched = try await repository.fetchCampusCredentialStatus()
            guard seq == requestSeq else { return }
            status = Self.sanitized(fetched)
            hasLoadedOnce = true
        } catch {
            guard seq == requestSeq, !error.isCancellationLike else { return }
            let message = (error as? LocalizedError)?.errorDescription ?? localizedString("campusCredential.loadFailed")
            errorMessage = message
            if !hasLoadedOnce {
                noticeMessage = message
            }
        }
    }

    func revokeConsent() async {
        guard canRunAction else { return }
        requestSeq &+= 1
        let seq = requestSeq
        isActionRunning = true
        errorMessage = nil
        defer {
            if seq == requestSeq {
                isActionRunning = false
            }
        }

        do {
            let confirmed = try await repository.revokeCampusCredentialConsent()
            guard seq == requestSeq else { return }
            status = Self.sanitized(confirmed, forceUnauthorized: true)
            hasLoadedOnce = true
            noticeMessage = localizedString("campusCredential.revokeSuccess")
            await refreshStatusAfterMutation(
                sequence: seq,
                expectedUnauthorized: true,
                expectedDeleted: false,
                expectedQuickAuthDisabled: true
            )
        } catch {
            guard seq == requestSeq, !error.isCancellationLike else { return }
            let message = (error as? LocalizedError)?.errorDescription ?? localizedString("campusCredential.actionFailed")
            errorMessage = message
            noticeMessage = message
        }
    }

    func recordConsent() async {
        guard canRunAction else { return }
        requestSeq &+= 1
        let seq = requestSeq
        isActionRunning = true
        errorMessage = nil
        defer {
            if seq == requestSeq {
                isActionRunning = false
            }
        }

        do {
            let confirmed = try await repository.recordCampusCredentialConsent(
                metadata: CampusCredentialConsentMetadata(scene: CampusCredentialDefaults.settingsScene)
            )
            guard seq == requestSeq else { return }
            status = Self.sanitized(confirmed)
            hasLoadedOnce = true
            noticeMessage = localizedString("campusCredential.reauthorizeSuccess")
            await refreshStatusAfterMutation(
                sequence: seq,
                expectedUnauthorized: false,
                expectedDeleted: false,
                expectedQuickAuthDisabled: false
            )
        } catch {
            guard seq == requestSeq, !error.isCancellationLike else { return }
            let message = (error as? LocalizedError)?.errorDescription ?? localizedString("campusCredential.actionFailed")
            errorMessage = message
            noticeMessage = message
        }
    }

    func deleteCredential() async {
        guard canRunAction else { return }
        requestSeq &+= 1
        let seq = requestSeq
        isActionRunning = true
        errorMessage = nil
        defer {
            if seq == requestSeq {
                isActionRunning = false
            }
        }

        do {
            let confirmed = try await repository.deleteCampusCredential()
            guard seq == requestSeq else { return }
            status = Self.sanitized(confirmed, forceDeleted: true)
            hasLoadedOnce = true
            noticeMessage = localizedString("campusCredential.deleteSuccess")
            await refreshStatusAfterMutation(
                sequence: seq,
                expectedUnauthorized: true,
                expectedDeleted: true,
                expectedQuickAuthDisabled: true
            )
        } catch {
            guard seq == requestSeq, !error.isCancellationLike else { return }
            let message = (error as? LocalizedError)?.errorDescription ?? localizedString("campusCredential.actionFailed")
            errorMessage = message
            noticeMessage = message
        }
    }

    func setQuickAuthEnabled(_ enabled: Bool) async {
        guard canRunAction else { return }
        if enabled && !(status.hasActiveConsent && status.hasSavedCredential) {
            let message = localizedString(
                status.hasActiveConsent ? "campusCredential.enableNeedCredential" : "campusCredential.enableNeedConsent"
            )
            status.quickAuthEnabled = false
            errorMessage = message
            noticeMessage = message
            return
        }

        requestSeq &+= 1
        let seq = requestSeq
        isActionRunning = true
        errorMessage = nil
        defer {
            if seq == requestSeq {
                isActionRunning = false
            }
        }

        do {
            let confirmed = try await repository.setQuickAuthEnabled(enabled)
            guard seq == requestSeq else { return }
            let sanitizedStatus = Self.sanitized(confirmed, forceQuickAuthDisabled: !enabled)
            status = sanitizedStatus
            hasLoadedOnce = true
            noticeMessage = enabled
                ? localizedString("campusCredential.quickAuthEnabled")
                : localizedString("campusCredential.quickAuthDisabled")
            await refreshStatusAfterMutation(
                sequence: seq,
                expectedUnauthorized: !sanitizedStatus.hasActiveConsent,
                expectedDeleted: false,
                expectedQuickAuthDisabled: !enabled
            )
        } catch {
            guard seq == requestSeq, !error.isCancellationLike else { return }
            let message = (error as? LocalizedError)?.errorDescription ?? localizedString("campusCredential.actionFailed")
            errorMessage = message
            noticeMessage = message
        }
    }

    private func refreshStatusAfterMutation(
        sequence: UInt64,
        expectedUnauthorized: Bool,
        expectedDeleted: Bool,
        expectedQuickAuthDisabled: Bool
    ) async {
        do {
            let refreshed = try await repository.fetchCampusCredentialStatus()
            guard sequence == requestSeq else { return }
            if expectedUnauthorized && refreshed.hasActiveConsent {
                return
            }
            if expectedDeleted && (refreshed.hasSavedCredential || refreshed.hasActiveConsent) {
                return
            }
            if expectedQuickAuthDisabled && refreshed.quickAuthEnabled {
                return
            }
            status = Self.sanitized(
                refreshed,
                forceUnauthorized: expectedUnauthorized,
                forceDeleted: expectedDeleted,
                forceQuickAuthDisabled: expectedQuickAuthDisabled
            )
        } catch {
            guard sequence == requestSeq, !error.isCancellationLike else { return }
            // Keep the locally confirmed revoked/deleted/toggled state on refresh failure.
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("campusCredential.loadFailed")
        }
    }

    private static func sanitized(
        _ raw: CampusCredentialStatus,
        forceUnauthorized: Bool = false,
        forceDeleted: Bool = false,
        forceQuickAuthDisabled: Bool = false
    ) -> CampusCredentialStatus {
        var result = raw
        if forceDeleted {
            result.hasActiveConsent = false
            result.hasSavedCredential = false
            result.quickAuthEnabled = false
            result.consentedAt = nil
            result.maskedCampusAccount = nil
        } else if forceUnauthorized || !result.hasActiveConsent {
            result.hasActiveConsent = false
            result.quickAuthEnabled = false
            result.consentedAt = nil
            result.maskedCampusAccount = nil
        }
        if forceQuickAuthDisabled {
            result.quickAuthEnabled = false
        }
        return result
    }
}
