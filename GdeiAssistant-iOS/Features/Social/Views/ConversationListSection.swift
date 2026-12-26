import SwiftUI

/// Private chats on the messages page.
struct ConversationListSection: View {
    @StateObject private var viewModel: ConversationListViewModel
    @EnvironmentObject private var container: AppContainer
    private let refreshToken: Int

    /// - Parameter refreshToken: Changes when the page around it is pulled to refresh.
    init(viewModel: @autoclosure @escaping () -> ConversationListViewModel, refreshToken: Int) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.refreshToken = refreshToken
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if viewModel.isLoading && viewModel.conversations.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 96)
            } else if let errorMessage = viewModel.errorMessage, viewModel.conversations.isEmpty {
                DSErrorStateView(message: errorMessage) {
                    Task { await viewModel.reload() }
                }
            } else if viewModel.conversations.isEmpty {
                DSEmptyStateView(title: localizedString("social.conversations.empty"), message: "")
            } else {
                if let bannerMessage = viewModel.errorMessage ?? viewModel.loadMoreErrorMessage {
                    DSInlineRetryBanner(message: bannerMessage) {
                        Task {
                            if viewModel.loadMoreErrorMessage != nil {
                                await viewModel.loadMore()
                            } else {
                                await viewModel.reload()
                            }
                        }
                    }
                }

                DSHairlineList(viewModel.conversations) { conversation in
                    NavigationLink {
                        ChatThreadView(
                            viewModel: container.makeChatThreadViewModel(conversationID: conversation.id)
                        )
                    } label: {
                        conversationRow(conversation)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("social.conversation.\(conversation.id)")
                }

                if viewModel.hasMore || viewModel.isLoadingMore {
                    DSPaginationFooter(
                        isLoadingMore: viewModel.isLoadingMore,
                        hasMore: viewModel.hasMore
                    ) {
                        Task { await viewModel.loadMore() }
                    }
                }
            }
        }
        .task {
            await viewModel.start()
        }
        .onChange(of: refreshToken) { _, _ in
            Task { await viewModel.reload() }
        }
        .onDisappear {
            viewModel.stop()
        }
    }

    private func conversationRow(_ conversation: ConversationSummary) -> some View {
        DSHairlineRow(verticalPadding: 12) {
            HStack(alignment: .center, spacing: DSSpacing.sm) {
                ZStack(alignment: .topTrailing) {
                    SocialAvatarView(urlString: conversation.peer.avatarURL, size: 46)
                    DSCountBadge(count: conversation.unreadCount)
                        .offset(x: 6, y: -4)
                        .accessibilityLabel(
                            String(format: localizedString("social.conversations.unreadTotal"), conversation.unreadCount)
                        )
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                        Text(conversation.peer.nickname)
                            .font(.body.weight(conversation.unreadCount > 0 ? .semibold : .medium))
                            .foregroundStyle(DSColor.title)
                            .lineLimit(1)
                        Spacer(minLength: DSSpacing.xs)
                        Text(SocialDisplayTime.format(conversation.updatedAt))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(DSColor.subtitle)
                            .fixedSize()
                    }
                    Text(conversation.lastMessage?.previewText ?? localizedString("social.conversations.noMessage"))
                        .font(conversation.unreadCount > 0 ? .subheadline.weight(.medium) : .subheadline)
                        .foregroundStyle(conversation.unreadCount > 0 ? DSColor.title : DSColor.subtitle)
                        .lineLimit(2)
                }
            }
            .frame(minHeight: 44)
        }
    }
}
