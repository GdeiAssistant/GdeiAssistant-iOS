import Foundation
import Combine

@MainActor
final class FeedbackViewModel: ObservableObject {
    @Published var selectedType = localizedString("feedback.defaultType")
    @Published var content = ""
    @Published var contact = ""
    @Published var submitState: SubmitState = .idle

    let typeOptions = [
        localizedString("feedback.type.crash"),
        localizedString("feedback.type.account"),
        localizedString("feedback.type.campus"),
        localizedString("feedback.type.community"),
        localizedString("feedback.type.malfunction"),
        localizedString("feedback.type.other")
    ]

    private let repository: any AccountCenterRepository

    init(repository: any AccountCenterRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var isFormValid: Bool {
        FormValidationSupport.hasText(content)
    }

    func submit() async {
        guard isFormValid else {
            submitState = .failure(localizedString("feedback.contentEmpty"))
            return
        }

        submitState = .submitting
        do {
            try await repository.submitFeedback(
                FeedbackSubmission(
                    content: FormValidationSupport.trimmed(content),
                    contact: FormValidationSupport.hasText(contact) ? FormValidationSupport.trimmed(contact) : nil,
                    type: selectedType
                )
            )
            submitState = .success(localizedString("feedback.success"))
        } catch {
            submitState = .failure((error as? LocalizedError)?.errorDescription ?? localizedString("feedback.failed"))
        }
    }
}

@MainActor
final class DownloadDataViewModel: ObservableObject {
    @Published var status = DownloadDataStatus(state: .idle, downloadURL: nil)
    @Published var isLoading = false
    @Published var errorMessage: String?

    private let repository: any AccountCenterRepository
    private var requestSeq: UInt64 = 0

    init(repository: any AccountCenterRepository) {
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
            let fetched = try await repository.fetchDownloadStatus()
            guard seq == requestSeq else { return }
            status = fetched
        } catch {
            guard seq == requestSeq, !error.isCancellationLike else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("downloadData.loadFailed")
        }
    }

    func startExport() async {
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
            let fetched = try await repository.startDataExport()
            guard seq == requestSeq else { return }
            status = fetched
        } catch {
            guard seq == requestSeq, !error.isCancellationLike else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("downloadData.exportFailed")
        }
    }

    func fetchDownloadURL() async {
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
            let fetched = try await repository.fetchDownloadURL()
            guard seq == requestSeq else { return }
            status = fetched
        } catch {
            guard seq == requestSeq, !error.isCancellationLike else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("downloadData.urlFailed")
        }
    }
}

@MainActor
final class AvatarEditViewModel: ObservableObject {
    @Published var avatarState = AvatarState(url: nil)
    @Published var submitState: SubmitState = .idle
    @Published var isLoading = false

    private let repository: any AccountCenterRepository
    private let sessionState: SessionState
    private let sessionGeneration: Int

    init(repository: any AccountCenterRepository, sessionState: SessionState) {
        self.repository = repository
        self.sessionState = sessionState
        self.sessionGeneration = sessionState.sessionGeneration
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            apply(try await repository.fetchAvatarState())
        } catch {
            submitState = .failure((error as? LocalizedError)?.errorDescription ?? localizedString("avatar.loadFailed"))
        }
    }

    func uploadAvatar(_ avatar: UploadImageAsset) async {
        submitState = .submitting
        do {
            apply(try await repository.uploadAvatar(avatar))
            submitState = .success(localizedString("avatar.updateSuccess"))
        } catch {
            submitState = .failure((error as? LocalizedError)?.errorDescription ?? localizedString("avatar.updateFailed"))
        }
    }

    func deleteAvatar() async {
        submitState = .submitting
        do {
            apply(try await repository.deleteAvatar())
            submitState = .success(localizedString("avatar.deleteSuccess"))
        } catch {
            submitState = .failure((error as? LocalizedError)?.errorDescription ?? localizedString("avatar.deleteFailed"))
        }
    }

    private func apply(_ state: AvatarState) {
        guard sessionGeneration == sessionState.sessionGeneration else { return }
        avatarState = state
        guard let currentUser = sessionState.currentUser else { return }
        sessionState.currentUser = UserProfile(
            id: currentUser.id,
            username: currentUser.username,
            nickname: currentUser.nickname,
            avatarURL: state.url ?? "",
            college: currentUser.college,
            major: currentUser.major,
            grade: currentUser.grade,
            bio: currentUser.bio,
            birthday: currentUser.birthday,
            location: currentUser.location,
            hometown: currentUser.hometown,
            ipArea: currentUser.ipArea
        )
    }
}

@MainActor
final class DeleteAccountViewModel: ObservableObject {
    @Published var password = ""
    @Published var agreed = false
    @Published var submitState: SubmitState = .idle

    private let repository: any AccountCenterRepository

    init(repository: any AccountCenterRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var canSubmit: Bool {
        agreed && FormValidationSupport.hasText(password)
    }

    func submit() async {
        guard canSubmit else {
            submitState = .failure(localizedString("deleteAccount.validation"))
            return
        }
        submitState = .submitting
        do {
            try await repository.deleteAccount(password: FormValidationSupport.trimmed(password))
            submitState = .success(localizedString("deleteAccount.success"))
        } catch {
            submitState = .failure((error as? LocalizedError)?.errorDescription ?? localizedString("deleteAccount.failed"))
        }
    }
}
