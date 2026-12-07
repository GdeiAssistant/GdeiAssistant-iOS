import SwiftUI

struct CETView: View {
    @StateObject private var viewModel: CETViewModel

    @ScaledMetric(relativeTo: .largeTitle) private var scoreSize: CGFloat = 44

    init(viewModel: CETViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if let errorMessage = viewModel.errorMessage, viewModel.dashboard == nil {
                DSErrorStateView(message: errorMessage) {
                    Task {
                        await viewModel.refreshCaptcha()
                    }
                }
            } else {
                content(viewModel.dashboard ?? CETRemoteMapper.emptyDashboard())
            }
        }
        .navigationTitle(localizedString("cet.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.loadIfNeeded()
        }
        .alert(localizedString("cet.alertTitle"), isPresented: Binding(
            get: { viewModel.queryState.message != nil },
            set: { isPresented in
                if !isPresented {
                    viewModel.clearQueryState()
                }
            }
        )) {
            Button(localizedString("cet.alertDismiss")) {
                viewModel.clearQueryState()
            }
        } message: {
            Text(viewModel.queryState.message ?? "")
        }
    }

    private func content(_ dashboard: CETDashboard) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: localizedString("cet.eyebrow"),
                    title: localizedString("cet.title")
                )

                queryForm
                resultsSection(dashboard)
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .refreshable {
            await viewModel.refreshCaptcha()
        }
    }

    private var queryForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            DSFieldBlock(label: localizedString("cet.ticketNumber")) {
                DSInputField(
                    title: localizedString("cet.ticketNumber"),
                    placeholder: localizedString("cet.ticketPlaceholder"),
                    text: $viewModel.ticketNumber,
                    keyboardType: .numberPad
                )
            }

            DSFieldBlock(label: localizedString("cet.candidateName")) {
                DSInputField(
                    title: localizedString("cet.candidateName"),
                    placeholder: localizedString("cet.namePlaceholder"),
                    text: $viewModel.candidateName
                )
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(LocalizedStringKey("cet.captcha"))
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)

                HStack(spacing: DSSpacing.sm) {
                    TextField(localizedString("cet.captchaPlaceholder"), text: $viewModel.captchaCode)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            DSColor.surface,
                            in: RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                                .strokeBorder(DSColor.border, lineWidth: 1)
                        )

                    CaptchaImageView(
                        base64String: viewModel.captchaImageBase64,
                        isLoading: viewModel.isCaptchaLoading,
                        refreshAction: {
                            Task { await viewModel.refreshCaptcha() }
                        }
                    )
                }

                Text(LocalizedStringKey("cet.captchaHint"))
                    .font(.caption)
                    .foregroundStyle(DSColor.subtitle)
            }

            DSButton(
                title: localizedString("cet.queryScore"),
                isLoading: viewModel.queryState.isSubmitting,
                cornerRadius: DSRadius.tile
            ) {
                Task { await viewModel.queryScore() }
            }
            .padding(.top, 2)
        }
    }

    private func resultsSection(_ dashboard: CETDashboard) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            DSSectionTitle(title: localizedString("cet.scoreRecords"))
                .padding(.top, 4)

            if dashboard.scoreRecords.isEmpty {
                DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: DSSpacing.md) {
                    Text(LocalizedStringKey("cet.scoreEmptyHint"))
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                }
            } else {
                ForEach(dashboard.scoreRecords) { record in
                    scoreCard(record)
                }

                VStack(spacing: 0) {
                    infoRow(title: localizedString("cet.name"), value: dashboard.profile.candidateName)
                    infoRow(title: localizedString("cet.school"), value: dashboard.profile.schoolName)
                    infoRow(title: localizedString("cet.level"), value: dashboard.profile.examLevel)
                    infoRow(title: localizedString("cet.ticketNumber"), value: dashboard.profile.admissionTicket)
                }
            }
        }
    }

    private func scoreCard(_ record: CETScoreRecord) -> some View {
        DSFlatCard(horizontalPadding: 18, verticalPadding: 16, spacing: 4) {
            Text("\(record.examSession) · \(record.level)")
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)

            Text("\(record.totalScore)")
                .font(DSTypography.keyNumberSerif(scoreSize, weight: .semibold))
                .foregroundStyle(record.passed ? DSColor.title : DSColor.danger)

            Text(
                "\(localizedString("cet.listening")) \(record.listeningScore) · "
                    + "\(localizedString("cet.reading")) \(record.readingScore) · "
                    + "\(localizedString("cet.writing")) \(record.writingScore)"
            )
            .font(.footnote)
            .monospacedDigit()
            .foregroundStyle(DSColor.subtitle)

            if let speaking = record.speakingScore {
                Text("\(localizedString("cet.speaking")) \(speaking)")
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(DSColor.subtitle)
            }
        }
    }

    private func infoRow(title: String, value: String) -> some View {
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
        CETView(viewModel: CETViewModel(repository: MockCETRepository()))
    }
}
#endif
