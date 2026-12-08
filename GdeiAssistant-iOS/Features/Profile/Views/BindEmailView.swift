import SwiftUI

struct BindEmailView: View {
    @StateObject private var viewModel: BindEmailViewModel
    @State private var showUnbindConfirmation = false

    init(viewModel: BindEmailViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                DSFlatCard(horizontalPadding: 16, verticalPadding: 6, spacing: 0) {
                    DSValueRow(
                        title: localizedString("bindEmail.status"),
                        value: viewModel.status.isBound ? localizedString("bindPhone.bound") : localizedString("bindPhone.unbound"),
                        valueColor: viewModel.status.isBound ? DSColor.primary : DSColor.subtitle
                    )
                    DSHairlineDivider()
                    DSValueRow(title: localizedString("bindEmail.currentEmail"), value: viewModel.status.maskedValue)
                }

                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    DSSectionTitle(title: localizedString("bindEmail.email"))

                    DSFieldBlock(label: localizedString("bindEmail.email")) {
                        TextField(localizedString("bindEmail.emailPlaceholder"), text: $viewModel.email)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    DSFieldBlock(label: localizedString("bindEmail.code")) {
                        HStack(spacing: DSSpacing.sm) {
                            TextField(localizedString("bindEmail.codePlaceholder"), text: $viewModel.randomCode)
                                .keyboardType(.numberPad)

                            Button {
                                Task { await viewModel.sendCode() }
                            } label: {
                                if viewModel.isSendingCode {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Text(retryCodeButtonTitle)
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                }
                            }
                            .buttonStyle(.borderless)
                            .tint(DSColor.primary)
                            .disabled(viewModel.isSendingCode || !viewModel.canSendCode)
                        }
                    }

                    if case .failure(let message) = viewModel.submitState {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(DSColor.danger)
                    }
                }

                DSButton(
                    title: localizedString("bindEmail.bind"),
                    icon: "envelope.badge.person.crop",
                    isLoading: viewModel.submitState.isSubmitting
                ) {
                    Task { await viewModel.bind() }
                }

                if viewModel.status.isBound {
                    Button(role: .destructive) {
                        showUnbindConfirmation = true
                    } label: {
                        Label(localizedString("bindEmail.unbind"), systemImage: "envelope.open.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(DSColor.kapok)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .overlay(
                                RoundedRectangle(cornerRadius: DSRadius.tile, style: .continuous)
                                    .strokeBorder(DSColor.kapok, lineWidth: 1.5)
                            )
                    }
                    .buttonStyle(DSPressableButtonStyle())
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.top, DSSpacing.sm)
            .padding(.bottom, DSSpacing.xxl)
        }
        .dsScreenBackground()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(localizedString("bindEmail.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.load()
        }
        .confirmationDialog(localizedString("bindEmail.confirmUnbind"), isPresented: $showUnbindConfirmation, titleVisibility: .visible) {
            Button(localizedString("bindPhone.confirmUnbindBtn"), role: .destructive) {
                Task { await viewModel.unbind() }
            }
            Button(localizedString("common.cancel"), role: .cancel) {}
        }
        .alert(localizedString("common.notice"), isPresented: Binding(
            get: {
                if case .success = viewModel.submitState { return true }
                return false
            },
            set: { if !$0 { viewModel.submitState = .idle } }
        )) {
            Button(localizedString("common.understood")) { viewModel.submitState = .idle }
        } message: {
            Text(viewModel.submitState.message ?? "")
        }
    }

    private var retryCodeButtonTitle: String {
        guard viewModel.countdown > 0 else {
            return localizedString("bindPhone.getCode")
        }

        return String(
            format: localizedString("common.retryAfterSeconds"),
            locale: Locale(identifier: UserPreferences.currentLocale),
            viewModel.countdown
        )
    }
}
