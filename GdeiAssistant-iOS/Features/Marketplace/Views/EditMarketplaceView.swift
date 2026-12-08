import SwiftUI

struct EditMarketplaceView: View {
    @ObservedObject var listViewModel: MarketplaceViewModel
    @StateObject private var viewModel: EditMarketplaceViewModel
    let onSaved: () async -> Void

    @Environment(\.dismiss) private var dismiss

    init(
        listViewModel: MarketplaceViewModel,
        viewModel: EditMarketplaceViewModel,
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
                    eyebrow: AppDestination.marketplace.title,
                    title: localizedString("marketplace.editTitle")
                )

                itemInfoFields
                contactFields

                if let failureMessage = viewModel.failureMessage {
                    Text(failureMessage)
                        .font(.footnote)
                        .foregroundStyle(DSColor.danger)
                }

                DSButton(
                    title: viewModel.submitState.isSubmitting
                        ? localizedString("marketplace.saving")
                        : localizedString("marketplace.save"),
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
        .navigationTitle(localizedString("marketplace.editTitle"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(localizedString("common.cancel")) {
                    dismiss()
                }
                .foregroundStyle(DSColor.primary)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(viewModel.submitState.isSubmitting ? localizedString("marketplace.saving") : localizedString("marketplace.save")) {
                    Task { await submit() }
                }
                .foregroundStyle(DSColor.primary)
                .disabled(viewModel.submitState.isSubmitting || !viewModel.isFormValid)
            }
        }
    }

    private var itemInfoFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            DSFieldBlock(label: localizedString("marketplace.itemCategory")) {
                Picker(localizedString("marketplace.itemCategory"), selection: $viewModel.selectedTypeID) {
                    ForEach(Array(viewModel.typeOptions.enumerated()), id: \.offset) { index, title in
                        Text(title).tag(index)
                    }
                }
                .pickerStyle(.menu)
                .tint(DSColor.title)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            DSFieldBlock(label: localizedString("marketplace.itemName")) {
                TextField(localizedString("marketplace.itemName"), text: $viewModel.title)
            }

            DSFieldBlock(label: localizedString("marketplace.price")) {
                TextField(localizedString("marketplace.pricePlaceholder"), text: $viewModel.priceText)
                    .keyboardType(.decimalPad)
                    .monospacedDigit()
            }

            DSFieldBlock(label: localizedString("marketplace.tradeLocation")) {
                TextField(localizedString("marketplace.tradeLocation"), text: $viewModel.location)
            }

            DSFieldBlock(label: localizedString("marketplace.itemDescription")) {
                TextField(localizedString("marketplace.itemDescription"), text: $viewModel.descriptionText, axis: .vertical)
                    .lineLimit(4...6)
            }
        }
    }

    private var contactFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            DSSectionTitle(title: localizedString("marketplace.contact"))
                .padding(.top, 4)

            DSFieldBlock(label: localizedString("marketplace.qq")) {
                TextField(localizedString("marketplace.qq"), text: $viewModel.qq)
                    .keyboardType(.numberPad)
                    .monospacedDigit()
            }

            DSFieldBlock(label: localizedString("marketplace.phoneOptional")) {
                TextField(localizedString("marketplace.phoneOptional"), text: $viewModel.phone)
                    .keyboardType(.numberPad)
                    .monospacedDigit()
            }
        }
    }

    private func submit() async {
        guard let draft = viewModel.buildDraft() else { return }
        viewModel.submitState = .submitting

        do {
            try await listViewModel.update(itemID: viewModel.itemID, draft: draft)
            viewModel.submitState = .success(localizedString("marketplace.itemUpdated"))
            await onSaved()
            dismiss()
        } catch {
            viewModel.submitState = .failure((error as? LocalizedError)?.errorDescription ?? localizedString("marketplace.saveFailed"))
        }
    }
}

#if DEBUG
#Preview {
    let container = AppContainer.preview
    return NavigationStack {
        MarketplaceView(viewModel: MarketplaceViewModel(repository: MockMarketplaceRepository()))
            .environmentObject(container)
    }
}
#endif
