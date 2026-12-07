import SwiftUI

struct EditLostFoundView: View {
    @ObservedObject var listViewModel: LostFoundViewModel
    @StateObject private var viewModel: EditLostFoundViewModel
    let onSaved: () async -> Void

    @Environment(\.dismiss) private var dismiss

    init(
        listViewModel: LostFoundViewModel,
        viewModel: EditLostFoundViewModel,
        onSaved: @escaping () async -> Void
    ) {
        self.listViewModel = listViewModel
        _viewModel = StateObject(wrappedValue: viewModel)
        self.onSaved = onSaved
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                DSPageHeader(
                    eyebrow: localizedString("lostFound.title"),
                    title: localizedString("lostFound.editTitle")
                )

                LostFoundModeSegment(selectedType: $viewModel.selectedType)

                basicInfoFields
                contactFields

                if let failureMessage = viewModel.failureMessage {
                    Text(failureMessage)
                        .font(.footnote)
                        .foregroundStyle(DSColor.danger)
                }

                DSButton(
                    title: viewModel.submitState.isSubmitting
                        ? localizedString("lostFound.saving")
                        : localizedString("common.save"),
                    isLoading: viewModel.submitState.isSubmitting,
                    isDisabled: viewModel.submitState.isSubmitting || !viewModel.isFormValid,
                    cornerRadius: DSRadius.tile
                ) {
                    Task { await submit() }
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(localizedString("lostFound.editTitle"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(localizedString("common.cancel")) {
                    dismiss()
                }
                .foregroundStyle(DSColor.primary)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(viewModel.submitState.isSubmitting ? localizedString("lostFound.saving") : localizedString("common.save")) {
                    Task { await submit() }
                }
                .foregroundStyle(DSColor.primary)
                .disabled(viewModel.submitState.isSubmitting || !viewModel.isFormValid)
            }
        }
    }

    private var basicInfoFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            DSFieldBlock(label: localizedString("lostFound.itemCategory")) {
                Picker(localizedString("lostFound.itemCategory"), selection: $viewModel.selectedItemTypeID) {
                    ForEach(Array(viewModel.itemTypeOptions.enumerated()), id: \.offset) { index, title in
                        Text(title).tag(index)
                    }
                }
                .pickerStyle(.menu)
                .tint(DSColor.title)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            DSFieldBlock(label: localizedString("lostFound.itemName")) {
                TextField(localizedString("lostFound.itemName"), text: $viewModel.title)
            }

            DSFieldBlock(
                label: viewModel.selectedType == .lost
                    ? localizedString("lostFound.lostLocation")
                    : localizedString("lostFound.foundLocation")
            ) {
                TextField(
                    viewModel.selectedType == .lost
                        ? localizedString("lostFound.lostLocation")
                        : localizedString("lostFound.foundLocation"),
                    text: $viewModel.location
                )
            }

            DSFieldBlock(label: localizedString("lostFound.itemDescription")) {
                TextField(localizedString("lostFound.itemDescription"), text: $viewModel.descriptionText, axis: .vertical)
                    .lineLimit(4...6)
            }
        }
    }

    private var contactFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            DSSectionTitle(title: localizedString("lostFound.contactInfo"))
                .padding(.top, 4)

            DSFieldBlock(label: localizedString("lostFound.qqOptional")) {
                TextField(localizedString("lostFound.qqOptional"), text: $viewModel.qq)
                    .keyboardType(.numberPad)
                    .monospacedDigit()
            }

            DSFieldBlock(label: localizedString("lostFound.wechatOptional")) {
                TextField(localizedString("lostFound.wechatOptional"), text: $viewModel.wechat)
            }

            DSFieldBlock(label: localizedString("lostFound.phoneOptional")) {
                TextField(localizedString("lostFound.phoneOptional"), text: $viewModel.phone)
                    .keyboardType(.numberPad)
                    .monospacedDigit()
            }

            Text(localizedString("lostFound.contactRequired"))
                .font(.caption)
                .foregroundStyle(DSColor.subtitle)
        }
    }

    private func submit() async {
        guard let draft = viewModel.buildDraft() else { return }
        viewModel.submitState = .submitting

        do {
            try await listViewModel.update(itemID: viewModel.itemID, draft: draft)
            viewModel.submitState = .success(localizedString("lostFound.updateSuccess"))
            await onSaved()
            dismiss()
        } catch {
            viewModel.submitState = .failure((error as? LocalizedError)?.errorDescription ?? localizedString("lostFound.saveFailed"))
        }
    }
}
