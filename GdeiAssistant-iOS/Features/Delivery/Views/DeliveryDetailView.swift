import SwiftUI

struct DeliveryDetailView: View {
    @ObservedObject var viewModel: DeliveryViewModel
    let orderID: String
    let dismissAfterMutation: Bool
    let notificationTargetType: String?
    let notificationTargetSubID: String?
    let notificationID: String?

    @Environment(\.dismiss) private var dismiss
    @State private var detail: DeliveryOrderDetail?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var resultMessage: String?
    @State private var confirmFinish = false
    @State private var isSubmitting = false

    @ScaledMetric(relativeTo: .title2) private var rewardSize: CGFloat = 28

    init(
        viewModel: DeliveryViewModel,
        orderID: String,
        dismissAfterMutation: Bool,
        notificationTargetType: String? = nil,
        notificationTargetSubID: String? = nil,
        notificationID: String? = nil
    ) {
        _viewModel = ObservedObject(wrappedValue: viewModel)
        self.orderID = orderID
        self.dismissAfterMutation = dismissAfterMutation
        self.notificationTargetType = notificationTargetType
        self.notificationTargetSubID = notificationTargetSubID
        self.notificationID = notificationID
    }

    var body: some View {
        Group {
            if isLoading {
                DSLoadingView(text: localizedString("delivery.detailLoading"))
            } else if let errorMessage {
                DSErrorStateView(message: errorMessage) {
                    Task { await loadDetail() }
                }
            } else if let detail {
                detailContent(detail)
            }
        }
        .navigationTitle(localizedString("delivery.detailTitle"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadDetail()
        }
    }

    private func detailContent(_ detail: DeliveryOrderDetail) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: detail.userRoleTitle,
                    title: localizedString("delivery.pickupDelivery")
                )

                statusHeroCard(detail)
                orderInfoSection(detail)

                if let trade = detail.trade {
                    tradeInfoSection(trade)
                }

                actionsSection(detail)
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
    }

    private func statusHeroCard(_ detail: DeliveryOrderDetail) -> some View {
        DSFlatCard(horizontalPadding: 18, verticalPadding: 16, spacing: DSSpacing.xs) {
            if let notificationSummaryText {
                Text(notificationSummaryText)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(DSColor.primary)
            }

            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                Text(String(format: "\u{00A5}%.2f", detail.order.price))
                    .font(DSTypography.keyNumberSerif(rewardSize, weight: .semibold))
                    .foregroundStyle(DSColor.kapok)

                Spacer(minLength: DSSpacing.xs)

                DeliveryStatusPill(state: detail.order.state)
            }

            Text(detail.statusDescription)
                .font(.subheadline)
                .foregroundStyle(DSColor.subtitle)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func orderInfoSection(_ detail: DeliveryOrderDetail) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("delivery.orderInfo"))
                .padding(.top, 4)

            VStack(spacing: 0) {
                infoRow(localizedString("delivery.myRole"), detail.userRoleTitle)
                infoRow(localizedString("delivery.publisherLabel"), detail.order.displayName)
                infoRow(
                    localizedString("delivery.pickupLocation"),
                    "\(detail.order.company) \(localizedString("delivery.pickupSuffix"))"
                )
                infoRow(localizedString("delivery.deliveryAddress"), detail.order.address)
                infoRow(localizedString("delivery.contactPhone"), detail.displayContactPhone)
                if detail.hasMeaningfulPickupCode {
                    infoRow(localizedString("delivery.pickupCode"), detail.displayPickupCode)
                }
                infoRow(localizedString("delivery.reward"), String(format: "\u{00A5}%.2f", detail.order.price))
                infoRow(localizedString("delivery.publishTime"), detail.order.orderTime)
                if !detail.order.remarks.isEmpty {
                    infoRow(localizedString("delivery.remarks"), detail.order.remarks)
                }
            }

            if !detail.canViewSensitiveInfo {
                Text(localizedString("delivery.sensitiveInfoHidden"))
                    .font(.caption)
                    .foregroundStyle(DSColor.subtitle)
            }
        }
    }

    private func tradeInfoSection(_ trade: DeliveryTrade) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("delivery.tradeInfo"))
                .padding(.top, 4)

            VStack(spacing: 0) {
                infoRow(localizedString("delivery.acceptor"), trade.displayName)
                infoRow(localizedString("delivery.acceptTime"), trade.createTime)
            }
        }
    }

    private func actionsSection(_ detail: DeliveryOrderDetail) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("delivery.actions"))
                .padding(.top, 4)

            if detail.canAccept {
                DSButton(
                    title: isSubmitting
                        ? localizedString("delivery.accepting")
                        : localizedString("delivery.acceptNow"),
                    isLoading: isSubmitting,
                    isDisabled: isSubmitting,
                    cornerRadius: DSRadius.tile
                ) {
                    Task { await accept(detail.order.orderID) }
                }
            }

            if detail.canComplete, let trade = detail.trade {
                DSButton(
                    title: isSubmitting
                        ? localizedString("delivery.processing")
                        : localizedString("delivery.confirmComplete"),
                    isLoading: isSubmitting,
                    isDisabled: isSubmitting,
                    cornerRadius: DSRadius.tile
                ) {
                    confirmFinish = true
                }
                .confirmationDialog(localizedString("delivery.confirmCompleteDialog"), isPresented: $confirmFinish) {
                    Button(localizedString("delivery.confirmCompleteButton")) {
                        Task { await finishTrade(trade.tradeID) }
                    }
                    Button(localizedString("common.cancel"), role: .cancel) {}
                }
            }

            if let resultMessage {
                Text(resultMessage)
                    .font(.footnote)
                    .foregroundStyle(DSColor.primary)
            }

            Text(detail.canComplete ? localizedString("delivery.completeFooter") : detail.order.state.descriptionText)
                .font(.caption)
                .foregroundStyle(DSColor.subtitle)
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            DSHairlineRow(verticalPadding: 11) {
                HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                    Text(title)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .frame(width: 92, alignment: .leading)
                    Text(value)
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(DSColor.title)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            DSHairlineDivider()
        }
    }

    private func loadDetail() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            detail = try await viewModel.fetchDetail(orderID: orderID)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("delivery.detailLoadFailed")
        }
    }

    private func accept(_ orderID: String) async {
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            try await viewModel.accept(orderID: orderID)
            resultMessage = localizedString("delivery.acceptSuccess")
            await loadDetail()
        } catch {
            resultMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("delivery.acceptFailed")
        }
    }

    private func finishTrade(_ tradeID: String) async {
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            try await viewModel.finishTrade(tradeID: tradeID)
            resultMessage = localizedString("delivery.orderCompleted")
            if dismissAfterMutation {
                dismiss()
            } else {
                await loadDetail()
            }
        } catch {
            resultMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("delivery.operationFailed")
        }
    }

    private var notificationSummaryText: String? {
        guard notificationID != nil else { return nil }

        switch normalizedNotificationTargetType {
        case "published":
            if let notificationTargetSubID {
                return String(format: localizedString("delivery.notificationAcceptedTrade"), notificationTargetSubID)
            }
            return localizedString("delivery.notificationAccepted")
        case "accepted":
            if let notificationTargetSubID {
                return String(format: localizedString("delivery.notificationCompletedTrade"), notificationTargetSubID)
            }
            return localizedString("delivery.notificationCompleted")
        default:
            return localizedString("delivery.notificationGeneric")
        }
    }

    private var normalizedNotificationTargetType: String? {
        RemoteMapperSupport.sanitizedText(notificationTargetType)
    }
}
