import Foundation
import Combine

@MainActor
final class SocialMeSummaryViewModel: ObservableObject {
    @Published private(set) var me: SocialUser?
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    private let repository: any SocialRepository
    private var requestSeq: UInt64 = 0
    private var loadedAccountID: String?

    init(repository: any SocialRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    func clearSessionState() {
        requestSeq &+= 1
        me = nil
        isLoading = false
        errorMessage = nil
        loadedAccountID = nil
    }

    /// Loads the summary for `accountID`; when the account changed since the last load,
    /// the previous account's counts are dropped first so they never show for the new account.
    func load(forAccount accountID: String?) async {
        if loadedAccountID != accountID {
            clearSessionState()
            loadedAccountID = accountID
        }
        await load()
    }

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
            let fetched = try await repository.fetchMe()
            guard seq == requestSeq else { return }
            me = fetched
        } catch {
            guard seq == requestSeq else { return }
            if error.isCancellationLike { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.profile.loadFailed")
        }
    }
}
