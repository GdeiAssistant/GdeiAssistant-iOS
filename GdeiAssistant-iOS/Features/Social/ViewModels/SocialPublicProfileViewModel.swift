import Foundation
import Combine

@MainActor
final class SocialPublicProfileViewModel: ObservableObject {
    @Published private(set) var user: SocialUser?
    @Published private(set) var isLoading = false
    @Published private(set) var isMutating = false
    @Published var errorMessage: String?
    @Published var infoMessage: String?
    @Published var openedConversationID: String?

    let userID: String
    private let repository: any SocialRepository
    private var requestSeq: UInt64 = 0

    init(userID: String, repository: any SocialRepository) {
        self.userID = userID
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
            let fetched = try await repository.fetchUser(id: userID)
            guard seq == requestSeq else { return }
            user = fetched
        } catch {
            guard seq == requestSeq else { return }
            if error.isCancellationLike { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.profile.loadFailed")
        }
    }

    func toggleFollow() async {
        guard let current = user, !current.isSelf else { return }
        requestSeq &+= 1
        let seq = requestSeq
        isMutating = true
        defer {
            if seq == requestSeq {
                isMutating = false
            }
        }
        do {
            let updated = current.isFollowing
                ? try await repository.unfollow(userID: current.id)
                : try await repository.follow(userID: current.id)
            guard seq == requestSeq else { return }
            user = updated
        } catch {
            guard seq == requestSeq, !error.isCancellationLike else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.action.failed")
        }
    }

    func toggleBlock() async {
        guard let current = user, !current.isSelf else { return }
        requestSeq &+= 1
        let seq = requestSeq
        isMutating = true
        defer {
            if seq == requestSeq {
                isMutating = false
            }
        }
        do {
            if current.blockedByMe {
                _ = try await repository.unblock(userID: current.id)
            } else {
                _ = try await repository.block(userID: current.id)
            }
            let refreshed = try await repository.fetchUser(id: current.id)
            guard seq == requestSeq else { return }
            user = refreshed
        } catch {
            guard seq == requestSeq, !error.isCancellationLike else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.action.failed")
        }
    }

    func openConversation() async {
        guard let current = user, current.canMessage else {
            infoMessage = localizedString("social.chat.permissionDenied")
            return
        }
        isMutating = true
        defer { isMutating = false }
        do {
            let conversation = try await repository.createConversation(peerID: current.id)
            openedConversationID = conversation.id
        } catch {
            if error.isCancellationLike { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.chat.openFailed")
        }
    }
}
