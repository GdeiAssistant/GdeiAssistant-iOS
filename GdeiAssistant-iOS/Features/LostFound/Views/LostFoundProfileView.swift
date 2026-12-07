import SwiftUI

struct LostFoundProfileView: View {
    @ObservedObject var viewModel: LostFoundViewModel
    @State private var summary: LostFoundPersonalSummary?
    @State private var selectedTab: LostFoundProfileTab = .lost
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var editingDetail: LostFoundDetail?
    @State private var markTargetID: String?
    @State private var actionMessage: String?

    @ScaledMetric(relativeTo: .title3) private var countSize: CGFloat = 20

    var body: some View {
        Group {
            if isLoading {
                DSLoadingView(text: localizedString("lostFound.profileLoading"))
            } else if let errorMessage {
                DSErrorStateView(message: errorMessage) {
                    Task { await loadData() }
                }
            } else if let summary {
                ScrollView {
                    VStack(alignment: .leading, spacing: DSSpacing.md) {
                        DSPageHeader(
                            eyebrow: localizedString("lostFound.title"),
                            title: localizedString("lostFound.profileCenter")
                        )

                        profileHeader(summary)

                        LostFoundUnderlineTabs(
                            tabs: LostFoundProfileTab.allCases,
                            selected: $selectedTab,
                            title: { $0.title }
                        )

                        content(summary)
                    }
                    .padding(.horizontal, DSSpacing.lg)
                    .padding(.vertical, DSSpacing.sm)
                }
                .background(DSColor.background.ignoresSafeArea())
                .refreshable {
                    await loadData()
                }
            }
        }
        .navigationTitle(localizedString("lostFound.profileCenter"))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(localizedString("lostFound.confirmMarkFound"), isPresented: Binding(
            get: { markTargetID != nil },
            set: { if !$0 { markTargetID = nil } }
        )) {
            Button(localizedString("lostFound.confirmFound")) {
                if let markTargetID {
                    Task { await markDidFound(markTargetID) }
                }
            }
            Button(localizedString("common.cancel"), role: .cancel) {}
        }
        .sheet(item: $editingDetail, onDismiss: {
            viewModel.cancelPendingEditRequest()
        }) { detail in
            NavigationStack {
                EditLostFoundView(
                    listViewModel: viewModel,
                    viewModel: EditLostFoundViewModel(detail: detail)
                ) {
                    await loadData()
                }
            }
        }
        .onDisappear {
            viewModel.cancelPendingEditRequest()
        }
        .task {
            await loadData()
        }
    }

    @ViewBuilder
    private func content(_ summary: LostFoundPersonalSummary) -> some View {
        if let actionMessage {
            DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 10, cornerRadius: DSRadius.field) {
                Text(actionMessage)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(DSColor.primary)
            }
        }

        let items = items(for: summary)
        if items.isEmpty {
            DSEmptyStateView(
                icon: "shippingbox.circle",
                category: .life,
                title: selectedTab.emptyTitle,
                message: selectedTab.emptyMessage
            )
            .frame(maxWidth: .infinity, minHeight: 240)
        } else {
            DSHairlineList(items, showsBottomDivider: true) { item in
                profileItemRow(item)
            }
        }
    }

    private func profileItemRow(_ item: LostFoundItem) -> some View {
        DSHairlineRow(verticalPadding: 12) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                NavigationLink {
                    LostFoundDetailView(viewModel: viewModel, itemID: item.id)
                } label: {
                    HStack(alignment: .center, spacing: DSSpacing.sm) {
                        DSRemoteImageView(
                            urlString: item.previewImageURL,
                            cornerRadius: DSRadius.control,
                            accessibilityLabel: item.title
                        )
                        .frame(width: 64, height: 64)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(DSColor.title)
                                .lineLimit(1)

                            Text("\(item.itemTypeDisplayName()) · \(item.location)")
                                .font(.caption)
                                .foregroundStyle(DSColor.subtitle)
                                .lineLimit(1)

                            Text(item.createdAt)
                                .font(.caption2)
                                .monospacedDigit()
                                .foregroundStyle(DSColor.tertiaryText)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        LostFoundTypePill(type: item.type)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(DSPressableButtonStyle())

                profileItemActions(item)
            }
        }
    }

    @ViewBuilder
    private func profileItemActions(_ item: LostFoundItem) -> some View {
        let rowActions = Self.actions(for: selectedTab)
        if !rowActions.isEmpty {
            HStack(spacing: DSSpacing.xs) {
                ForEach(rowActions) { action in
                    switch action {
                    case .edit:
                        Button(action.title) {
                            Task { await openDetailForEditing(item.id) }
                        }
                        .buttonStyle(.bordered)
                        .tint(DSColor.primary)
                    case .markFound:
                        Button(action.title) {
                            markTargetID = item.id
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(DSColor.primary)
                        .foregroundStyle(DSColor.onPrimary)
                    }
                }
            }
            .controlSize(.small)
            .buttonBorderShape(.roundedRectangle(radius: DSRadius.control))
        }
    }

    private func profileHeader(_ summary: LostFoundPersonalSummary) -> some View {
        DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 16, spacing: DSSpacing.sm) {
            HStack(alignment: .center, spacing: DSSpacing.sm) {
                DSAvatarView(urlString: summary.avatarURL, size: 60)
                VStack(alignment: .leading, spacing: 4) {
                    Text(summary.nickname)
                        .font(DSTypography.title3Serif)
                        .foregroundStyle(DSColor.title)
                    Text(summary.introduction)
                        .font(.caption)
                        .foregroundStyle(DSColor.subtitle)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }

            DSHairlineDivider()

            HStack(spacing: DSSpacing.sm) {
                summaryMetric(title: localizedString("lostFound.tabLost"), count: summary.lost.count, tint: DSColor.kapok)
                summaryMetric(title: localizedString("lostFound.tabFound"), count: summary.found.count, tint: DSColor.primary)
                summaryMetric(title: localizedString("lostFound.tabDidFound"), count: summary.didFound.count, tint: DSColor.subtitle)
            }
        }
    }

    private func summaryMetric(title: String, count: Int, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(count)")
                .font(DSTypography.keyNumberSerif(countSize, weight: .semibold))
                .foregroundStyle(tint)
            Text(title)
                .font(.caption)
                .foregroundStyle(DSColor.subtitle)
        }
        .frame(maxWidth: .infinity)
    }

    private func items(for summary: LostFoundPersonalSummary) -> [LostFoundItem] {
        switch selectedTab {
        case .lost:
            return summary.lost
        case .found:
            return summary.found
        case .didFound:
            return summary.didFound
        }
    }

    static func actions(for tab: LostFoundProfileTab) -> [LostFoundProfileAction] {
        switch tab {
        case .lost, .found:
            return [.edit, .markFound]
        case .didFound:
            return []
        }
    }

    private func openDetailForEditing(_ itemID: String) async {
        do {
            if let detail = try await viewModel.fetchDetailForEditing(itemID: itemID) {
                editingDetail = detail
            }
        } catch {
            actionMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("lostFound.detailLoadFailed")
        }
    }

    private func markDidFound(_ itemID: String) async {
        defer { markTargetID = nil }
        do {
            try await viewModel.markDidFound(itemID: itemID)
            actionMessage = localizedString("lostFound.statusUpdated")
            await loadData()
        } catch {
            actionMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("lostFound.updateFailed")
        }
    }

    private func loadData() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            summary = try await viewModel.fetchMySummary()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("lostFound.profileLoadFailed")
        }
    }
}

enum LostFoundProfileAction: String, CaseIterable, Identifiable {
    case edit
    case markFound

    var id: String { rawValue }

    var title: String {
        switch self {
        case .edit:
            return localizedString("lostFound.edit")
        case .markFound:
            return localizedString("lostFound.confirmFound")
        }
    }
}

enum LostFoundProfileTab: String, CaseIterable, Identifiable {
    case lost
    case found
    case didFound

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lost:
            return localizedString("lostFound.tabLost")
        case .found:
            return localizedString("lostFound.tabFound")
        case .didFound:
            return localizedString("lostFound.tabDidFound")
        }
    }

    var emptyTitle: String {
        switch self {
        case .lost:
            return localizedString("lostFound.emptyLost")
        case .found:
            return localizedString("lostFound.emptyFound")
        case .didFound:
            return localizedString("lostFound.emptyDidFound")
        }
    }

    var emptyMessage: String {
        switch self {
        case .lost:
            return localizedString("lostFound.emptyLostMessage")
        case .found:
            return localizedString("lostFound.emptyFoundMessage")
        case .didFound:
            return localizedString("lostFound.emptyDidFoundMessage")
        }
    }
}
