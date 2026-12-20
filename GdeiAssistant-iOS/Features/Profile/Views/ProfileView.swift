import SwiftUI

struct ProfileView: View {
    @StateObject private var viewModel: ProfileViewModel
    @EnvironmentObject private var container: AppContainer
    @Environment(\.locale) private var locale
    @State private var activeEditor: ProfileEditorField?
    @State private var activeLocationPicker: ProfileLocationPickerField?
    @State private var statsRefreshToken = UUID()

    @ScaledMetric(relativeTo: .title2) private var heroNameSize: CGFloat = 22

    init(viewModel: ProfileViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    private var accountEntries: [ProfileMenuEntry] {
        ProfileMenuEntry.accountFunctionEntries.filter {
            $0.screen != .deleteAccount || container.sessionState.school?.isDefault != false
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isLoading && viewModel.displayProfile == nil {
                    DSLoadingView(text: localizedString("profile.loading"))
                } else if let errorMessage = viewModel.errorMessage, viewModel.displayProfile == nil {
                    DSErrorStateView(message: errorMessage) {
                        Task { await viewModel.loadProfile() }
                    }
                } else if let profile = viewModel.displayProfile {
                    profileContent(profile)
                } else {
                    DSEmptyStateView(
                        icon: "person.crop.circle",
                        category: .life,
                        title: localizedString("profile.emptyTitle"),
                        message: localizedString("profile.emptyMsg")
                    )
                }
            }
            .navigationTitle(localizedString("profile.center", locale: locale.identifier))
            .navigationBarTitleDisplayMode(.inline)
            .task {
                await viewModel.loadIfNeeded()
            }
            .sheet(item: $activeEditor) { field in
                ProfileFieldEditorSheet(
                    field: field,
                    viewModel: viewModel
                )
            }
            .sheet(item: $activeLocationPicker) { pickerField in
                ProfileLocationPickerSheet(
                    title: pickerField.title,
                    regions: viewModel.locationRegions,
                    currentSelection: {
                        switch pickerField {
                        case .location:
                            return viewModel.displayProfile?.locationSelection
                        case .hometown:
                            return viewModel.displayProfile?.hometownSelection
                        }
                    }(),
                    onConfirm: { selection in
                        switch pickerField {
                        case .location:
                            viewModel.updateLocationSelection(selection)
                            return ProfileSaveResult.from(
                                didSave: await viewModel.saveProfile(),
                                errorMessage: viewModel.saveErrorMessage
                            )
                        case .hometown:
                            viewModel.updateHometownSelection(selection)
                            return ProfileSaveResult.from(
                                didSave: await viewModel.saveProfile(),
                                errorMessage: viewModel.saveErrorMessage
                            )
                        }
                    }
                )
            }
        }
    }

    @ViewBuilder
    private func profileContent(_ profile: UserProfile) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                if let errorMessage = viewModel.errorMessage {
                    DSInlineRetryBanner(message: errorMessage) {
                        Task { await viewModel.loadProfile() }
                    }
                }

                heroCard(profile)

                profileSection(title: localizedString("profile.accountInfo", locale: locale.identifier)) {
                    profileFields(profile)
                }

                profileSection(title: localizedString("profile.accountFunctions", locale: locale.identifier)) {
                    ForEach(Array(accountEntries.enumerated()), id: \.element.id) { index, entry in
                        menuRow(for: entry)
                        if index < accountEntries.count - 1 {
                            DSHairlineDivider()
                        }
                    }
                    DSHairlineDivider()
                }

                profileSection(title: localizedString("profile.moreServices", locale: locale.identifier)) {
                    ForEach(Array(ProfileMenuEntry.moreServiceEntries.enumerated()), id: \.element.id) { index, entry in
                        menuRow(for: entry)
                        if index < ProfileMenuEntry.moreServiceEntries.count - 1 {
                            DSHairlineDivider()
                        }
                    }
                    DSHairlineDivider()
                }

                Button(role: .destructive) {
                    Task {
                        await container.authManager.logout()
                    }
                } label: {
                    Text(localizedString("profile.logout", locale: locale.identifier))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(DSColor.kapok)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(Rectangle())
                        .overlay(
                            RoundedRectangle(cornerRadius: DSRadius.tile, style: .continuous)
                                .strokeBorder(DSColor.kapok, lineWidth: 1.5)
                        )
                }
                .buttonStyle(DSPressableButtonStyle())
                .accessibilityIdentifier("profile.logout")
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.top, DSSpacing.sm)
            .padding(.bottom, DSSpacing.xxl)
        }
        .dsScreenBackground()
        .refreshable {
            statsRefreshToken = UUID()
            await viewModel.loadProfile()
        }
    }

    private func heroCard(_ profile: UserProfile) -> some View {
        DSFlatCard(horizontalPadding: 16, verticalPadding: 16, cornerRadius: DSRadius.surfaceCard, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                NavigationLink {
                    AvatarEditView(viewModel: container.makeAvatarEditViewModel())
                } label: {
                    DSAvatarView(urlString: profile.avatarURL, size: 64)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 3) {
                    Text(viewModel.displayText(profile.nickname, fallback: localizedString("profile.tapToSet", locale: locale.identifier)))
                        .font(DSTypography.serif(heroNameSize, weight: .semibold))
                        .foregroundStyle(DSColor.title)
                        .lineLimit(2)

                    Text("\(localizedString("profile.usernameLabel", locale: locale.identifier))\(profile.username)")
                        .font(.footnote)
                        .foregroundStyle(DSColor.subtitle)

                    if !profile.ipArea.isEmpty {
                        Label {
                            Text("\(localizedString("profile.ipAreaLabel", locale: locale.identifier))\(ProfileLocationCatalog.areaDisplayName(profile.ipArea, localeIdentifier: locale.identifier))")
                        } icon: {
                            Image(systemName: "location")
                        }
                        .font(.caption)
                        .foregroundStyle(DSColor.tertiaryText)
                        .labelStyle(.titleAndIcon)
                    }
                }

                Spacer(minLength: 0)
            }

            DSHairlineDivider()

            SocialProfileStatsRow(
                viewModel: container.makeSocialMeSummaryViewModel(),
                accountID: viewModel.displayProfile?.id,
                refreshToken: statsRefreshToken
            )
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profile.header")
    }

    private func profileSection<Rows: View>(title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: title)

            VStack(alignment: .leading, spacing: 0) {
                rows()
            }
        }
    }

    private func profileFields(_ profile: UserProfile) -> some View {
        VStack(spacing: 0) {
            editableRow(title: localizedString("profile.nickname", locale: locale.identifier), value: viewModel.displayText(profile.nickname, fallback: localizedString("profile.tapToSet", locale: locale.identifier))) {
                activeEditor = .nickname
            }
            DSHairlineDivider()
            editableRow(title: localizedString("profile.birthday", locale: locale.identifier), value: viewModel.displayText(profile.birthday, fallback: localizedString("profile.notSet", locale: locale.identifier))) {
                activeEditor = .birthday
            }
            DSHairlineDivider()
            if container.sessionState.school?.isDefault != false {
                editableRow(title: localizedString("profile.faculty", locale: locale.identifier), value: viewModel.displayText(profile.collegeDisplayName(localeIdentifier: locale.identifier), fallback: localizedString("profile.notSelected", locale: locale.identifier))) {
                    activeEditor = .college
                }
                DSHairlineDivider()
                editableRow(title: localizedString("profile.major", locale: locale.identifier), value: viewModel.displayText(profile.majorDisplayName(localeIdentifier: locale.identifier), fallback: localizedString("profile.notSelected", locale: locale.identifier))) {
                    activeEditor = .major
                }
                DSHairlineDivider()
            }
            editableRow(title: localizedString("profile.enrollment", locale: locale.identifier), value: viewModel.displayText(profile.grade, fallback: localizedString("profile.notSelected", locale: locale.identifier))) {
                activeEditor = .grade
            }
            DSHairlineDivider()
            editableRow(title: localizedString("profile.country", locale: locale.identifier), value: viewModel.displayText(profile.locationDisplayName(localeIdentifier: locale.identifier), fallback: localizedString("profile.notSelected", locale: locale.identifier))) {
                activeLocationPicker = .location
            }
            DSHairlineDivider()
            editableRow(title: localizedString("profile.hometown", locale: locale.identifier), value: viewModel.displayText(profile.hometownDisplayName(localeIdentifier: locale.identifier), fallback: localizedString("profile.notSelected", locale: locale.identifier))) {
                activeLocationPicker = .hometown
            }
            DSHairlineDivider()
            editableRow(title: localizedString("profile.bio", locale: locale.identifier), value: viewModel.displayText(profile.bio, fallback: localizedString("profile.goWrite", locale: locale.identifier)), multiline: true) {
                activeEditor = .bio
            }
            DSHairlineDivider()
        }
    }

    private func editableRow(title: String, value: String, multiline: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            DSHairlineRow(verticalPadding: 11) {
                HStack(alignment: multiline ? .firstTextBaseline : .center, spacing: DSSpacing.sm) {
                    Text(title)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .lineLimit(1)
                        .layoutPriority(1)

                    Spacer(minLength: DSSpacing.xs)

                    Text(value)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.title)
                        .multilineTextAlignment(.trailing)
                        .lineLimit(multiline ? 3 : 1)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DSColor.tertiaryText)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 24)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(DSPressableButtonStyle())
    }

    @ViewBuilder
    private func menuRow(for entry: ProfileMenuEntry) -> some View {
        switch entry {
        case .socialSearch:
            profileMenuLink(title: localizedString("social.search.title", locale: locale.identifier), systemImage: "magnifyingglass") {
                entry.screen.makeView(container: container)
            }
        case .directMessages:
            profileMenuLink(title: localizedString("social.conversations.title", locale: locale.identifier), systemImage: "bubble.left.and.bubble.right") {
                entry.screen.makeView(container: container)
            }
        case .privacy:
            profileMenuLink(
                title: localizedString("profile.privacySettings", locale: locale.identifier),
                systemImage: "lock.shield",
                accessibilityIdentifier: "profile.entry.privacy"
            ) {
                entry.screen.makeView(container: container)
            }
        case .campusCredential:
            profileMenuLink(title: localizedString("profile.campusCredential", locale: locale.identifier), systemImage: "key") {
                entry.screen.makeView(container: container)
            }
        case .loginRecord:
            profileMenuLink(title: localizedString("profile.loginRecord", locale: locale.identifier), systemImage: "clock.arrow.circlepath") {
                entry.screen.makeView(container: container)
            }
        case .bindPhone:
            profileMenuLink(title: localizedString("profile.bindPhone", locale: locale.identifier), systemImage: "phone") {
                entry.screen.makeView(container: container)
            }
        case .bindEmail:
            profileMenuLink(title: localizedString("profile.bindEmail", locale: locale.identifier), systemImage: "envelope") {
                entry.screen.makeView(container: container)
            }
        case .deleteAccount:
            profileMenuLink(
                title: localizedString("profile.deleteAccount", locale: locale.identifier),
                systemImage: "person.crop.circle.badge.xmark",
                isDestructive: true
            ) {
                entry.screen.makeView(container: container)
            }
        case .appearance:
            profileMenuLink(
                title: localizedString("appearance.title", locale: locale.identifier),
                systemImage: "paintbrush",
                accessibilityIdentifier: "profile.entry.appearance"
            ) {
                entry.screen.makeView(container: container)
            }
        case .downloadData:
            profileMenuLink(title: localizedString("profile.downloadData", locale: locale.identifier), systemImage: "arrow.down.doc") {
                entry.screen.makeView(container: container)
            }
        case .feedback:
            profileMenuLink(title: localizedString("profile.helpFeedback", locale: locale.identifier), systemImage: "questionmark.bubble") {
                entry.screen.makeView(container: container)
            }
        case .settings:
            profileMenuLink(title: localizedString("profile.settings", locale: locale.identifier), systemImage: "gearshape") {
                entry.screen.makeView(container: container)
            }
        }
    }

    @ViewBuilder
    private func profileMenuLink<Destination: View>(
        title: String,
        systemImage: String,
        isDestructive: Bool = false,
        accessibilityIdentifier: String? = nil,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        let link = NavigationLink {
            destination()
        } label: {
            DSHairlineRow(verticalPadding: 12) {
                HStack(spacing: DSSpacing.sm) {
                    Image(systemName: systemImage)
                        .font(.body.weight(.regular))
                        .foregroundStyle(isDestructive ? DSColor.kapok : DSColor.primary)
                        .frame(width: 24, height: 24)
                        .accessibilityHidden(true)

                    Text(title)
                        .font(.body)
                        .foregroundStyle(isDestructive ? DSColor.kapok : DSColor.title)

                    Spacer(minLength: DSSpacing.xs)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DSColor.tertiaryText)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 24)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(DSPressableButtonStyle())

        if let accessibilityIdentifier {
            link.accessibilityIdentifier(accessibilityIdentifier)
        } else {
            link
        }
    }
}

private extension ProfileViewModel {
    func displayText(_ value: String, fallback: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed == ProfileFormSupport.unselectedOption ? fallback : trimmed
    }
}

#if DEBUG
#Preview {
    let container = AppContainer.preview
    return ProfileView(viewModel: ProfileViewModel(repository: MockProfileRepository(), sessionState: container.sessionState))
        .environmentObject(container)
}
#endif
