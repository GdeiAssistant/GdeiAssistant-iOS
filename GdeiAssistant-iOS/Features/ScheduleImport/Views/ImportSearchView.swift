import SwiftUI

/// School search: loading, index error with retry, empty result, and the grouped school list.
struct ImportSearchView: View {
    let step: ImportStep
    let query: String
    let results: [ImportSchool]
    let problem: ImportProblem?
    let openingID: String?
    let onQueryChange: (String) -> Void
    let onOpen: (ImportSchool) -> Void
    let onRetryIndex: () -> Void
    let onRetryOpen: () -> Void

    private var isOpening: Bool { step == .opening }

    private var sections: [SchoolSection] {
        ImportPresentation.groupSchools(results)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                DSPageHeader(
                    eyebrow: localizedString("scheduleImport.searchSubtitle"),
                    title: localizedString("scheduleImport.title")
                )

                searchField
                    .padding(.top, DSSpacing.xs)
                    .padding(.bottom, DSSpacing.xs)

                if isOpening {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .tint(DSColor.primary)
                        .padding(.vertical, DSSpacing.xxs)
                }

                stateContent
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.bottom, DSSpacing.xxl)
        }
        .scrollDismissesKeyboard(.interactively)
        .dsScreenBackground()
    }

    @ViewBuilder
    private var stateContent: some View {
        switch step {
        case .loading:
            loadingRow
        case .indexError:
            DSEmptyStateView(
                category: .error,
                title: localizedString("common.error"),
                message: localizedString(ImportPresentation.indexProblemKey(problem)),
                actionTitle: localizedString("common.retry"),
                actionIcon: "arrow.clockwise",
                action: onRetryIndex
            )
            .padding(.top, DSSpacing.xl)
        default:
            if results.isEmpty {
                DSEmptyStateView(
                    icon: "magnifyingglass",
                    category: .noResults,
                    title: localizedString("scheduleImport.emptyTitle"),
                    message: localizedString("scheduleImport.emptyBody")
                )
                .padding(.top, DSSpacing.xl)
            } else {
                resultList
            }
        }
    }

    @ViewBuilder
    private var resultList: some View {
        if let problem {
            DSInlineRetryBanner(
                message: localizedString(ImportPresentation.openProblemKey(problem)),
                retryAction: onRetryOpen
            )
            .padding(.vertical, DSSpacing.xs)
        }

        Text(String(format: localizedString("scheduleImport.schoolCount"), results.count))
            .font(.footnote)
            .monospacedDigit()
            .foregroundStyle(DSColor.subtitle)
            .padding(.vertical, DSSpacing.xxs)

        ForEach(sections) { section in
            Section {
                ForEach(section.schools, id: \.id) { school in
                    schoolRow(school)
                }
            } header: {
                Text(section.letter)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DSColor.primary)
                    .padding(.top, DSSpacing.md)
                    .padding(.bottom, DSSpacing.xxs)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(DSColor.background)
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }

    private var loadingRow: some View {
        HStack(spacing: DSSpacing.sm) {
            ProgressView()
                .tint(DSColor.primary)
            Text(localizedString("scheduleImport.loading"))
                .font(.subheadline)
                .foregroundStyle(DSColor.subtitle)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DSSpacing.xxl)
        .accessibilityElement(children: .combine)
    }

    private var searchField: some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(DSColor.subtitle)
                .accessibilityHidden(true)

            TextField(
                localizedString("scheduleImport.searchHint"),
                text: Binding(
                    get: { query },
                    set: { newValue in onQueryChange(newValue) }
                )
            )
            .font(.body)
            .foregroundStyle(DSColor.title)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.search)
            .accessibilityIdentifier("scheduleImport.search")

            if !query.isEmpty {
                Button {
                    onQueryChange("")
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(DSColor.tertiaryText)
                        .frame(minWidth: 32, minHeight: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(localizedString("scheduleImport.searchClear"))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .background(
            DSColor.surface,
            in: RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
        )
        .dsHairlineBorder(DSRadius.field, color: DSColor.border)
        .disabled(isOpening)
    }

    private func schoolRow(_ school: ImportSchool) -> some View {
        VStack(spacing: 0) {
            Button {
                onOpen(school)
            } label: {
                HStack(spacing: DSSpacing.sm) {
                    Text(school.name)
                        .font(.body)
                        .foregroundStyle(DSColor.title)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if isOpening && school.id == openingID {
                        ProgressView()
                            .controlSize(.small)
                            .tint(DSColor.primary)
                    } else {
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(DSColor.tertiaryText)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.vertical, DSSpacing.sm)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(DSPressableButtonStyle())
            .disabled(isOpening)
            .accessibilityIdentifier("scheduleImport.school")

            DSHairlineDivider()
        }
    }
}
