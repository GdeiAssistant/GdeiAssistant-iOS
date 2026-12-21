import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class ProfilePhase4ViewModelTests: XCTestCase {
    func testProfileAndSettingsEntriesRemainCompletelyWired() {
        let profileEntries = ProfileMenuEntry.accountFunctionEntries + ProfileMenuEntry.moreServiceEntries
        XCTAssertEqual(profileEntries.count, ProfileMenuEntry.allCases.count)
        XCTAssertEqual(Set(profileEntries), Set(ProfileMenuEntry.allCases))

        let settingsEntries = SettingsMenuEntry.preferenceEntries
            + SettingsMenuEntry.accountSecurityEntries
            + SettingsMenuEntry.dataEntries
        XCTAssertEqual(settingsEntries.count, SettingsMenuEntry.allCases.count)
        XCTAssertEqual(Set(settingsEntries), Set(SettingsMenuEntry.allCases))
    }

    func testMenuEntriesOpenTheirOwnScreens() {
        // The views render `entry.screen` through one switch, so pointing an entry at the
        // wrong screen (e.g. privacy at appearance) fails here.
        let settingsExpected: [SettingsMenuEntry: ProfileScreen] = [
            .appearance: .appearance,
            .privacy: .privacySettings,
            .campusCredential: .campusCredential,
            .bindPhone: .bindPhone,
            .bindEmail: .bindEmail,
            .loginRecord: .loginRecord,
            .downloadData: .downloadData,
            .feedback: .feedback,
            .deleteAccount: .deleteAccount
        ]
        XCTAssertEqual(Set(settingsExpected.keys), Set(SettingsMenuEntry.allCases))
        for (entry, screen) in settingsExpected {
            XCTAssertEqual(entry.screen, screen, "settings entry \(entry)")
        }

        let profileExpected: [ProfileMenuEntry: ProfileScreen] = [
            .socialSearch: .socialSearch,
            .directMessages: .conversations,
            .privacy: .privacySettings,
            .campusCredential: .campusCredential,
            .loginRecord: .loginRecord,
            .bindPhone: .bindPhone,
            .bindEmail: .bindEmail,
            .deleteAccount: .deleteAccount,
            .appearance: .appearance,
            .downloadData: .downloadData,
            .feedback: .feedback,
            .settings: .settings
        ]
        XCTAssertEqual(Set(profileExpected.keys), Set(ProfileMenuEntry.allCases))
        for (entry, screen) in profileExpected {
            XCTAssertEqual(entry.screen, screen, "profile entry \(entry)")
        }
    }

    func testLanguageAndThemeOptionsKeepExactLabelsOrderAndImmediateApply() {
        let suiteName = "ProfilePhase4ViewModelTests.\(#function)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertEqual(
            AppLanguage.allCases.map(\.localeIdentifier),
            ["zh-CN", "zh-HK", "zh-TW", "en", "ja", "ko"]
        )
        XCTAssertEqual(
            AppLanguage.allCases.map(\.nativeName),
            ["简体中文", "繁體中文（港澳）", "繁體中文（台灣）", "English", "日本語", "한국어"]
        )
        XCTAssertEqual(UserPreferences.ThemeMode.allCases, [.system, .light, .dark])

        let preferences = UserPreferences(defaults: defaults)
        for language in AppLanguage.allCases {
            preferences.selectedLocale = language.localeIdentifier
            XCTAssertEqual(preferences.selectedLocale, language.localeIdentifier)
            XCTAssertEqual(
                defaults.string(forKey: AppConstants.UserDefaultsKeys.selectedLocale),
                language.localeIdentifier
            )
            for theme in UserPreferences.ThemeMode.allCases {
                let label = localizedString(theme.localizationKey, locale: language.localeIdentifier)
                XCTAssertFalse(label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }

        for theme in UserPreferences.ThemeMode.allCases {
            preferences.selectedTheme = theme
            XCTAssertEqual(preferences.selectedTheme, theme)
            XCTAssertEqual(
                defaults.string(forKey: AppConstants.UserDefaultsKeys.selectedTheme),
                theme.rawValue
            )
        }
    }

    func testCampusCredentialRevokeDeleteAndQuickAuthApplyLocalStateAndSurviveFailedRefresh() async {
        let repository = Phase4AccountCenterStubRepository()
        repository.status = CampusCredentialStatus(
            hasActiveConsent: true,
            hasSavedCredential: true,
            quickAuthEnabled: true,
            consentedAt: "2026-04-25 10:00",
            revokedAt: nil,
            policyDate: "2026-04-25",
            effectiveDate: "2026-05-11",
            maskedCampusAccount: "20****34"
        )
        let vm = CampusCredentialViewModel(repository: repository)
        TestLifetimeRetainer.retain(vm)

        await vm.load()
        XCTAssertTrue(vm.status.hasActiveConsent)
        XCTAssertEqual(vm.status.maskedCampusAccount, "20****34")

        // Disable quick auth while follow-up refresh fails: must stay disabled.
        repository.fetchStatusError = Phase4ProfileStubError.networkDown
        await vm.setQuickAuthEnabled(false)
        XCTAssertFalse(vm.status.quickAuthEnabled)
        XCTAssertNotNil(vm.errorMessage)

        // Turning quick auth off is only a preference change: with consent and a saved
        // credential still active, turning it back on sends the request.
        let callsBeforeReenable = repository.quickAuthCalls
        await vm.setQuickAuthEnabled(true)
        XCTAssertEqual(repository.quickAuthCalls, callsBeforeReenable + 1)
        XCTAssertTrue(vm.status.quickAuthEnabled)

        // Revoke consent while follow-up refresh fails: local revoked state applied & never restored.
        await vm.revokeConsent()
        XCTAssertFalse(vm.status.hasActiveConsent)
        XCTAssertFalse(vm.status.quickAuthEnabled)
        XCTAssertNil(vm.status.consentedAt)
        XCTAssertNil(vm.status.maskedCampusAccount)

        // Re-enabling quick auth without re-consenting must be refused locally.
        let callsBefore = repository.quickAuthCalls
        await vm.setQuickAuthEnabled(true)
        XCTAssertFalse(vm.status.quickAuthEnabled)
        XCTAssertEqual(repository.quickAuthCalls, callsBefore)
        XCTAssertEqual(vm.errorMessage, localizedString("campusCredential.enableNeedConsent"))

        // Re-authorizing restores consent so quick auth can be toggled again.
        repository.fetchStatusError = nil
        await vm.recordConsent()
        XCTAssertTrue(vm.status.hasActiveConsent)

        // Deleting credential with failed follow-up refresh clears account, saved flag, consent time and quick auth.
        repository.fetchStatusError = Phase4ProfileStubError.networkDown
        await vm.deleteCredential()
        XCTAssertFalse(vm.status.hasActiveConsent)
        XCTAssertFalse(vm.status.hasSavedCredential)
        XCTAssertFalse(vm.status.quickAuthEnabled)
        XCTAssertNil(vm.status.consentedAt)
        XCTAssertNil(vm.status.maskedCampusAccount)

        // Re-enabling quick auth after deletion still requires consent again.
        let callsAfterDelete = repository.quickAuthCalls
        await vm.setQuickAuthEnabled(true)
        XCTAssertFalse(vm.status.quickAuthEnabled)
        XCTAssertEqual(repository.quickAuthCalls, callsAfterDelete)
    }

    func testQuickAuthEnableIsRefusedWithoutSavedCredentialEvenWithConsent() async {
        let repository = Phase4AccountCenterStubRepository()
        repository.status = CampusCredentialStatus(
            hasActiveConsent: true,
            hasSavedCredential: false,
            quickAuthEnabled: false,
            consentedAt: "2026-04-25 10:00",
            revokedAt: nil,
            policyDate: nil,
            effectiveDate: nil,
            maskedCampusAccount: nil
        )
        let vm = CampusCredentialViewModel(repository: repository)
        TestLifetimeRetainer.retain(vm)

        await vm.load()
        await vm.setQuickAuthEnabled(true)
        XCTAssertEqual(repository.quickAuthCalls, 0)
        XCTAssertFalse(vm.status.quickAuthEnabled)
        XCTAssertEqual(vm.errorMessage, localizedString("campusCredential.enableNeedCredential"))
    }

    func testLateProfileAndAvatarResponsesCannotOverwriteANewLogin() async {
        let session = SessionState()
        let repository = Phase4ProfileStubRepository()
        session.markLoggedIn(user: repository.profile)
        let oldProfile = ProfileViewModel(repository: repository, sessionState: session)
        repository.suspendNextFetch = true
        let pending = Task { await oldProfile.loadProfile() }
        await repository.waitForSuspendedFetch()

        let replacement = MockLoginSchools.profile
        let account = Phase4AccountCenterStubRepository()
        let avatar = AvatarEditViewModel(repository: account, sessionState: session)
        account.onAvatarFetch = {
            session.markLoggedOut()
            session.markLoggedIn(user: replacement, school: MockLoginSchools.second.access)
        }
        await avatar.load()
        repository.resumeSuspendedFetch(returning: repository.profile)
        await pending.value

        XCTAssertNil(avatar.avatarState.url)
        XCTAssertEqual(session.currentUser, replacement)
        XCTAssertEqual(oldProfile.displayProfile, replacement)
        XCTAssertEqual(oldProfile.nickname, replacement.nickname)
        XCTAssertFalse(oldProfile.isLoading)
    }

    func testProfileSaveFromPreviousAccountCannotRevertAnInPlaceSwitch() async {
        let repository = Phase4ProfileStubRepository()
        let sessionState = SessionState()
        let vm = ProfileViewModel(repository: repository, sessionState: sessionState)
        TestLifetimeRetainer.retain(vm)
        await vm.loadProfile()
        let accountA = vm.displayProfile?.id

        repository.suspendNextUpdate = true
        let save = Task { await vm.saveProfile() }
        await repository.waitForSuspendedUpdate()

        // Switch to account B in place while A's save is in flight.
        sessionState.currentUser = Self.makeProfile(id: "u2", nickname: "B")
        // displayProfile reads the session directly; wait for the view model's own switch handling.
        for _ in 0..<50 where vm.isSaving {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(vm.displayProfile?.id, "u2")
        let savingAfterSwitch = vm.isSaving
        XCTAssertFalse(savingAfterSwitch)

        repository.resumeSuspendedUpdate(returning: Self.makeProfile(id: accountA ?? "u1", nickname: "A saved"))
        let saved = await save.value
        XCTAssertFalse(saved)
        XCTAssertEqual(vm.displayProfile?.id, "u2")
        XCTAssertEqual(sessionState.currentUser?.id, "u2")
    }

    func testProfileLatestRequestWinsRetryBannerAndSessionClear() async {
        let repository = Phase4ProfileStubRepository()
        let sessionState = SessionState()
        let vm = ProfileViewModel(repository: repository, sessionState: sessionState)
        TestLifetimeRetainer.retain(vm)

        // Initial load succeeds.
        await vm.loadProfile()
        XCTAssertEqual(vm.displayProfile?.nickname, "Fresh")
        XCTAssertNil(vm.errorMessage)

        // Failed refresh keeps existing profile and exposes errorMessage for retry banner.
        repository.fetchError = Phase4ProfileStubError.networkDown
        await vm.loadProfile()
        XCTAssertEqual(vm.displayProfile?.nickname, "Fresh")
        XCTAssertNotNil(vm.errorMessage)

        // Latest request wins for stale success & stale failure.
        repository.fetchError = nil
        repository.suspendNextFetch = true
        let staleSuccessTask = Task { await vm.loadProfile() }
        await repository.waitForSuspendedFetch()

        repository.suspendNextFetch = false
        repository.profile = Self.makeProfile(id: "u1", nickname: "Newest")
        await vm.loadProfile()
        XCTAssertEqual(vm.displayProfile?.nickname, "Newest")

        repository.resumeSuspendedFetch(returning: Self.makeProfile(id: "u1", nickname: "Stale"))
        await staleSuccessTask.value
        XCTAssertEqual(vm.displayProfile?.nickname, "Newest")

        repository.suspendNextFetch = true
        let staleFailureTask = Task { await vm.loadProfile() }
        await repository.waitForSuspendedFetch()

        repository.suspendNextFetch = false
        repository.profile = Self.makeProfile(id: "u1", nickname: "AfterError")
        await vm.loadProfile()
        XCTAssertEqual(vm.displayProfile?.nickname, "AfterError")
        XCTAssertNil(vm.errorMessage)

        repository.resumeSuspendedFetch(throwing: Phase4ProfileStubError.networkDown)
        await staleFailureTask.value
        XCTAssertEqual(vm.displayProfile?.nickname, "AfterError")
        XCTAssertNil(vm.errorMessage)

        // Session clear on logout clears profile and errors.
        sessionState.markLoggedOut()
        vm.clearSessionState()
        XCTAssertNil(vm.displayProfile)
        XCTAssertNil(vm.errorMessage)
    }

    func testPrivacySettingsUpdateInvalidatesInFlightLoad() async {
        let repository = Phase4AccountCenterStubRepository()
        repository.privacySettings.facultyOpen = true
        let vm = PrivacySettingsViewModel(repository: repository)
        TestLifetimeRetainer.retain(vm)

        await vm.load()
        XCTAssertTrue(vm.hasLoaded)
        XCTAssertTrue(vm.settings.facultyOpen)

        repository.suspendNextPrivacyFetch = true
        let staleLoad = Task { await vm.load() }
        await repository.waitForSuspendedPrivacyFetch()

        await vm.update { $0.facultyOpen = false }
        XCTAssertFalse(vm.settings.facultyOpen)

        var staleSettings = PrivacySettings.default
        staleSettings.facultyOpen = true
        repository.resumeSuspendedPrivacyFetch(returning: staleSettings)
        await staleLoad.value
        XCTAssertFalse(vm.settings.facultyOpen)
        XCTAssertNil(vm.errorMessage)
    }

    func testPrivacyReloadDuringSaveDoesNotStrandSavingOrDropTheSavedSettings() async {
        let repository = Phase4AccountCenterStubRepository()
        repository.privacySettings.facultyOpen = true
        let vm = PrivacySettingsViewModel(repository: repository)
        TestLifetimeRetainer.retain(vm)
        await vm.load()

        repository.suspendNextPrivacyUpdate = true
        let save = Task { await vm.update { $0.facultyOpen = false } }
        await repository.waitForSuspendedPrivacyUpdate()
        let savingDuringUpdate = vm.isSaving
        XCTAssertTrue(savingDuringUpdate)

        // A reload while the save is in flight must not invalidate it.
        await vm.load()

        var saved = PrivacySettings.default
        saved.facultyOpen = false
        repository.resumeSuspendedPrivacyUpdate(returning: saved)
        await save.value
        let savingAfter = vm.isSaving
        XCTAssertFalse(savingAfter)
        XCTAssertFalse(vm.settings.facultyOpen)
    }

    private static func makeProfile(id: String, nickname: String) -> UserProfile {
        UserProfile(
            id: id,
            username: "demo",
            nickname: nickname,
            avatarURL: "",
            college: "计算机科学系",
            major: "软件工程",
            grade: "2023",
            bio: "bio"
        )
    }
}

private enum Phase4ProfileStubError: LocalizedError {
    case networkDown

    var errorDescription: String? { "Request failed" }
}

@MainActor
private final class Phase4ProfileStubRepository: ProfileRepository {
    var profile = UserProfile(
        id: "u1",
        username: "demo",
        nickname: "Fresh",
        avatarURL: "",
        college: "计算机科学系",
        major: "软件工程",
        grade: "2023",
        bio: "bio"
    )
    var fetchError: Error?
    var suspendNextFetch = false
    private var fetchContinuation: CheckedContinuation<UserProfile, Error>?
    private var fetchStarted: CheckedContinuation<Void, Never>?

    nonisolated deinit {}

    func fetchProfile() async throws -> UserProfile {
        if suspendNextFetch {
            return try await withCheckedThrowingContinuation { cont in
                fetchContinuation = cont
                fetchStarted?.resume()
                fetchStarted = nil
            }
        }
        if let fetchError { throw fetchError }
        return profile
    }

    func fetchLocationRegions() async throws -> [ProfileLocationRegion] { [] }
    func fetchProfileOptions() async throws -> ProfileOptions { ProfileFormSupport.defaultOptions }
    var suspendNextUpdate = false
    private var updateContinuation: CheckedContinuation<UserProfile, Error>?
    private var updateStarted: CheckedContinuation<Void, Never>?

    func updateProfile(request: ProfileUpdateRequest) async throws -> UserProfile {
        if suspendNextUpdate {
            suspendNextUpdate = false
            return try await withCheckedThrowingContinuation { cont in
                updateContinuation = cont
                updateStarted?.resume()
                updateStarted = nil
            }
        }
        return profile
    }

    func waitForSuspendedUpdate() async {
        if updateContinuation != nil { return }
        await withCheckedContinuation { updateStarted = $0 }
    }

    func resumeSuspendedUpdate(returning profile: UserProfile) {
        updateContinuation?.resume(returning: profile)
        updateContinuation = nil
    }

    func waitForSuspendedFetch() async {
        if fetchContinuation != nil { return }
        await withCheckedContinuation { fetchStarted = $0 }
    }

    func resumeSuspendedFetch(returning profile: UserProfile) {
        fetchContinuation?.resume(returning: profile)
        fetchContinuation = nil
    }

    func resumeSuspendedFetch(throwing error: Error) {
        fetchContinuation?.resume(throwing: error)
        fetchContinuation = nil
    }
}

@MainActor
private final class Phase4AccountCenterStubRepository: AccountCenterRepository {
    var status = CampusCredentialStatus.empty
    var fetchStatusError: Error?
    var privacySettings = PrivacySettings.default
    var suspendNextPrivacyFetch = false
    var suspendNextPrivacyUpdate = false
    private var updateContinuation: CheckedContinuation<PrivacySettings, Error>?
    private var updateStarted: CheckedContinuation<Void, Never>?
    private(set) var quickAuthCalls = 0
    private var privacyContinuation: CheckedContinuation<PrivacySettings, Error>?
    private var privacyStarted: CheckedContinuation<Void, Never>?

    nonisolated deinit {}

    func fetchPrivacySettings() async throws -> PrivacySettings {
        if suspendNextPrivacyFetch {
            return try await withCheckedThrowingContinuation { cont in
                privacyContinuation = cont
                privacyStarted?.resume()
                privacyStarted = nil
            }
        }
        return privacySettings
    }

    func updatePrivacySettings(_ settings: PrivacySettings) async throws -> PrivacySettings {
        if suspendNextPrivacyUpdate {
            suspendNextPrivacyUpdate = false
            let saved = try await withCheckedThrowingContinuation { cont in
                updateContinuation = cont
                updateStarted?.resume()
                updateStarted = nil
            }
            privacySettings = saved
            return saved
        }
        privacySettings = settings
        return settings
    }

    func waitForSuspendedPrivacyUpdate() async {
        if updateContinuation != nil { return }
        await withCheckedContinuation { updateStarted = $0 }
    }

    func resumeSuspendedPrivacyUpdate(returning settings: PrivacySettings) {
        updateContinuation?.resume(returning: settings)
        updateContinuation = nil
    }

    func fetchLoginRecords() async throws -> [LoginRecordItem] { [] }
    func fetchPhoneAttributions() async throws -> [PhoneAttribution] { [] }
    func fetchPhoneStatus() async throws -> ContactBindingStatus {
        ContactBindingStatus(isBound: false, rawValue: nil, maskedValue: "", note: "", countryCode: nil, username: nil)
    }
    func sendPhoneVerification(areaCode: Int, phone: String) async throws {}
    func bindPhone(request: PhoneBindRequest) async throws -> ContactBindingStatus {
        ContactBindingStatus(isBound: true, rawValue: request.phone, maskedValue: request.phone, note: "", countryCode: nil, username: nil)
    }
    func unbindPhone() async throws -> ContactBindingStatus {
        ContactBindingStatus(isBound: false, rawValue: nil, maskedValue: "", note: "", countryCode: nil, username: nil)
    }
    func fetchEmailStatus() async throws -> ContactBindingStatus {
        ContactBindingStatus(isBound: false, rawValue: nil, maskedValue: "", note: "", countryCode: nil, username: nil)
    }
    func sendEmailVerification(email: String) async throws {}
    func bindEmail(email: String, randomCode: String) async throws -> ContactBindingStatus {
        ContactBindingStatus(isBound: true, rawValue: email, maskedValue: email, note: "", countryCode: nil, username: nil)
    }
    func unbindEmail() async throws -> ContactBindingStatus {
        ContactBindingStatus(isBound: false, rawValue: nil, maskedValue: "", note: "", countryCode: nil, username: nil)
    }
    func submitFeedback(_ submission: FeedbackSubmission) async throws {}
    func fetchDownloadStatus() async throws -> DownloadDataStatus { DownloadDataStatus(state: .idle, downloadURL: nil) }
    func startDataExport() async throws -> DownloadDataStatus { DownloadDataStatus(state: .exporting, downloadURL: nil) }
    func fetchDownloadURL() async throws -> DownloadDataStatus { DownloadDataStatus(state: .exported, downloadURL: nil) }
    var onAvatarFetch: (() -> Void)?
    func fetchAvatarState() async throws -> AvatarState {
        onAvatarFetch?()
        return AvatarState(url: "previous-avatar")
    }
    func uploadAvatar(_ avatar: UploadImageAsset) async throws -> AvatarState { AvatarState(url: nil) }
    func deleteAvatar() async throws -> AvatarState { AvatarState(url: nil) }
    func deleteAccount(password: String) async throws {}

    func fetchCampusCredentialStatus() async throws -> CampusCredentialStatus {
        if let fetchStatusError { throw fetchStatusError }
        return status
    }

    func recordCampusCredentialConsent(metadata: CampusCredentialConsentMetadata) async throws -> CampusCredentialStatus {
        status.hasActiveConsent = true
        status.consentedAt = "2026-12-07 19:00"
        return status
    }

    func revokeCampusCredentialConsent() async throws -> CampusCredentialStatus {
        // Deliberately leave stale fields in server response to verify local fail-closed clearing.
        status.hasActiveConsent = false
        status.quickAuthEnabled = false
        return status
    }

    func deleteCampusCredential() async throws -> CampusCredentialStatus {
        status.hasActiveConsent = false
        status.hasSavedCredential = false
        status.quickAuthEnabled = false
        return status
    }

    func setQuickAuthEnabled(_ enabled: Bool) async throws -> CampusCredentialStatus {
        quickAuthCalls += 1
        status.quickAuthEnabled = enabled
        return status
    }

    func waitForSuspendedPrivacyFetch() async {
        if privacyContinuation != nil { return }
        await withCheckedContinuation { privacyStarted = $0 }
    }

    func resumeSuspendedPrivacyFetch(returning settings: PrivacySettings) {
        privacyContinuation?.resume(returning: settings)
        privacyContinuation = nil
    }
}
