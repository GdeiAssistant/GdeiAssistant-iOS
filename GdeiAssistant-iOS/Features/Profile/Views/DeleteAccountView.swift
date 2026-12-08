import SwiftUI

struct DeleteAccountView: View {
    @StateObject private var viewModel: DeleteAccountViewModel
    @EnvironmentObject private var container: AppContainer
    @State private var showConfirmation = false

    init(viewModel: DeleteAccountViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                DSFlatCard(horizontalPadding: 16, verticalPadding: 16, spacing: DSSpacing.sm) {
                    Label(localizedString("deleteAccount.warning"), systemImage: "exclamationmark.triangle.fill")
                        .font(DSTypography.headlineSerif)
                        .foregroundStyle(DSColor.kapok)

                    riskRow(localizedString("deleteAccount.risk1"))
                    riskRow(localizedString("deleteAccount.risk2"))
                    riskRow(localizedString("deleteAccount.risk3"))
                    riskRow(localizedString("deleteAccount.risk4"))
                    riskRow(localizedString("deleteAccount.risk5"))
                }

                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    DSFieldBlock(label: localizedString("deleteAccount.password")) {
                        SecureFormField(
                            title: localizedString("deleteAccount.password"),
                            placeholder: localizedString("deleteAccount.passwordPlaceholder"),
                            text: $viewModel.password
                        )
                    }

                    DSHairlineRow(verticalPadding: 8) {
                        Toggle(localizedString("deleteAccount.agree"), isOn: $viewModel.agreed)
                            .tint(DSColor.primary)
                            .foregroundStyle(DSColor.title)
                    }
                    DSHairlineDivider()

                    if case .failure(let message) = viewModel.submitState {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(DSColor.danger)
                    }
                }

                DSButton(
                    title: localizedString("deleteAccount.confirmBtn"),
                    icon: "person.crop.circle.badge.xmark",
                    variant: .destructive,
                    isLoading: viewModel.submitState.isSubmitting,
                    isDisabled: !viewModel.canSubmit
                ) {
                    showConfirmation = true
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.top, DSSpacing.sm)
            .padding(.bottom, DSSpacing.xxl)
        }
        .dsScreenBackground()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(localizedString("deleteAccount.title"))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(localizedString("deleteAccount.confirmDialog"), isPresented: $showConfirmation, titleVisibility: .visible) {
            Button(localizedString("deleteAccount.proceed"), role: .destructive) {
                Task {
                    await viewModel.submit()
                    if case .success = viewModel.submitState {
                        await container.authManager.logout()
                    }
                }
            }
            Button(localizedString("common.cancel"), role: .cancel) {}
        } message: {
            Text(localizedString("deleteAccount.verifyNote"))
        }
    }

    private func riskRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: DSSpacing.xs) {
            Image(systemName: "minus.circle.fill")
                .font(.footnote)
                .foregroundStyle(DSColor.kapok)
                .padding(.top, 2)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(DSColor.title)
        }
    }
}
