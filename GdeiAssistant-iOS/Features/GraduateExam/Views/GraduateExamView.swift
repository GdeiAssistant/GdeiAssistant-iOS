import SwiftUI

struct GraduateExamView: View {
    @StateObject private var viewModel: GraduateExamViewModel
    @Environment(\.openURL) private var openURL

    @ScaledMetric(relativeTo: .largeTitle) private var scoreSize: CGFloat = 44

    init(viewModel: GraduateExamViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: localizedString("graduateExam.eyebrow"),
                    title: localizedString("graduateExam.title")
                )

                queryForm

                if viewModel.isLoading {
                    DSLoadingView(text: localizedString("graduateExam.querying"))
                        .frame(maxWidth: .infinity, minHeight: 120)
                } else if let score = viewModel.score {
                    resultSection(score)
                }

                alternateEntrySection
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(localizedString("graduateExam.title"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var queryForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            DSFieldBlock(label: localizedString("graduateExam.name")) {
                TextField(localizedString("graduateExam.name"), text: $viewModel.query.name)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            DSFieldBlock(label: localizedString("graduateExam.examNumber")) {
                TextField(localizedString("graduateExam.examNumber"), text: $viewModel.query.examNumber)
                    .keyboardType(.asciiCapable)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            DSFieldBlock(label: localizedString("graduateExam.idNumber")) {
                TextField(localizedString("graduateExam.idNumber"), text: $viewModel.query.idNumber)
                    .keyboardType(.asciiCapable)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(DSColor.danger)
            }

            DSButton(
                title: localizedString("graduateExam.query"),
                isLoading: viewModel.isLoading,
                isDisabled: viewModel.isLoading,
                cornerRadius: DSRadius.tile
            ) {
                Task { await viewModel.submit() }
            }
            .padding(.top, 2)
        }
    }

    private func resultSection(_ score: GraduateExamScore) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            DSSectionTitle(title: localizedString("graduateExam.result"))
                .padding(.top, 4)

            DSFlatCard(horizontalPadding: 18, verticalPadding: 16, spacing: 4) {
                Text(localizedString("graduateExam.totalScore"))
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)

                Text(score.totalScore)
                    .font(DSTypography.keyNumberSerif(scoreSize, weight: .semibold))
                    .foregroundStyle(DSColor.title)

                Text(
                    "\(localizedString("graduateExam.politics")) \(score.politicsScore) · "
                        + "\(localizedString("graduateExam.foreignLang")) \(score.foreignLanguageScore)"
                )
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(DSColor.subtitle)
            }
            .accessibilityElement(children: .combine)

            VStack(spacing: 0) {
                infoRow(localizedString("graduateExam.name"), score.name)
                infoRow(localizedString("graduateExam.regNumber"), score.signupNumber)
                infoRow(localizedString("graduateExam.examNumber"), score.examNumber)
                infoRow(localizedString("graduateExam.politics"), score.politicsScore)
                infoRow(localizedString("graduateExam.foreignLang"), score.foreignLanguageScore)
                infoRow(localizedString("graduateExam.course1"), score.businessOneScore)
                infoRow(localizedString("graduateExam.course2"), score.businessTwoScore)
            }
        }
    }

    private var alternateEntrySection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("graduateExam.altEntry"))
                .padding(.top, 4)

            Button {
                if let url = URL(string: "https://yz.chsi.com.cn/apply/cjcxa/") {
                    openURL(url)
                }
            } label: {
                DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 14) {
                    HStack(spacing: DSSpacing.sm) {
                        Image(systemName: "arrow.up.right.square")
                            .foregroundStyle(DSColor.primary)
                            .accessibilityHidden(true)
                        Text(localizedString("graduateExam.openAltEntry"))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(DSColor.primary)
                        Spacer(minLength: DSSpacing.xs)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(DSColor.subtitle)
                            .accessibilityHidden(true)
                    }
                }
            }
            .buttonStyle(DSPressableButtonStyle())
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            DSHairlineRow(verticalPadding: 11) {
                HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                    Text(title)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .frame(width: 92, alignment: .leading)
                    Text(value)
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(DSColor.title)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            DSHairlineDivider()
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        GraduateExamView(viewModel: GraduateExamViewModel(repository: MockGraduateExamRepository()))
    }
}
#endif
