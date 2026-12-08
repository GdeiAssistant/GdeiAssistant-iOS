import SwiftUI

struct PublishExpressView: View {
    @StateObject private var viewModel: PublishExpressViewModel
    @ObservedObject var listViewModel: ExpressViewModel
    @Environment(\.dismiss) private var dismiss

    init(viewModel: PublishExpressViewModel, listViewModel: ExpressViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.listViewModel = listViewModel
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                DSPageHeader(
                    eyebrow: localizedString("express.title"),
                    title: localizedString("express.publish.title")
                )

                DSSectionTitle(title: localizedString("express.publish.yourInfo"))
                    .padding(.top, 2)

                DSFieldBlock(label: localizedString("express.publish.nickname")) {
                    TextField(LocalizedStringKey("express.publish.nickname"), text: $viewModel.nickname)
                }

                DSFieldBlock(label: localizedString("express.publish.realNameOptional")) {
                    TextField(LocalizedStringKey("express.publish.realNameOptional"), text: $viewModel.realName)
                }

                genderSelector(
                    label: localizedString("express.publish.selfGender"),
                    selection: $viewModel.selfGender
                )

                DSSectionTitle(title: localizedString("express.publish.contentSection"))
                    .padding(.top, 4)

                DSFieldBlock(label: localizedString("express.publish.targetName")) {
                    TextField(LocalizedStringKey("express.publish.targetName"), text: $viewModel.targetName)
                }

                genderSelector(
                    label: localizedString("express.publish.targetGender"),
                    selection: $viewModel.targetGender
                )

                DSFieldBlock(label: localizedString("express.publish.contentSection")) {
                    TextField(LocalizedStringKey("express.publish.contentPlaceholder"), text: $viewModel.content, axis: .vertical)
                        .lineLimit(5...8)
                }

                if let message = viewModel.submitState.message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(viewModel.submitState.isSuccess ? DSColor.primary : DSColor.danger)
                }

                DSButton(
                    title: viewModel.submitState.isSubmitting
                        ? localizedString("express.publish.submitting")
                        : localizedString("express.publish.submit"),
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
        .navigationTitle(LocalizedStringKey("express.publish.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(
                    viewModel.submitState.isSubmitting
                        ? LocalizedStringKey("express.publish.submitting")
                        : LocalizedStringKey("express.publish.submit")
                ) {
                    Task { await submit() }
                }
                .foregroundStyle(DSColor.primary)
                .disabled(viewModel.submitState.isSubmitting || !viewModel.isFormValid)
            }
        }
    }

    private func genderSelector(label: String, selection: Binding<ExpressGender>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)

            HStack(spacing: DSSpacing.xs) {
                ForEach(ExpressGender.allCases) { gender in
                    let isSelected = selection.wrappedValue == gender
                    Button {
                        selection.wrappedValue = gender
                    } label: {
                        Text(gender.title)
                            .font(.footnote.weight(isSelected ? .medium : .regular))
                            .foregroundStyle(isSelected ? DSColor.onPrimary : DSColor.subtitle)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                isSelected ? DSColor.primary : DSColor.background,
                                in: Capsule()
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(isSelected ? DSColor.primary : DSColor.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(DSPressableButtonStyle())
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func submit() async {
        let success = await viewModel.submit()
        if success {
            await listViewModel.didPublish()
            dismiss()
        }
    }
}
