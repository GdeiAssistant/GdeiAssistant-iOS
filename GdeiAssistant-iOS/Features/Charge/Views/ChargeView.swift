import SwiftUI

struct ChargeView: View {
    @ObservedObject var viewModel: ChargeViewModel

    @ScaledMetric(relativeTo: .largeTitle) private var balanceSize: CGFloat = 44

    var body: some View {
        Group {
            if let session = viewModel.paymentSession {
                PaymentWebView(
                    session: session,
                    order: session.order,
                    onDismiss: { viewModel.clearPaymentSession() }
                )
            } else if viewModel.isLoading && viewModel.cardInfo == nil {
                DSLoadingView(text: localizedString("charge.loading"))
            } else {
                chargeForm
            }
        }
        .navigationTitle(localizedString("charge.title"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { viewModel.loadIfNeeded() }
    }

    private var chargeForm: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: viewModel.cardInfo?.ownerName ?? localizedString("charge.fallbackUser"),
                    title: localizedString("charge.subtitle")
                )

                overviewCard

                if let order = viewModel.latestOrder {
                    chargeOrderStatusCard(order)
                }

                amountSection
                passwordSection
                submitButton
                recentOrdersSection
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .refreshable {
            await viewModel.refreshContent()
        }
    }

    private var overviewCard: some View {
        DSFlatCard(horizontalPadding: 18, verticalPadding: 16, spacing: 6) {
            Text(localizedString("charge.currentBalance"))
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)

            Text(viewModel.balanceText)
                .font(DSTypography.keyNumberSerif(balanceSize, weight: .semibold))
                .foregroundStyle(DSColor.title)

            HStack(spacing: DSSpacing.xs) {
                Text("\(localizedString("charge.cardNumber")) \(viewModel.cardNumber)")
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(DSColor.subtitle)

                Text("·")
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)

                Text("\(localizedString("charge.cardStatus")) \(viewModel.cardInfo?.status.displayName ?? "—")")
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)
            }
        }
    }

    private var amountSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(
                title: localizedString("charge.inputTitle"),
                detail: localizedString("charge.quickAmount")
            )
            .padding(.top, 4)

            HStack(spacing: DSSpacing.xs) {
                ForEach(["20", "50", "100", "200"], id: \.self) { preset in
                    let isSelected = viewModel.amount == preset
                    Button {
                        viewModel.amount = preset
                    } label: {
                        Text(preset)
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? DSColor.onPrimary : DSColor.title)
                            .frame(maxWidth: .infinity, minHeight: 42)
                            .background(
                                isSelected ? DSColor.primary : DSColor.surface,
                                in: RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                            )
                    }
                    .buttonStyle(DSPressableButtonStyle())
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }

            DSFieldBlock(label: localizedString("charge.amountHint")) {
                TextField(localizedString("charge.amountHint"), text: $viewModel.amount)
                    .keyboardType(.numberPad)
                    .monospacedDigit()
            }
        }
    }

    private var passwordSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSFieldBlock(label: localizedString("charge.passwordLabel")) {
                SecureField(localizedString("charge.passwordHint"), text: $viewModel.password)
            }

            if let error = viewModel.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(DSColor.danger)
            }
        }
    }

    private var submitButton: some View {
        DSButton(
            title: viewModel.isSubmitting
                ? localizedString("charge.processing")
                : localizedString("charge.submit"),
            icon: "creditcard",
            isLoading: viewModel.isSubmitting,
            isDisabled: !viewModel.canSubmit,
            cornerRadius: DSRadius.tile
        ) {
            viewModel.submitCharge()
        }
    }

    private func chargeOrderStatusCard(_ order: ChargeOrder) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("charge.order.statusTitle"))

            DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 14, spacing: DSSpacing.xs) {
                HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                    Text(order.localizedStatusMessage)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.title)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: DSSpacing.xs)
                    statusBadge(order)
                }

                orderMetaRows(order)
            }
        }
    }

    private var recentOrdersSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            HStack(alignment: .firstTextBaseline) {
                DSSectionTitle(title: localizedString("charge.order.recentTitle"))

                Button {
                    viewModel.refreshChargeOrders()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DSColor.primary)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isLoadingOrders)
                .accessibilityLabel(localizedString("charge.order.refresh"))
            }
            .padding(.top, 4)

            if viewModel.isLoadingOrders && viewModel.recentOrders.isEmpty {
                DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: DSSpacing.md) {
                    ProgressView()
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            } else if let error = viewModel.orderErrorMessage {
                DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: DSSpacing.md) {
                    Text(error)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.danger)
                }
            } else if viewModel.recentOrders.isEmpty {
                DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: DSSpacing.md) {
                    Text(localizedString("charge.order.empty"))
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            } else {
                DSHairlineList(viewModel.recentOrders, showsBottomDivider: true) { order in
                    DSHairlineRow(verticalPadding: 11) {
                        chargeOrderRow(order)
                    }
                }
            }

            Text(localizedString("charge.order.recentHint"))
                .font(.caption)
                .foregroundStyle(DSColor.subtitle)
        }
    }

    private func chargeOrderRow(_ order: ChargeOrder) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                Text(orderTitle(order))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(DSColor.title)
                    .lineLimit(1)
                Spacer(minLength: DSSpacing.xs)
                statusBadge(order)
            }

            Text(order.localizedStatusMessage)
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)
                .fixedSize(horizontal: false, vertical: true)

            orderMetaRows(order)
        }
    }

    private func orderMetaRows(_ order: ChargeOrder) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            HStack {
                Label(orderAmountText(order), systemImage: "yensign.circle")
                Spacer()
                Label(orderUpdatedText(order), systemImage: "clock")
            }
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(DSColor.subtitle)

            if let retryAfter = order.retryAfter, retryAfter > 0 {
                Text(String(format: localizedString("charge.order.retryAfter"), retryAfter))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(DSColor.subtitle)
            }
        }
    }

    private func statusBadge(_ order: ChargeOrder) -> some View {
        Text(order.localizedStatusLabel)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(statusTint(order))
            .background(statusBackground(order), in: Capsule())
    }

    private func orderTitle(_ order: ChargeOrder) -> String {
        if let orderId = order.orderId?.trimmingCharacters(in: .whitespacesAndNewlines), !orderId.isEmpty {
            return String(format: localizedString("charge.order.id"), orderId)
        }
        return localizedString("charge.order.statusTitle")
    }

    private func orderAmountText(_ order: ChargeOrder) -> String {
        guard let amount = order.amount else {
            return "\(localizedString("charge.order.amount")) —"
        }
        return "\(localizedString("charge.order.amount")) \(amount) \(localizedString("charge.currencyUnit"))"
    }

    private func orderUpdatedText(_ order: ChargeOrder) -> String {
        let updatedAt = order.updatedAt ?? order.submittedAt ?? order.createdAt ?? "—"
        return "\(localizedString("charge.order.updated")) \(updatedAt)"
    }

    private func statusTint(_ order: ChargeOrder) -> Color {
        switch order.normalizedStatus {
        case "PAYMENT_SESSION_CREATED":
            return DSColor.primaryInk
        case "PROCESSING", "CREATED", "MANUAL_REVIEW", "UNKNOWN":
            return DSColor.warning
        case "FAILED":
            return DSColor.kapok
        default:
            return DSColor.subtitle
        }
    }

    private func statusBackground(_ order: ChargeOrder) -> Color {
        switch order.normalizedStatus {
        case "PAYMENT_SESSION_CREATED":
            return DSColor.primarySoft
        case "PROCESSING", "CREATED", "MANUAL_REVIEW", "UNKNOWN":
            return DSColor.warningSoft
        case "FAILED":
            return DSColor.kapokSoft
        default:
            return DSColor.surface
        }
    }
}
