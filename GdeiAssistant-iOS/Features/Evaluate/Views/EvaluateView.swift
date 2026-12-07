import SwiftUI

struct EvaluateView: View {
    @StateObject private var viewModel: EvaluateViewModel

    init(viewModel: EvaluateViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: localizedString("evaluate.eyebrow"),
                    title: localizedString("evaluate.title")
                )

                DSFlatCard(horizontalPadding: 18, verticalPadding: 16, spacing: DSSpacing.sm) {
                    Toggle(isOn: $viewModel.submission.directSubmit) {
                        Text(localizedString("evaluate.description"))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(DSColor.title)
                    }
                    .tint(DSColor.primary)

                    DSHairlineDivider()

                    HStack(alignment: .top, spacing: DSSpacing.xs) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(DSColor.warning)
                            .padding(.top, 2)
                            .accessibilityHidden(true)

                        Text(localizedString("evaluate.warning"))
                            .font(.footnote)
                            .foregroundStyle(DSColor.subtitle)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                DSButton(
                    title: viewModel.submitState.isSubmitting
                        ? localizedString("evaluate.submitting")
                        : localizedString("evaluate.oneClick"),
                    isLoading: viewModel.submitState.isSubmitting,
                    isDisabled: viewModel.submitState.isSubmitting,
                    cornerRadius: DSRadius.tile
                ) {
                    viewModel.requestSubmit()
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .navigationTitle(localizedString("evaluate.title"))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            localizedString("evaluate.confirmTitle"),
            isPresented: $viewModel.showConfirm,
            titleVisibility: .visible
        ) {
            Button(localizedString("evaluate.confirmSubmit"), role: .destructive) {
                Task { await viewModel.submit() }
            }
            Button(localizedString("common.cancel"), role: .cancel) {}
        } message: {
            Text(localizedString("evaluate.irreversible"))
        }
        .alert(localizedString("evaluate.notice"), isPresented: Binding(
            get: { viewModel.submitState.message != nil },
            set: { if !$0 { viewModel.submitState = .idle } }
        )) {
            Button(localizedString("evaluate.understood"), role: .cancel) {}
        } message: {
            Text(viewModel.submitState.message ?? "")
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        EvaluateView(viewModel: EvaluateViewModel(repository: MockEvaluateRepository()))
    }
}
#endif
