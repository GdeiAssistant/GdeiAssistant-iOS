import SwiftUI

struct ConversationListView: View {
    @StateObject private var viewModel: ConversationListViewModel
    @EnvironmentObject private var container: AppContainer

    init(viewModel: ConversationListViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if viewModel.isLoading && viewModel.conversations.isEmpty {
                DSLoadingView(text: localizedString("common.loading"))
            } else if let errorMessage = viewModel.errorMessage, viewModel.conversations.isEmpty {
                DSErrorStateView(message: errorMessage) {
                    Task { await viewModel.reload() }
                }
            } else if viewModel.conversations.isEmpty {
                DSEmptyStateView(
                    icon: "bubble.left.and.bubble.right",
                    category: .messages,
                    title: localizedString("social.conversations.empty"),
                    message: localizedString("social.conversations.entryHint")
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: DSSpacing.sm) {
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

                        if viewModel.unreadTotal > 0 {
                            HStack(spacing: DSSpacing.xs) {
                                Circle()
                                    .fill(DSColor.kapok)
                                    .frame(width: 8, height: 8)
                                Text(String(format: localizedString("social.conversations.unreadTotal"), viewModel.unreadTotal))
                                    .font(.footnote.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(DSColor.kapok)
                            }
                            .padding(.top, DSSpacing.xxs)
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
                            .onAppear {
                                if conversation.id == viewModel.conversations.last?.id {
                                    Task { await viewModel.loadMore() }
                                }
                            }
                        }

                        DSPaginationFooter(
                            isLoadingMore: viewModel.isLoadingMore,
                            hasMore: viewModel.hasMore
                        ) {
                            Task { await viewModel.loadMore() }
                        }
                    }
                    .padding(.horizontal, DSSpacing.lg)
                    .padding(.top, DSSpacing.sm)
                    .padding(.bottom, DSSpacing.xxl)
                }
                .dsScreenBackground()
                .refreshable {
                    await viewModel.reload()
                }
            }
        }
        .navigationTitle(localizedString("social.conversations.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    SocialUserSearchView(viewModel: container.makeSocialUserSearchViewModel())
                } label: {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(DSColor.primary)
                        .accessibilityLabel(localizedString("social.search.title"))
                }
            }
        }
        .task {
            await viewModel.start()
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
                    if conversation.unreadCount > 0 {
                        Text(conversation.unreadCount > 99 ? "99+" : "\(conversation.unreadCount)")
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(DSColor.kapok, in: Capsule())
                            .offset(x: 6, y: -4)
                            .accessibilityLabel(
                                String(format: localizedString("social.conversations.unreadTotal"), conversation.unreadCount)
                            )
                    }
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
