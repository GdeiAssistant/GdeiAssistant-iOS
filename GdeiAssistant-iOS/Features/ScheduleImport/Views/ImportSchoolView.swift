import SwiftUI

/// School detail: eligible import methods, calmly explained hidden ones, and the trust note.
struct ImportSchoolView: View {
    let school: ImportSchool
    let problem: ImportProblem?
    let onChoose: (ScheduleAdapter) -> Void
    let onShowTrust: () -> Void

    private var hiddenGroups: [HiddenGroup] {
        ImportPresentation.hiddenGroups(school.hidden)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(eyebrow: localizedString("scheduleImport.title"), title: school.name)

                if let problem {
                    ImportBanner(
                        title: localizedString("scheduleImport.failedTitle"),
                        message: localizedString(ImportPresentation.attemptProblemKey(problem)),
                        systemImage: "exclamationmark.circle",
                        tint: DSColor.danger,
                        fill: DSColor.kapokSoft
                    )
                }

                ImportTrustCard(onLearnMore: onShowTrust)

                DSSectionTitle(
                    title: localizedString("scheduleImport.methodsTitle"),
                    detail: school.adapters.isEmpty
                        ? nil
                        : String(format: localizedString("scheduleImport.methodsCount"), school.adapters.count)
                )

                if school.adapters.isEmpty {
                    DSFlatCard {
                        Text(localizedString("scheduleImport.methodsEmpty"))
                            .font(.subheadline)
                            .foregroundStyle(DSColor.subtitle)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    VStack(spacing: 0) {
                        ForEach(school.adapters, id: \.id) { adapter in
                            adapterRow(adapter)
                        }
                    }
                }

                if !hiddenGroups.isEmpty {
                    hiddenNote
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.bottom, DSSpacing.xxl)
        }
        .dsScreenBackground()
    }

    private func adapterRow(_ adapter: ScheduleAdapter) -> some View {
        let subtitle = ImportPresentation.adapterSubtitle(
            adapter,
            maintainerFormat: localizedString("scheduleImport.maintainer")
        )
        return VStack(spacing: 0) {
            Button {
                onChoose(adapter)
            } label: {
                HStack(alignment: .center, spacing: DSSpacing.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ImportPresentation.adapterTitle(adapter))
                            .font(.body.weight(.semibold))
                            .foregroundStyle(DSColor.title)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.footnote)
                                .foregroundStyle(DSColor.subtitle)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if adapter.isUnencrypted {
                        DSTag(
                            text: localizedString("scheduleImport.httpTag"),
                            tint: DSColor.warning,
                            background: DSColor.warningSoft
                        )
                    }

                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DSColor.tertiaryText)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, DSSpacing.sm)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(DSPressableButtonStyle())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)

            DSHairlineDivider()
        }
    }

    private var hiddenNote: some View {
        DSFlatCard(spacing: 6) {
            Text(localizedString("scheduleImport.hiddenTitle"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DSColor.title)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(hiddenGroups, id: \.self) { group in
                Text(localizedString(ImportPresentation.hiddenGroupKey(group)))
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
