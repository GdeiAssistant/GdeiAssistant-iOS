import Combine
import UIKit
import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class SocialPhase4ViewModelTests: XCTestCase {
    func testChatFailedTextSendAndRetryPreservesClientMessageID() async throws {
        let repository = SocialPhase4StubRepository()
        repository.sendTextError = SocialPhase4StubError.networkDown
        let realtime = NoopSocialRealtimeManager()
        let vm = ChatThreadViewModel(conversationID: "conv-1", repository: repository, realtimeManager: realtime)
        TestLifetimeRetainer.retain(vm)
        defer { vm.stop() }

        await vm.start()
        vm.draft = "今晚八点见"
        await vm.send()

        let failed = try XCTUnwrap(vm.messages.first(where: { $0.deliveryState == .failed }))
        XCTAssertEqual(failed.content, "今晚八点见")
        XCTAssertEqual(repository.sendTextCalls, 1)

        repository.sendTextError = nil
        await vm.retry(failed)

        let retried = try XCTUnwrap(vm.messages.first(where: { $0.clientMessageId == failed.clientMessageId }))
        XCTAssertEqual(retried.deliveryState, .sent)
        XCTAssertEqual(vm.messages.filter { $0.clientMessageId == failed.clientMessageId }.count, 1)
        XCTAssertEqual(repository.sendTextCalls, 2)
    }

    func testChatSendPermissionFailClosedAcrossTextImageAndFailedRetry() async throws {
        let repository = SocialPhase4StubRepository()
        repository.sendTextError = SocialPhase4StubError.networkDown
        repository.sendImageError = SocialPhase4StubError.networkDown
        let realtime = NoopSocialRealtimeManager()
        let vm = ChatThreadViewModel(conversationID: "conv-1", repository: repository, realtimeManager: realtime)
        TestLifetimeRetainer.retain(vm)
        defer { vm.stop() }

        await vm.start()
        XCTAssertTrue(vm.canSendText)
        XCTAssertTrue(vm.canSendImage)

        // Create one failed text message and one failed image message while allowed.
        vm.draft = "hello"
        await vm.send()
        let failedText = try XCTUnwrap(vm.messages.first(where: { $0.type == .text && $0.deliveryState == .failed }))

        let sampleImage = try XCTUnwrap(UIImage(data: MockSocialSeed.seedJPEGData))
        vm.setDraftImage(sampleImage)
        await vm.send()
        let failedImage = try XCTUnwrap(vm.messages.first(where: { $0.type == .image && $0.deliveryState == .failed }))

        XCTAssertEqual(repository.sendTextCalls, 1)
        XCTAssertEqual(repository.sendImageCalls, 1)

        // Permission flips to denied.
        repository.canSend = false
        repository.sendTextError = nil
        repository.sendImageError = nil
        await vm.refreshPermissions()
        XCTAssertFalse(vm.canSendText)
        XCTAssertFalse(vm.canSendImage)

        // Text send blocked.
        vm.draft = "blocked text"
        await vm.send()
        XCTAssertEqual(repository.sendTextCalls, 1)

        // Image send blocked.
        vm.setDraftImage(sampleImage)
        await vm.sendDraftImage()
        XCTAssertEqual(repository.sendImageCalls, 1)

        // Failed text retry blocked.
        await vm.retry(failedText)
        XCTAssertEqual(repository.sendTextCalls, 1)
        let stillFailedText = try XCTUnwrap(vm.messages.first(where: { $0.clientMessageId == failedText.clientMessageId }))
        XCTAssertEqual(stillFailedText.deliveryState, .failed)

        // Failed image retry blocked.
        await vm.retry(failedImage)
        XCTAssertEqual(repository.sendImageCalls, 1)
        let stillFailedImage = try XCTUnwrap(vm.messages.first(where: { $0.clientMessageId == failedImage.clientMessageId }))
        XCTAssertEqual(stillFailedImage.deliveryState, .failed)
    }

    func testChatLateCannotSendAppliesAndLaterFailureOrStaleAllowCannotUndoIt() async {
        let repository = SocialPhase4StubRepository()
        let realtime = NoopSocialRealtimeManager()
        let vm = ChatThreadViewModel(conversationID: "conv-1", repository: repository, realtimeManager: realtime)
        TestLifetimeRetainer.retain(vm)
        defer { vm.stop() }

        await vm.start()
        XCTAssertTrue(vm.canSendText)

        // Case 1: Req 1 suspended, Req 2 resolves with canSend=true, then Req 1 resolves LATE with canSend=false.
        repository.suspendNextConversationFetch = true
        let lateDenyTask = Task { await vm.refreshPermissions() }
        await repository.waitForSuspendedConversationFetch()

        repository.suspendNextConversationFetch = false
        repository.canSend = true
        await vm.refreshPermissions()
        XCTAssertTrue(vm.canSendText)

        repository.resumeSuspendedConversationFetch(returning: repository.makeConversationSummary(canSend: false))
        await lateDenyTask.value
        XCTAssertFalse(vm.canSendText, "Late 'cannot send' answer must still apply")

        // Case 2: A later failed permission fetch must not undo 'cannot send'.
        repository.conversationError = SocialPhase4StubError.networkDown
        await vm.refreshPermissions()
        XCTAssertFalse(vm.canSendText, "Later failed request must not undo denied permission")
        repository.conversationError = nil

        // Case 3: Stale 'canSend=true' arriving after a newer 'canSend=false' must NOT re-enable sending.
        repository.suspendNextConversationFetch = true
        let staleAllowTask = Task { await vm.refreshPermissions() }
        await repository.waitForSuspendedConversationFetch()

        repository.suspendNextConversationFetch = false
        repository.canSend = false
        await vm.refreshPermissions()
        XCTAssertFalse(vm.canSendText)

        repository.resumeSuspendedConversationFetch(returning: repository.makeConversationSummary(canSend: true))
        await staleAllowTask.value
        XCTAssertFalse(vm.canSendText, "Stale 'can send' must not override newer 'cannot send'")
    }

    func testChatLateImageDisabledAnswerAppliesAndBlocksImageSendAndRetry() async throws {
        let repository = SocialPhase4StubRepository()
        repository.sendImageError = SocialPhase4StubError.networkDown
        let realtime = NoopSocialRealtimeManager()
        let vm = ChatThreadViewModel(conversationID: "conv-1", repository: repository, realtimeManager: realtime)
        TestLifetimeRetainer.retain(vm)
        defer { vm.stop() }

        await vm.start()
        let sampleImage = try XCTUnwrap(UIImage(data: MockSocialSeed.seedJPEGData))
        vm.setDraftImage(sampleImage)
        await vm.send()
        let failedImage = try XCTUnwrap(vm.messages.first(where: { $0.type == .image && $0.deliveryState == .failed }))
        XCTAssertEqual(repository.sendImageCalls, 1)
        repository.sendImageError = nil

        // Old request is in flight; the newer one allows images; the old one then answers
        // canSend=true with imageMessagingEnabled=false.
        repository.suspendNextConversationFetch = true
        let lateTask = Task { await vm.refreshPermissions() }
        await repository.waitForSuspendedConversationFetch()
        repository.suspendNextConversationFetch = false
        await vm.refreshPermissions()
        XCTAssertTrue(vm.canSendImage)

        repository.resumeSuspendedConversationFetch(
            returning: repository.makeConversationSummary(canSend: true, imageEnabled: false)
        )
        await lateTask.value
        XCTAssertFalse(vm.canSendImage, "Late image-disabled answer must still apply")
        XCTAssertTrue(vm.canSendText)

        // The refresh on a blocked attempt returns the permissive answer, so keep the server denying.
        repository.imageMessagingEnabled = false
        vm.setDraftImage(sampleImage)
        await vm.sendDraftImage()
        XCTAssertEqual(repository.sendImageCalls, 1)
        await vm.retry(failedImage)
        XCTAssertEqual(repository.sendImageCalls, 1)
    }

    func testMeSummaryDropsPreviousAccountCountsWhenAccountChanges() async {
        let repository = SocialPhase4StubRepository()
        let vm = SocialMeSummaryViewModel(repository: repository)
        TestLifetimeRetainer.retain(vm)
        let userB = SocialUser(
            id: "me-b",
            nickname: "账号B",
            avatarURL: nil,
            introduction: nil,
            followingCount: 9,
            followerCount: 8,
            friendCount: 7,
            relationship: .selfRelation,
            blockedByMe: false,
            canMessage: false,
            messagePermissionReason: nil
        )

        await vm.load(forAccount: "account-a")
        XCTAssertEqual(vm.me?.id, "me-1")

        // Same account: a failed reload keeps the loaded summary.
        repository.meError = SocialPhase4StubError.networkDown
        await vm.load(forAccount: "account-a")
        XCTAssertEqual(vm.me?.id, "me-1")

        // New account whose load fails must not keep showing the old account's counts or id.
        await vm.load(forAccount: "account-b")
        XCTAssertNil(vm.me, "Previous account's summary must be dropped on account change")
        XCTAssertNotNil(vm.errorMessage)

        // The new account loads its own identity and counts, not account A's.
        repository.meError = nil
        repository.meUser = userB
        await vm.load(forAccount: "account-b")
        XCTAssertEqual(vm.me?.id, "me-b")
        XCTAssertEqual(vm.me?.followingCount, 9)
    }

    func testDirectMessagePrivacySaveInvalidatesInFlightQuery() async {
        let repository = SocialPhase4StubRepository()
        let vm = DirectMessagePrivacyViewModel(repository: repository)
        TestLifetimeRetainer.retain(vm)

        // Start a load that suspends and would resolve with .all.
        repository.suspendNextPrivacyFetch = true
        let staleLoad = Task { await vm.load() }
        await repository.waitForSuspendedPrivacyFetch()

        // Save .none while load is in flight.
        await vm.update(.none)
        XCTAssertEqual(vm.policy, .none)
        XCTAssertTrue(vm.hasLoaded)

        // Stale load finishes with .all — must be ignored.
        repository.resumeSuspendedPrivacyFetch(returning: DirectMessagePrivacy(dmPolicy: .all))
        await staleLoad.value
        XCTAssertEqual(vm.policy, .none)
        XCTAssertNil(vm.errorMessage)

        // Stale failing load after save must also be ignored.
        repository.suspendNextPrivacyFetch = true
        let staleFailingLoad = Task { await vm.load() }
        await repository.waitForSuspendedPrivacyFetch()

        await vm.update(.following)
        XCTAssertEqual(vm.policy, .following)

        repository.resumeSuspendedPrivacyFetch(throwing: SocialPhase4StubError.networkDown)
        await staleFailingLoad.value
        XCTAssertEqual(vm.policy, .following)
        XCTAssertNil(vm.errorMessage)
    }

    func testConversationListLatestRequestWinsRetryBannerAndSessionClear() async {
        let repository = SocialPhase4StubRepository()
        let realtime = NoopSocialRealtimeManager()
        let vm = ConversationListViewModel(repository: repository, realtimeManager: realtime)
        TestLifetimeRetainer.retain(vm)
        defer { vm.stop() }

        // Initial error shows error state, not empty.
        repository.conversationsError = SocialPhase4StubError.networkDown
        await vm.reload()
        XCTAssertTrue(vm.conversations.isEmpty)
        XCTAssertNotNil(vm.errorMessage)

        // Successful reload populates list and unread count.
        repository.conversationsError = nil
        repository.unreadTotal = 3
        await vm.reload()
        XCTAssertEqual(vm.conversations.map(\.id), ["conv-1"])
        XCTAssertEqual(vm.unreadTotal, 3)
        XCTAssertNil(vm.errorMessage)

        // Failed refresh keeps existing conversations and exposes errorMessage for retry banner.
        repository.conversationsError = SocialPhase4StubError.networkDown
        await vm.reload()
        XCTAssertEqual(vm.conversations.map(\.id), ["conv-1"])
        XCTAssertEqual(vm.unreadTotal, 3)
        XCTAssertNotNil(vm.errorMessage)

        // Stale failure after newer success is ignored.
        repository.conversationsError = nil
        repository.suspendNextConversationsFetch = true
        let staleFailingReload = Task { await vm.reload() }
        await repository.waitForSuspendedConversationsFetch()

        repository.suspendNextConversationsFetch = false
        repository.unreadTotal = 1
        await vm.reload()
        XCTAssertEqual(vm.unreadTotal, 1)
        XCTAssertNil(vm.errorMessage)

        repository.resumeSuspendedConversationsFetch(throwing: SocialPhase4StubError.networkDown)
        await staleFailingReload.value
        XCTAssertEqual(vm.unreadTotal, 1)
        XCTAssertNil(vm.errorMessage)

        // Session clear zeroes unread count and list.
        vm.clearSessionState()
        XCTAssertTrue(vm.conversations.isEmpty)
        XCTAssertEqual(vm.unreadTotal, 0)
        XCTAssertNil(vm.errorMessage)
    }

    func testBlockListUnblockInvalidatesInFlightReload() async {
        let repository = SocialPhase4StubRepository()
        let blockedUser = repository.peerUser
        repository.blockedUsers = [blockedUser]
        let vm = SocialBlockListViewModel(repository: repository)
        TestLifetimeRetainer.retain(vm)

        await vm.reload()
        XCTAssertEqual(vm.users.map(\.id), [blockedUser.id])

        repository.suspendNextBlocksFetch = true
        let staleReload = Task { await vm.reload() }
        await repository.waitForSuspendedBlocksFetch()

        await vm.unblock(blockedUser)
        XCTAssertTrue(vm.users.isEmpty)

        repository.resumeSuspendedBlocksFetch(returning: SocialPage(items: [blockedUser], nextCursor: nil, hasMore: false))
        await staleReload.value
        XCTAssertTrue(vm.users.isEmpty)
    }
}

private enum SocialPhase4StubError: LocalizedError {
    case networkDown

    var errorDescription: String? { "Network unavailable" }
}

@MainActor
private final class SocialPhase4StubRepository: SocialRepository {
    var meUser = SocialUser(
        id: "me-1",
        nickname: "林知远",
        avatarURL: nil,
        introduction: nil,
        followingCount: 3,
        followerCount: 4,
        friendCount: 2,
        relationship: .selfRelation,
        blockedByMe: false,
        canMessage: false,
        messagePermissionReason: nil
    )
    let peerUser = SocialUser(
        id: "peer-1",
        nickname: "陈同学",
        avatarURL: nil,
        introduction: "软件工程",
        followingCount: 1,
        followerCount: 2,
        friendCount: 1,
        relationship: .mutual,
        blockedByMe: false,
        canMessage: true,
        messagePermissionReason: nil
    )

    var canSend = true
    var imageMessagingEnabled = true
    var unreadTotal = 1
    var blockedUsers: [SocialUser] = []
    var conversationError: Error?
    var meError: Error?
    var conversationsError: Error?
    var sendTextError: Error?
    var sendImageError: Error?
    private(set) var sendTextCalls = 0
    private(set) var sendImageCalls = 0
    private var nextSeq = 10

    var suspendNextConversationFetch = false
    private var conversationContinuation: CheckedContinuation<ConversationSummary, Error>?
    private var conversationStarted: CheckedContinuation<Void, Never>?

    var suspendNextPrivacyFetch = false
    private var privacyContinuation: CheckedContinuation<DirectMessagePrivacy, Error>?
    private var privacyStarted: CheckedContinuation<Void, Never>?

    var suspendNextConversationsFetch = false
    private var conversationsContinuation: CheckedContinuation<SocialPage<ConversationSummary>, Error>?
    private var conversationsStarted: CheckedContinuation<Void, Never>?

    var suspendNextBlocksFetch = false
    private var blocksContinuation: CheckedContinuation<SocialPage<SocialUser>, Error>?
    private var blocksStarted: CheckedContinuation<Void, Never>?

    nonisolated deinit {}

    func makeConversationSummary(canSend: Bool, imageEnabled: Bool? = nil) -> ConversationSummary {
        ConversationSummary(
            id: "conv-1",
            peer: peerUser,
            lastMessage: nil,
            updatedAt: "2026-12-07T19:42:00+08:00",
            unreadCount: unreadTotal,
            lastReadSeq: "1",
            canSend: canSend,
            sendPermissionReason: canSend ? nil : SocialErrorCode.privacyRestricted,
            imageMessagingEnabled: imageEnabled ?? imageMessagingEnabled
        )
    }

    func fetchMe() async throws -> SocialUser {
        if let meError { throw meError }
        return meUser
    }
    func searchUsers(query: String, cursor: String?, limit: Int) async throws -> SocialPage<SocialUser> {
        SocialPage(items: [peerUser], nextCursor: nil, hasMore: false)
    }
    func fetchUser(id: String) async throws -> SocialUser { peerUser }
    func fetchRelationships(userID: String, kind: SocialRelationshipKind, cursor: String?, limit: Int) async throws -> SocialPage<SocialUser> {
        SocialPage(items: [peerUser], nextCursor: nil, hasMore: false)
    }
    func follow(userID: String) async throws -> SocialUser { peerUser }
    func unfollow(userID: String) async throws -> SocialUser { peerUser }
    func block(userID: String) async throws -> SocialBlockState { SocialBlockState(blocked: true) }
    func unblock(userID: String) async throws -> SocialBlockState {
        blockedUsers.removeAll { $0.id == userID }
        return SocialBlockState(blocked: false)
    }

    func fetchBlocks(cursor: String?, limit: Int) async throws -> SocialPage<SocialUser> {
        if suspendNextBlocksFetch {
            return try await withCheckedThrowingContinuation { cont in
                blocksContinuation = cont
                blocksStarted?.resume()
                blocksStarted = nil
            }
        }
        return SocialPage(items: blockedUsers, nextCursor: nil, hasMore: false)
    }

    func fetchPrivacy() async throws -> DirectMessagePrivacy {
        if suspendNextPrivacyFetch {
            return try await withCheckedThrowingContinuation { cont in
                privacyContinuation = cont
                privacyStarted?.resume()
                privacyStarted = nil
            }
        }
        return DirectMessagePrivacy(dmPolicy: .mutual)
    }

    func updatePrivacy(_ policy: DirectMessagePolicy) async throws -> DirectMessagePrivacy {
        DirectMessagePrivacy(dmPolicy: policy)
    }

    func fetchUnreadCount() async throws -> SocialUnreadCount {
        if let conversationsError { throw conversationsError }
        return SocialUnreadCount(total: unreadTotal)
    }

    func createConversation(peerID: String) async throws -> ConversationSummary {
        makeConversationSummary(canSend: canSend)
    }

    func fetchConversations(cursor: String?, limit: Int) async throws -> SocialPage<ConversationSummary> {
        if suspendNextConversationsFetch {
            return try await withCheckedThrowingContinuation { cont in
                conversationsContinuation = cont
                conversationsStarted?.resume()
                conversationsStarted = nil
            }
        }
        if let conversationsError { throw conversationsError }
        return SocialPage(items: [makeConversationSummary(canSend: canSend)], nextCursor: nil, hasMore: false)
    }

    func fetchConversation(id: String) async throws -> ConversationSummary {
        if suspendNextConversationFetch {
            return try await withCheckedThrowingContinuation { cont in
                conversationContinuation = cont
                conversationStarted?.resume()
                conversationStarted = nil
            }
        }
        if let conversationError { throw conversationError }
        return makeConversationSummary(canSend: canSend)
    }

    func fetchMessages(conversationID: String, beforeSeq: String?, afterSeq: String?, limit: Int) async throws -> SocialPage<ChatMessage> {
        SocialPage(items: [], nextCursor: nil, hasMore: false)
    }

    func sendMessage(conversationID: String, clientMessageID: String, content: String) async throws -> ChatMessage {
        sendTextCalls += 1
        if let sendTextError { throw sendTextError }
        nextSeq += 1
        return ChatMessage(
            id: "msg-\(nextSeq)",
            conversationId: conversationID,
            seq: "\(nextSeq)",
            senderId: meUser.id,
            clientMessageId: clientMessageID,
            type: .text,
            content: content,
            createdAt: "2026-12-07T19:45:00+08:00",
            deliveryState: .sent
        )
    }

    func sendImageMessage(conversationID: String, clientMessageID: String, imageData: Data, fileName: String, mimeType: String) async throws -> ChatMessage {
        sendImageCalls += 1
        if let sendImageError { throw sendImageError }
        nextSeq += 1
        return ChatMessage(
            id: "img-\(nextSeq)",
            conversationId: conversationID,
            seq: "\(nextSeq)",
            senderId: meUser.id,
            clientMessageId: clientMessageID,
            type: .image,
            content: "",
            createdAt: "2026-12-07T19:46:00+08:00",
            image: ChatImageMetadata(url: "/api/social/img/\(nextSeq)", width: 100, height: 100, size: imageData.count, contentType: mimeType),
            deliveryState: .sent
        )
    }

    func markRead(conversationID: String, lastReadSeq: String) async throws -> ConversationReadState {
        ConversationReadState(lastReadSeq: lastReadSeq, unreadCount: 0)
    }

    func waitForSuspendedConversationFetch() async {
        if conversationContinuation != nil { return }
        await withCheckedContinuation { conversationStarted = $0 }
    }

    func resumeSuspendedConversationFetch(returning summary: ConversationSummary) {
        conversationContinuation?.resume(returning: summary)
        conversationContinuation = nil
    }

    func waitForSuspendedPrivacyFetch() async {
        if privacyContinuation != nil { return }
        await withCheckedContinuation { privacyStarted = $0 }
    }

    func resumeSuspendedPrivacyFetch(returning privacy: DirectMessagePrivacy) {
        privacyContinuation?.resume(returning: privacy)
        privacyContinuation = nil
    }

    func resumeSuspendedPrivacyFetch(throwing error: Error) {
        privacyContinuation?.resume(throwing: error)
        privacyContinuation = nil
    }

    func waitForSuspendedConversationsFetch() async {
        if conversationsContinuation != nil { return }
        await withCheckedContinuation { conversationsStarted = $0 }
    }

    func resumeSuspendedConversationsFetch(throwing error: Error) {
        conversationsContinuation?.resume(throwing: error)
        conversationsContinuation = nil
    }

    func waitForSuspendedBlocksFetch() async {
        if blocksContinuation != nil { return }
        await withCheckedContinuation { blocksStarted = $0 }
    }

    func resumeSuspendedBlocksFetch(returning page: SocialPage<SocialUser>) {
        blocksContinuation?.resume(returning: page)
        blocksContinuation = nil
    }
}
