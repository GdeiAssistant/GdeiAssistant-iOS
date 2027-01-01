import SwiftUI

struct LostFoundView: View {
    @StateObject private var viewModel: LostFoundViewModel
    @EnvironmentObject private var container: AppContainer
    @State private var isPublishPresented = false

    init(viewModel: LostFoundViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    DSPageHeader()

                    DSUnderlineTabs(
                        tabs: LostFoundListFilter.allCases,
                        selected: $viewModel.selectedLostTypeFilter,
                        title: { $0.title }
                    )

                    searchBar
                    itemTypeChips

                    if let errorMessage = viewModel.errorMessage, viewModel.displayState == .content {
                        DSInlineRetryBanner(message: errorMessage) {
                            Task { await viewModel.refresh() }
                        }
                    }

                    resultsContent
                }
                .padding(.horizontal, DSSpacing.lg)
                .padding(.top, DSSpacing.sm)
                .padding(.bottom, 88)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                await viewModel.refresh()
            }

            publishFloatingButton
        }
        .dsPage(title: localizedString("lostFound.title"), scene: .lostFound) {
            await viewModel.refresh()
        }
        .navigationDestination(isPresented: $isPublishPresented) {
            PublishLostFoundView(
                listViewModel: viewModel,
                publishViewModel: container.makePublishLostFoundViewModel()
            )
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(localizedString("lostFound.mine")) {
                    LostFoundProfileView(viewModel: viewModel)
                }
                .foregroundStyle(DSColor.primary)
            }
        }
        .task {
            await viewModel.loadIfNeeded()
        }
    }

    private var searchBar: some View {
        DSSearchField(
            placeholder: localizedString("lostFound.searchPlaceholder"),
            text: $viewModel.searchQuery,
            onClear: { viewModel.clearSearch() }
        )
    }

    private var itemTypeChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.xs) {
                itemTypeChip(
                    title: localizedString("lostFound.filter.allItems"),
                    isSelected: viewModel.selectedItemTypeID == nil
                ) {
                    viewModel.selectedItemTypeID = nil
                }

                ForEach(viewModel.itemTypeOptions, id: \.id) { option in
                    itemTypeChip(
                        title: option.title,
                        isSelected: viewModel.selectedItemTypeID == option.id
                    ) {
                        viewModel.selectedItemTypeID = option.id
                    }
                }
            }
        }
    }

    private func itemTypeChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            DSChoiceChip(title: title, isSelected: isSelected)
        }
        .buttonStyle(DSPressableButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var resultsContent: some View {
        switch viewModel.displayState {
        case .loading:
            DSLoadingView(text: localizedString("lostFound.loading"))
                .frame(maxWidth: .infinity, minHeight: 200)
        case .error(let message):
            DSErrorStateView(message: message) {
                Task { await viewModel.refresh() }
            }
            .frame(maxWidth: .infinity, minHeight: 200)
        case .empty(let isFiltered):
            if isFiltered {
                DSEmptyStateView(
                    title: localizedString("lostFound.emptyFilteredTitle"),
                    message: localizedString("lostFound.emptyFilteredMessage"),
                    actionTitle: localizedString("home.allFunctions.clearSearch"),
                    action: { viewModel.clearFilters() }
                )
                .frame(maxWidth: .infinity, minHeight: 200)
            } else {
                DSEmptyStateView(
                    title: localizedString("lostFound.emptyTitle"),
                    message: localizedString("lostFound.emptyMessage")
                )
                .frame(maxWidth: .infinity, minHeight: 200)
            }
        case .content:
            DSHairlineList(viewModel.filteredItems, showsBottomDivider: true) { item in
                NavigationLink {
                    LostFoundDetailView(viewModel: viewModel, itemID: item.id)
                } label: {
                    LostFoundItemRow(item: item)
                }
                .buttonStyle(DSPressableButtonStyle())
            }
        }
    }

    private var publishFloatingButton: some View {
        DSPublishFloatingButton(
            accessibilityLabel: localizedString("lostFound.publish")
        ) {
            isPublishPresented = true
        }
    }
}

struct LostFoundItemRow: View {
    let item: LostFoundItem

    var body: some View {
        DSHairlineRow(verticalPadding: 11) {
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

                    if !item.summary.isEmpty {
                        Text(item.summary)
                            .font(.caption)
                            .foregroundStyle(DSColor.subtitle)
                            .lineLimit(1)
                    }

                    Text(item.createdAt)
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(DSColor.tertiaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .trailing, spacing: 4) {
                    LostFoundTypePill(type: item.type)

                    if item.state != .active {
                        LostFoundStatePill(state: item.state)
                    }
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

struct LostFoundTypePill: View {
    let type: LostFoundType

    var body: some View {
        Text(type.displayName)
            .font(.caption.weight(.medium))
            .foregroundStyle(type == .lost ? DSColor.kapok : DSColor.primaryInk)
    }
}

struct LostFoundStatePill: View {
    let state: LostFoundItemState
    var customTitle: String? = nil

    var body: some View {
        Text(customTitle ?? state.title)
            .font(.caption2.weight(.medium))
            .foregroundStyle(foreground)
    }

    private var foreground: Color {
        switch state {
        case .active:
            return DSColor.primaryInk
        case .resolved, .unknown:
            return DSColor.subtitle
        case .systemDeleted:
            return DSColor.kapok
        }
    }
}

struct LostFoundModeSegment: View {
    @Binding var selectedType: LostFoundType

    var body: some View {
        HStack(spacing: DSSpacing.xs) {
            ForEach(LostFoundType.allCases, id: \.rawValue) { type in
                let isSelected = selectedType == type
                Button {
                    selectedType = type
                } label: {
                    DSChoiceChip(title: type.displayName, isSelected: isSelected)
                }
                .buttonStyle(DSPressableButtonStyle())
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
    }
}

#if DEBUG
#Preview {
    let container = AppContainer.preview
    return NavigationStack {
        LostFoundView(viewModel: LostFoundViewModel(repository: MockLostFoundRepository()))
            .environmentObject(container)
    }
}
#endif
