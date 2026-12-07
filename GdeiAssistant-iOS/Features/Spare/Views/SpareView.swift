import SwiftUI

struct SpareView: View {
    @StateObject private var viewModel: SpareViewModel

    init(viewModel: SpareViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: localizedString("spare.eyebrow"),
                    title: localizedString("spare.title")
                )

                filterChipsRow

                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    DSSectionTitle(title: localizedString("spare.queryConditions"))
                    filterCard
                }

                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(DSColor.danger)
                }

                DSButton(
                    title: localizedString("spare.search"),
                    isLoading: viewModel.isLoading,
                    isDisabled: viewModel.isLoading,
                    cornerRadius: DSRadius.tile
                ) {
                    Task { await viewModel.submitQuery() }
                }

                resultsSection
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .navigationTitle(localizedString("spare.title"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: viewModel.query.startTime) { _, newStart in
            if viewModel.query.endTime < newStart {
                viewModel.query.endTime = newStart
            }
        }
    }

    private var filterChipsRow: some View {
        let zoneTitle = safeTitle(SpareRemoteMapper.zoneTitles, index: viewModel.query.zone)
        let typeTitle = safeTitle(SpareRemoteMapper.typeTitles, index: viewModel.query.type)
        let weekTypeTitle = safeTitle(SpareRemoteMapper.weekTypeTitles, index: viewModel.query.weekType)
        let sectionSummary = String(
            format: localizedString("schedule.sectionRange"),
            viewModel.query.startTime,
            viewModel.query.endTime
        )
        let chips = [zoneTitle, typeTitle, sectionSummary, weekTypeTitle]

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.xs) {
                ForEach(Array(chips.enumerated()), id: \.offset) { _, label in
                    Text(label)
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(DSColor.title)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(DSColor.surface, in: Capsule())
                }
            }
        }
    }

    private var filterCard: some View {
        DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 4, spacing: 0) {
            pickerRow(
                titleKey: LocalizedStringKey("spare.campus"),
                selection: $viewModel.query.zone,
                titles: SpareRemoteMapper.zoneTitles
            )
            DSHairlineDivider()

            pickerRow(
                titleKey: LocalizedStringKey("spare.roomType"),
                selection: $viewModel.query.type,
                titles: SpareRemoteMapper.typeTitles
            )
            DSHairlineDivider()

            filterRow {
                Stepper(
                    String(format: localizedString("spare.startSection"), viewModel.query.startTime),
                    value: $viewModel.query.startTime,
                    in: 1...20
                )
                .monospacedDigit()
            }
            DSHairlineDivider()

            filterRow {
                Stepper(
                    String(format: localizedString("spare.endSection"), viewModel.query.endTime),
                    value: $viewModel.query.endTime,
                    in: viewModel.query.startTime...20
                )
                .monospacedDigit()
            }
            DSHairlineDivider()

            filterRow {
                Stepper(
                    String(format: localizedString("spare.weekday"), viewModel.query.minWeek + 1),
                    value: $viewModel.query.minWeek,
                    in: 0...6
                )
                .monospacedDigit()
            }
            DSHairlineDivider()

            pickerRow(
                titleKey: LocalizedStringKey("spare.weekType"),
                selection: $viewModel.query.weekType,
                titles: SpareRemoteMapper.weekTypeTitles
            )
            DSHairlineDivider()

            filterRow {
                Stepper(
                    String(format: localizedString("spare.classGroup"), viewModel.query.classNumber),
                    value: $viewModel.query.classNumber,
                    in: 1...10
                )
                .monospacedDigit()
            }
        }
    }

    private func pickerRow(
        titleKey: LocalizedStringKey,
        selection: Binding<Int>,
        titles: [String]
    ) -> some View {
        filterRow {
            HStack(spacing: DSSpacing.sm) {
                Text(titleKey)
                    .foregroundStyle(DSColor.title)
                Spacer(minLength: DSSpacing.xs)
                Picker(titleKey, selection: selection) {
                    ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                        Text(title).tag(index)
                    }
                }
                .labelsHidden()
                .tint(DSColor.primary)
            }
        }
    }

    private func filterRow<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .font(.subheadline)
            .foregroundStyle(DSColor.title)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var resultsSection: some View {
        if viewModel.isLoading {
            DSLoadingView(text: localizedString("spare.searching"))
                .frame(maxWidth: .infinity, minHeight: 140)
        } else if viewModel.items.isEmpty {
            DSEmptyStateView(
                icon: "building.2",
                category: .study,
                title: localizedString("spare.emptyTitle"),
                message: localizedString("spare.emptyMessage")
            )
            .frame(maxWidth: .infinity, minHeight: 220)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                DSSectionTitle(
                    title: localizedString("spare.results"),
                    detail: String(format: localizedString("spare.resultCount"), viewModel.items.count)
                )
                .padding(.top, 4)

                DSHairlineList(viewModel.items, showsBottomDivider: true) { item in
                    DSHairlineRow(verticalPadding: 11) {
                        HStack(alignment: .center, spacing: DSSpacing.sm) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.roomName)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(DSColor.title)

                                Text(
                                    "\(item.zoneName) · \(item.roomType) · "
                                        + String(
                                            format: localizedString("spare.sectionSeating"),
                                            item.sectionText,
                                            item.classSeating
                                        )
                                )
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(DSColor.subtitle)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Text(localizedString("spare.statusFree"))
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(DSColor.primary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func safeTitle(_ list: [String], index: Int) -> String {
        guard list.indices.contains(index) else { return list.first ?? "" }
        return list[index]
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        SpareView(viewModel: SpareViewModel(repository: MockSpareRepository()))
    }
}
#endif
