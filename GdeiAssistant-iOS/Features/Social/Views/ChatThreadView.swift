import SwiftUI
import PhotosUI
import UIKit

struct ChatThreadView: View {
    @StateObject private var viewModel: ChatThreadViewModel
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var container: AppContainer
    @State private var imageLoadTask: Task<Void, Never>?
    @State private var photoPickerItem: PhotosPickerItem?
    @State private var previewItem: SocialChatImagePreviewItem?

    init(viewModel: ChatThreadViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if viewModel.isLoading && viewModel.messages.isEmpty {
                DSLoadingView(text: localizedString("social.chat.loading"))
            } else if let errorMessage = viewModel.errorMessage, viewModel.messages.isEmpty {
                DSErrorStateView(message: errorMessage) {
                    Task { await viewModel.reload() }
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: DSSpacing.sm) {
                            if viewModel.hasMoreEarlier {
                                Button(localizedString("social.chat.loadEarlier")) {
                                    Task { await viewModel.loadEarlier() }
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(DSColor.primary)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 44)
                            }
                            ForEach(viewModel.messages) { message in
                                messageBubble(message)
                                    .id(message.id)
                            }
                        }
                        .padding(.horizontal, DSSpacing.lg)
                        .padding(.vertical, DSSpacing.sm)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: viewModel.messages) { previous, current in
                        switch ChatThreadAutoScroll.action(previous: previous, current: current) {
                        case .none:
                            break
                        case .scrollToBottom(let messageID):
                            withAnimation {
                                proxy.scrollTo(messageID, anchor: .bottom)
                            }
                        case .preserve(let messageID):
                            proxy.scrollTo(messageID, anchor: .top)
                        }
                        Task { await viewModel.markVisibleAsRead() }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .dsScreenBackground()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                DSHairlineDivider()
                if let preview = viewModel.draftImagePreview {
                    draftImageBar(preview)
                }
                composer
            }
            .background(DSColor.background)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: DSSpacing.xs) {
                    SocialAvatarView(
                        urlString: viewModel.conversation?.peer.avatarURL,
                        size: 30
                    )
                    Text(viewModel.conversation?.peer.nickname ?? localizedString("social.chat.title"))
                        .font(.headline)
                        .foregroundStyle(DSColor.title)
                        .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
            }
            if AppRuntime.isRunningTests && UITestRuntimeOverrides.useMockData {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(localizedString("profile.logout")) {
                        Task { await container.authManager.logout() }
                    }
                    .accessibilityIdentifier("social.chat.testLogout")
                }
            }
        }
        .task {
            await viewModel.start()
        }
        .onDisappear {
            imageLoadTask?.cancel()
            imageLoadTask = nil
            photoPickerItem = nil
            previewItem = nil
            viewModel.stop()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                viewModel.handleScenePhase(.active)
            case .inactive, .background:
                viewModel.handleScenePhase(.inactive)
            @unknown default:
                viewModel.handleScenePhase(.inactive)
            }
        }
        .onChange(of: photoPickerItem) { _, item in
            guard let item else { return }
            imageLoadTask?.cancel()
            let token = container.authManager.currentToken()
            imageLoadTask = Task {
                let data = try? await item.loadTransferable(type: Data.self)
                guard !Task.isCancelled, token == container.authManager.currentToken() else { return }
                if let data, let image = UIImage(data: data) {
                    viewModel.setDraftImage(image)
                } else {
                    viewModel.infoMessage = localizedString("social.chat.imageInvalid")
                }
                photoPickerItem = nil
            }
        }
        .sheet(item: $previewItem) { item in
            SocialChatImagePreviewSheet(item: item)
        }
        .alert(localizedString("common.notice"), isPresented: Binding(
            get: { viewModel.infoMessage != nil || viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.infoMessage = nil; viewModel.errorMessage = nil } }
        )) {
            Button(localizedString("common.understood"), role: .cancel) {}
        } message: {
            Text(viewModel.infoMessage ?? viewModel.errorMessage ?? "")
        }
    }

    private func draftImageBar(_ preview: UIImage) -> some View {
        HStack(spacing: DSSpacing.sm) {
            Image(uiImage: preview)
                .resizable()
                .scaledToFill()
                .frame(width: 56, height: 56)
                .clipShape(DSRadius.controlShape)
                .accessibilityLabel(localizedString("social.chat.imageReady"))
                .accessibilityValue("\(Int(preview.size.width)) × \(Int(preview.size.height))")
                .accessibilityIdentifier("social.chat.draftImage")
            Text(localizedString("social.chat.imageReady"))
                .font(.subheadline)
                .foregroundStyle(DSColor.subtitle)
            Spacer(minLength: 0)
            Button(localizedString("common.cancel")) {
                viewModel.clearDraftImage()
            }
            .foregroundStyle(DSColor.primary)
            .frame(minWidth: 44, minHeight: 44)
            .accessibilityIdentifier("social.chat.removeImage")
        }
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, DSSpacing.xs)
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: DSSpacing.xs) {
            if viewModel.canSendImage {
                PhotosPicker(selection: $photoPickerItem, matching: .images, photoLibrary: .shared()) {
                    Image(systemName: "photo")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(DSColor.primary)
                        .frame(width: 44, height: 44)
                }
                .disabled(viewModel.isSending || !viewModel.canSendImage)
                .accessibilityLabel(localizedString("social.chat.pickImage"))
                .accessibilityIdentifier("social.chat.pickImage")
            }

            TextField(localizedString("social.chat.placeholder"), text: $viewModel.draft, axis: .vertical)
                .lineLimit(1...4)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    DSColor.surface,
                    in: RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                        .strokeBorder(DSColor.border, lineWidth: 1)
                )
                .disabled(!viewModel.canSendText || viewModel.draftImagePreview != nil)
                .accessibilityIdentifier("social.chat.composer")

            Button {
                Task { await viewModel.send() }
            } label: {
                Image(systemName: "paperplane.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DSColor.onPrimary)
                    .frame(width: 40, height: 40)
                    .background(
                        (viewModel.isSending || !canTapSend) ? DSColor.primary.opacity(0.4) : DSColor.primary,
                        in: Circle()
                    )
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isSending || !canTapSend)
            .accessibilityLabel(localizedString("social.chat.send"))
            .accessibilityIdentifier("social.chat.send")
        }
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, DSSpacing.xs)
        .background(DSColor.background)
    }

    private var canTapSend: Bool {
        if viewModel.draftImagePreview != nil {
            return viewModel.canSendImage
        }
        return viewModel.canSendText && !viewModel.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func messageBubble(_ message: ChatMessage) -> some View {
        let isMine = message.senderId == viewModel.currentUserID
        let bubbleShape = UnevenRoundedRectangle(
            topLeadingRadius: 16,
            bottomLeadingRadius: isMine ? 16 : 4,
            bottomTrailingRadius: isMine ? 4 : 16,
            topTrailingRadius: 16,
            style: .continuous
        )

        return HStack(alignment: .bottom, spacing: DSSpacing.xs) {
            if isMine { Spacer(minLength: 48) }
            VStack(alignment: isMine ? .trailing : .leading, spacing: 4) {
                Group {
                    switch message.type {
                    case .image:
                        Button {
                            previewItem = SocialChatImagePreviewItem(
                                id: message.id,
                                remoteURL: message.image?.url,
                                localData: viewModel.localImageData(for: message.clientMessageId)
                            )
                        } label: {
                            SocialChatImageView(
                                remoteURL: message.image?.url,
                                localData: viewModel.localImageData(for: message.clientMessageId)
                            )
                            .overlay(alignment: .bottomTrailing) {
                                if message.deliveryState == .pending {
                                    ProgressView()
                                        .tint(.white)
                                        .padding(DSSpacing.xs)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .frame(minHeight: 44)
                        .accessibilityLabel(localizedString("social.chat.imagePreview"))
                        .accessibilityValue(
                            message.image.map { "\($0.width) × \($0.height)" } ?? ""
                        )
                        .accessibilityIdentifier(
                            "social.chat.image.\(isMine ? "mine" : "peer").\(message.clientMessageId)"
                        )
                    case .text:
                        Text(message.content)
                            .font(.body)
                            .foregroundStyle(isMine ? DSColor.onPrimary : DSColor.title)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 9)
                            .background(isMine ? DSColor.primary : DSColor.surface, in: bubbleShape)
                    }
                }

                HStack(spacing: DSSpacing.xs) {
                    Text(SocialDisplayTime.format(message.createdAt))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(DSColor.subtitle)
                    if isMine {
                        Text(deliveryText(message.deliveryState))
                            .font(.caption2)
                            .foregroundStyle(message.deliveryState == .failed ? DSColor.danger : DSColor.subtitle)
                            .accessibilityIdentifier("social.chat.delivery.\(message.clientMessageId)")
                        if message.deliveryState == .failed {
                            Button(localizedString("common.retry")) {
                                Task { await viewModel.retry(message) }
                            }
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(DSColor.primary)
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("social.chat.retry.\(message.clientMessageId)")
                        }
                    }
                }
            }
            if !isMine { Spacer(minLength: 48) }
        }
    }

    private func deliveryText(_ state: ChatDeliveryState) -> String {
        switch state {
        case .pending:
            return localizedString("social.chat.state.pending")
        case .sent:
            return localizedString("social.chat.state.sent")
        case .failed:
            return localizedString("social.chat.state.failed")
        }
    }
}
