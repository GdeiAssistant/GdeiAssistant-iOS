import Foundation
import Combine

extension ChatThreadViewModel {
    func handleScenePhase(_ phase: ChatThreadLifecyclePhase) {
        switch phase {
        case .active:
            guard isPageVisible else { return }
            allowsForegroundWork = true
            if pollTask == nil {
                startPolling()
            }
            if eventCancellable == nil {
                observeRealtime()
            }
            Task { [weak self] in
                guard let self else { return }
                await self.pullNewerMessages()
            }
        case .inactive:
            allowsForegroundWork = false
            realtimeSyncSequence &+= 1
            cancelBackgroundTasks()
        }
    }

    func cancelBackgroundTasks() {
        pollTask?.cancel()
        pollTask = nil
        realtimeSyncTask?.cancel()
        realtimeSyncTask = nil
        eventCancellable?.cancel()
        eventCancellable = nil
        isSyncingRealtime = false
        pendingRealtimePullMessages = false
        pendingRealtimeRefreshPermissions = false
    }

    func fetchConversationResult() async -> Result<ConversationSummary, Error> {
        do {
            return .success(try await repository.fetchConversation(id: conversationID))
        } catch {
            return .failure(error)
        }
    }

    func fetchInitialMessagesResult() async -> Result<SocialPage<ChatMessage>, Error> {
        do {
            return .success(try await repository.fetchMessages(
                conversationID: conversationID,
                beforeSeq: nil,
                afterSeq: nil,
                limit: 20
            ))
        } catch {
            return .failure(error)
        }
    }

    func performTextSend(
        senderId: String,
        clientMessageID: String,
        content: String,
        restoreDraftOnRestriction: Bool
    ) async {
        let generation = sessionGeneration
        let token = tokenProvider()
        do {
            let sent = try await repository.sendMessage(
                conversationID: conversationID,
                clientMessageID: clientMessageID,
                content: content
            )
            guard isCurrentSession(generation, token: token) else { return }
            messages = ChatMessageMerge.replaceLocalBubble(
                in: messages,
                senderId: senderId,
                clientMessageId: clientMessageID,
                with: sent
            )
            await refreshPermissions()
        } catch {
            guard isCurrentSession(generation, token: token) else { return }
            if ChatMessageMerge.hasCommittedSend(
                in: messages,
                senderId: senderId,
                clientMessageId: clientMessageID
            ) {
                return
            }
            messages = ChatMessageMerge.updateLocalBubbleState(
                in: messages,
                senderId: senderId,
                clientMessageId: clientMessageID,
                deliveryState: .failed
            )
            if let networkError = error as? NetworkError,
               networkError.errorCode == SocialErrorCode.privacyRestricted
                || networkError.errorCode == SocialErrorCode.contactUnavailable {
                if restoreDraftOnRestriction {
                    draft = content
                }
                denySendPermissionLocally(reason: networkError.errorCode)
                await refreshPermissions()
            }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.chat.sendFailed")
        }
    }

    func performImageSend(
        senderId: String,
        clientMessageID: String,
        imageData: Data
    ) async {
        let generation = sessionGeneration
        let token = tokenProvider()
        do {
            let sent = try await repository.sendImageMessage(
                conversationID: conversationID,
                clientMessageID: clientMessageID,
                imageData: imageData,
                fileName: "chat-\(clientMessageID).jpg",
                mimeType: "image/jpeg"
            )
            guard isCurrentSession(generation, token: token) else { return }
            messages = ChatMessageMerge.replaceLocalBubble(
                in: messages,
                senderId: senderId,
                clientMessageId: clientMessageID,
                with: sent
            )
            localImageDataByClientID.removeValue(forKey: clientMessageID)
            await refreshPermissions()
        } catch {
            guard isCurrentSession(generation, token: token) else { return }
            if ChatMessageMerge.hasCommittedSend(
                in: messages,
                senderId: senderId,
                clientMessageId: clientMessageID
            ) {
                localImageDataByClientID.removeValue(forKey: clientMessageID)
                return
            }
            messages = ChatMessageMerge.updateLocalBubbleState(
                in: messages,
                senderId: senderId,
                clientMessageId: clientMessageID,
                deliveryState: .failed
            )
            if let networkError = error as? NetworkError,
               networkError.errorCode == SocialErrorCode.privacyRestricted
                || networkError.errorCode == SocialErrorCode.contactUnavailable {
                denySendPermissionLocally(reason: networkError.errorCode)
                await refreshPermissions()
            }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("social.chat.sendFailed")
        }
    }

    func markVisibleAsRead() async {
        guard isPageVisible, allowsForegroundWork else { return }
        let generation = sessionGeneration
        let token = tokenProvider()
        guard let seq = ChatMessageMerge.latestCommittedPeerSeq(
            messages,
            excludingSenderId: currentUserID
        ) else { return }
        if lastMarkedReadSeq == seq { return }
        do {
            let state = try await repository.markRead(conversationID: conversationID, lastReadSeq: seq)
            guard isCurrentSession(generation, token: token), allowsForegroundWork else { return }
            lastMarkedReadSeq = state.lastReadSeq
            if let existing = conversation {
                conversation = ConversationSummary(
                    id: existing.id,
                    peer: existing.peer,
                    lastMessage: existing.lastMessage,
                    updatedAt: existing.updatedAt,
                    unreadCount: state.unreadCount,
                    lastReadSeq: state.lastReadSeq,
                    canSend: existing.canSend,
                    sendPermissionReason: existing.sendPermissionReason,
                    imageMessagingEnabled: existing.imageMessagingEnabled
                )
            }
        } catch {
            // Visible-read sync is best-effort.
        }
    }

    func refreshPermissions() async {
        let generation = sessionGeneration
        let token = tokenProvider()
        permissionRefreshSequence &+= 1
        let refreshSeq = permissionRefreshSequence
        do {
            let summary = try await repository.fetchConversation(id: conversationID)
            guard isCurrentSession(generation, token: token) else { return }
            applyPermissionSummary(summary, sequence: refreshSeq)
        } catch {
            guard isCurrentSession(generation, token: token), !error.isCancellationLike else { return }
            applyPermissionFetchFailure(sequence: refreshSeq)
        }
    }

    func applyPermissionSummary(_ summary: ConversationSummary, sequence: UInt64) {
        let isLatest = sequence == permissionRefreshSequence
        if !summary.canSend {
            // Any "cannot send" answer applies even if it arrives late.
            isSendPermissionDenied = true
            if isLatest || conversation == nil {
                conversation = summary
            } else if let existing = conversation {
                var restricted = existing.updatingSendPermission(
                    canSend: false,
                    reason: summary.sendPermissionReason ?? existing.sendPermissionReason
                )
                if !summary.imageMessagingEnabled {
                    restricted = restricted.updatingImageMessaging(enabled: false)
                }
                conversation = restricted
            }
            return
        }
        if !isLatest {
            // A late "images disabled" answer still applies (fail closed); permissive late answers do not.
            if !summary.imageMessagingEnabled, let existing = conversation {
                conversation = existing.updatingImageMessaging(enabled: false)
            }
            return
        }
        // Sending is allowed only when the latest successful answer says it may.
        isSendPermissionDenied = false
        conversation = summary
    }

    func applyPermissionFetchFailure(sequence: UInt64) {
        guard sequence == permissionRefreshSequence else { return }
        isSendPermissionDenied = true
        if let existing = conversation {
            conversation = existing.updatingSendPermission(
                canSend: false,
                reason: existing.sendPermissionReason
            )
        }
    }

    func denySendPermissionLocally(reason: String?) {
        permissionRefreshSequence &+= 1
        isSendPermissionDenied = true
        if let existing = conversation {
            conversation = existing.updatingSendPermission(
                canSend: false,
                reason: reason ?? existing.sendPermissionReason
            )
        }
    }

    func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                guard let self, !Task.isCancelled else { return }
                guard self.isPageVisible, self.allowsForegroundWork else { return }
                await self.pullNewerMessages()
            }
        }
    }

    func observeRealtime() {
        eventCancellable?.cancel()
        eventCancellable = realtimeManager.eventPublisher.sink { [weak self] event in
            self?.scheduleRealtimeEvent(event)
        }
    }

    func scheduleRealtimeEvent(_ event: SocialRealtimeEvent) {
        guard isPageVisible, allowsForegroundWork else { return }
        switch event {
        case .messageCreated(let conversationId, _, _) where conversationId == conversationID:
            pendingRealtimePullMessages = true
        case .conversationRead(let conversationId, _, _) where conversationId == conversationID:
            pendingRealtimeRefreshPermissions = true
        case .ready, .socialChanged, .disconnected:
            pendingRealtimePullMessages = true
            pendingRealtimeRefreshPermissions = true
        default:
            return
        }

        guard !isSyncingRealtime else { return }
        isSyncingRealtime = true
        realtimeSyncSequence &+= 1
        let syncSequence = realtimeSyncSequence
        realtimeSyncTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.realtimeSyncSequence == syncSequence {
                    self.isSyncingRealtime = false
                    self.pendingRealtimePullMessages = false
                    self.pendingRealtimeRefreshPermissions = false
                    self.realtimeSyncTask = nil
                }
            }
            while !Task.isCancelled,
                  self.realtimeSyncSequence == syncSequence,
                  self.isPageVisible,
                  self.allowsForegroundWork,
                  (self.pendingRealtimePullMessages || self.pendingRealtimeRefreshPermissions) {
                let shouldPullMessages = self.pendingRealtimePullMessages
                let shouldRefreshPermissions = self.pendingRealtimeRefreshPermissions
                self.pendingRealtimePullMessages = false
                self.pendingRealtimeRefreshPermissions = false

                if shouldPullMessages {
                    await self.pullNewerMessages()
                } else if shouldRefreshPermissions {
                    await self.refreshPermissions()
                }
            }
        }
    }

    func pullNewerMessages() async {
        guard isPageVisible, allowsForegroundWork else { return }
        let generation = sessionGeneration
        let token = tokenProvider()
        var afterSeq = ChatMessageMerge.latestCommittedSeq(messages)
        var pagesPulled = 0
        do {
            while pagesPulled < maxNewerPullPages {
                guard isPageVisible, allowsForegroundWork else { return }
                pagesPulled += 1
                let page = try await repository.fetchMessages(
                    conversationID: conversationID,
                    beforeSeq: nil,
                    afterSeq: afterSeq,
                    limit: 50
                )
                guard isCurrentSession(generation, token: token), allowsForegroundWork else { return }
                if !page.items.isEmpty {
                    messages = ChatMessageMerge.merge(messages + page.items)
                    afterSeq = ChatMessageMerge.latestCommittedSeq(messages) ?? afterSeq
                }
                if !page.hasMore || page.items.isEmpty {
                    break
                }
            }
            if isPageVisible, allowsForegroundWork {
                await markVisibleAsRead()
                await refreshPermissions()
            }
        } catch {
            // Keep current messages on background sync failure.
        }
    }
}
