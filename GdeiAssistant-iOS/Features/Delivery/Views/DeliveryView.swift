import SwiftUI

struct DeliveryView: View {
    @StateObject private var viewModel: DeliveryViewModel
    @EnvironmentObject private var container: AppContainer
    @State private var selectedTab: DeliveryHallTab = .hall
    @State private var isPublishPresented = false

    init(viewModel: DeliveryViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    private var visibleOrders: [DeliveryOrder] {
        switch selectedTab {
        case .hall:
            return viewModel.orders
        case .published:
            return viewModel.mine.published
        case .accepted:
            return viewModel.mine.accepted
        }
    }

    var body: some View {
        Group {
            if viewModel.isLoading && viewModel.orders.isEmpty {
                DSScrollPage {
                    DSLoadingView(text: localizedString("delivery.loading"))
                }
            } else if let errorMessage = viewModel.errorMessage, viewModel.orders.isEmpty {
                DSScrollPage {
                    DSErrorStateView(message: errorMessage) {
                        Task { await viewModel.refresh() }
                    }
                }
            } else {
                content
            }
        }
        .dsPage(title: localizedString("delivery.title"), scene: .delivery)
        .navigationDestination(isPresented: $isPublishPresented) {
            PublishDeliveryView(
                viewModel: container.makePublishDeliveryViewModel(),
                listViewModel: viewModel
            )
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button(localizedString("delivery.publish")) {
                    isPublishPresented = true
                }
                .foregroundStyle(DSColor.primary)
                .accessibilityIdentifier("delivery.toolbar.publishButton")

                NavigationLink(localizedString("delivery.mine")) {
                    MyDeliveryView(viewModel: viewModel)
                }
                .foregroundStyle(DSColor.primary)
            }
        }
        .task {
            await viewModel.loadIfNeeded()
        }
        .onChange(of: selectedTab) { _, newTab in
            if newTab != .hall {
                Task { await viewModel.refreshMine() }
            }
        }
    }

    private var content: some View {
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    DSPageHeader()

                    DSUnderlineTabs(
                        tabs: DeliveryHallTab.allCases,
                        selected: $selectedTab,
                        title: { $0.title }
                    )

                    if let actionMessage = viewModel.actionMessage {
                        DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 10, cornerRadius: DSRadius.control) {
                            Text(actionMessage)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(DSColor.primary)
                        }
                    }

                    ordersList
                }
                .padding(.horizontal, DSSpacing.lg)
                .padding(.top, DSSpacing.sm)
                .padding(.bottom, 88)
            }
            .refreshable {
                await viewModel.refresh()
            }

            publishFloatingButton
        }
    }

    @ViewBuilder
    private var ordersList: some View {
        if visibleOrders.isEmpty {
            DSEmptyStateView(
                title: emptyTitle,
                message: emptyMessage
            )
            .frame(maxWidth: .infinity, minHeight: 200)
        } else {
            DSHairlineList(visibleOrders, showsBottomDivider: true) { order in
                NavigationLink {
                    DeliveryDetailView(
                        viewModel: viewModel,
                        orderID: order.orderID,
                        dismissAfterMutation: selectedTab != .hall
                    )
                } label: {
                    DeliveryOrderRow(order: order)
                }
                .buttonStyle(DSPressableButtonStyle())
            }
        }
    }

    private var publishFloatingButton: some View {
        DSPublishFloatingButton(
            accessibilityLabel: localizedString("delivery.publish"),
            accessibilityIdentifier: "delivery.publishButton"
        ) {
            isPublishPresented = true
        }
    }

    private var emptyTitle: String {
        switch selectedTab {
        case .hall:
            return localizedString("delivery.noOrders")
        case .published:
            return localizedString("delivery.noPublishedOrders")
        case .accepted:
            return localizedString("delivery.noAcceptedOrders")
        }
    }

    private var emptyMessage: String {
        switch selectedTab {
        case .hall:
            return localizedString("delivery.noOrdersMessage")
        case .published:
            return localizedString("delivery.emptyPublished")
        case .accepted:
            return localizedString("delivery.emptyAccepted")
        }
    }
}

struct DeliveryOrderRow: View {
    let order: DeliveryOrder

    @ScaledMetric(relativeTo: .headline) private var priceSize: CGFloat = 16

    var body: some View {
        DSHairlineRow(verticalPadding: 12) {
            HStack(alignment: .center, spacing: DSSpacing.sm) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(localizedString("delivery.pickupDelivery"))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DSColor.title)

                    Text("\(order.company) \(localizedString("delivery.pickupSuffix")) → \(order.address)")
                        .font(.caption)
                        .foregroundStyle(DSColor.subtitle)
                        .lineLimit(2)

                    Text(order.orderTime)
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(DSColor.tertiaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .trailing, spacing: 4) {
                    Text(String(format: "\u{00A5}%.2f", order.price))
                        .font(DSTypography.keyNumberSerif(priceSize))
                        .foregroundStyle(DSColor.kapok)

                    DeliveryStatusPill(state: order.state)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

struct DeliveryStatusPill: View {
    let state: DeliveryOrderState

    var body: some View {
        Text(state.title)
            .font(.caption2.weight(.medium))
            .foregroundStyle(foreground)
    }

    private var foreground: Color {
        switch state {
        case .pending:
            return DSColor.kapok
        case .delivering:
            return DSColor.primaryInk
        case .completed, .unknown:
            return DSColor.subtitle
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        DeliveryView(viewModel: DeliveryViewModel(repository: MockDeliveryRepository()))
            .environmentObject(AppContainer.preview)
    }
}
#endif
