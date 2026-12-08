import SwiftUI

struct MarketplaceView: View {
    @StateObject private var viewModel: MarketplaceViewModel
    @EnvironmentObject private var container: AppContainer
    @Environment(\.locale) private var locale
    @State private var isPublishPresented = false

    private let gridColumns = [
        GridItem(.flexible(), spacing: DSSpacing.sm),
        GridItem(.flexible(), spacing: DSSpacing.sm)
    ]

    init(viewModel: MarketplaceViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    DSPageHeader(
                        eyebrow: localizedString("marketplace.eyebrow"),
                        title: AppDestination.marketplace.title
                    )

                    searchBar
                    typeSelector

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
        .navigationTitle(AppDestination.marketplace.title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $isPublishPresented) {
            PublishMarketplaceView(
                listViewModel: viewModel,
                publishViewModel: container.makePublishMarketplaceViewModel()
            )
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(localizedString("marketplace.mine")) {
                    MarketplaceProfileView(viewModel: viewModel)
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

            TextField(localizedString("marketplace.search"), text: $viewModel.searchQuery)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit {
                    Task { await viewModel.search() }
                }

            if !viewModel.searchQuery.isEmpty {
                Button {
                    Task { await viewModel.clearSearch() }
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

    private var typeSelector: some View {
        let isAllSelected = viewModel.selectedTypeID == nil
            && viewModel.submittedSearchQuery.isEmpty

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.xs) {
                filterChip(title: localizedString("marketplace.all"), isSelected: isAllSelected) {
                    Task { await viewModel.selectType(nil) }
                }

                ForEach(viewModel.typeOptions, id: \.id) { option in
                    filterChip(title: option.title, isSelected: viewModel.selectedTypeID == option.id) {
                        Task { await viewModel.selectType(option.id) }
                    }
                }
            }
        }
    }

    private func filterChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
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
            DSLoadingView(text: localizedString("marketplace.loading"))
                .frame(maxWidth: .infinity, minHeight: 260)
        case .error(let message):
            DSErrorStateView(message: message) {
                Task { await viewModel.refresh() }
            }
            .frame(maxWidth: .infinity, minHeight: 280)
        case .empty(let isFiltered):
            if isFiltered {
                DSEmptyStateView(
                    icon: "bag",
                    category: .noResults,
                    title: localizedString("marketplace.emptyFilteredTitle"),
                    message: localizedString("marketplace.emptyFilteredMessage"),
                    actionTitle: localizedString("home.allFunctions.clearSearch"),
                    action: { Task { await viewModel.clearFilters() } }
                )
                .frame(maxWidth: .infinity, minHeight: 280)
            } else {
                DSEmptyStateView(
                    icon: "bag",
                    category: .life,
                    title: localizedString("marketplace.emptyTitle"),
                    message: localizedString("marketplace.emptyMessage")
                )
                .frame(maxWidth: .infinity, minHeight: 280)
            }
        case .content:
            LazyVGrid(columns: gridColumns, spacing: 14) {
                ForEach(viewModel.items) { item in
                    MarketplaceGridCard(
                        item: item,
                        categoryTitle: item.typeDisplayName(localeIdentifier: locale.identifier),
                        viewModel: viewModel
                    )
                }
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
        .accessibilityLabel(localizedString("marketplace.publish"))
        .accessibilityIdentifier("marketplace.publishEntry")
        .padding(.trailing, DSSpacing.lg)
        .padding(.bottom, DSSpacing.md)
    }
}

private struct MarketplaceGridCard: View {
    let item: MarketplaceItem
    let categoryTitle: String?
    @ObservedObject var viewModel: MarketplaceViewModel

    @ScaledMetric(relativeTo: .headline) private var priceSize: CGFloat = 18

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            NavigationLink {
                MarketplaceDetailView(viewModel: viewModel, itemID: item.id)
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    DSRemoteImageView(
                        urlString: item.previewImageURL,
                        cornerRadius: DSRadius.control,
                        accessibilityLabel: item.title
                    )
                    .frame(maxWidth: .infinity)
                    .frame(height: 140)

                    Text(item.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DSColor.title)
                        .lineLimit(1)

                    Text(String(format: "\u{00A5}%.2f", item.price))
                        .font(DSTypography.keyNumberSerif(priceSize, weight: .semibold))
                        .foregroundStyle(DSColor.kapok)
                        .lineLimit(1)

                    Text(item.summary)
                        .font(.caption)
                        .foregroundStyle(DSColor.subtitle)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if let categoryTitle, !categoryTitle.isEmpty {
                        Text("\(categoryTitle) · \(item.location)")
                            .font(.caption2)
                            .foregroundStyle(DSColor.tertiaryText)
                            .lineLimit(1)
                    } else {
                        Text(item.location)
                            .font(.caption2)
                            .foregroundStyle(DSColor.tertiaryText)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(DSPressableButtonStyle())
            .accessibilityIdentifier("marketplace.item.\(item.id)")

            HStack(spacing: DSSpacing.xxs) {
                if let authorId = item.authorId {
                    NavigationLink {
                        SocialPublicProfileRoute(userID: authorId)
                    } label: {
                        Text(item.sellerName)
                            .font(.caption2)
                            .foregroundStyle(DSColor.primary)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(item.sellerName)
                        .font(.caption2)
                        .foregroundStyle(DSColor.subtitle)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Text(item.postedAt)
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(DSColor.tertiaryText)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

struct MarketplaceStatusPill: View {
    let state: MarketplaceItemState

    var body: some View {
        Text(state.title)
            .font(.caption.weight(.medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(background, in: Capsule())
    }

    private var foreground: Color {
        switch state {
        case .selling:
            return DSColor.primaryInk
        case .sold, .unknown:
            return DSColor.subtitle
        case .offShelf, .systemDeleted:
            return DSColor.kapok
        }
    }

    private var background: Color {
        switch state {
        case .selling:
            return DSColor.primarySoft
        case .sold, .unknown:
            return DSColor.surface
        case .offShelf, .systemDeleted:
            return DSColor.kapokSoft
        }
    }
}
