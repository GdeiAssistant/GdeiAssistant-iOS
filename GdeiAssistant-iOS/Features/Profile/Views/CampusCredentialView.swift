import SwiftUI

struct CampusCredentialView: View {
    @StateObject private var viewModel: CampusCredentialViewModel
    @EnvironmentObject private var environment: AppEnvironment
    @State private var showRevokeConfirmation = false
    @State private var showDeleteConfirmation = false

    init(viewModel: CampusCredentialViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                if let errorMessage = viewModel.errorMessage {
                    DSInlineRetryBanner(message: errorMessage) {
                        Task { await viewModel.load() }
                    }
                }

                statusSection
                quickAuthSection
                actionSection
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.top, DSSpacing.sm)
            .padding(.bottom, DSSpacing.xxl)
        }
        .dsScreenBackground()
        .navigationTitle(localizedString("campusCredential.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.load()
        }
        .refreshable {
            await viewModel.load()
        }
        .onChange(of: environment.dataSourceMode) { _, _ in
            Task { await viewModel.load() }
        }
        .onChange(of: environment.networkEnvironment) { _, _ in
            Task { await viewModel.load() }
        }
        .confirmationDialog(
            localizedString("campusCredential.revokeTitle"),
            isPresented: $showRevokeConfirmation,
            titleVisibility: .visible
        ) {
            Button(localizedString("campusCredential.revoke"), role: .destructive) {
                Task { await viewModel.revokeConsent() }
            }
            .disabled(!viewModel.canRunAction)

            Button(localizedString("common.cancel"), role: .cancel) {}
        } message: {
            Text(localizedString("campusCredential.revokeMessage"))
        }
        .confirmationDialog(
            localizedString("campusCredential.deleteTitle"),
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button(localizedString("campusCredential.delete"), role: .destructive) {
                Task { await viewModel.deleteCredential() }
            }
            .disabled(!viewModel.canRunAction)

            Button(localizedString("common.cancel"), role: .cancel) {}
        } message: {
            Text(localizedString("campusCredential.deleteMessage"))
        }
        .alert(localizedString("common.notice"), isPresented: Binding(
            get: { viewModel.noticeMessage != nil },
            set: { if !$0 { viewModel.noticeMessage = nil } }
        )) {
            Button(localizedString("common.understood")) {
                viewModel.noticeMessage = nil
            }
        } message: {
            Text(viewModel.noticeMessage ?? "")
        }
    }

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            HStack(spacing: DSSpacing.xs) {
                DSSectionTitle(title: localizedString("campusCredential.title"))
                if viewModel.isLoading {
                    ProgressView()
                        .controlSize(.mini)
                }
            }

            DSFlatCard(horizontalPadding: 16, verticalPadding: 6, spacing: 0) {
                statusRow(
                    localizedString("campusCredential.authStatus"),
                    viewModel.status.hasActiveConsent
                        ? localizedString("campusCredential.authorized")
                        : localizedString("campusCredential.unauthorized")
                )
                DSHairlineDivider()
                statusRow(
                    localizedString("campusCredential.saved"),
                    viewModel.status.hasSavedCredential
                        ? localizedString("campusCredential.yes")
                        : localizedString("campusCredential.no")
                )
                DSHairlineDivider()
                statusRow(
                    localizedString("campusCredential.quickAuth"),
                    viewModel.status.quickAuthEnabled
                        ? localizedString("campusCredential.enabled")
                        : localizedString("campusCredential.disabled")
                )

                if let consentedAt = viewModel.status.consentedAt {
                    DSHairlineDivider()
                    statusRow(localizedString("campusCredential.consentedAt"), consentedAt)
                }
                if let revokedAt = viewModel.status.revokedAt {
                    DSHairlineDivider()
                    statusRow(localizedString("campusCredential.revokedAt"), revokedAt)
                }
                if let policyDate = viewModel.status.policyDate {
                    DSHairlineDivider()
                    statusRow(localizedString("campusCredential.policyDate"), policyDate)
                }
                if let effectiveDate = viewModel.status.effectiveDate {
                    DSHairlineDivider()
                    statusRow(localizedString("campusCredential.effectiveDate"), effectiveDate)
                }
                if let maskedCampusAccount = viewModel.status.maskedCampusAccount {
                    DSHairlineDivider()
                    statusRow(localizedString("campusCredential.account"), maskedCampusAccount)
                }
            }
        }
    }

    private var quickAuthSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSHairlineRow(verticalPadding: 10) {
                Toggle(isOn: quickAuthBinding) {
                    Text(localizedString("campusCredential.quickAuth"))
                        .foregroundStyle(DSColor.title)
                }
                .tint(DSColor.primary)
                .disabled(!viewModel.canRunAction)
                .accessibilityIdentifier("campusCredential.quickAuth")
            }
            DSHairlineDivider()
            Text(localizedString("campusCredential.quickAuthHint"))
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)
        }
    }

    private var actionSection: some View {
        VStack(spacing: DSSpacing.sm) {
            if !viewModel.status.hasActiveConsent {
                DSButton(
                    title: localizedString("campusCredential.reauthorize"),
                    icon: "checkmark.shield",
                    variant: .primary,
                    isLoading: viewModel.isActionRunning,
                    isDisabled: !viewModel.canRunAction,
                    accessibilityIdentifier: "campusCredential.reauthorize"
                ) {
                    Task { await viewModel.recordConsent() }
                }
            }

            DSButton(
                title: localizedString("campusCredential.revoke"),
                icon: "xmark.shield",
                variant: .secondary,
                isLoading: viewModel.isActionRunning,
                isDisabled: !viewModel.canRunAction,
                accessibilityIdentifier: "campusCredential.revoke"
            ) {
                showRevokeConfirmation = true
            }

            DSButton(
                title: localizedString("campusCredential.delete"),
                icon: "trash",
                variant: .destructive,
                isLoading: viewModel.isActionRunning,
                isDisabled: !viewModel.canRunAction,
                accessibilityIdentifier: "campusCredential.delete"
            ) {
                showDeleteConfirmation = true
            }
        }
    }

    private var quickAuthBinding: Binding<Bool> {
        Binding(
            get: { viewModel.status.quickAuthEnabled },
            set: { enabled in
                Task { await viewModel.setQuickAuthEnabled(enabled) }
            }
        )
    }

    private func statusRow(_ title: String, _ value: String) -> some View {
        DSValueRow(title: title, value: value)
    }
}

#if DEBUG
#Preview {
    let container = AppContainer.preview
    return NavigationStack {
        CampusCredentialView(viewModel: CampusCredentialViewModel(repository: container.accountCenterRepository))
    }
    .environmentObject(container.environment)
}
#endif
