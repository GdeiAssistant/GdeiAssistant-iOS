import SwiftUI

struct SocialUserSearchView: View {
    @StateObject private var viewModel: SocialUserSearchViewModel

    init(viewModel: SocialUserSearchViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                searchBar

                if let bannerMessage = viewModel.errorMessage ?? viewModel.loadMoreErrorMessage, !viewModel.users.isEmpty {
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

                if viewModel.isLoading && viewModel.users.isEmpty {
                    DSLoadingView(text: localizedString("common.loading"))
                        .frame(maxWidth: .infinity, minHeight: 240)
                } else if let errorMessage = viewModel.errorMessage, viewModel.users.isEmpty {
                    DSErrorStateView(message: errorMessage) {
                        Task { await viewModel.reload() }
                    }
                    .frame(maxWidth: .infinity, minHeight: 260)
                } else if viewModel.users.isEmpty {
                    DSEmptyStateView(
                        icon: "magnifyingglass",
                        category: .noResults,
                        title: localizedString("social.search.empty"),
                        message: localizedString("social.search.emptyHint"),
                        actionTitle: viewModel.query.isEmpty ? nil : localizedString("home.allFunctions.clearSearch"),
                        action: viewModel.query.isEmpty ? nil : { Task { await viewModel.clearSearch() } }
                    )
                    .frame(maxWidth: .infinity, minHeight: 260)
                } else {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        DSHairlineList(viewModel.users) { user in
                            NavigationLink {
                                SocialPublicProfileRoute(userID: user.id)
                            } label: {
                                DSHairlineRow {
                                    HStack(spacing: DSSpacing.sm) {
                                        SocialUserRow(user: user)
                                        Spacer(minLength: DSSpacing.xs)
                                        Image(systemName: "chevron.right")
                                            .font(.footnote.weight(.semibold))
                                            .foregroundStyle(DSColor.tertiaryText)
                                            .accessibilityHidden(true)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .task {
                                await viewModel.loadMoreIfNeeded(currentItem: user)
                            }
                        }

                        DSPaginationFooter(
                            isLoadingMore: viewModel.isLoadingMore,
                            hasMore: viewModel.hasMore
                        ) {
                            Task { await viewModel.loadMore() }
                        }
                    }
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.top, DSSpacing.sm)
            .padding(.bottom, DSSpacing.xxl)
        }
        .dsScreenBackground()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(localizedString("social.search.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.reload()
        }
    }

    private var searchBar: some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline)
                .foregroundStyle(DSColor.subtitle)
                .accessibilityHidden(true)

            TextField(localizedString("social.search.placeholder"), text: $viewModel.query)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .onChange(of: viewModel.query) { _, _ in
                    viewModel.search()
                }

            if !viewModel.query.isEmpty {
                Button {
                    Task { await viewModel.clearSearch() }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(localizedString("home.allFunctions.clearSearch"))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            DSColor.surface,
            in: RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                .strokeBorder(DSColor.border, lineWidth: 1)
        )
    }
}

struct SocialPublicProfileView: View {
    @StateObject private var viewModel: SocialPublicProfileViewModel
    @EnvironmentObject private var container: AppContainer
    @State private var conversationRoute: String?

    init(viewModel: SocialPublicProfileViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if viewModel.isLoading && viewModel.user == nil {
                DSLoadingView(text: localizedString("social.profile.loading"))
            } else if let errorMessage = viewModel.errorMessage, viewModel.user == nil {
                DSErrorStateView(message: errorMessage) {
                    Task { await viewModel.load() }
                }
            } else if let user = viewModel.user {
                ScrollView {
                    VStack(alignment: .leading, spacing: DSSpacing.md) {
                        DSFlatCard(horizontalPadding: 16, verticalPadding: 16, spacing: DSSpacing.sm) {
                            HStack(alignment: .center, spacing: 14) {
                                SocialAvatarView(urlString: user.avatarURL, size: 64)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(user.nickname)
                                        .font(DSTypography.title2Serif)
                                        .foregroundStyle(DSColor.title)
                                        .lineLimit(1)
                                    Text(user.relationshipBadgeText)
                                        .font(.footnote.weight(.medium))
                                        .foregroundStyle(DSColor.primary)
                                }
                                Spacer(minLength: 0)
                            }

                            if let introduction = user.introduction, !introduction.isEmpty {
                                Text(introduction)
                                    .font(.subheadline)
                                    .foregroundStyle(DSColor.subtitle)
                            }

                            DSHairlineDivider()

                            HStack(spacing: DSSpacing.sm) {
                                statLink(
                                    title: localizedString("social.relationship.following"),
                                    value: user.followingCount,
                                    kind: .following,
                                    userID: user.id
                                )
                                statLink(
                                    title: localizedString("social.relationship.followers"),
                                    value: user.followerCount,
                                    kind: .followers,
                                    userID: user.id
                                )
                                statLink(
                                    title: localizedString("social.relationship.friends"),
                                    value: user.friendCount,
                                    kind: .friends,
                                    userID: user.id
                                )
                            }
                        }

                        if !user.isSelf {
                            HStack(spacing: DSSpacing.sm) {
                                DSButton(
                                    title: user.isFollowing
                                        ? localizedString("social.action.unfollow")
                                        : localizedString("social.action.follow"),
                                    icon: user.isFollowing ? "person.badge.minus" : "person.badge.plus",
                                    variant: .primary
                                ) {
                                    Task { await viewModel.toggleFollow() }
                                }
                                .disabled(viewModel.isMutating || user.blockedByMe)

                                DSButton(
                                    title: localizedString("social.action.message"),
                                    icon: "bubble.left",
                                    variant: .secondary
                                ) {
                                    Task {
                                        await viewModel.openConversation()
                                        if let conversationID = viewModel.openedConversationID {
                                            conversationRoute = conversationID
                                        }
                                    }
                                }
                                .disabled(viewModel.isMutating || !user.canMessage)
                            }

                            Button {
                                Task { await viewModel.toggleBlock() }
                            } label: {
                                Text(user.blockedByMe
                                      ? localizedString("social.action.unblock")
                                      : localizedString("social.action.block"))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(DSColor.kapok)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: DSRadius.tile, style: .continuous)
                                            .strokeBorder(DSColor.kapok, lineWidth: 1.5)
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(viewModel.isMutating)
                        }
                    }
                    .padding(.horizontal, DSSpacing.lg)
                    .padding(.top, DSSpacing.sm)
                    .padding(.bottom, DSSpacing.xxl)
                }
                .dsScreenBackground()
            }
        }
        .navigationTitle(localizedString("social.profile.title"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $conversationRoute) { conversationID in
            ChatThreadView(
                viewModel: container.makeChatThreadViewModel(conversationID: conversationID)
            )
        }
        .task {
            await viewModel.load()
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

    private func statLink(
        title: String,
        value: Int,
        kind: SocialRelationshipKind,
        userID: String
    ) -> some View {
        NavigationLink {
            SocialRelationshipListView(
                viewModel: container.makeSocialRelationshipListViewModel(userID: userID, kind: kind)
            )
        } label: {
            VStack(spacing: 2) {
                Text("\(value)")
                    .font(DSTypography.keyNumberSerif(18, weight: .semibold))
                    .foregroundStyle(DSColor.title)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(DSColor.subtitle)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct SocialPublicProfileRoute: View {
    @EnvironmentObject private var container: AppContainer
    let userID: String

    var body: some View {
        SocialPublicProfileView(viewModel: container.makeSocialPublicProfileViewModel(userID: userID))
    }
}

struct SocialRelationshipListView: View {
    @StateObject private var viewModel: SocialRelationshipListViewModel

    init(viewModel: SocialRelationshipListViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if viewModel.isLoading && viewModel.users.isEmpty {
                DSLoadingView(text: localizedString("common.loading"))
            } else if let errorMessage = viewModel.errorMessage, viewModel.users.isEmpty {
                DSErrorStateView(message: errorMessage) {
                    Task { await viewModel.reload() }
                }
            } else if viewModel.users.isEmpty {
                DSEmptyStateView(
                    icon: "person.2",
                    category: .community,
                    title: localizedString("social.list.empty"),
                    message: localizedString("social.list.emptyHint")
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

                        DSHairlineList(viewModel.users) { user in
                            NavigationLink {
                                SocialPublicProfileRoute(userID: user.id)
                            } label: {
                                DSHairlineRow {
                                    HStack(spacing: DSSpacing.sm) {
                                        SocialUserRow(user: user)
                                        Spacer(minLength: DSSpacing.xs)
                                        Image(systemName: "chevron.right")
                                            .font(.footnote.weight(.semibold))
                                            .foregroundStyle(DSColor.tertiaryText)
                                            .accessibilityHidden(true)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .onAppear {
                                if user.id == viewModel.users.last?.id {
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
        .navigationTitle(viewModel.kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.reload() }
    }
}

struct SocialUserRow: View {
    let user: SocialUser

    var body: some View {
        HStack(spacing: DSSpacing.sm) {
            SocialAvatarView(urlString: user.avatarURL, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(user.nickname)
                    .font(.body.weight(.medium))
                    .foregroundStyle(DSColor.title)
                    .lineLimit(1)
                if let introduction = user.introduction, !introduction.isEmpty {
                    Text(introduction)
                        .font(.caption)
                        .foregroundStyle(DSColor.subtitle)
                        .lineLimit(1)
                }
            }
        }
    }
}
