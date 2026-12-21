import SwiftUI

struct MessagesView: View {
    @StateObject private var viewModel: MessagesViewModel
    @EnvironmentObject private var container: AppContainer
    @Environment(\.locale) private var locale

    init(viewModel: MessagesViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isInitialLoading {
                    DSLoadingView(text: localizedString("messages.loading"))
                } else if !viewModel.hasAnyContent && viewModel.hasAnyError {
                    DSErrorStateView(message: viewModel.primaryErrorMessage) {
                        Task { await viewModel.refresh() }
                    }
                } else {
                    content
                }
            }
            .navigationTitle(localizedString("messages.title", locale: locale.identifier))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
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

    @ViewBuilder
    private func sectionView(_ section: MessagesSection) -> some View {
        switch section {
        case .directMessages: directMessageSection
        case .festival: festivalSection
        case .news: newsSection
        case .systemNotices: systemNoticeSection
        case .interaction: interactionSection
        }
    }

    private func makeInteractionList() -> InteractionMessagesListView {
        let listViewModel = viewModel.makeInteractionListViewModel(using: container.makeInteractionMessageListViewModel)
        return InteractionMessagesListView(viewModel: listViewModel)
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: localizedString("messages.eyebrow", locale: locale.identifier),
                    title: localizedString("messages.title", locale: locale.identifier)
                )

                DSUnderlineTabs(
                    tabs: MessagesFilterTab.allCases,
                    selected: $viewModel.selectedTab
                ) { tab in
                    tab.title
                }

                ForEach(viewModel.visibleSections, id: \.self) { section in
                    sectionView(section)
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.top, DSSpacing.xs)
            .padding(.bottom, DSSpacing.xxl)
        }
        .dsScreenBackground()
        .refreshable {
            await viewModel.refresh()
        }
    }

    private var directMessageSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            MessagesSectionHeader(
                title: localizedString("social.conversations.title"),
                accessibilityIdentifier: "messages.section.directMessage"
            ) {
                HStack(spacing: DSSpacing.xs) {
                    if viewModel.directMessageUnreadCount > 0 {
                        unreadPill(count: viewModel.directMessageUnreadCount)
                    }
                    NavigationLink {
                        ConversationListView(viewModel: container.makeConversationListViewModel())
                    } label: {
                        moreLinkLabel
                    }
                    .buttonStyle(.plain)
                }
            }

            if let errorMessage = viewModel.directMessageErrorMessage {
                DSInlineRetryBanner(message: errorMessage) {
                    Task { await viewModel.refreshDirectMessageUnread() }
                }
            }

            VStack(spacing: 0) {
                NavigationLink {
                    ConversationListView(viewModel: container.makeConversationListViewModel())
                } label: {
                    DSHairlineRow {
                        HStack(spacing: DSSpacing.sm) {
                            MessagesAvatarChip(
                                systemImage: "bubble.left.and.bubble.right",
                                tint: DSColor.primaryInk,
                                background: DSColor.primarySoft,
                                badgeCount: viewModel.directMessageUnreadCount
                            )
                            VStack(alignment: .leading, spacing: 3) {
                                Text(localizedString("social.conversations.title"))
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(DSColor.title)
                                Text(localizedString("social.conversations.entryHint"))
                                    .font(.caption)
                                    .foregroundStyle(DSColor.subtitle)
                                    .lineLimit(2)
                            }
                            Spacer(minLength: DSSpacing.xs)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(DSColor.tertiaryText)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .buttonStyle(.plain)

                DSHairlineDivider()

                NavigationLink {
                    SocialUserSearchView(viewModel: container.makeSocialUserSearchViewModel())
                } label: {
                    DSHairlineRow {
                        HStack(spacing: DSSpacing.sm) {
                            MessagesAvatarChip(
                                systemImage: "magnifyingglass",
                                tint: DSColor.primaryInk,
                                background: DSColor.primarySoft
                            )
                            Text(localizedString("social.search.title"))
                                .font(.body.weight(.medium))
                                .foregroundStyle(DSColor.title)
                            Spacer(minLength: DSSpacing.xs)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(DSColor.tertiaryText)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .buttonStyle(.plain)

                DSHairlineDivider()
            }
        }
    }

    @ViewBuilder
    private var festivalSection: some View {
        if let festival = viewModel.festival {
            DSFlatCard(spacing: DSSpacing.xs) {
                HStack(spacing: DSSpacing.xs) {
                    Image(systemName: "calendar.badge.clock")
                        .foregroundStyle(DSColor.primary)
                        .accessibilityHidden(true)
                    Text(festival.name)
                        .font(DSTypography.headlineSerif)
                        .foregroundStyle(DSColor.title)
                }
                ForEach(festival.description, id: \.self) { line in
                    Text(line)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                }
            }
        }
    }

    private var newsSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            MessagesSectionHeader(
                title: localizedString("messages.newsSection"),
                accessibilityIdentifier: "messages.section.news"
            ) {
                NavigationLink {
                    NewsView(viewModel: container.makeNewsViewModel())
                } label: {
                    moreLinkLabel
                }
                .buttonStyle(.plain)
            }

            if let errorMessage = viewModel.newsErrorMessage, !viewModel.newsItems.isEmpty {
                DSInlineRetryBanner(message: errorMessage) {
                    Task { await viewModel.refreshNews() }
                }
            }

            if viewModel.isNewsLoading && viewModel.newsItems.isEmpty {
                sectionLoadingRow
            } else if let errorMessage = viewModel.newsErrorMessage, viewModel.newsItems.isEmpty {
                DSInlineRetryBanner(message: errorMessage) {
                    Task { await viewModel.refreshNews() }
                }
            } else if viewModel.newsItems.isEmpty {
                sectionEmptyRow(title: localizedString("messages.noNews"))
            } else {
                DSHairlineList(viewModel.newsItems) { item in
                    NavigationLink {
                        NewsDetailView(
                            newsID: item.id,
                            fallbackTitle: item.title,
                            fallbackContent: item.content,
                            fallbackPublishDate: item.publishDate,
                            fallbackType: item.type,
                            fallbackSourceURL: item.sourceURL
                        )
                    } label: {
                        MessagesNewsRow(item: item)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var systemNoticeSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            MessagesSectionHeader(
                title: localizedString("messages.systemNoticeSection"),
                accessibilityIdentifier: "messages.section.system"
            ) {
                NavigationLink {
                    SystemNoticeListView(viewModel: container.makeSystemNoticeListViewModel())
                } label: {
                    moreLinkLabel
                }
                .buttonStyle(.plain)
            }

            if let errorMessage = viewModel.systemErrorMessage, !viewModel.systemNoticeItems.isEmpty {
                DSInlineRetryBanner(message: errorMessage) {
                    Task { await viewModel.refreshSystemNotices() }
                }
            }

            if viewModel.isSystemLoading && viewModel.systemNoticeItems.isEmpty {
                sectionLoadingRow
            } else if let errorMessage = viewModel.systemErrorMessage, viewModel.systemNoticeItems.isEmpty {
                DSInlineRetryBanner(message: errorMessage) {
                    Task { await viewModel.refreshSystemNotices() }
                }
            } else if viewModel.systemNoticeItems.isEmpty {
                sectionEmptyRow(title: localizedString("messages.noSystemNotice"))
            } else {
                DSHairlineList(viewModel.systemNoticeItems) { item in
                    NavigationLink {
                        AnnouncementDetailView(
                            navigationTitleText: localizedString("messages.systemNoticeSection"),
                            announcementID: item.targetID ?? item.id,
                            fallbackTitle: item.title,
                            fallbackContent: item.message,
                            fallbackCreatedAt: item.createdAt
                        )
                    } label: {
                        MessagesSystemNoticeRow(item: item)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var interactionSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            MessagesSectionHeader(
                title: localizedString("messages.interactionSection"),
                accessibilityIdentifier: "messages.section.interaction"
            ) {
                HStack(spacing: DSSpacing.xs) {
                    if viewModel.interactionUnreadCount > 0 {
                        unreadPill(count: viewModel.interactionUnreadCount)
                        Button {
                            Task { await viewModel.markAllInteractionNotificationsRead() }
                        } label: {
                            Text(localizedString("messages.markAllRead"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(DSColor.primary)
                        }
                        .buttonStyle(.plain)
                    }

                    NavigationLink {
                        makeInteractionList()
                    } label: {
                        moreLinkLabel
                    }
                    .buttonStyle(.plain)
                }
            }

            if let errorMessage = viewModel.interactionErrorMessage, !viewModel.interactionNoticeItems.isEmpty {
                DSInlineRetryBanner(message: errorMessage) {
                    Task { await viewModel.refreshInteractionItems() }
                }
            }

            if viewModel.isInteractionLoading && viewModel.interactionNoticeItems.isEmpty {
                sectionLoadingRow
            } else if let errorMessage = viewModel.interactionErrorMessage, viewModel.interactionNoticeItems.isEmpty {
                if viewModel.selectedTab == .interaction {
                    DSErrorStateView(message: errorMessage) {
                        Task { await viewModel.refreshInteractionItems() }
                    }
                    .frame(minHeight: 240)
                } else {
                    DSInlineRetryBanner(message: errorMessage) {
                        Task { await viewModel.refreshInteractionItems() }
                    }
                }
            } else if viewModel.interactionNoticeItems.isEmpty {
                if viewModel.selectedTab == .interaction {
                    DSEmptyStateView(
                        icon: "bubble.left.and.bubble.right",
                        category: .messages,
                        title: localizedString("messages.noInteractionEmpty"),
                        message: localizedString("messages.noInteractionMessage")
                    )
                    .frame(minHeight: 240)
                } else {
                    sectionEmptyRow(title: localizedString("messages.noInteraction"))
                }
            } else {
                DSHairlineList(viewModel.interactionNoticeItems) { item in
                    overviewInteractionRow(item)
                }
            }
        }
    }

    @ViewBuilder
    private func overviewInteractionRow(_ item: AppNotificationItem) -> some View {
        if item.canNavigate(for: viewModel.school) {
            NavigationLink {
                MessageNavigationDestinationView(item: item)
            } label: {
                MessagesInteractionRow(item: item)
            }
            .accessibilityIdentifier("messages.interaction.\(item.id)")
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture().onEnded {
                Task { await viewModel.markNotificationRead(notificationID: item.id) }
            })
        } else {
            MessagesInteractionRow(item: item)
                .accessibilityIdentifier("messages.interaction.\(item.id)")
        }
    }

    private func unreadPill(count: Int) -> some View {
        Text(String(format: localizedString("messages.unreadCount"), count))
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(DSColor.kapok, in: Capsule())
    }

    private var moreLinkLabel: some View {
        HStack(spacing: 2) {
            Text(localizedString("messages.more"))
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(DSColor.primary)
    }

    private var sectionLoadingRow: some View {
        HStack {
            Spacer()
            ProgressView()
                .padding(.vertical, DSSpacing.md)
            Spacer()
        }
    }

    private func sectionEmptyRow(title: String) -> some View {
        Text(title)
            .font(.subheadline)
            .foregroundStyle(DSColor.subtitle)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, DSSpacing.sm)
    }
}

#if DEBUG
#Preview {
    let container = AppContainer.preview
    return MessagesView(viewModel: container.makeMessagesViewModel())
        .environmentObject(container)
}
#endif
