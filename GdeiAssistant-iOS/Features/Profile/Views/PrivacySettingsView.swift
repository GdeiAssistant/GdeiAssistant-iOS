import SwiftUI

struct PrivacySettingsView: View {
    @StateObject private var viewModel: PrivacySettingsViewModel
    @EnvironmentObject private var container: AppContainer
    @Environment(\.locale) private var locale

    init(viewModel: PrivacySettingsViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if viewModel.isLoading && !viewModel.hasLoaded {
                DSScrollPage {
                    DSLoadingView(text: localizedString("privacy.loading"))
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: DSSpacing.lg) {
                        DSPageHeader()

                        if let errorMessage = viewModel.errorMessage {
                            DSInlineRetryBanner(message: errorMessage) {
                                Task { await viewModel.load() }
                            }
                        }

                        if viewModel.hasLoaded {
                            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                                DSSectionTitle(title: localizedString("privacy.title", locale: locale.identifier))

                                VStack(spacing: 0) {
                                    toggleRow(localizedString("privacy.faculty"), value: viewModel.settings.facultyOpen) { value in
                                        await viewModel.update { $0.facultyOpen = value }
                                    }
                                    DSHairlineDivider()
                                    toggleRow(localizedString("privacy.major"), value: viewModel.settings.majorOpen) { value in
                                        await viewModel.update { $0.majorOpen = value }
                                    }
                                    DSHairlineDivider()
                                    toggleRow(localizedString("privacy.intro"), value: viewModel.settings.introductionOpen) { value in
                                        await viewModel.update { $0.introductionOpen = value }
                                    }
                                    DSHairlineDivider()
                                    toggleRow(localizedString("privacy.enrollment"), value: viewModel.settings.enrollmentOpen) { value in
                                        await viewModel.update { $0.enrollmentOpen = value }
                                    }
                                    DSHairlineDivider()
                                    toggleRow(localizedString("privacy.location"), value: viewModel.settings.locationOpen) { value in
                                        await viewModel.update { $0.locationOpen = value }
                                    }
                                    DSHairlineDivider()
                                    toggleRow(localizedString("privacy.hometown"), value: viewModel.settings.hometownOpen) { value in
                                        await viewModel.update { $0.hometownOpen = value }
                                    }
                                    DSHairlineDivider()
                                    toggleRow(localizedString("privacy.age"), value: viewModel.settings.ageOpen) { value in
                                        await viewModel.update { $0.ageOpen = value }
                                    }
                                    DSHairlineDivider()
                                    toggleRow(localizedString("privacy.cache"), value: viewModel.settings.cacheAllow) { value in
                                        await viewModel.update { $0.cacheAllow = value }
                                    }
                                    DSHairlineDivider()
                                    toggleRow(localizedString("privacy.robotsIndex"), value: viewModel.settings.robotsIndexAllow) { value in
                                        await viewModel.update { $0.robotsIndexAllow = value }
                                    }
                                    DSHairlineDivider()
                                }
                            }
                        } else if viewModel.errorMessage != nil, !viewModel.isLoading {
                            DSButton(
                                title: localizedString("common.retry"),
                                icon: "arrow.clockwise",
                                variant: .secondary,
                                accessibilityIdentifier: "privacy.retry"
                            ) {
                                Task { await viewModel.load() }
                            }
                        }

                        VStack(alignment: .leading, spacing: DSSpacing.xs) {
                            DSSectionTitle(title: localizedString("social.conversations.title", locale: locale.identifier))

                            VStack(spacing: 0) {
                                NavigationLink {
                                    DirectMessagePrivacyView(viewModel: container.makeDirectMessagePrivacyViewModel())
                                } label: {
                                    privacyLinkRow(
                                        title: localizedString("social.dmPolicy.title", locale: locale.identifier),
                                        systemImage: "envelope.badge.shield.half.filled"
                                    )
                                }
                                .buttonStyle(DSPressableButtonStyle())
                                .accessibilityIdentifier("privacy.dmPolicy")

                                DSHairlineDivider()

                                NavigationLink {
                                    SocialBlockListView(viewModel: container.makeSocialBlockListViewModel())
                                } label: {
                                    privacyLinkRow(
                                        title: localizedString("social.blockList.title", locale: locale.identifier),
                                        systemImage: "nosign"
                                    )
                                }
                                .buttonStyle(DSPressableButtonStyle())
                                .accessibilityIdentifier("privacy.blockList")

                                DSHairlineDivider()
                            }
                        }
                    }
                    .padding(.horizontal, DSSpacing.lg)
                    .padding(.top, DSSpacing.sm)
                    .padding(.bottom, DSSpacing.xxl)
                }
            }
        }
        .dsPage(title: localizedString("privacy.title", locale: locale.identifier), scene: .settings)
        .task {
            await viewModel.load()
        }
        .alert(localizedString("common.notice"), isPresented: Binding(
            get: { viewModel.successMessage != nil },
            set: { if !$0 { viewModel.successMessage = nil } }
        )) {
            Button(localizedString("common.understood"), role: .cancel) {}
        } message: {
            Text(viewModel.successMessage ?? "")
        }
    }

    private func toggleRow(_ title: String, value: Bool, action: @escaping (Bool) async -> Void) -> some View {
        DSHairlineRow(verticalPadding: 10) {
            Toggle(title, isOn: Binding(
                get: { value },
                set: { newValue in
                    Task { await action(newValue) }
                }
            ))
            .tint(DSColor.primary)
            .foregroundStyle(DSColor.title)
            .disabled(viewModel.isSaving)
        }
    }

    private func privacyLinkRow(title: String, systemImage: String) -> some View {
        DSHairlineRow(verticalPadding: 12) {
            HStack(spacing: DSSpacing.sm) {
                Image(systemName: systemImage)
                    .font(.body)
                    .foregroundStyle(DSColor.primary)
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.body)
                    .foregroundStyle(DSColor.title)
                Spacer(minLength: DSSpacing.xs)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DSColor.tertiaryText)
                    .accessibilityHidden(true)
            }
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        PrivacySettingsView(viewModel: PrivacySettingsViewModel(repository: MockAccountCenterRepository()))
            .environmentObject(AppContainer.preview)
    }
}
#endif
