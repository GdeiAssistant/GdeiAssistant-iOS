import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class DatingViewModelTests: XCTestCase {

    func testInitialStateAndSynchronousRelease() {
        let hallVM = DatingHallViewModel(repository: MockDatingRepository())
        XCTAssertTrue(hallVM.profiles.isEmpty)
        XCTAssertEqual(hallVM.selectedArea, .girl)
        XCTAssertEqual(hallVM.displayState, .empty)

        let centerVM = DatingCenterViewModel(repository: MockDatingRepository())
        XCTAssertEqual(centerVM.selectedTab, .received)
        XCTAssertEqual(centerVM.displayState, .empty)

        for _ in 0..<20 {
            var candidate: DatingHallViewModel? = DatingHallViewModel(repository: MockDatingRepository())
            weak var weakCandidate = candidate
            candidate = nil
            XCTAssertNil(weakCandidate)
        }
    }

    func testHallErrorVsEmptyRetryBannerAndLatestRequestWins() async {
        let stub = DatingRepositoryStub()
        stub.shouldFail = true
        let vm = DatingHallViewModel(repository: stub)

        await vm.refresh()
        XCTAssertEqual(vm.displayState, .error(DatingStubError.unavailable.localizedDescription))
        XCTAssertNotNil(vm.errorMessage)

        stub.shouldFail = false
        stub.profilesByArea[.girl] = [Self.makeProfile(id: "g1", area: .girl)]
        stub.profilesByArea[.boy] = [Self.makeProfile(id: "b1", area: .boy)]

        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertEqual(vm.profiles.map(\.id), ["g1"])

        // Failed refresh keeps existing profiles for retry banner.
        stub.shouldFail = true
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertEqual(vm.profiles.map(\.id), ["g1"])
        XCTAssertNotNil(vm.errorMessage)

        // Cancelled refresh is silent.
        stub.shouldFail = false
        stub.nextError = CancellationError()
        await vm.refresh()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertNil(vm.errorMessage)
        stub.nextError = nil

        // Fast area switching: stale success is ignored.
        stub.suspendArea = .girl
        let staleGirlTask = Task { await vm.refresh() }
        await stub.waitForSuspendedProfiles()

        await vm.updateArea(.boy)
        XCTAssertEqual(vm.selectedArea, .boy)
        XCTAssertEqual(vm.profiles.map(\.id), ["b1"])

        stub.resumeSuspendedProfiles(returning: [Self.makeProfile(id: "stale-girl", area: .girl)])
        await staleGirlTask.value
        XCTAssertEqual(vm.profiles.map(\.id), ["b1"])
        XCTAssertNil(vm.errorMessage)

        // Fast area switching: stale failure is ignored.
        stub.suspendArea = .boy
        let failingBoyTask = Task { await vm.refresh() }
        await stub.waitForSuspendedProfiles()

        await vm.updateArea(.girl)
        XCTAssertEqual(vm.profiles.map(\.id), ["g1"])

        stub.resumeSuspendedProfiles(throwing: DatingStubError.unavailable)
        await failingBoyTask.value
        XCTAssertEqual(vm.profiles.map(\.id), ["g1"])
        XCTAssertNil(vm.errorMessage)
        XCTAssertFalse(vm.isLoading)
    }

    func testDatingCenterTabsErrorRetryBannerLatestWinsAndActions() async {
        XCTAssertEqual(DatingCenterTab.allCases, [.received, .sent, .posts])

        let stub = DatingRepositoryStub()
        stub.shouldFail = true
        let vm = DatingCenterViewModel(repository: stub)

        await vm.loadData()
        XCTAssertEqual(vm.displayState, .error(DatingStubError.unavailable.localizedDescription))

        stub.shouldFail = false
        stub.receivedToReturn = [DatingReceivedPick(id: "r1", senderName: "晴天", content: "你好", time: "刚刚", status: .pending, avatarURL: nil)]
        stub.sentToReturn = [DatingSentPick(id: "s1", targetName: "晚风", content: "一起自习", status: .accepted, targetQq: "12345", targetWechat: "wf", targetAvatarURL: nil)]
        stub.myPostsToReturn = [DatingMyPost(id: "p1", name: "室友", imageURL: nil, publishTime: "已发布", grade: "大二", faculty: "计算机", hometown: "广州", area: .girl, state: 1)]

        await vm.loadData()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertEqual(vm.receivedItems.map(\.id), ["r1"])

        // Failed refresh keeps items and sets errorMessage for retry banner.
        stub.shouldFail = true
        await vm.loadData()
        XCTAssertEqual(vm.displayState, .content)
        XCTAssertEqual(vm.receivedItems.map(\.id), ["r1"])
        XCTAssertNotNil(vm.errorMessage)
        stub.shouldFail = false

        // Stale tab failure does not clobber newer tab.
        stub.suspendReceived = true
        let staleReceivedTask = Task { await vm.selectTab(.received) }
        await stub.waitForSuspendedReceived()

        await vm.selectTab(.sent)
        XCTAssertEqual(vm.selectedTab, .sent)
        XCTAssertEqual(vm.sentItems.map(\.id), ["s1"])

        stub.resumeSuspendedReceived(throwing: DatingStubError.unavailable)
        await staleReceivedTask.value
        XCTAssertEqual(vm.selectedTab, .sent)
        XCTAssertNil(vm.errorMessage)

        // Approve/reject and hide actions persist through repository.
        await vm.selectTab(.received)
        await vm.updatePickState(id: "r1", state: .accepted)
        XCTAssertEqual(stub.updatedPickStates.last?.state, .accepted)
        XCTAssertNotNil(vm.actionMessage)

        await vm.selectTab(.posts)
        await vm.hideProfile(id: "p1")
        XCTAssertEqual(stub.hiddenProfileIDs, ["p1"])
    }

    func testPublishValidationAndHallPickActionsWired() async throws {
        XCTAssertEqual(DatingArea.allCases.map(\.rawValue), [0, 1])

        let publishVM = PublishDatingViewModel(profileRepository: MockProfileRepository())
        await publishVM.loadFacultyOptionsIfNeeded()
        XCTAssertFalse(publishVM.facultyOptions.isEmpty)

        XCTAssertNil(publishVM.buildDraft())
        XCTAssertNotNil(publishVM.failureMessage)

        publishVM.nickname = "小海"
        publishVM.selectedFaculty = publishVM.facultyOptions.first(where: { $0 != ProfileFormSupport.unselectedOption }) ?? "计算机科学系"
        publishVM.hometown = "广州"
        publishVM.content = "作息规律，喜欢摄影。"
        publishVM.selectedGrade = 2
        publishVM.selectedArea = .girl
        publishVM.qq = "123456"
        publishVM.wechat = "xiaohai"

        let draft = try XCTUnwrap(publishVM.buildDraft())
        XCTAssertEqual(draft.grade, 2)
        XCTAssertEqual(draft.area, .girl)

        let repository = MockDatingRepository()
        let hallVM = DatingHallViewModel(repository: repository)
        await hallVM.refresh()
        let first = try XCTUnwrap(hallVM.profiles.first)

        try await hallVM.publish(draft: draft)
        try await hallVM.submitPick(profileID: first.id, content: "想认识一下")
        let detail = try await hallVM.fetchDetail(profileID: first.id)
        XCTAssertTrue(detail.isPickNotAvailable)
    }

    func testDetailFailedRefreshKeepsLoadedDetailWithInlineBanner() async throws {
        let hallVM = DatingHallViewModel(repository: MockDatingRepository())
        await hallVM.refresh()
        let first = try XCTUnwrap(hallVM.profiles.first)
        let loaded = try await hallVM.fetchDetail(profileID: first.id)

        var shouldFail = false
        let detailVM = DatingDetailViewModel(profileID: first.id) { _ in
            if shouldFail { throw DatingStubError.unavailable }
            return loaded
        }
        XCTAssertEqual(detailVM.screen, .loading)

        await detailVM.load()
        XCTAssertEqual(detailVM.screen, .content(banner: nil))

        shouldFail = true
        await detailVM.load()
        XCTAssertEqual(detailVM.detail, loaded)
        XCTAssertEqual(detailVM.screen, .content(banner: DatingStubError.unavailable.localizedDescription))

        shouldFail = false
        await detailVM.load()
        XCTAssertEqual(detailVM.screen, .content(banner: nil))
    }

    func testStaleDetailRefreshCannotOverwriteNewerLoadOrShowBanner() async throws {
        let hallVM = DatingHallViewModel(repository: MockDatingRepository())
        await hallVM.refresh()
        let first = try XCTUnwrap(hallVM.profiles.first)
        let loaded = try await hallVM.fetchDetail(profileID: first.id)
        let open = DatingProfileDetail(profile: loaded.profile, isPickNotAvailable: false)
        let sent = DatingProfileDetail(profile: loaded.profile, isPickNotAvailable: true)

        for staleFails in [false, true] {
            var pending: CheckedContinuation<DatingProfileDetail, Error>?
            var calls = 0
            let detailVM = DatingDetailViewModel(profileID: first.id) { _ in
                calls += 1
                if calls == 1 {
                    return try await withCheckedThrowingContinuation { pending = $0 }
                }
                return sent
            }

            let staleRefresh = Task { await detailVM.load() }
            while pending == nil { await Task.yield() }
            await detailVM.load()
            XCTAssertEqual(detailVM.detail, sent)

            if staleFails {
                pending?.resume(throwing: DatingStubError.unavailable)
            } else {
                pending?.resume(returning: open)
            }
            await staleRefresh.value
            XCTAssertEqual(detailVM.detail, sent, "older refresh must not restore the open pick form")
            XCTAssertEqual(detailVM.screen, .content(banner: nil))
            XCTAssertFalse(detailVM.isLoading)
        }
    }

    func testPickMarkedSentLocallyEvenWhenFollowUpDetailFails() async throws {
        let hallVM = DatingHallViewModel(repository: MockDatingRepository())
        await hallVM.refresh()
        let first = try XCTUnwrap(hallVM.profiles.first)
        let loaded = try await hallVM.fetchDetail(profileID: first.id)
        let open = DatingProfileDetail(profile: loaded.profile, isPickNotAvailable: false)

        var shouldFail = false
        let detailVM = DatingDetailViewModel(profileID: first.id) { _ in
            if shouldFail { throw DatingStubError.unavailable }
            return open
        }
        await detailVM.load()
        XCTAssertEqual(detailVM.detail?.isPickNotAvailable, false)

        detailVM.markPickSent()
        shouldFail = true
        await detailVM.load()
        XCTAssertEqual(detailVM.detail?.isPickNotAvailable, true, "failed GET keeps the sent state, so no second POST")
    }

    func testDetailFirstLoadFailureShowsFullScreenError() async {
        let detailVM = DatingDetailViewModel(profileID: "x") { _ in throw DatingStubError.unavailable }
        await detailVM.load()
        XCTAssertEqual(detailVM.screen, .error(DatingStubError.unavailable.localizedDescription))
    }

    private static func makeProfile(id: String, area: DatingArea) -> DatingProfile {
        DatingProfile(
            id: id,
            nickname: "昵称 \(id)",
            headline: "大二 · 计算机",
            college: "计算机",
            major: "广州",
            grade: "大二",
            tags: [],
            bio: "简介 \(id)",
            imageURL: nil,
            hometown: "广州",
            qq: nil,
            wechat: nil,
            isContactVisible: false,
            area: area,
            authorId: "author-\(id)"
        )
    }
}

private enum DatingStubError: LocalizedError {
    case unavailable

    var errorDescription: String? { "Dating network failure" }
}

@MainActor
private final class DatingRepositoryStub: DatingRepository {
    var shouldFail = false
    var nextError: Error?
    var profilesByArea: [DatingArea: [DatingProfile]] = [:]
    var receivedToReturn: [DatingReceivedPick] = []
    var sentToReturn: [DatingSentPick] = []
    var myPostsToReturn: [DatingMyPost] = []
    var suspendArea: DatingArea?
    var suspendReceived = false
    private(set) var updatedPickStates: [(id: String, state: DatingPickStatus)] = []
    private(set) var hiddenProfileIDs: [String] = []

    private var profilesContinuation: CheckedContinuation<[DatingProfile], Error>?
    private var waitProfilesContinuation: CheckedContinuation<Void, Never>?
    private var receivedContinuation: CheckedContinuation<[DatingReceivedPick], Error>?
    private var waitReceivedContinuation: CheckedContinuation<Void, Never>?

    nonisolated deinit {}

    func waitForSuspendedProfiles() async {
        if profilesContinuation != nil { return }
        await withCheckedContinuation { waitProfilesContinuation = $0 }
    }

    func resumeSuspendedProfiles(returning items: [DatingProfile]) {
        let cont = profilesContinuation
        profilesContinuation = nil
        cont?.resume(returning: items)
    }

    func resumeSuspendedProfiles(throwing error: Error) {
        let cont = profilesContinuation
        profilesContinuation = nil
        cont?.resume(throwing: error)
    }

    func waitForSuspendedReceived() async {
        if receivedContinuation != nil { return }
        await withCheckedContinuation { waitReceivedContinuation = $0 }
    }

    func resumeSuspendedReceived(throwing error: Error) {
        let cont = receivedContinuation
        receivedContinuation = nil
        cont?.resume(throwing: error)
    }

    func fetchProfiles(filter: DatingFilter) async throws -> [DatingProfile] {
        if suspendArea == filter.area {
            suspendArea = nil
            return try await withCheckedThrowingContinuation { cont in
                profilesContinuation = cont
                waitProfilesContinuation?.resume()
                waitProfilesContinuation = nil
            }
        }
        if let nextError { throw nextError }
        if shouldFail { throw DatingStubError.unavailable }
        return profilesByArea[filter.area] ?? []
    }

    func fetchProfileDetail(profileID: String) async throws -> DatingProfileDetail { throw DatingStubError.unavailable }
    func publishProfile(draft: DatingPublishDraft) async throws {}
    func submitPick(profileID: String, content: String) async throws {}

    func fetchReceivedPicks() async throws -> [DatingReceivedPick] {
        if suspendReceived {
            suspendReceived = false
            return try await withCheckedThrowingContinuation { cont in
                receivedContinuation = cont
                waitReceivedContinuation?.resume()
                waitReceivedContinuation = nil
            }
        }
        if let nextError { throw nextError }
        if shouldFail { throw DatingStubError.unavailable }
        return receivedToReturn
    }

    func fetchSentPicks() async throws -> [DatingSentPick] {
        if let nextError { throw nextError }
        if shouldFail { throw DatingStubError.unavailable }
        return sentToReturn
    }

    func fetchMyPosts() async throws -> [DatingMyPost] {
        if let nextError { throw nextError }
        if shouldFail { throw DatingStubError.unavailable }
        return myPostsToReturn
    }

    func updatePickState(pickID: String, state: DatingPickStatus) async throws {
        updatedPickStates.append((id: pickID, state: state))
    }

    func hideProfile(profileID: String) async throws {
        hiddenProfileIDs.append(profileID)
        myPostsToReturn.removeAll { $0.id == profileID }
    }
}
