import SwiftUI

enum ProfileMenuEntry: String, CaseIterable, Identifiable {
    case socialSearch
    case directMessages
    case privacy
    case campusCredential
    case loginRecord
    case bindPhone
    case bindEmail
    case deleteAccount
    case appearance
    case downloadData
    case feedback
    case settings

    var id: String { rawValue }

    /// The screen each profile menu row opens; the view renders it through `ProfileScreen.makeView`.
    var screen: ProfileScreen {
        switch self {
        case .socialSearch: return .socialSearch
        case .directMessages: return .conversations
        case .privacy: return .privacySettings
        case .campusCredential: return .campusCredential
        case .loginRecord: return .loginRecord
        case .bindPhone: return .bindPhone
        case .bindEmail: return .bindEmail
        case .deleteAccount: return .deleteAccount
        case .appearance: return .appearance
        case .downloadData: return .downloadData
        case .feedback: return .feedback
        case .settings: return .settings
        }
    }

    static let accountFunctionEntries: [ProfileMenuEntry] = [
        .socialSearch,
        .directMessages,
        .privacy,
        .campusCredential,
        .loginRecord,
        .bindPhone,
        .bindEmail,
        .deleteAccount
    ]

    static let moreServiceEntries: [ProfileMenuEntry] = [
        .appearance,
        .downloadData,
        .feedback,
        .settings
    ]
}

/// Screens reachable from the profile and settings menus.
enum ProfileScreen: Equatable {
    case socialSearch
    case conversations
    case privacySettings
    case campusCredential
    case loginRecord
    case bindPhone
    case bindEmail
    case deleteAccount
    case appearance
    case downloadData
    case feedback
    case settings

    /// The single place that maps a screen to its view; both menus use it.
    @MainActor
    func makeView(container: AppContainer) -> AnyView {
        switch self {
        case .socialSearch:
            return AnyView(SocialUserSearchView(viewModel: container.makeSocialUserSearchViewModel()))
        case .conversations:
            return AnyView(ConversationListView(viewModel: container.makeConversationListViewModel()))
        case .privacySettings:
            return AnyView(PrivacySettingsView(viewModel: container.makePrivacySettingsViewModel()))
        case .campusCredential:
            return AnyView(
                CampusCredentialView(viewModel: container.makeCampusCredentialViewModel())
                    .environmentObject(container.environment)
            )
        case .loginRecord:
            return AnyView(LoginRecordView(viewModel: container.makeLoginRecordViewModel()))
        case .bindPhone:
            return AnyView(BindPhoneView(viewModel: container.makeBindPhoneViewModel()))
        case .bindEmail:
            return AnyView(BindEmailView(viewModel: container.makeBindEmailViewModel()))
        case .deleteAccount:
            return AnyView(DeleteAccountView(viewModel: container.makeDeleteAccountViewModel()))
        case .appearance:
            return AnyView(AppearanceView())
        case .downloadData:
            return AnyView(DownloadDataView(viewModel: container.makeDownloadDataViewModel()))
        case .feedback:
            return AnyView(FeedbackView(viewModel: container.makeFeedbackViewModel()))
        case .settings:
            return AnyView(SettingsView(viewModel: container.makeSettingsViewModel()))
        }
    }
}

struct SocialProfileStatsRow: View {
    @EnvironmentObject private var container: AppContainer
    @Environment(\.locale) private var locale
    @StateObject private var viewModel: SocialMeSummaryViewModel
    let accountID: String?
    let refreshToken: UUID

    private struct LoadKey: Equatable {
        let accountID: String?
        let refreshToken: UUID
    }

    init(viewModel: SocialMeSummaryViewModel, accountID: String?, refreshToken: UUID) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.accountID = accountID
        self.refreshToken = refreshToken
    }

    var body: some View {
        VStack(spacing: 0) {
            if viewModel.isLoading && viewModel.me == nil {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
            } else if let me = viewModel.me {
                HStack(spacing: DSSpacing.sm) {
                    statItem(
                        title: localizedString("social.relationship.following", locale: locale.identifier),
                        value: me.followingCount,
                        kind: .following,
                        userID: me.id,
                        accessibilityIdentifier: "profile.stats.following"
                    )
                    statItem(
                        title: localizedString("social.relationship.followers", locale: locale.identifier),
                        value: me.followerCount,
                        kind: .followers,
                        userID: me.id,
                        accessibilityIdentifier: "profile.stats.followers"
                    )
                    statItem(
                        title: localizedString("social.relationship.friends", locale: locale.identifier),
                        value: me.friendCount,
                        kind: .friends,
                        userID: me.id,
                        accessibilityIdentifier: "profile.stats.friends"
                    )
                }
            } else if let errorMessage = viewModel.errorMessage {
                HStack(spacing: DSSpacing.xs) {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(DSColor.danger)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(localizedString("common.retry")) {
                        Task { await viewModel.load(forAccount: accountID) }
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DSColor.primary)
                }
                .frame(minHeight: 44)
            }
        }
        .task(id: LoadKey(accountID: accountID, refreshToken: refreshToken)) {
            await viewModel.load(forAccount: accountID)
        }
    }

    private func statItem(
        title: String,
        value: Int,
        kind: SocialRelationshipKind,
        userID: String,
        accessibilityIdentifier: String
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
                    .minimumScaleFactor(0.8)
                    .lineLimit(1)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(DSColor.subtitle)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}
