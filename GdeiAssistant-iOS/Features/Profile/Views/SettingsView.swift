import SwiftUI

struct SettingsView: View {
    @StateObject private var viewModel: SettingsViewModel
    @EnvironmentObject private var container: AppContainer
    @Environment(\.locale) private var locale

    init(viewModel: SettingsViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    private var dataEntries: [SettingsMenuEntry] {
        SettingsMenuEntry.dataEntries.filter {
            $0.screen != .deleteAccount || container.sessionState.school?.isDefault != false
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                DSPageHeader(
                    eyebrow: localizedString("settings.eyebrow", locale: locale.identifier),
                    title: localizedString("settings.title", locale: locale.identifier)
                )

                settingsSection(title: localizedString("settings.section.preferences", locale: locale.identifier)) {
                    ForEach(Array(SettingsMenuEntry.preferenceEntries.enumerated()), id: \.element.id) { index, entry in
                        settingsRow(for: entry)
                        if index < SettingsMenuEntry.preferenceEntries.count - 1 {
                            DSHairlineDivider()
                        }
                    }
                    DSHairlineDivider()
                }

                settingsSection(title: localizedString("settings.section.accountSecurity", locale: locale.identifier)) {
                    ForEach(Array(SettingsMenuEntry.accountSecurityEntries.enumerated()), id: \.element.id) { index, entry in
                        settingsRow(for: entry)
                        if index < SettingsMenuEntry.accountSecurityEntries.count - 1 {
                            DSHairlineDivider()
                        }
                    }
                    DSHairlineDivider()
                }

                settingsSection(title: localizedString("settings.section.data", locale: locale.identifier)) {
                    ForEach(Array(dataEntries.enumerated()), id: \.element.id) { index, entry in
                        settingsRow(for: entry)
                        if index < dataEntries.count - 1 {
                            DSHairlineDivider()
                        }
                    }
                    DSHairlineDivider()
                }

                if viewModel.allowsRuntimeDebugOptions {
                    debugDataSourceSection
                    debugEnvironmentSection
                    debugInfoSection
                }

                aboutSection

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
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.top, DSSpacing.xs)
            .padding(.bottom, DSSpacing.xxl)
        }
        .dsScreenBackground()
        .navigationTitle(localizedString("settings.title", locale: locale.identifier))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var debugDataSourceSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("settings.debugDataSource", locale: locale.identifier))

            DSFlatCard(spacing: DSSpacing.xs) {
                Toggle(LocalizedStringKey("settings.useMockData"), isOn: mockBinding)
                    .tint(DSColor.primary)

                Text(LocalizedStringKey("settings.mockDataEnabled"))
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)

                if viewModel.showReloadHint {
                    Text(LocalizedStringKey("settings.reloadHint"))
                        .font(.footnote)
                        .foregroundStyle(DSColor.warning)
                }
            }
        }
    }

    private var debugEnvironmentSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("settings.apiEnvironment", locale: locale.identifier))

            DSFlatCard(spacing: DSSpacing.sm) {
                Picker(LocalizedStringKey("settings.apiEnvironmentLabel"), selection: networkEnvironmentBinding) {
                    ForEach(NetworkEnvironment.allCases, id: \.self) { environment in
                        Text(environment.displayName).tag(environment)
                    }
                }
                .pickerStyle(.segmented)

                Text(LocalizedStringKey("settings.apiDebugHint"))
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)
            }
        }
    }

    private var debugInfoSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("settings.debugInfo", locale: locale.identifier))

            VStack(spacing: 0) {
                infoRow(title: "networkEnvironment", value: viewModel.networkEnvironmentText)
                DSHairlineDivider()
                infoRow(title: "baseURL", value: viewModel.baseURLText)
                DSHairlineDivider()
                infoRow(title: "dataSourceMode", value: viewModel.modeDisplayText)
                DSHairlineDivider()
                infoRow(title: "X-Client-Type", value: viewModel.clientTypeText)
                DSHairlineDivider()
                infoRow(title: "isDebug", value: viewModel.isDebug ? "true" : "false")
                DSHairlineDivider()
            }
        }
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("settings.appInfo", locale: locale.identifier))

            DSFlatCard(spacing: DSSpacing.xxs) {
                VStack(spacing: DSSpacing.xxs) {
                    Text(AppConstants.Brand.displayName)
                        .font(DSTypography.headlineSerif)
                        .foregroundStyle(DSColor.title)
                    Text(LocalizedStringKey("settings.iOSClient"))
                        .font(.footnote)
                        .foregroundStyle(DSColor.subtitle)
                    Text(LocalizedStringKey("settings.copyright"))
                        .font(.footnote)
                        .foregroundStyle(DSColor.subtitle)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .multilineTextAlignment(.center)
            }
        }
    }

    @ViewBuilder
    private func settingsRow(for entry: SettingsMenuEntry) -> some View {
        switch entry {
        case .appearance:
            settingsLink(title: localizedString("appearance.title", locale: locale.identifier), systemImage: "paintbrush") {
                entry.screen.makeView(container: container)
            }
        case .privacy:
            settingsLink(title: localizedString("profile.privacySettings", locale: locale.identifier), systemImage: "lock.shield") {
                entry.screen.makeView(container: container)
            }
        case .campusCredential:
            settingsLink(title: localizedString("profile.campusCredential", locale: locale.identifier), systemImage: "key") {
                entry.screen.makeView(container: container)
            }
        case .bindPhone:
            settingsLink(title: localizedString("profile.bindPhone", locale: locale.identifier), systemImage: "phone") {
                entry.screen.makeView(container: container)
            }
        case .bindEmail:
            settingsLink(title: localizedString("profile.bindEmail", locale: locale.identifier), systemImage: "envelope") {
                entry.screen.makeView(container: container)
            }
        case .loginRecord:
            settingsLink(title: localizedString("profile.loginRecord", locale: locale.identifier), systemImage: "clock.arrow.circlepath") {
                entry.screen.makeView(container: container)
            }
        case .downloadData:
            settingsLink(title: localizedString("profile.downloadData", locale: locale.identifier), systemImage: "arrow.down.doc") {
                entry.screen.makeView(container: container)
            }
        case .feedback:
            settingsLink(title: localizedString("profile.helpFeedback", locale: locale.identifier), systemImage: "questionmark.bubble") {
                entry.screen.makeView(container: container)
            }
        case .deleteAccount:
            settingsLink(
                title: localizedString("profile.deleteAccount", locale: locale.identifier),
                systemImage: "person.crop.circle.badge.xmark",
                isDestructive: true
            ) {
                entry.screen.makeView(container: container)
            }
        }
    }

    private func settingsSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: title)
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
        }
    }

    private func settingsLink<Destination: View>(
        title: String,
        systemImage: String,
        isDestructive: Bool = false,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink {
            destination()
        } label: {
            DSHairlineRow(verticalPadding: 12) {
                HStack(spacing: DSSpacing.sm) {
                    Image(systemName: systemImage)
                        .font(.body)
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
            }
        }
        .buttonStyle(DSPressableButtonStyle())
    }

    private var mockBinding: Binding<Bool> {
        Binding(
            get: { viewModel.useMockData },
            set: { newValue in
                viewModel.updateMockEnabled(newValue)
            }
        )
    }

    private var networkEnvironmentBinding: Binding<NetworkEnvironment> {
        Binding(
            get: { viewModel.selectedNetworkEnvironment },
            set: { newValue in
                viewModel.updateNetworkEnvironment(newValue)
            }
        )
    }

    private func infoRow(title: String, value: String) -> some View {
        DSHairlineRow(verticalPadding: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(DSColor.subtitle)
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(DSColor.title)
                    .textSelection(.enabled)
            }
        }
    }
}

#if DEBUG
#Preview {
    let container = AppContainer.preview
    NavigationStack {
        SettingsView(viewModel: SettingsViewModel(environment: container.environment, preferences: container.userPreferences))
    }
    .environmentObject(container)
    .environmentObject(container.userPreferences)
}
#endif
