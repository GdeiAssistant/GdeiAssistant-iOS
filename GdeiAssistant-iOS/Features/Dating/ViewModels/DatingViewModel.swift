import Foundation
import Combine

enum DatingListDisplayState: Equatable {
    case loading
    case error(String)
    case empty
    case content
}

@MainActor
final class DatingHallViewModel: ObservableObject {
    @Published var selectedArea: DatingArea = .girl
    @Published var profiles: [DatingProfile] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var hasLoadedOnce = false

    private let repository: any DatingRepository
    private var requestGeneration = 0

    init(repository: any DatingRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var displayState: DatingListDisplayState {
        if isLoading && profiles.isEmpty {
            return .loading
        }
        if let errorMessage, profiles.isEmpty {
            return .error(errorMessage)
        }
        if profiles.isEmpty {
            return .empty
        }
        return .content
    }

    func loadIfNeeded() async {
        guard !hasLoadedOnce, profiles.isEmpty else { return }
        await refresh()
    }

    func refresh() async {
        requestGeneration += 1
        let generation = requestGeneration
        let area = selectedArea
        isLoading = true
        errorMessage = nil

        do {
            let fetched = try await repository.fetchProfiles(filter: DatingFilter(area: area))
            guard generation == requestGeneration else { return }
            profiles = Self.deduplicated(fetched)
            hasLoadedOnce = true
            isLoading = false
        } catch is CancellationError {
            guard generation == requestGeneration else { return }
            isLoading = false
        } catch let error as URLError where error.code == .cancelled {
            guard generation == requestGeneration else { return }
            isLoading = false
        } catch {
            guard generation == requestGeneration else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("dating.hallLoadFailed")
            isLoading = false
        }
    }

    func updateArea(_ area: DatingArea) async {
        let changed = selectedArea != area
        selectedArea = area
        if changed {
            profiles = []
        }
        await refresh()
    }

    func fetchDetail(profileID: String) async throws -> DatingProfileDetail {
        try await repository.fetchProfileDetail(profileID: profileID)
    }

    func publish(draft: DatingPublishDraft) async throws {
        try await repository.publishProfile(draft: draft)
        await refresh()
    }

    func submitPick(profileID: String, content: String) async throws {
        try await repository.submitPick(profileID: profileID, content: content)
    }

    private static func deduplicated(_ items: [DatingProfile]) -> [DatingProfile] {
        var seen = Set<String>()
        var result: [DatingProfile] = []
        for item in items where seen.insert(item.id).inserted {
            result.append(item)
        }
        return result
    }
}

@MainActor
final class DatingCenterViewModel: ObservableObject {
    @Published var selectedTab: DatingCenterTab = .received
    @Published var receivedItems: [DatingReceivedPick] = []
    @Published var sentItems: [DatingSentPick] = []
    @Published var myPosts: [DatingMyPost] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var actionMessage: String?

    private let repository: any DatingRepository
    private var requestGeneration = 0

    init(repository: any DatingRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    private var isCurrentTabEmpty: Bool {
        switch selectedTab {
        case .received:
            return receivedItems.isEmpty
        case .sent:
            return sentItems.isEmpty
        case .posts:
            return myPosts.isEmpty
        }
    }

    var displayState: DatingListDisplayState {
        if isLoading && isCurrentTabEmpty {
            return .loading
        }
        if let errorMessage, isCurrentTabEmpty {
            return .error(errorMessage)
        }
        if isCurrentTabEmpty {
            return .empty
        }
        return .content
    }

    func selectTab(_ tab: DatingCenterTab) async {
        selectedTab = tab
        await loadData()
    }

    func loadData() async {
        requestGeneration += 1
        let generation = requestGeneration
        let targetTab = selectedTab
        isLoading = true
        errorMessage = nil

        do {
            switch targetTab {
            case .received:
                let items = try await repository.fetchReceivedPicks()
                guard generation == requestGeneration else { return }
                receivedItems = items
            case .sent:
                let items = try await repository.fetchSentPicks()
                guard generation == requestGeneration else { return }
                sentItems = items
            case .posts:
                let items = try await repository.fetchMyPosts()
                guard generation == requestGeneration else { return }
                myPosts = items
            }
            isLoading = false
        } catch is CancellationError {
            guard generation == requestGeneration else { return }
            isLoading = false
        } catch let error as URLError where error.code == .cancelled {
            guard generation == requestGeneration else { return }
            isLoading = false
        } catch {
            guard generation == requestGeneration else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("dating.centerLoadFailed")
            isLoading = false
        }
    }

    func updatePickState(id: String, state: DatingPickStatus) async {
        do {
            try await repository.updatePickState(pickID: id, state: state)
            actionMessage = state == .accepted ? localizedString("dating.approvedMessage") : localizedString("dating.rejectedMessage")
            await loadData()
        } catch {
            actionMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("delivery.operationFailed")
        }
    }

    func hideProfile(id: String) async {
        do {
            try await repository.hideProfile(profileID: id)
            actionMessage = localizedString("dating.hidden")
            await loadData()
        } catch {
            actionMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("dating.hideFailed")
        }
    }
}

@MainActor
final class PublishDatingViewModel: ObservableObject {
    @Published var nickname = ""
    @Published var selectedGrade = 1
    @Published var selectedArea: DatingArea = .girl
    @Published var selectedFaculty = ProfileFormSupport.unselectedOption
    @Published var hometown = ""
    @Published var qq = ""
    @Published var wechat = ""
    @Published var content = ""
    @Published var image: UploadImageAsset?
    @Published var facultyOptions: [String] = ProfileFormSupport.defaultOptions.facultyOptions
    @Published var submitState: SubmitState = .idle

    private let profileRepository: any ProfileRepository

    init(profileRepository: any ProfileRepository) {
        self.profileRepository = profileRepository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var isFormValid: Bool {
        !nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        selectedFaculty != ProfileFormSupport.unselectedOption &&
        !hometown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var failureMessage: String? {
        if case .failure(let message) = submitState {
            return message
        }
        return nil
    }

    func loadFacultyOptionsIfNeeded() async {
        do {
            let options = try await profileRepository.fetchProfileOptions()
            facultyOptions = options.facultyOptions
        } catch {
            facultyOptions = ProfileFormSupport.defaultOptions.facultyOptions
        }
    }

    func buildDraft() -> DatingPublishDraft? {
        let normalizedNickname = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedFaculty = selectedFaculty.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedHometown = hometown.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedQQ = qq.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedWechat = wechat.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedContent = content.trimmingCharacters(in: .whitespacesAndNewlines)

        if normalizedNickname.isEmpty {
            submitState = .failure(localizedString("dating.nicknameRequired"))
            return nil
        }
        if normalizedNickname.count > 15 {
            submitState = .failure(localizedString("dating.nicknameTooLong"))
            return nil
        }
        if normalizedFaculty.isEmpty || normalizedFaculty == ProfileFormSupport.unselectedOption {
            submitState = .failure(localizedString("dating.facultyRequired"))
            return nil
        }
        if normalizedHometown.isEmpty {
            submitState = .failure(localizedString("dating.hometownRequired"))
            return nil
        }
        if normalizedHometown.count > 10 {
            submitState = .failure(localizedString("dating.hometownTooLong"))
            return nil
        }
        if normalizedContent.isEmpty {
            submitState = .failure(localizedString("dating.bioRequired"))
            return nil
        }
        if normalizedContent.count > 100 {
            submitState = .failure(localizedString("dating.bioTooLong"))
            return nil
        }
        if normalizedQQ.count > 15 {
            submitState = .failure(localizedString("dating.qqTooLong"))
            return nil
        }
        if normalizedWechat.count > 20 {
            submitState = .failure(localizedString("dating.wechatTooLong"))
            return nil
        }

        return DatingPublishDraft(
            nickname: normalizedNickname,
            grade: selectedGrade,
            area: selectedArea,
            faculty: normalizedFaculty,
            hometown: normalizedHometown,
            qq: normalizedQQ.isEmpty ? nil : normalizedQQ,
            wechat: normalizedWechat.isEmpty ? nil : normalizedWechat,
            content: normalizedContent,
            image: image
        )
    }
}

enum DatingDetailScreen: Equatable {
    case loading
    case error(String)
    /// Loaded detail; `banner` carries a failed refresh so the content stays visible.
    case content(banner: String?)
}

@MainActor
final class DatingDetailViewModel: ObservableObject {
    @Published private(set) var detail: DatingProfileDetail?
    @Published private(set) var isLoading = true
    @Published private(set) var errorMessage: String?

    private var generation = 0
    private let profileID: String
    private let fetch: @MainActor (String) async throws -> DatingProfileDetail

    init(profileID: String, fetch: @escaping @MainActor (String) async throws -> DatingProfileDetail) {
        self.profileID = profileID
        self.fetch = fetch
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var screen: DatingDetailScreen {
        if detail != nil {
            return .content(banner: errorMessage)
        }
        if isLoading {
            return .loading
        }
        if let errorMessage {
            return .error(errorMessage)
        }
        return .loading
    }

    func load() async {
        generation += 1
        let token = generation
        isLoading = true
        errorMessage = nil

        do {
            let loaded = try await fetch(profileID)
            guard token == generation else { return }
            detail = loaded
            isLoading = false
        } catch {
            guard token == generation else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("dating.detailLoadFailed")
            isLoading = false
        }
    }

    /// Marks the pick as sent locally so it cannot be submitted twice even if the
    /// follow-up detail GET fails; also invalidates any older in-flight load.
    func markPickSent() {
        generation += 1
        isLoading = false
        guard let current = detail else { return }
        detail = DatingProfileDetail(profile: current.profile, isPickNotAvailable: true)
    }
}
