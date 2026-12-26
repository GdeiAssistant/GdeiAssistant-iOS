import SwiftUI

struct PublishDeliveryView: View {
    @StateObject private var viewModel: PublishDeliveryViewModel
    @ObservedObject var listViewModel: DeliveryViewModel
    @Environment(\.dismiss) private var dismiss

    init(viewModel: PublishDeliveryViewModel, listViewModel: DeliveryViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.listViewModel = listViewModel
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                DSPageHeader()

                DSFieldBlock(label: localizedString("delivery.pickupLocation")) {
                    TextField(localizedString("delivery.pickupPlacePlaceholder"), text: $viewModel.pickupPlace)
                }

                DSFieldBlock(label: localizedString("delivery.pickupCode")) {
                    TextField(localizedString("delivery.pickupCodePlaceholder"), text: $viewModel.pickupNumber)
                }

                DSFieldBlock(label: localizedString("delivery.contactPhone")) {
                    TextField(localizedString("delivery.phonePlaceholder"), text: $viewModel.phone)
                        .keyboardType(.numberPad)
                        .monospacedDigit()
                }

                DSFieldBlock(label: localizedString("delivery.deliveryAddress")) {
                    TextField(localizedString("delivery.addressPlaceholder"), text: $viewModel.address)
                }

                DSFieldBlock(label: localizedString("delivery.remarks")) {
                    TextField(localizedString("delivery.remarksPlaceholder"), text: $viewModel.remarks, axis: .vertical)
                        .lineLimit(3...5)
                }

                DSFieldBlock(label: localizedString("delivery.reward")) {
                    TextField(localizedString("delivery.rewardPlaceholder"), text: $viewModel.rewardText)
                        .keyboardType(.decimalPad)
                        .monospacedDigit()
                }

                Text(localizedString("delivery.publishFooter"))
                    .font(.caption)
                    .foregroundStyle(DSColor.subtitle)

                if let message = viewModel.submitState.message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(viewModel.submitState.isSuccess ? DSColor.primary : DSColor.danger)
                }

                DSButton(
                    title: viewModel.submitState.isSubmitting
                        ? localizedString("delivery.submitting")
                        : localizedString("common.submit"),
                    isLoading: viewModel.submitState.isSubmitting,
                    isDisabled: viewModel.submitState.isSubmitting || !viewModel.isFormValid,
                    cornerRadius: DSRadius.card
                ) {
                    Task { await submitOrder() }
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .scrollDismissesKeyboard(.interactively)
        .dsPage(title: localizedString("delivery.publishTitle"), scene: .delivery)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(viewModel.submitState.isSubmitting ? localizedString("delivery.submitting") : localizedString("common.submit")) {
                    Task { await submitOrder() }
                }
                .foregroundStyle(DSColor.primary)
                .disabled(viewModel.submitState.isSubmitting || !viewModel.isFormValid)
            }
        }
    }

    private func submitOrder() async {
        let success = await viewModel.submit()
        if success {
            await listViewModel.refresh()
            dismiss()
        }
    }
}

struct MyDeliveryView: View {
    @StateObject private var viewModel: DeliveryViewModel
    @State private var selectedTab: DeliveryMineTab = .published
    @State private var statusFilter: DeliveryMineStatusFilter = .all

    init(viewModel: @autoclosure @escaping () -> DeliveryViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel())
    }

    private func count(for tab: DeliveryMineTab) -> Int {
        tab == .published ? viewModel.mine.published.count : viewModel.mine.accepted.count
    }

    private var currentOrders: [DeliveryOrder] {
        let base: [DeliveryOrder]
        switch selectedTab {
        case .published:
            base = viewModel.mine.published
        case .accepted:
            base = viewModel.mine.accepted
        }
        return base.filter { statusFilter.matches($0.state) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader()

                DSUnderlineTabs(
                    tabs: DeliveryMineTab.allCases,
                    selected: $selectedTab,
                    title: { "\($0.title) \(count(for: $0))" }
                )

                statusFilterChips

                if let actionMessage = viewModel.actionMessage {
                    DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 10, cornerRadius: DSRadius.control) {
                        Text(actionMessage)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(DSColor.primary)
                    }
                }

                if currentOrders.isEmpty {
                    DSEmptyStateView(
                        title: selectedTab == .published
                            ? localizedString("delivery.noPublishedOrders")
                            : localizedString("delivery.noAcceptedOrders"),
                        message: emptyMessage
                    )
                    .frame(maxWidth: .infinity, minHeight: 200)
                } else {
                    DSHairlineList(currentOrders, showsBottomDivider: true) { order in
                        NavigationLink {
                            DeliveryDetailView(viewModel: viewModel, orderID: order.orderID, dismissAfterMutation: true)
                        } label: {
                            DeliveryOrderRow(order: order)
                        }
                        .buttonStyle(DSPressableButtonStyle())
                    }
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .dsPage(title: localizedString("delivery.myDelivery"), scene: .delivery)
        .refreshable {
            await viewModel.refresh()
        }
        .task {
            await viewModel.refreshMine()
        }
    }

    private var statusFilterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.xs) {
                ForEach(DeliveryMineStatusFilter.allCases) { filter in
                    let isSelected = statusFilter == filter
                    Button {
                        statusFilter = filter
                    } label: {
                        DSChoiceChip(title: filter.title, isSelected: isSelected)
                    }
                    .buttonStyle(DSPressableButtonStyle())
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    private var emptyMessage: String {
        switch (selectedTab, statusFilter) {
        case (.published, .all):
            return localizedString("delivery.emptyPublished")
        case (.accepted, .all):
            return localizedString("delivery.emptyAccepted")
        default:
            return localizedString("delivery.emptyFiltered")
        }
    }
}
