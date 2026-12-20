import SwiftUI

struct GradeView: View {
    @StateObject private var viewModel: GradeViewModel

    @ScaledMetric(relativeTo: .largeTitle) private var gpaSize: CGFloat = 44
    @ScaledMetric(relativeTo: .headline) private var scoreSize: CGFloat = 17

    init(viewModel: GradeViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if viewModel.isLoading && viewModel.report == nil {
                DSLoadingView(text: localizedString("grade.loading"))
            } else if let message = viewModel.unavailableMessage {
                DSEmptyStateView(category: .study, title: localizedString("school.unavailableTitle"), message: message)
            } else if let errorMessage = viewModel.errorMessage, viewModel.report == nil {
                DSErrorStateView(message: errorMessage) {
                    Task { await viewModel.loadIfNeeded() }
                }
            } else if let report = viewModel.report {
                content(report)
            } else {
                DSEmptyStateView(
                    icon: "chart.bar",
                    category: .study,
                    title: localizedString("grade.emptyTitle"),
                    message: localizedString("grade.emptyMsg")
                )
            }
        }
        .navigationTitle(localizedString("grade.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.loadIfNeeded()
        }
    }

    private func content(_ report: GradeReport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: selectedAcademicYearLabel(in: report),
                    title: localizedString("grade.title")
                )

                VStack(spacing: DSSpacing.xs) {
                    Picker(localizedString("grade.academicYear"), selection: yearBinding) {
                        ForEach(viewModel.displayYearOptions) { option in
                            Text(option.title).tag(option.id)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("grade.yearPicker")

                    Picker(localizedString("grade.semester"), selection: $viewModel.selectedTermID) {
                        ForEach(report.terms) { term in
                            Text(term.title).tag(term.id)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("grade.termPicker")
                }

                if let term = viewModel.selectedTermReport {
                    summaryCard(for: term)
                    coursesSection(for: term)
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .refreshable {
            await viewModel.loadGrades(yearIndex: Int(report.selectedYear))
        }
    }

    private func selectedAcademicYearLabel(in report: GradeReport) -> String {
        report.yearOptions.first(where: { $0.id == report.selectedYear })?.title
            ?? localizedString("grade.academicYear")
    }

    private func summaryCard(for term: GradeTermReport) -> some View {
        let totalCredits = term.items.reduce(0.0) { $0 + $1.credit }
        return DSFlatCard(horizontalPadding: 18, verticalPadding: 16, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                Text(localizedString("grade.gpa"))
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)
                Text("·")
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)
                Text(term.title)
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)
                    .accessibilityIdentifier("grade.term.title")
            }

            Text(String(format: "%.2f", term.gpa))
                .font(DSTypography.keyNumberSerif(gpaSize, weight: .semibold))
                .foregroundStyle(DSColor.title)

            Text(
                String(
                    format: localizedString("grade.summaryMeta"),
                    formattedCredit(totalCredits),
                    term.items.count
                )
            )
            .font(.footnote)
            .monospacedDigit()
            .foregroundStyle(DSColor.subtitle)
        }
    }

    private func coursesSection(for term: GradeTermReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            DSSectionTitle(
                title: localizedString("grade.coursesSection"),
                detail: "\(term.items.count)"
            )

            if term.items.isEmpty {
                DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: DSSpacing.lg) {
                    Text(localizedString("grade.noGrade"))
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            } else {
                DSHairlineList(term.items, showsBottomDivider: true) { item in
                    DSHairlineRow(verticalPadding: 12) {
                        HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.courseName)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(DSColor.title)
                                    .accessibilityIdentifier("grade.course.\(item.id)")

                                Text("\(item.courseType) · \(formattedCredit(item.credit))\(localizedString("grade.credit"))")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(DSColor.subtitle)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Text(String(format: "%.1f", item.score))
                                .font(DSTypography.keyNumberSerif(scoreSize, weight: .semibold))
                                .foregroundStyle(item.score < 60 ? DSColor.danger : DSColor.title)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func formattedCredit(_ value: Double) -> String {
        String(format: "%.1f", value)
    }

    private var yearBinding: Binding<String> {
        Binding(
            get: { viewModel.selectedYear },
            set: { newValue in
                Task { await viewModel.changeYear(newValue) }
            }
        )
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        GradeView(viewModel: GradeViewModel(repository: MockGradeRepository()))
    }
}
#endif
