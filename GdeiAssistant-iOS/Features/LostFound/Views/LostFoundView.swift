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
                    DSPageHeader(
                        eyebrow: localizedString("lostFound.eyebrow"),
                        title: localizedString("lostFound.title")
                    )

                    LostFoundUnderlineTabs(
                        tabs: LostFoundListFilter.allCases,
                        selected: $viewModel.selectedLostTypeFilter,
                        title: { $0.title }
                    )

                    searchBar
                    itemTypeChips

                    if let errorMessage = viewModel.errorMessage, viewModel.displayState == .content {
                        inlineErrorBanner(message: errorMessage)
                    }

                    resultsContent
                }
                .padding(.horizontal, DSSpacing.lg)
                .padding(.top, DSSpacing.sm)
                .padding(.bottom, 88)
            }
            .background(DSColor.background.ignoresSafeArea())
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                await viewModel.refresh()
            }

            publishFloatingButton
        }
        .navigationTitle(localizedString("lostFound.title"))
        .navigationBarTitleDisplayMode(.inline)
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
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline)
                .foregroundStyle(DSColor.subtitle)
                .accessibilityHidden(true)

            TextField(localizedString("lostFound.searchPlaceholder"), text: $viewModel.searchQuery)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)

            if !viewModel.searchQuery.isEmpty {
                Button {
                    viewModel.clearSearch()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(localizedString("home.allFunctions.clearSearch"))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(
            DSColor.surface,
            in: RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                .strokeBorder(DSColor.border, lineWidth: 1)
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
            Text(title)
                .font(.footnote.weight(isSelected ? .medium : .regular))
                .foregroundStyle(isSelected ? DSColor.onPrimary : DSColor.subtitle)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    isSelected ? DSColor.primary : DSColor.surface,
                    in: Capsule()
                )
        }
        .buttonStyle(DSPressableButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func inlineErrorBanner(message: String) -> some View {
        DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 10, cornerRadius: DSRadius.field) {
            HStack(spacing: DSSpacing.sm) {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(DSColor.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button(localizedString("common.retry")) {
                    Task { await viewModel.refresh() }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(DSColor.primary)
            }
        }
    }

    @ViewBuilder
    private var resultsContent: some View {
        switch viewModel.displayState {
        case .loading:
            DSLoadingView(text: localizedString("lostFound.loading"))
                .frame(maxWidth: .infinity, minHeight: 260)
        case .error(let message):
            DSErrorStateView(message: message) {
                Task { await viewModel.refresh() }
            }
            .frame(maxWidth: .infinity, minHeight: 280)
        case .empty(let isFiltered):
            if isFiltered {
                DSEmptyStateView(
                    icon: "shippingbox.circle",
                    category: .noResults,
                    title: localizedString("lostFound.emptyFilteredTitle"),
                    message: localizedString("lostFound.emptyFilteredMessage"),
                    actionTitle: localizedString("home.allFunctions.clearSearch"),
                    action: { viewModel.clearFilters() }
                )
                .frame(maxWidth: .infinity, minHeight: 280)
            } else {
                DSEmptyStateView(
                    icon: "shippingbox.circle",
                    category: .life,
                    title: localizedString("lostFound.emptyTitle"),
                    message: localizedString("lostFound.emptyMessage")
                )
                .frame(maxWidth: .infinity, minHeight: 280)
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
        Button {
            isPublishPresented = true
        } label: {
            Image(systemName: "plus")
                .font(.title3.weight(.semibold))
                .foregroundStyle(DSColor.onPrimary)
                .frame(width: 56, height: 56)
                .background(DSColor.primary, in: Circle())
                .shadow(color: Color.black.opacity(0.16), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(DSPressableButtonStyle())
        .accessibilityLabel(localizedString("lostFound.publish"))
        .padding(.trailing, DSSpacing.lg)
        .padding(.bottom, DSSpacing.md)
    }
}

struct LostFoundUnderlineTabs<Tab: Identifiable & Hashable>: View {
    let tabs: [Tab]
    @Binding var selected: Tab
    let title: (Tab) -> String

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: DSSpacing.md) {
                ForEach(tabs) { tab in
                    let isSelected = selected == tab
                    Button {
                        selected = tab
                    } label: {
                        VStack(spacing: 8) {
                            Text(title(tab))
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
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                type == .lost ? DSColor.kapokSoft : DSColor.primarySoft,
                in: Capsule()
            )
    }
}

struct LostFoundStatePill: View {
    let state: LostFoundItemState
    var customTitle: String? = nil

    var body: some View {
        Text(customTitle ?? state.title)
            .font(.caption2.weight(.medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(background, in: Capsule())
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

    private var background: Color {
        switch state {
        case .active:
            return DSColor.primarySoft
        case .resolved, .unknown:
            return DSColor.surface
        case .systemDeleted:
            return DSColor.kapokSoft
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
                    Text(type.displayName)
                        .font(.subheadline.weight(isSelected ? .medium : .regular))
                        .foregroundStyle(isSelected ? DSColor.onPrimary : DSColor.subtitle)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(
                            isSelected ? DSColor.primary : DSColor.background,
                            in: Capsule()
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(isSelected ? DSColor.primary : DSColor.border, lineWidth: 1)
                        )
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
