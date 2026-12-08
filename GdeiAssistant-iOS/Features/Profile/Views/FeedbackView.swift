import SwiftUI

struct FeedbackView: View {
    @StateObject private var viewModel: FeedbackViewModel
    @Environment(\.dismiss) private var dismiss

    init(viewModel: FeedbackViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSFieldBlock(label: localizedString("feedback.type")) {
                    Picker(localizedString("feedback.type"), selection: $viewModel.selectedType) {
                        ForEach(viewModel.typeOptions, id: \.self) { option in
                            Text(option).tag(option)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(DSColor.title)
                }

                DSFieldBlock(label: localizedString("feedback.content")) {
                    TextEditor(text: $viewModel.content)
                        .frame(minHeight: 140)
                        .scrollContentBackground(.hidden)
                }

                DSFieldBlock(label: localizedString("feedback.contact")) {
                    TextField(localizedString("feedback.contactPlaceholder"), text: $viewModel.contact)
                }

                if case .failure(let message) = viewModel.submitState {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(DSColor.danger)
                }

                DSButton(
                    title: localizedString("feedback.submit"),
                    icon: "paperplane",
                    isLoading: viewModel.submitState.isSubmitting,
                    isDisabled: !viewModel.isFormValid
                ) {
                    Task { await viewModel.submit() }
                }
                .padding(.top, DSSpacing.xs)
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.top, DSSpacing.sm)
            .padding(.bottom, DSSpacing.xxl)
        }
        .dsScreenBackground()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(localizedString("feedback.title"))
        .navigationBarTitleDisplayMode(.inline)
        .alert(localizedString("common.notice"), isPresented: Binding(
            get: {
                if case .success = viewModel.submitState { return true }
                return false
            },
            set: { if !$0 { viewModel.submitState = .idle } }
        )) {
            Button(localizedString("feedback.done")) {
                viewModel.submitState = .idle
                dismiss()
            }
        } message: {
            Text(viewModel.submitState.message ?? "")
        }
    }
}
