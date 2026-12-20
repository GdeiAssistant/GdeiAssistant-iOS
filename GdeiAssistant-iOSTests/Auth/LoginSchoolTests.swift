import SwiftUI
import UIKit
import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class LoginSchoolTests: XCTestCase {
    private let primary = LoginSchool(access: .gdei, name: "Primary", experimental: false)
    private let other = LoginSchool(
        access: SchoolAccess(id: "example", capabilities: ["academic"]),
        name: "Second", experimental: true
    )

    private func makeManager(
        _ repository: AuthRepositorySpy,
        storage: TrackingTokenStorage = TrackingTokenStorage(),
        state: SessionState
    ) -> AuthManager {
        let manager = AuthManager(tokenStorage: storage, sessionState: state)
        manager.configure(repository: repository, dataSourceModeProvider: { .remote })
        return manager
    }

    private func makeForm(_ repository: AuthRepositorySpy) async -> LoginViewModel {
        let viewModel = LoginViewModel(authManager: makeManager(repository, state: SessionState()))
        viewModel.username = " student "
        viewModel.password = "test"
        viewModel.campusCredentialConsentChecked = true
        await viewModel.loadSchools()
        return viewModel
    }

    func testCatalogueDeduplicatesHidesDemoAndDefaultsMissingExperimentalFlag() throws {
        let data = Data("""
        [{"id":"demo"},{"id":""},{},{"id":"gdei","name":" Primary ","isDefault":true,
        "capabilities":["academic","card"]},{"id":"example","name":"Second","experimental":true,
        "capabilities":["academic"]},{"id":"example","name":"duplicate"}]
        """.utf8)
        let schools = AuthRemoteMapper.mapSchools(try JSONDecoder().decode([LoginSchoolDTO].self, from: data))
        XCTAssertEqual(schools, [primary, other])
        XCTAssertTrue(other.displayName.contains(localizedString("login.school.experimental")))
    }

    func testCompletingCredentialsRevealsSubmitAboveKeyboardWithAndWithoutPicker() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let suite = "gdeiassistant.login.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            window.isHidden = true
            defaults.removePersistentDomain(forName: suite)
        }
        let preferences = UserPreferences(defaults: defaults)
        preferences.setUseMockData(true)
        let environment = AppEnvironment(networkEnvironment: .dev, dataSourceMode: .mock)
        let clock = ContinuousClock()

        // Reproduce the space left between the navigation bar and input assistant
        // without depending on the simulator's software keyboard setting.
        let keyboardTop: CGFloat = 539
        let viewportHeight = keyboardTop - 116
        for schools in [[primary], [primary, other]] {
            let repository = AuthRepositorySpy()
            repository.schools = schools
            let manager = AuthManager(tokenStorage: InMemoryTokenStorage(), sessionState: SessionState())
            manager.configure(repository: repository, dataSourceModeProvider: { .mock })
            let form = LoginViewModel(authManager: manager)
            await form.loadSchools()
            form.username = "student"

            let content = LoginView(viewModel: form, onOtherSchool: {})
                .environmentObject(preferences)
                .environmentObject(environment)
                .environment(\.locale, Locale(identifier: "zh-Hans"))
                .dynamicTypeSize(.large)
                .frame(width: 402, height: viewportHeight)
            let host = UIHostingController(rootView: content)
            window.rootViewController = host
            window.isHidden = false
            let layoutDeadline = clock.now + .seconds(2)
            while loginScrollView(in: host.view) == nil && clock.now < layoutDeadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            let scroll = try XCTUnwrap(loginScrollView(in: host.view))
            XCTAssertEqual(form.showsSchoolPicker, schools.count > 1)
            XCTAssertFalse(form.canSubmit)

            form.password = "test"
            XCTAssertTrue(form.canSubmit)
            // The bottom of the 74 pt button was at 615.7 / 685.3 in the two
            // failing layouts. The constrained host also contains the navigation bar.
            let minimumTravel: CGFloat = (form.showsSchoolPicker ? 685.3 : 615.7) - keyboardTop
            let deadline = clock.now + .seconds(2)
            while scroll.contentOffset.y + scroll.adjustedContentInset.top < minimumTravel && clock.now < deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertGreaterThanOrEqual(scroll.contentOffset.y + scroll.adjustedContentInset.top, minimumTravel)
            XCTAssertTrue(repository.loginRequests.isEmpty)
        }
    }

    private func loginScrollView(in view: UIView) -> UIScrollView? {
        if let scroll = view as? UIScrollView, scroll.contentSize.height > scroll.bounds.height {
            return scroll
        }
        for child in view.subviews {
            if let scroll = loginScrollView(in: child) { return scroll }
        }
        return nil
    }

    func testFailedEmptyAndSingleCataloguesKeepOriginalLoginBody() async throws {
        let catalogues: [[LoginSchool]] = [[], [primary], [other]]
        for list in catalogues {
            let repository = AuthRepositorySpy()
            repository.schools = list
            if list.isEmpty { repository.schoolsError = NetworkError.invalidResponse }
            let form = await makeForm(repository)
            XCTAssertFalse(form.showsSchoolPicker)
            await form.login()
            let request = try XCTUnwrap(repository.loginRequests.first)
            let data = try JSONEncoder().encode(AuthRemoteMapper.mapLoginRequest(request))
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            XCTAssertEqual(Set(body.keys), ["username", "password", "campusCredentialConsent", "consentScene"])
            XCTAssertEqual(body["username"] as? String, "student")
            XCTAssertEqual(body["campusCredentialConsent"] as? Bool, true)
        }
    }

    func testPreselectionUsesGdeiRegardlessOfOrderAndOnlyOtherSchoolSendsID() async throws {
        for selected in [primary, other] {
            let repository = AuthRepositorySpy()
            repository.schools = [other, primary]
            let form = await makeForm(repository)
            XCTAssertTrue(form.showsSchoolPicker)
            XCTAssertEqual(form.selectedSchool, primary)
            if selected == other { form.selectSchool(other) }
            await form.login()
            let request = try XCTUnwrap(repository.loginRequests.first)
            let data = try JSONEncoder().encode(AuthRemoteMapper.mapLoginRequest(request))
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            XCTAssertEqual(body["username"] as? String, "student")
            XCTAssertEqual(body["schoolId"] as? String, selected == other ? "example" : nil)
            XCTAssertEqual(body.keys.contains("schoolId"), selected == other)
        }
    }

    func testUnavailableRefreshesOnceAndRequiresExplicitReselectionEvenIfRefreshFails() async {
        for fails in [false, true] {
            let repository = AuthRepositorySpy()
            repository.schools = [primary, other]
            let form = await makeForm(repository)
            form.selectSchool(other)
            repository.loginError = NetworkError.contract(statusCode: 400, message: "", errorCode: "SCHOOL_NOT_AVAILABLE")
            if fails { repository.schoolsError = NetworkError.invalidResponse }
            await form.login()
            XCTAssertEqual(repository.schoolRequests, 2)
            XCTAssertEqual(repository.loginRequests.count, 1)
            XCTAssertNil(form.selectedSchool)
            XCTAssertFalse(form.showImportHint)
            XCTAssertTrue(form.password.isEmpty)
            XCTAssertEqual(form.errorMessage, localizedString("login.school.reselect"))
            form.password = "replacement"
            XCTAssertFalse(form.canSubmit)
            form.selectSchool(primary)
            XCTAssertTrue(form.canSubmit)
            XCTAssertNil(form.errorMessage)
        }
    }

    func testUnavailableRefreshToSingleSchoolRestoresDefaultRequest() async {
        let repository = AuthRepositorySpy()
        repository.schools = [primary, other]
        let form = await makeForm(repository)
        form.selectSchool(other)
        repository.schools = [primary]
        repository.loginError = NetworkError.contract(statusCode: 400, message: "", errorCode: "SCHOOL_NOT_AVAILABLE")
        await form.login()
        XCTAssertFalse(form.showsSchoolPicker)
        XCTAssertEqual(form.errorMessage, localizedString("login.school.removed"))
        XCTAssertFalse(form.canSubmit)
        form.password = "replacement"
        repository.loginError = nil
        await form.login()
        XCTAssertEqual(repository.loginRequests.count, 2)
        XCTAssertNil(repository.loginRequests.last?.schoolId)
    }

    func testHintIsLimitedToExperimentalServiceFailuresAndResetsOnSelection() async {
        let repository = AuthRepositorySpy()
        repository.schools = [primary, other]
        let form = await makeForm(repository)
        let failures: [(NetworkError, Bool)] = [
            (.httpStatus(503, ""), true), (.httpStatus(408, ""), true),
            (.server(code: 50001, message: ""), true), (.server(code: 50301, message: ""), true),
            (.transport(URLError(.timedOut)), true), (.transport(URLError(.cancelled)), false),
            (.unauthorized, false), (.server(code: 40017, message: ""), false),
            (.httpStatus(429, ""), false), (.httpStatus(401, ""), false),
            (.contract(statusCode: 429, message: "", errorCode: "LOGIN_THROTTLED"), false)
        ]
        form.selectSchool(other)
        for (failure, expected) in failures {
            repository.loginError = failure
            await form.login()
            XCTAssertEqual(form.showImportHint, expected)
        }
        repository.loginError = NetworkError.httpStatus(500, "")
        await form.login()
        XCTAssertTrue(form.showImportHint)
        form.selectSchool(primary)
        XCTAssertFalse(form.showImportHint)
        await form.login()
        XCTAssertFalse(form.showImportHint)
    }

    func testDefaultSchoolAlwaysStoresTheBareTokenRegardlessOfCapabilities() async throws {
        let repository = AuthRepositorySpy()
        repository.loginResponse = LoginResponse(token: "header.payload.signature")
        let variants: [Set<String>] = [[], ["card"], ["academic"], ["academic", "card"]]
        for capabilities in variants {
            let storage = TrackingTokenStorage()
            let manager = makeManager(repository, storage: storage, state: SessionState())
            let school = SchoolAccess(id: "gdei", capabilities: capabilities)
            try await manager.login(username: "student", password: "test", school: school)
            XCTAssertEqual(storage.savedTokens, [repository.loginResponse.token])
            XCTAssertFalse(manager.hasNonDefaultSchool)
        }
    }

    func testPlainStoredTokenRestoresDefaultSchoolWithoutRewritingIt() async throws {
        let repository = AuthRepositorySpy()
        let storage = TrackingTokenStorage()
        try storage.saveToken("header.payload.signature")
        let state = SessionState()
        let manager = makeManager(repository, storage: storage, state: state)
        await manager.restoreSession()
        XCTAssertTrue(state.isLoggedIn)
        XCTAssertEqual(state.currentUser, repository.profile)
        XCTAssertEqual(state.school, .gdei)
        XCTAssertEqual(manager.currentToken(), "header.payload.signature")
        XCTAssertEqual(storage.savedTokens, ["header.payload.signature"])
    }

    func testSchoolFollowsBearerAcrossRestoreAndIsClearedOnLogoutAndExpiry() async throws {
        let repository = AuthRepositorySpy()
        let storage = TrackingTokenStorage()
        let state = SessionState()
        let manager = makeManager(repository, storage: storage, state: state)
        try await manager.login(username: "student", password: "test", school: other.access)
        XCTAssertEqual(state.school, other.access)
        let restored = SessionState()
        let next = makeManager(repository, storage: storage, state: restored)
        await next.restoreSession()
        XCTAssertEqual(restored.school, other.access)
        XCTAssertEqual(next.currentToken(), repository.loginResponse.token)
        repository.logoutError = NetworkError.invalidResponse
        await next.logout()
        XCTAssertNil(restored.school)
        XCTAssertNil(storage.token)
        try await next.login(username: "student", password: "test", school: other.access)
        next.handleUnauthorized()
        XCTAssertNil(restored.school)
        XCTAssertNil(storage.token)
        try storage.saveToken("legacy")
        await next.restoreSession()
        XCTAssertEqual(restored.school, .gdei)
    }

    func testFilteringIncludesOnlyVerifiedDestinationsEvenForSectionAndTitleSearch() {
        let allowed: Set<AppDestination> = [
            .grade, .schedule, .delivery, .marketplace, .lostFound, .topic, .express, .secret, .dating, .photograph
        ]
        let entries = HomeEntryConfig.filteredSections(matching: "", school: other.access).flatMap(\.entries)
        XCTAssertEqual(Set(entries.map(\.destination)), allowed)
        let study = HomeEntryConfig.filteredSections(matching: HomeSection.study.title, school: other.access)
        XCTAssertEqual(study.first?.entries.map(\.destination), [.schedule, .grade])
        let card = HomeEntryConfig.filteredSections(matching: AppDestination.card.title, school: other.access)
        XCTAssertFalse(card.flatMap(\.entries).contains { $0.destination == .card })
        XCTAssertFalse(other.access.allows(.news))
        XCTAssertTrue(HomeEntryConfig.allEntries.allSatisfy { SchoolAccess.gdei.allows($0.destination) })
    }

    func testAdapterKeepsSocialMessagesAndNoticesButSkipsSchoolNews() async {
        let messages = MessagesViewModel(
            school: other.access, newsRepository: MockNewsRepository(), messagesRepository: MockMessagesRepository()
        )
        XCTAssertEqual(messages.visibleSections, [.directMessages, .festival, .systemNotices, .interaction])
        messages.selectedTab = .notices
        XCTAssertEqual(messages.visibleSections, [.festival, .systemNotices])
        await messages.refreshNews()
        XCTAssertTrue(messages.newsItems.isEmpty)
        XCTAssertNil(messages.newsErrorMessage)
    }

    func testSecondMockSchoolDoesNotInheritTheDefaultAvatar() async throws {
        let container = AppContainer.testing
        TestLifetimeRetainer.retain(container)
        container.environment.updateDataSourceMode(.mock)
        _ = try XCTUnwrap(container.accountCenterRepository as? MockAccountCenterRepository)
        let session = container.sessionState
        session.markLoggedIn(user: MockFactory.makeUserProfile())
        let primaryAvatar = container.makeAvatarEditViewModel()
        await primaryAvatar.load()
        XCTAssertNotNil(primaryAvatar.avatarState.url)

        session.markLoggedOut()
        session.markLoggedIn(user: MockLoginSchools.profile, school: MockLoginSchools.second.access)
        let secondAvatar = container.makeAvatarEditViewModel()
        await secondAvatar.load()
        XCTAssertNil(secondAvatar.avatarState.url)
        XCTAssertEqual(session.currentUser, MockLoginSchools.profile)
    }

    func testProfileFailureRollsBackSchoolAndBearer() async {
        let repository = AuthRepositorySpy()
        repository.profileError = NetworkError.invalidResponse
        let storage = TrackingTokenStorage()
        let state = SessionState()
        let manager = makeManager(repository, storage: storage, state: state)
        do {
            try await manager.login(username: "student", password: "test", school: other.access)
            XCTFail("Expected profile failure")
        } catch {
            XCTAssertNil(state.school)
            XCTAssertNil(manager.currentToken())
            XCTAssertNil(storage.token)
        }
    }

    func testNoAcademicCapabilitySkipsHomeTimetableAndDisabledScheduleDoesNotLoop() async {
        let repository = UnavailableSchoolSchedule()
        let signInOnly = SchoolAccess(id: "limited", capabilities: [])
        let limited = HomeViewModel(school: signInOnly, scheduleRepository: repository)
        await limited.loadIfNeeded()
        await limited.refresh()
        XCTAssertEqual(repository.requests, 0)
        XCTAssertFalse(signInOnly.allows(.grade))
        XCTAssertFalse(HomeEntryConfig.filteredSections(matching: "", school: signInOnly).contains { $0.section == .study })

        let academic = HomeViewModel(school: other.access, scheduleRepository: repository)
        await academic.loadIfNeeded()
        await academic.loadIfNeeded()
        await academic.refresh()
        XCTAssertTrue(academic.scheduleUnavailable)
        XCTAssertFalse(academic.scheduleLoadFailed)
        XCTAssertEqual(repository.requests, 1)
        XCTAssertEqual(repository.sectionTimeRequests, 0)
    }
}

@MainActor
private final class UnavailableSchoolSchedule: ScheduleRepository {
    var requests = 0
    var sectionTimeRequests = 0

    func fetchCurrentWeeklySchedule() async throws -> WeeklySchedule {
        requests += 1
        throw NetworkError.schoolFeatureUnavailable
    }

    func fetchWeeklySchedule(weekIndex: Int?) async throws -> WeeklySchedule {
        try await fetchCurrentWeeklySchedule()
    }

    func fetchSectionTimes() async throws -> SectionTimes {
        sectionTimeRequests += 1
        throw ScheduleSectionTimesError.unavailable
    }
}
