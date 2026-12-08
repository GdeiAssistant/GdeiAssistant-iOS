import SwiftUI

struct BindPhoneView: View {
    @StateObject private var viewModel: BindPhoneViewModel
    @State private var showUnbindConfirmation = false
    @State private var showAreaCodePicker = false

    init(viewModel: BindPhoneViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    DSFlatCard(horizontalPadding: 16, verticalPadding: 6, spacing: 0) {
                        DSValueRow(
                            title: localizedString("bindPhone.status"),
                            value: viewModel.status.isBound ? localizedString("bindPhone.bound") : localizedString("bindPhone.unbound"),
                            valueColor: viewModel.status.isBound ? DSColor.primary : DSColor.subtitle
                        )
                        if let username = viewModel.status.username {
                            DSHairlineDivider()
                            DSValueRow(title: localizedString("bindPhone.account"), value: username)
                        }
                        if let countryCode = viewModel.status.countryCode {
                            DSHairlineDivider()
                            DSValueRow(title: localizedString("bindPhone.areaCode"), value: "+\(countryCode)")
                        }
                        DSHairlineDivider()
                        DSValueRow(title: localizedString("bindPhone.currentNumber"), value: viewModel.status.maskedValue)
                    }

                    if !viewModel.status.note.isEmpty {
                        Text(viewModel.status.note)
                            .font(.footnote)
                            .foregroundStyle(DSColor.subtitle)
                    }
                }

                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    DSSectionTitle(title: localizedString("bindPhone.phone"))

                    DSFieldBlock(label: localizedString("bindPhone.intlCode")) {
                        Button {
                            showAreaCodePicker = true
                        } label: {
                            HStack(spacing: DSSpacing.sm) {
                                Text(selectedAreaCodeText)
                                    .font(.body)
                                    .foregroundStyle(DSColor.title)
                                Spacer(minLength: DSSpacing.xs)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.footnote)
                                    .foregroundStyle(DSColor.tertiaryText)
                                    .accessibilityHidden(true)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    DSFieldBlock(label: localizedString("bindPhone.phone")) {
                        TextField(localizedString("bindPhone.phonePlaceholder"), text: $viewModel.phone)
                            .keyboardType(.numberPad)
                    }

                    DSFieldBlock(label: localizedString("bindPhone.code")) {
                        HStack(spacing: DSSpacing.sm) {
                            TextField(localizedString("bindPhone.codePlaceholder"), text: $viewModel.randomCode)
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
                    title: localizedString("bindPhone.bind"),
                    icon: "phone.badge.plus",
                    isLoading: viewModel.submitState.isSubmitting
                ) {
                    Task { await viewModel.bind() }
                }

                if viewModel.status.isBound {
                    Button(role: .destructive) {
                        showUnbindConfirmation = true
                    } label: {
                        Label(localizedString("bindPhone.unbind"), systemImage: "phone.down.fill")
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
        .navigationTitle(localizedString("bindPhone.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.load()
        }
        .sheet(isPresented: $showAreaCodePicker) {
            NavigationStack {
                BindPhoneAreaCodePickerView(
                    attributions: viewModel.attributions,
                    selectedAreaCode: viewModel.selectedAreaCode
                ) { selectedCode in
                    viewModel.selectedAreaCode = selectedCode
                }
            }
        }
        .confirmationDialog(localizedString("bindPhone.confirmUnbind"), isPresented: $showUnbindConfirmation, titleVisibility: .visible) {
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

    private var selectedAreaCodeText: String {
        viewModel.selectedAttribution?.displayText
            ?? "+\(viewModel.selectedAreaCode)"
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

private struct BindPhoneAreaCodePickerView: View {
    @Environment(\.dismiss) private var dismiss

    let attributions: [PhoneAttribution]
    let selectedAreaCode: Int
    let onSelect: (Int) -> Void

    @State private var searchText = ""

    var body: some View {
        List(filteredAttributions) { attribution in
            Button {
                onSelect(attribution.code)
                dismiss()
            } label: {
                HStack(spacing: DSSpacing.sm) {
                    VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                        Text(attribution.displayName())
                            .foregroundStyle(DSColor.title)
                        Text("+\(attribution.code)")
                            .font(.footnote)
                            .foregroundStyle(DSColor.subtitle)
                    }

                    Spacer()

                    Text(attribution.flag)
                        .font(.title3)

                    if attribution.code == selectedAreaCode {
                        Image(systemName: "checkmark")
                            .foregroundStyle(DSColor.primary)
                    }
                }
            }
            .buttonStyle(.plain)
        }
        .dsListBackground()
        .searchable(text: $searchText)
        .navigationTitle(localizedString("bindPhone.intlCode"))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(localizedString("common.cancel")) {
                    dismiss()
                }
            }
        }
    }

    private var filteredAttributions: [PhoneAttribution] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return attributions }

        let normalizedQuery = query.lowercased()
        let codeQuery = normalizedQuery.replacingOccurrences(of: "+", with: "")

        return attributions.filter { attribution in
            attribution.displayName().lowercased().contains(normalizedQuery)
                || attribution.name.lowercased().contains(normalizedQuery)
                || String(attribution.code).contains(codeQuery)
        }
    }
}
