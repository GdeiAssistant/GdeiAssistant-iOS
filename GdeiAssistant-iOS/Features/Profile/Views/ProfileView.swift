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

    var body: some View {
        NavigationStack {
            DSScrollPage {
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
                        title: localizedString("profile.emptyTitle"),
                        message: localizedString("profile.emptyMsg")
                    )
                }
            }
            .refreshable {
                statsRefreshToken = UUID()
                await viewModel.loadProfile()
            }
            .dsPage(title: localizedString("profile.center", locale: locale.identifier), scene: .people)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        SettingsView(viewModel: container.makeSettingsViewModel())
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel(localizedString("profile.settings", locale: locale.identifier))
                    .accessibilityIdentifier("profile.settings")
                }
            }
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
        if let errorMessage = viewModel.errorMessage {
            DSInlineRetryBanner(message: errorMessage) {
                Task { await viewModel.loadProfile() }
            }
        }

        heroCard(profile)

        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("profile.accountInfo", locale: locale.identifier))
            profileFields(profile)
        }
        .padding(.top, DSSpacing.xs)
    }

    private func heroCard(_ profile: UserProfile) -> some View {
        DSFlatCard(horizontalPadding: 16, verticalPadding: 16, cornerRadius: DSRadius.card, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                NavigationLink {
                    AvatarEditView(viewModel: container.makeAvatarEditViewModel())
                } label: {
                    DSAvatarView(urlString: profile.avatarURL, size: 64)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 3) {
                    Text(viewModel.displayText(profile.nickname, fallback: localizedString("profile.tapToSet", locale: locale.identifier)))
                        .font(DSTypography.serif(heroNameSize))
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
