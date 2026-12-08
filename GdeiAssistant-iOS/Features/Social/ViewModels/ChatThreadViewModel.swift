import Foundation
import Combine
import UIKit

@MainActor
final class ChatThreadViewModel: ObservableObject {
    @Published var conversation: ConversationSummary?
    @Published var messages: [ChatMessage] = []
    @Published var draft = ""
    @Published var draftImagePreview: UIImage?
    @Published var isLoading = false
    @Published var isSending = false
    @Published var hasMoreEarlier = false
    @Published var errorMessage: String?
    @Published var infoMessage: String?

    let conversationID: String
    let repository: any SocialRepository
    let realtimeManager: any SocialRealtimeManaging
    var earlierCursor: String?
    var pollTask: Task<Void, Never>?
    var realtimeSyncTask: Task<Void, Never>?
    var eventCancellable: AnyCancellable?
    var isSyncingRealtime = false
    var pendingRealtimePullMessages = false
    var pendingRealtimeRefreshPermissions = false
    var realtimeSyncSequence: UInt64 = 0
    var permissionRefreshSequence: UInt64 = 0
    var messagesRequestSequence: UInt64 = 0
    var isSendPermissionDenied = false
    var lastMarkedReadSeq: String?
    var resolvedCurrentUserID: String?
    var isPageVisible = false
    var allowsForegroundWork = false
    let maxNewerPullPages = 8
    /// Pending/failed IMAGE payloads keyed by original clientMessageId for multipart retry.
    var localImageDataByClientID: [String: Data] = [:]
    var draftImageData: Data?
    var sessionGeneration: UInt64 = 0
    let tokenProvider: @MainActor () -> String?

    init(
        conversationID: String,
        repository: any SocialRepository,
        realtimeManager: any SocialRealtimeManaging,
        tokenProvider: @escaping @MainActor () -> String? = { nil }
    ) {
        self.conversationID = conversationID
        self.repository = repository
        self.realtimeManager = realtimeManager
        self.tokenProvider = tokenProvider
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    var currentUserID: String? {
        resolvedCurrentUserID
    }

    var canSendText: Bool {
        !isSendPermissionDenied && (conversation?.canSend == true)
    }

    var canSendImage: Bool {
        canSendText && (conversation?.imageMessagingEnabled == true)
    }

    func localImageData(for clientMessageId: String) -> Data? {
        localImageDataByClientID[clientMessageId]
    }

    func setDraftImage(_ image: UIImage?) {
        guard isPageVisible else { return }
        guard let image else {
            clearDraftImage()
            return
        }
        guard let asset = SocialChatImageSupport.jpegUploadAsset(
            from: image,
            fileName: "chat-draft.jpg"
        ) else {
            infoMessage = localizedString("social.chat.imageTooLarge")
            clearDraftImage()
            return
        }
        draftImageData = asset.data
        draftImagePreview = UIImage(data: asset.data) ?? image
    }

    func clearDraftImage() {
        draftImageData = nil
        draftImagePreview = nil
    }

    func start() async {
        isPageVisible = true
        allowsForegroundWork = true
        let generation = sessionGeneration
        let token = tokenProvider()
        if resolvedCurrentUserID == nil {
            let userID = try? await repository.fetchMe().id
            guard isCurrentSession(generation, token: token) else { return }
            resolvedCurrentUserID = userID
        }
        await reload()
        guard isPageVisible, allowsForegroundWork else { return }
        startPolling()
        observeRealtime()
    }

    func stop() {
        sessionGeneration &+= 1
        realtimeSyncSequence &+= 1
        permissionRefreshSequence &+= 1
        messagesRequestSequence &+= 1
        isPageVisible = false
        allowsForegroundWork = false
        isSendPermissionDenied = false
        lastMarkedReadSeq = nil
        cancelBackgroundTasks()
        clearDraftImage()
        localImageDataByClientID.removeAll()
        messages.removeAll()
        conversation = nil
        resolvedCurrentUserID = nil
        draft = ""
        isLoading = false
        isSending = false
        errorMessage = nil
        infoMessage = nil
    }

    func isCurrentSession(_ generation: UInt64, token: String?) -> Bool {
        isPageVisible && sessionGeneration == generation && tokenProvider() == token
    }

    func reload() async {
        let generation = sessionGeneration
        let token = tokenProvider()
        permissionRefreshSequence &+= 1
        let refreshSeq = permissionRefreshSequence
        messagesRequestSequence &+= 1
        let msgSeq = messagesRequestSequence
        isLoading = true
        errorMessage = nil
        defer {
            if isCurrentSession(generation, token: token), msgSeq == messagesRequestSequence {
                isLoading = false
            }
        }

        async let conversationResult = fetchConversationResult()
        async let messagesResult = fetchInitialMessagesResult()
        let resolvedConversation = await conversationResult
        let resolvedMessages = await messagesResult
        guard isCurrentSession(generation, token: token) else { return }

        var firstError: Error?
        switch resolvedConversation {
        case .success(let summary):
            applyPermissionSummary(summary, sequence: refreshSeq)
        case .failure(let error):
            if !error.isCancellationLike {
                applyPermissionFetchFailure(sequence: refreshSeq)
                firstError = error
            }
        }

        switch resolvedMessages {
        case .success(let page):
            if msgSeq == messagesRequestSequence {
                messages = ChatMessageMerge.merge(page.items)
                earlierCursor = page.nextCursor
                hasMoreEarlier = page.hasMore
                if isPageVisible, allowsForegroundWork {
                    await markVisibleAsRead()
                }
            }
        case .failure(let error):
            if !error.isCancellationLike, firstError == nil {
                firstError = error
            }
        }

        if let firstError, msgSeq == messagesRequestSequence {
            errorMessage = (firstError as? LocalizedError)?.errorDescription ?? localizedString("social.chat.loadFailed")
        }
    }

    func loadEarlier() async {
        let generation = sessionGeneration
        let token = tokenProvider()
        let msgSeq = messagesRequestSequence
        guard hasMoreEarlier, let earlierCursor else { return }
        do {
            let page = try await repository.fetchMessages(
                conversationID: conversationID,
                beforeSeq: earlierCursor,
                afterSeq: nil,
                limit: 20
            )
            guard isCurrentSession(generation, token: token), msgSeq == messagesRequestSequence else { return }
            messages = ChatMessageMerge.merge(page.items + messages)
            self.earlierCursor = page.nextCursor
            hasMoreEarlier = page.hasMore
        } catch {
            guard isCurrentSession(generation, token: token), msgSeq == messagesRequestSequence else { return }
            if error.isCancellationLike { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.chat.loadFailed")
        }
    }

    func send() async {
        guard isPageVisible, !isSending else { return }
        if draftImageData != nil {
            await sendDraftImage()
            return
        }
        guard let sanitized = SocialRemoteMapper.sanitizedMessageContent(draft) else {
            infoMessage = localizedString("social.chat.invalidContent")
            return
        }
        guard canSendText else {
            infoMessage = localizedString("social.chat.permissionDenied")
            await refreshPermissions()
            return
        }
        guard let senderId = currentUserID else { return }

        let generation = sessionGeneration
        let token = tokenProvider()
        let clientMessageID = UUID().uuidString
        let pending = ChatMessage(
            id: "pending-\(clientMessageID)",
            conversationId: conversationID,
            seq: "",
            senderId: senderId,
            clientMessageId: clientMessageID,
            type: .text,
            content: sanitized,
            createdAt: ISO8601DateFormatter().string(from: Date()),
            deliveryState: .pending
        )
        messages = ChatMessageMerge.merge(messages + [pending])
        draft = ""
        isSending = true
        defer { if isCurrentSession(generation, token: token) { isSending = false } }

        await performTextSend(
            senderId: senderId,
            clientMessageID: clientMessageID,
            content: sanitized,
            restoreDraftOnRestriction: true
        )
    }

    func sendDraftImage() async {
        guard isPageVisible, !isSending else { return }
        guard let imageData = draftImageData else { return }
        guard canSendImage else {
            infoMessage = conversation?.imageMessagingEnabled == false
                ? localizedString("social.chat.imageDisabled")
                : localizedString("social.chat.permissionDenied")
            await refreshPermissions()
            return
        }
        guard let senderId = currentUserID else { return }

        let generation = sessionGeneration
        let token = tokenProvider()
        let clientMessageID = UUID().uuidString
        localImageDataByClientID[clientMessageID] = imageData
        let pending = ChatMessage(
            id: "pending-\(clientMessageID)",
            conversationId: conversationID,
            seq: "",
            senderId: senderId,
            clientMessageId: clientMessageID,
            type: .image,
            content: "",
            createdAt: ISO8601DateFormatter().string(from: Date()),
            image: nil,
            deliveryState: .pending
        )
        messages = ChatMessageMerge.merge(messages + [pending])
        clearDraftImage()
        isSending = true
        defer { if isCurrentSession(generation, token: token) { isSending = false } }

        await performImageSend(
            senderId: senderId,
            clientMessageID: clientMessageID,
            imageData: imageData
        )
    }

    func retry(_ message: ChatMessage) async {
        guard isPageVisible, message.deliveryState == .failed else { return }
        let senderId = message.senderId

        if message.type == .image {
            guard canSendImage else {
                infoMessage = conversation?.imageMessagingEnabled == false
                    ? localizedString("social.chat.imageDisabled")
                    : localizedString("social.chat.permissionDenied")
                await refreshPermissions()
                return
            }
            guard let imageData = localImageDataByClientID[message.clientMessageId] else {
                errorMessage = localizedString("social.chat.imageRetryMissing")
                return
            }
            messages = ChatMessageMerge.updateLocalBubbleState(
                in: messages,
                senderId: senderId,
                clientMessageId: message.clientMessageId,
                deliveryState: .pending
            )
            await performImageSend(
                senderId: senderId,
                clientMessageID: message.clientMessageId,
                imageData: imageData
            )
            return
        }

        guard canSendText else {
            infoMessage = localizedString("social.chat.permissionDenied")
            await refreshPermissions()
            return
        }
        messages = ChatMessageMerge.updateLocalBubbleState(
            in: messages,
            senderId: senderId,
            clientMessageId: message.clientMessageId,
            deliveryState: .pending
        )
        await performTextSend(
            senderId: senderId,
            clientMessageID: message.clientMessageId,
            content: message.content,
            restoreDraftOnRestriction: false
        )
    }
}
