import SwiftUI

/// Summary of an import held in memory, with Save and Discard.
struct ImportReviewView: View {
    let source: String
    let review: ImportReview
    let isSaving: Bool
    let problem: ImportProblem?
    let onSave: () -> Void
    let onDiscard: () -> Void

    private var notes: [ImportWarning] {
        ImportPresentation.reviewNotes(review.warnings)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(subtitle: source)

                if let problem {
                    ImportBanner(
                        title: localizedString("scheduleImport.saveFailedTitle"),
                        message: localizedString(ImportPresentation.saveProblemKey(problem)),
                        systemImage: "exclamationmark.circle",
                        tint: DSColor.danger,
                        fill: DSColor.kapokSoft
                    )
                }

                figures

                if review.warnings.contains(.unencrypted) {
                    ImportHTTPBanner()
                }

                if !notes.isEmpty {
                    notesCard
                }

                Text(localizedString("scheduleImport.reviewReplaceNote"))
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: DSSpacing.sm) {
                    DSButton(
                        title: localizedString(isSaving ? "scheduleImport.saving" : "scheduleImport.save"),
                        variant: .primary,
                        isLoading: isSaving,
                        isDisabled: isSaving,
                        accessibilityIdentifier: "scheduleImport.save",
                        action: onSave
                    )

                    DSButton(
                        title: localizedString("scheduleImport.discard"),
                        variant: .secondary,
                        isDisabled: isSaving,
                        action: onDiscard
                    )
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.bottom, DSSpacing.xxl)
        }
        .dsPage(title: localizedString("scheduleImport.reviewTitle"), scene: .timetable)
    }

    private var figures: some View {
        DSFlatCard(spacing: DSSpacing.xs) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: DSSpacing.sm) {
                    figureItems
                }
                VStack(alignment: .leading, spacing: DSSpacing.sm) {
                    figureItems
                }
            }

            if review.templates > 0 {
                Text(String(format: localizedString("scheduleImport.reviewTemplates"), review.templates))
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var figureItems: some View {
        figure(localizedString("scheduleImport.reviewCourses"), "\(review.courses)")
        figure(localizedString("scheduleImport.reviewWeeks"), ImportPresentation.weekSpan(review.weeks))
        figure(localizedString("scheduleImport.reviewSlots"), "\(review.slots)")
    }

    private func figure(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(DSTypography.title2Serif)
                .monospacedDigit()
                .foregroundStyle(DSColor.title)
                .lineLimit(1)
            Text(label)
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var notesCard: some View {
        DSFlatCard(spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("scheduleImport.reviewNotes"))

            ForEach(notes, id: \.self) { warning in
                HStack(alignment: .top, spacing: DSSpacing.xs) {
                    Image(systemName: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(DSColor.primary)
                        .padding(.top, 2)
                        .accessibilityHidden(true)

                    Text(localizedString(ImportPresentation.warningKey(warning)))
                        .font(.subheadline)
                        .foregroundStyle(DSColor.title)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}
