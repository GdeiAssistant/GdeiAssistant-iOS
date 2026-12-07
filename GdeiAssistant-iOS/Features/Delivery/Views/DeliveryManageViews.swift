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
                DSPageHeader(
                    eyebrow: localizedString("delivery.orderInfo"),
                    title: localizedString("delivery.publishTitle")
                )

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
                    cornerRadius: DSRadius.tile
                ) {
                    Task { await submitOrder() }
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(localizedString("delivery.publishTitle"))
        .navigationBarTitleDisplayMode(.inline)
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
    @ObservedObject var viewModel: DeliveryViewModel
    @State private var selectedTab: DeliveryMineTab = .published
    @State private var statusFilter: DeliveryMineStatusFilter = .all

    @ScaledMetric(relativeTo: .title2) private var countSize: CGFloat = 24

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
                DSPageHeader(
                    eyebrow: localizedString("delivery.myOrders"),
                    title: localizedString("delivery.myDelivery")
                )

                summaryCard

                DeliveryUnderlineTabs(
                    tabs: DeliveryMineTab.allCases,
                    selected: $selectedTab,
                    title: { $0.title }
                )

                statusFilterChips

                if let actionMessage = viewModel.actionMessage {
                    DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 10, cornerRadius: DSRadius.field) {
                        Text(actionMessage)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(DSColor.primary)
                    }
                }

                if currentOrders.isEmpty {
                    DSEmptyStateView(
                        icon: selectedTab == .published ? "square.and.arrow.up" : "shippingbox.circle",
                        category: .life,
                        title: selectedTab == .published
                            ? localizedString("delivery.noPublishedOrders")
                            : localizedString("delivery.noAcceptedOrders"),
                        message: emptyMessage
                    )
                    .frame(maxWidth: .infinity, minHeight: 240)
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
        .background(DSColor.background.ignoresSafeArea())
        .navigationTitle(localizedString("delivery.myDelivery"))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await viewModel.refresh()
        }
        .task {
            await viewModel.refreshMine()
        }
    }

    private var summaryCard: some View {
        DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 14) {
            HStack(spacing: DSSpacing.md) {
                summaryMetric(
                    title: localizedString("delivery.publishedTab"),
                    value: viewModel.mine.published.count,
                    tint: DSColor.primary
                )

                Rectangle()
                    .fill(DSColor.divider)
                    .frame(width: 1, height: 34)

                summaryMetric(
                    title: localizedString("delivery.acceptedTab"),
                    value: viewModel.mine.accepted.count,
                    tint: DSColor.title
                )
            }
        }
    }

    private func summaryMetric(title: String, value: Int, tint: Color) -> some View {
        VStack(spacing: 4) {
            Text("\(value)")
                .font(DSTypography.keyNumberSerif(countSize, weight: .semibold))
                .foregroundStyle(tint)
            Text(title)
                .font(.caption)
                .foregroundStyle(DSColor.subtitle)
        }
        .frame(maxWidth: .infinity)
    }

    private var statusFilterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.xs) {
                ForEach(DeliveryMineStatusFilter.allCases) { filter in
                    let isSelected = statusFilter == filter
                    Button {
                        statusFilter = filter
                    } label: {
                        Text(filter.title)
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
