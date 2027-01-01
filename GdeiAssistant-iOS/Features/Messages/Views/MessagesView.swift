import SwiftUI

/// Private chats, interactions and notices, one tab each.
struct MessagesView: View {
    @StateObject private var viewModel: MessagesViewModel
    @EnvironmentObject private var container: AppContainer
    @Environment(\.locale) private var locale
    @State private var chatRefreshToken = 0

    init(viewModel: MessagesViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            DSScrollPage {
                DSUnderlineTabs(
                    tabs: MessagesFilterTab.allCases,
                    selected: $viewModel.selectedTab,
                    count: unreadCount
                ) { tab in
                    tab.title
                }

                ForEach(viewModel.visibleSections, id: \.self) { section in
                    sectionView(section)
                }
            }
            .refreshable {
                chatRefreshToken += 1
                await viewModel.refresh()
            }
            .dsPage(title: localizedString("messages.title", locale: locale.identifier), scene: .messages) {
                await viewModel.refresh()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        SocialUserSearchView(viewModel: container.makeSocialUserSearchViewModel())
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel(localizedString("social.search.title"))
                    .accessibilityIdentifier("messages.searchUsers")
                }
            }
            .task {
                await viewModel.loadIfNeeded()
            }
            .onAppear {
                if viewModel.hasLoadedOnce {
                    Task { await viewModel.refreshUnreadCounts() }
                }
            }
        }
    }

    private func unreadCount(for tab: MessagesFilterTab) -> Int {
        switch tab {
        case .directMessages: return viewModel.directMessageUnreadCount
        case .interaction: return viewModel.interactionUnreadCount
        case .notices: return 0
        }
    }

    @ViewBuilder
    private func sectionView(_ section: MessagesSection) -> some View {
        switch section {
        case .directMessages:
            ConversationListSection(
                viewModel: container.makeConversationListViewModel(),
                refreshToken: chatRefreshToken
            )
        case .festival: festivalSection
        case .news: newsSection
        case .systemNotices: systemNoticeSection
        case .interaction: interactionSection
        }
    }

    // MARK: - Interactions

    private var interactionSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            feed(
                viewModel.interactionNoticeItems,
                isLoading: viewModel.isInteractionLoading,
                errorMessage: viewModel.interactionErrorMessage,
                emptyTitle: localizedString("messages.noInteractionEmpty"),
                retry: viewModel.refreshInteractionItems
            ) { item in
                InteractionMessageLink(item: item, school: viewModel.school) {
                    await viewModel.markNotificationRead(notificationID: item.id)
                }
            }

            // Unread records can sit below a preview that filtered to nothing.
            if !viewModel.interactionNoticeItems.isEmpty || viewModel.interactionUnreadCount > 0 {
                HStack {
                    NavigationLink {
                        InteractionMessagesListView(
                            viewModel: viewModel.makeInteractionListViewModel(
                                using: container.makeInteractionMessageListViewModel
                            )
                        )
                    } label: {
                        moreLabel
                    }
                    Spacer()
                    if viewModel.interactionUnreadCount > 0 {
                        Button(localizedString("messages.markAllRead")) {
                            Task { await viewModel.markAllInteractionNotificationsRead() }
                        }
                    }
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(DSColor.primaryInk)
                .frame(minHeight: 44)
            }
        }
    }

    // MARK: - Notices

    @ViewBuilder
    private var festivalSection: some View {
        if let festival = viewModel.festival {
            VStack(alignment: .leading, spacing: 4) {
                DSSectionTitle(title: festival.name)
                ForEach(festival.description, id: \.self) { line in
                    Text(line)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                }
            }
        }
    }

    private var systemNoticeSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(localizedString("messages.systemNoticeSection"), identifier: "messages.section.system") {
                SystemNoticeListView(viewModel: container.makeSystemNoticeListViewModel())
            }
            feed(
                viewModel.systemNoticeItems,
                isLoading: viewModel.isSystemLoading,
                errorMessage: viewModel.systemErrorMessage,
                emptyTitle: localizedString("messages.noSystemNotice"),
                retry: viewModel.refreshSystemNotices
            ) { item in
                SystemNoticeLink(item: item)
            }
        }
    }

    private var newsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(localizedString("messages.newsSection"), identifier: "messages.section.news") {
                NewsView(viewModel: container.makeNewsViewModel())
            }
            feed(
                viewModel.newsItems,
                isLoading: viewModel.isNewsLoading,
                errorMessage: viewModel.newsErrorMessage,
                emptyTitle: localizedString("messages.noNews"),
                retry: viewModel.refreshNews
            ) { item in
                NewsLink(item: item)
            }
        }
    }

    // MARK: - Shared parts

    private func sectionHeader<Destination: View>(
        _ title: String,
        identifier: String,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        HStack(alignment: .firstTextBaseline) {
            DSSectionTitle(title: title)
                .accessibilityIdentifier(identifier)
            NavigationLink(destination: destination) {
                moreLabel
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(DSColor.primaryInk)
        }
        .frame(minHeight: 44)
    }

    private var moreLabel: some View {
        Text(localizedString("messages.more"))
            .contentShape(Rectangle())
    }

    @ViewBuilder
    private func feed<Item: Identifiable, Row: View>(
        _ items: [Item],
        isLoading: Bool,
        errorMessage: String?,
        emptyTitle: String,
        retry: @escaping () async -> Void,
        @ViewBuilder row: @escaping (Item) -> Row
    ) -> some View {
        if let errorMessage {
            DSInlineRetryBanner(message: errorMessage) {
                Task { await retry() }
            }
        }
        if !items.isEmpty {
            DSHairlineList(items, rowContent: row)
        } else if isLoading {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 96)
        } else if errorMessage == nil {
            DSEmptyStateView(title: emptyTitle, message: "")
        }
    }
}

#if DEBUG
#Preview {
    let container = AppContainer.preview
    return MessagesView(viewModel: container.makeMessagesViewModel())
        .environmentObject(container)
}
#endif
