import SwiftUI

struct MarketplaceProfileView: View {
    @ObservedObject var viewModel: MarketplaceViewModel
    @State private var summary: MarketplacePersonalSummary?
    @State private var selectedTab: MarketplaceProfileTab = .doing
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var editingDetail: MarketplaceDetail?
    @State private var pendingStateChange: MarketplaceStateChangeContext?
    @State private var actionMessage: String?

    var body: some View {
        Group {
            if isLoading {
                DSLoadingView(text: localizedString("marketplace.profileLoading"))
            } else if let errorMessage {
                DSErrorStateView(message: errorMessage) {
                    Task { await loadData() }
                }
            } else if let summary {
                MarketplaceProfileSummaryView(
                    viewModel: viewModel,
                    summary: summary,
                    selectedTab: $selectedTab,
                    actionMessage: actionMessage,
                    actionsProvider: actions(for:),
                    onAction: { action, item in
                        handleAction(action, item: item)
                    }
                )
                .refreshable {
                    await loadData()
                }
            }
        }
        .navigationTitle(localizedString("marketplace.profileCenter"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingDetail, onDismiss: {
            viewModel.cancelPendingEditRequest()
        }) { detail in
            NavigationStack {
                EditMarketplaceView(
                    listViewModel: viewModel,
                    viewModel: EditMarketplaceViewModel(detail: detail)
                ) {
                    await loadData()
                }
            }
        }
        .onDisappear {
            viewModel.cancelPendingEditRequest()
        }
        .confirmationDialog(localizedString("marketplace.confirmUpdateState"), isPresented: Binding(
            get: { pendingStateChange != nil },
            set: { if !$0 { pendingStateChange = nil } }
        )) {
            if let pendingStateChange {
                Button(pendingStateChange.buttonTitle, role: pendingStateChange.role) {
                    Task { await updateState(pendingStateChange) }
                }
            }
            Button(localizedString("common.cancel"), role: .cancel) {}
        }
        .task {
            await loadData()
        }
    }

    static func actions(for tab: MarketplaceProfileTab) -> [MarketplaceProfileAction] {
        switch tab {
        case .doing:
            return [.edit, .offShelf, .sold]
        case .sold:
            return []
        case .off:
            return [.edit, .putBack]
        }
    }

    static func targetState(for action: MarketplaceProfileAction) -> MarketplaceItemState? {
        switch action {
        case .edit:
            return nil
        case .offShelf:
            return .offShelf
        case .sold:
            return .sold
        case .putBack:
            return .selling
        }
    }

    private func actions(for item: MarketplaceItem) -> [MarketplaceProfileAction] {
        Self.actions(for: selectedTab)
    }

    private func handleAction(_ action: MarketplaceProfileAction, item: MarketplaceItem) {
        if let state = Self.targetState(for: action) {
            pendingStateChange = MarketplaceStateChangeContext(itemID: item.id, state: state)
        } else {
            Task { await openDetailForEditing(item.id) }
        }
    }

    private func openDetailForEditing(_ itemID: String) async {
        do {
            if let detail = try await viewModel.fetchDetailForEditing(itemID: itemID) {
                editingDetail = detail
            }
        } catch {
            actionMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("marketplace.detailLoadFailed")
        }
    }

    private func updateState(_ context: MarketplaceStateChangeContext) async {
        defer { pendingStateChange = nil }
        do {
            try await viewModel.updateState(itemID: context.itemID, state: context.state)
            actionMessage = context.successMessage
            await loadData()
        } catch {
            actionMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("marketplace.actionFailed")
        }
    }

    private func loadData() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            summary = try await viewModel.fetchMySummary()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("marketplace.profileLoadFailed")
        }
    }
}

struct MarketplaceProfileSummaryView: View {
    @ObservedObject var viewModel: MarketplaceViewModel
    let summary: MarketplacePersonalSummary
    @Binding var selectedTab: MarketplaceProfileTab
    let actionMessage: String?
    let actionsProvider: (MarketplaceItem) -> [MarketplaceProfileAction]
    let onAction: (MarketplaceProfileAction, MarketplaceItem) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: AppDestination.marketplace.title,
                    title: localizedString("marketplace.profileCenter")
                )

                MarketplaceProfileHeaderView(summary: summary)
                MarketplaceProfileTabSelector(selectedTab: $selectedTab)

                if let actionMessage {
                    DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 10, cornerRadius: DSRadius.field) {
                        Text(actionMessage)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(DSColor.primary)
                    }
                }

                if currentItems.isEmpty {
                    DSEmptyStateView(
                        icon: "bag",
                        category: .life,
                        title: selectedTab.emptyTitle,
                        message: selectedTab.emptyMessage
                    )
                    .frame(maxWidth: .infinity, minHeight: 240)
                } else {
                    DSHairlineList(currentItems, showsBottomDivider: true) { item in
                        MarketplaceProfileItemCard(
                            viewModel: viewModel,
                            item: item,
                            actions: actionsProvider(item),
                            onAction: { action in
                                onAction(action, item)
                            }
                        )
                    }
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
    }

    private var currentItems: [MarketplaceItem] {
        switch selectedTab {
        case .doing:
            return summary.doing
        case .sold:
            return summary.sold
        case .off:
            return summary.off
        }
    }
}

struct MarketplaceProfileHeaderView: View {
    let summary: MarketplacePersonalSummary

    @ScaledMetric(relativeTo: .title3) private var countSize: CGFloat = 20

    var body: some View {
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
                summaryMetric(title: localizedString("marketplace.tabSelling"), count: summary.doing.count, tint: DSColor.primary)
                summaryMetric(title: localizedString("marketplace.tabSold"), count: summary.sold.count, tint: DSColor.title)
                summaryMetric(title: localizedString("marketplace.tabOff"), count: summary.off.count, tint: DSColor.subtitle)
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
}

struct MarketplaceProfileTabSelector: View {
    @Binding var selectedTab: MarketplaceProfileTab

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: DSSpacing.md) {
                ForEach(MarketplaceProfileTab.allCases) { tab in
                    let isSelected = selectedTab == tab
                    Button {
                        selectedTab = tab
                    } label: {
                        VStack(spacing: 8) {
                            Text(tab.title)
                                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? DSColor.title : DSColor.subtitle)
                            Rectangle()
                                .fill(isSelected ? DSColor.primary : Color.clear)
                                .frame(height: 2)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }
            DSHairlineDivider()
        }
    }
}

enum MarketplaceProfileTab: String, CaseIterable, Identifiable {
    case doing
    case sold
    case off

    var id: String { rawValue }

    var title: String {
        switch self {
        case .doing:
            return localizedString("marketplace.tabSelling")
        case .sold:
            return localizedString("marketplace.tabSold")
        case .off:
            return localizedString("marketplace.tabOff")
        }
    }

    var emptyTitle: String {
        switch self {
        case .doing:
            return localizedString("marketplace.emptySelling")
        case .sold:
            return localizedString("marketplace.emptySold")
        case .off:
            return localizedString("marketplace.emptyOff")
        }
    }

    var emptyMessage: String {
        switch self {
        case .doing:
            return localizedString("marketplace.emptySellMsg")
        case .sold:
            return localizedString("marketplace.emptySoldMsg")
        case .off:
            return localizedString("marketplace.emptyOffMsg")
        }
    }
}

struct MarketplaceProfileItemCard: View {
    @ObservedObject var viewModel: MarketplaceViewModel
    let item: MarketplaceItem
    let actions: [MarketplaceProfileAction]
    let onAction: (MarketplaceProfileAction) -> Void

    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .headline) private var priceSize: CGFloat = 17

    var body: some View {
        DSHairlineRow(verticalPadding: 12) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                NavigationLink {
                    MarketplaceDetailView(viewModel: viewModel, itemID: item.id)
                } label: {
                    HStack(alignment: .top, spacing: DSSpacing.sm) {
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

                            Text(String(format: "\u{00A5}%.2f", item.price))
                                .font(DSTypography.keyNumberSerif(priceSize, weight: .semibold))
                                .foregroundStyle(DSColor.kapok)

                            HStack(spacing: 6) {
                                if let category = item.typeDisplayName(localeIdentifier: locale.identifier) {
                                    Text(category)
                                }
                                Text(item.postedAt)
                                    .monospacedDigit()
                            }
                            .font(.caption)
                            .foregroundStyle(DSColor.subtitle)
                        }

                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(DSPressableButtonStyle())

                if !actions.isEmpty {
                    HStack(spacing: DSSpacing.xs) {
                        ForEach(actions) { action in
                            if action.isPrimary {
                                Button(action.title, role: action.role) {
                                    onAction(action)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(DSColor.primary)
                                .foregroundStyle(DSColor.onPrimary)
                            } else {
                                Button(action.title, role: action.role) {
                                    onAction(action)
                                }
                                .buttonStyle(.bordered)
                                .tint(action.role == .destructive ? DSColor.danger : DSColor.primary)
                            }
                        }
                    }
                    .controlSize(.small)
                    .buttonBorderShape(.roundedRectangle(radius: DSRadius.control))
                }
            }
        }
    }
}

enum MarketplaceProfileAction: String, CaseIterable, Identifiable {
    case edit
    case offShelf
    case sold
    case putBack

    var id: String { rawValue }

    var title: String {
        switch self {
        case .edit:
            return localizedString("marketplace.edit")
        case .offShelf:
            return localizedString("marketplace.offShelf")
        case .sold:
            return localizedString("marketplace.confirmSold")
        case .putBack:
            return localizedString("marketplace.putBack")
        }
    }

    var isPrimary: Bool {
        self == .sold || self == .putBack
    }

    var role: ButtonRole? {
        self == .offShelf ? .destructive : nil
    }
}

struct MarketplaceStateChangeContext: Identifiable {
    let itemID: String
    let state: MarketplaceItemState

    var id: String { "\(itemID)-\(state.rawValue)" }

    var buttonTitle: String {
        switch state {
        case .offShelf:
            return localizedString("marketplace.confirmOff")
        case .sold:
            return localizedString("marketplace.confirmSold")
        case .selling:
            return localizedString("marketplace.confirmSelling")
        case .unknown, .systemDeleted:
            return localizedString("marketplace.confirm")
        }
    }

    var role: ButtonRole? {
        state == .offShelf ? .destructive : nil
    }

    var successMessage: String {
        switch state {
        case .offShelf:
            return localizedString("marketplace.stateOffShelf")
        case .sold:
            return localizedString("marketplace.stateMarkedSold")
        case .selling:
            return localizedString("marketplace.stateRelist")
        case .unknown, .systemDeleted:
            return localizedString("marketplace.stateUpdated")
        }
    }
}
