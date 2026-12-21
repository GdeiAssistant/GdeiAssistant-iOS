import SwiftUI

struct LoginView: View {
    private static let submitID = "login.submit"

    @StateObject private var viewModel: LoginViewModel
    @EnvironmentObject private var preferences: UserPreferences
    @EnvironmentObject private var environment: AppEnvironment

    @ScaledMetric(relativeTo: .largeTitle) private var brandTitleSize: CGFloat = 30

    private let hasLocalTimetable: Bool
    private let onOtherSchool: (() -> Void)?

    init(viewModel: LoginViewModel, hasLocalTimetable: Bool = false, onOtherSchool: (() -> Void)? = nil) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.hasLocalTimetable = hasLocalTimetable
        self.onOtherSchool = onOtherSchool
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                DSColor.background
                    .ignoresSafeArea()

                DSLoginSkyline()

                ScrollViewReader { proxy in
                    ScrollView {
                        HStack(spacing: 0) {
                            Spacer(minLength: 0)

                            VStack(spacing: 0) {
                                brandHeader
                                loginForm
                                    .padding(.top, 36)

                                if let onOtherSchool {
                                    LocalModeEntryRow(
                                        hasTimetable: hasLocalTimetable,
                                        isEnabled: !viewModel.isLoading,
                                        action: onOtherSchool
                                    )
                                    .padding(.top, 32)
                                }

                                #if DEBUG
                                if environment.isDebug, viewModel.showsSchoolPicker {
                                    debugMockControls
                                        .padding(.top, DSSpacing.lg)
                                        .disabled(viewModel.isLoading)
                                }
                                #endif
                            }
                            .padding(.horizontal, DSSpacing.lg)
                            .padding(.top, 36)
                            .padding(.bottom, 112)
                            .frame(maxWidth: 440)

                            Spacer(minLength: 0)
                        }
                    }
                    .scrollDismissesKeyboard(.interactively)
                    // Keyboard avoidance only reveals the focused field. Scroll once
                    // when the credentials become valid, leaving the keyboard open.
                    .onChange(of: viewModel.canSubmit) { _, canSubmit in
                        if canSubmit {
                            proxy.scrollTo(Self.submitID, anchor: .bottom)
                        }
                    }
                }
            }
            .task(id: environment.dataSourceMode) {
                // The unit-test host must never bootstrap a live catalogue.
                guard !AppRuntime.isRunningTests || environment.dataSourceMode == .mock else { return }
                await viewModel.loadSchools()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    languageMenuButton
                }
            }
        }
    }

    private var brandHeader: some View {
        VStack(spacing: 0) {
            DSAppIconMark(size: 72)

            Text(localizedString("login.brandName"))
                .font(DSTypography.serif(brandTitleSize, weight: .semibold))
                .foregroundStyle(DSColor.title)
                .multilineTextAlignment(.center)
                .padding(.top, 12)
                .accessibilityAddTraits(.isHeader)

            Text(localizedString("login.brandSubtitle"))
                .font(.subheadline)
                .foregroundStyle(DSColor.subtitle)
                .multilineTextAlignment(.center)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
    }

    private var schoolMenu: some View {
        let title = localizedString("login.school.label")
        let selection = viewModel.selectedSchool?.displayName ?? localizedString("login.school.choose")
        return VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)
                .accessibilityHidden(true)
            Menu {
                ForEach(viewModel.schools) { school in
                    Button {
                        viewModel.selectSchool(school)
                    } label: {
                        if school == viewModel.selectedSchool {
                            Label(school.displayName, systemImage: "checkmark")
                        } else {
                            Text(school.displayName)
                        }
                    }
                }
            } label: {
                HStack {
                    Text(selection)
                        .multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .foregroundStyle(DSColor.subtitle)
                }
                .font(.subheadline)
                .foregroundStyle(DSColor.title)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(minHeight: 48)
                .background(DSColor.surface, in: RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous))
                .dsHairlineBorder(DSRadius.field, color: DSColor.border)
            }
            .disabled(viewModel.isLoading)
            .accessibilityLabel(title)
            .accessibilityValue(selection)
            .accessibilityIdentifier("login.school")

            if let school = viewModel.selectedSchool, !school.access.isDefault {
                if school.access.capabilities.isEmpty {
                    schoolNote(localizedString("login.school.signInOnly"))
                } else if school.experimental {
                    schoolNote(localizedString("login.school.limited"))
                }
            }
        }
    }

    private func schoolNote(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(DSColor.subtitle)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var loginForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            if viewModel.showsSchoolPicker {
                schoolMenu
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(localizedString("login.account"))
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)

                DSInputField(
                    title: localizedString("login.account"),
                    placeholder: localizedString("login.accountPlaceholder"),
                    text: $viewModel.username,
                    accessibilityIdentifier: "login.username",
                    textContentType: .username
                )
                .font(.subheadline)
                .foregroundStyle(DSColor.title)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(minHeight: 48)
                .background(
                    DSColor.surface,
                    in: RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                )
                .dsHairlineBorder(DSRadius.field, color: DSColor.border)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(localizedString("login.password"))
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)

                DSInputField(
                    title: localizedString("login.password"),
                    placeholder: localizedString("login.passwordPlaceholder"),
                    text: $viewModel.password,
                    isSecureEntry: $viewModel.isPasswordSecure,
                    accessibilityIdentifier: "login.password",
                    textContentType: .password
                )
                .font(.subheadline)
                .foregroundStyle(DSColor.title)
                .padding(.leading, 14)
                .padding(.trailing, 4)
                .padding(.vertical, 2)
                .frame(minHeight: 48)
                .background(
                    DSColor.surface,
                    in: RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                )
                .dsHairlineBorder(DSRadius.field, color: DSColor.border)
            }

            agreementRow

            if let errorMessage = viewModel.errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(DSColor.danger)
            }

            if viewModel.showImportHint {
                schoolNote(localizedString("login.school.importHint"))
                    .accessibilityIdentifier("login.school.importHint")
            }

            DSButton(
                title: localizedString("login.submit"),
                variant: .primary,
                isLoading: viewModel.isLoading,
                isDisabled: !viewModel.canSubmit,
                cornerRadius: DSRadius.tile,
                accessibilityIdentifier: Self.submitID
            ) {
                Task {
                    await viewModel.login()
                }
            }
            .id(Self.submitID)

            if viewModel.requiresCampusCredentialConsent {
                Text(LocalizedStringKey("login.privacyNote"))
                    .font(.caption)
                    .foregroundStyle(DSColor.tertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            #if DEBUG
            if viewModel.shouldShowMockHint {
                Text(mockHint)
                    .font(.caption)
                    .foregroundStyle(DSColor.tertiaryText)
                    .frame(maxWidth: .infinity, alignment: .center)
            }

            if environment.isDebug, !viewModel.showsSchoolPicker {
                debugMockControls
                    .padding(.top, DSSpacing.xs)
                    .disabled(viewModel.isLoading)
            }
            #endif
        }
    }

    @ViewBuilder
    private var agreementRow: some View {
        if viewModel.requiresCampusCredentialConsent {
            Toggle(isOn: $viewModel.campusCredentialConsentChecked) {
                Text(localizedString("login.campusCredentialConsentText"))
                    .font(.caption)
                    .foregroundStyle(DSColor.subtitle)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .toggleStyle(LoginCheckboxToggleStyle())
            .disabled(viewModel.isLoading)
            .accessibilityIdentifier("login.campusCredentialConsent")
        } else {
            Text(LocalizedStringKey("login.privacyNote"))
                .font(.caption)
                .foregroundStyle(DSColor.subtitle)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    #if DEBUG
    private var mockHint: String {
        let username = viewModel.selectedSchool?.id == MockLoginSchools.second.id
            ? MockLoginSchools.username : MockLoginSchools.defaultUsername
        return String(format: localizedString("login.mockCredentialsHint"), username, MockLoginSchools.password)
    }

    private var debugMockControls: some View {
        DSFlatCard(horizontalPadding: 14, verticalPadding: 12, spacing: DSSpacing.xs) {
            Toggle(isOn: Binding(
                get: { preferences.useMockData },
                set: { newValue in
                    preferences.setUseMockData(newValue)
                    environment.updateDataSourceMode(newValue ? .mock : .remote)
                }
            )) {
                Text(LocalizedStringKey("settings.useMockData"))
                    .font(.subheadline)
                    .foregroundStyle(DSColor.title)
            }
            .tint(DSColor.primary)
            .accessibilityIdentifier("login.mock.toggle")

            if preferences.useMockData, !viewModel.showsSchoolPicker {
                Text(mockHint)
                    .font(.caption)
                    .foregroundStyle(DSColor.subtitle)
                    .accessibilityIdentifier("login.mock.hint")
            }
        }
    }
    #endif

    private var languageMenuButton: some View {
        Menu {
            ForEach(AppLanguage.allCases) { option in
                Button {
                    preferences.selectedLocale = option.localeIdentifier
                } label: {
                    HStack {
                        Text(option.nativeName)
                        if preferences.selectedLocale == option.localeIdentifier {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "globe")
        }
        .accessibilityLabel(Text(LocalizedStringKey("appearance.language.label")))
    }
}

private struct LoginCheckboxToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(alignment: .top, spacing: DSSpacing.xs) {
                ZStack {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(configuration.isOn ? DSColor.primary : Color.clear)
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(
                            configuration.isOn ? DSColor.primary : DSColor.subtitle,
                            lineWidth: 1.5
                        )
                    if configuration.isOn {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(DSColor.onPrimary)
                    }
                }
                .frame(width: 16, height: 16)
                .padding(.top, 1)
                .accessibilityHidden(true)

                configuration.label
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

#if DEBUG
#Preview {
    let container = AppContainer.preview
    return LoginView(viewModel: LoginViewModel(authManager: container.authManager))
        .environmentObject(container.userPreferences)
        .environmentObject(container.environment)
}
#endif
