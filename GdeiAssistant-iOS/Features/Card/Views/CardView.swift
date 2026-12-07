import SwiftUI

struct CardView: View {
    @StateObject private var viewModel: CardViewModel
    @EnvironmentObject private var container: AppContainer
    @State private var showLossConfirm = false
    @State private var showPasswordSheet = false
    @State private var cardPassword = ""

    @ScaledMetric(relativeTo: .largeTitle) private var balanceSize: CGFloat = 44

    init(viewModel: CardViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if viewModel.isLoading && viewModel.dashboard == nil {
                DSLoadingView(text: localizedString("card.loading"))
            } else if let errorMessage = viewModel.errorMessage, viewModel.dashboard == nil {
                DSErrorStateView(message: errorMessage) {
                    Task { await viewModel.loadDashboard() }
                }
            } else if let dashboard = viewModel.dashboard {
                content(dashboard)
            } else {
                DSEmptyStateView(
                    icon: "creditcard",
                    category: .life,
                    title: localizedString("card.emptyTitle"),
                    message: localizedString("card.emptyMessage")
                )
            }
        }
        .navigationTitle(localizedString("card.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.loadIfNeeded()
        }
        .alert(localizedString("card.confirmLoss"), isPresented: $showLossConfirm) {
            Button(localizedString("common.cancel"), role: .cancel) {}
            Button(localizedString("common.confirm"), role: .destructive) {
                showPasswordSheet = true
            }
        } message: {
            Text(localizedString("card.confirmLossMessage"))
        }
        .sheet(isPresented: $showPasswordSheet, onDismiss: resetPasswordInput) {
            PasswordInputSheet(
                title: localizedString("card.lossSheetTitle"),
                message: localizedString("card.lossSheetMessage"),
                placeholder: localizedString("card.lossSheetPlaceholder"),
                confirmTitle: localizedString("card.lossSheetConfirm"),
                keyboardType: .numberPad,
                isSubmitting: viewModel.submitState.isSubmitting,
                errorMessage: {
                    if case .failure(let message) = viewModel.submitState { return message }
                    return nil
                }(),
                password: $cardPassword,
                onCancel: {
                    showPasswordSheet = false
                },
                onConfirm: {
                    Task { await submitLossRequest() }
                }
            )
            .presentationDetents([.medium])
        }
        .alert(localizedString("card.notice"), isPresented: Binding(
            get: {
                if case .success = viewModel.submitState {
                    return true
                }
                return false
            },
            set: { isPresented in
                if !isPresented {
                    viewModel.clearSubmitState()
                }
            }
        )) {
            Button(localizedString("card.understood")) {
                viewModel.clearSubmitState()
            }
        } message: {
            Text(viewModel.submitState.message ?? "")
        }
    }

    private func content(_ dashboard: CampusCardDashboard) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: localizedString("card.eyebrow"),
                    title: localizedString("card.title")
                )

                balanceCard(dashboard.info)
                rechargeLink
                dateQuerySection
                transactionsSection(dashboard.transactions)
                securitySection(dashboard.info)
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .refreshable {
            await viewModel.loadDashboard()
        }
    }

    private func balanceCard(_ info: CampusCardInfo) -> some View {
        DSFlatCard(horizontalPadding: 18, verticalPadding: 16, spacing: 6) {
            Text(localizedString("card.balance"))
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)

            Text("\u{00A5}\(info.balance, specifier: "%.2f")")
                .font(DSTypography.keyNumberSerif(balanceSize, weight: .semibold))
                .foregroundStyle(DSColor.title)

            HStack(spacing: DSSpacing.xs) {
                Text(String(format: localizedString("card.number"), info.cardNumber))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(DSColor.subtitle)

                Text("·")
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)

                Text(String(format: localizedString("card.status"), info.status.displayName))
                    .font(.footnote.weight(info.status == .normal ? .regular : .medium))
                    .foregroundStyle(statusColor(for: info.status))
            }
        }
    }

    private var rechargeLink: some View {
        NavigationLink {
            ChargeView(viewModel: container.makeChargeViewModel())
        } label: {
            DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 13, cornerRadius: DSRadius.tile) {
                HStack(spacing: DSSpacing.sm) {
                    Image(systemName: "plus.circle.fill")
                        .font(.body)
                        .foregroundStyle(DSColor.primary)
                        .accessibilityHidden(true)

                    Text(localizedString("charge.title"))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DSColor.primary)

                    Spacer(minLength: DSSpacing.xs)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DSColor.subtitle)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(DSPressableButtonStyle())
    }

    private var dateQuerySection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(
                title: localizedString("card.transactions"),
                detail: viewModel.selectedDateText
            )
            .padding(.top, 4)

            DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 4, spacing: 0) {
                DatePicker(
                    LocalizedStringKey("card.queryDate"),
                    selection: $viewModel.selectedDate,
                    in: ...Date(),
                    displayedComponents: .date
                )
                .datePickerStyle(.compact)
                .tint(DSColor.primary)
                .padding(.vertical, 8)

                DSHairlineDivider()

                Button {
                    Task { await viewModel.loadDashboard(for: viewModel.selectedDate) }
                } label: {
                    HStack(spacing: DSSpacing.xs) {
                        Image(systemName: "calendar")
                            .font(.subheadline)
                            .accessibilityHidden(true)
                        Text(localizedString("card.queryButton"))
                            .font(.subheadline.weight(.medium))
                        Spacer()
                    }
                    .foregroundStyle(DSColor.primary)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(DSPressableButtonStyle())
                .disabled(viewModel.isLoading)
            }

            Text(String(format: localizedString("card.currentDate"), viewModel.selectedDateText))
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(DSColor.subtitle)
        }
    }

    private func transactionsSection(_ transactions: [CardTransaction]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            DSSectionTitle(
                title: String(format: localizedString("card.dateTransactions"), viewModel.selectedDateText),
                detail: transactions.isEmpty ? nil : "\(transactions.count)"
            )
            .padding(.top, 4)

            if transactions.isEmpty {
                DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: DSSpacing.lg) {
                    Text(LocalizedStringKey("card.noTransactions"))
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            } else {
                DSHairlineList(transactions, showsBottomDivider: true) { transaction in
                    DSHairlineRow(verticalPadding: 11) {
                        HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(transaction.merchantName)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(DSColor.title)

                                Text(transaction.category)
                                    .font(.caption)
                                    .foregroundStyle(DSColor.subtitle)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Text(transaction.timeText)
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(DSColor.subtitle)

                            Text(String(format: "-\u{00A5}%.2f", transaction.amount))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(DSColor.title)
                                .frame(minWidth: 70, alignment: .trailing)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func securitySection(_ info: CampusCardInfo) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("card.security"))
                .padding(.top, 4)

            DSButton(
                title: info.status == .lost
                    ? localizedString("card.alreadyLost")
                    : localizedString("card.reportLoss"),
                icon: "lock.shield",
                variant: .destructive,
                isLoading: viewModel.submitState.isSubmitting,
                isDisabled: info.status == .lost,
                cornerRadius: DSRadius.tile
            ) {
                showLossConfirm = true
            }

            Text(LocalizedStringKey("card.securityNote"))
                .font(.caption)
                .foregroundStyle(DSColor.subtitle)
        }
    }

    private func statusColor(for status: CardStatus) -> Color {
        switch status {
        case .normal:
            return DSColor.subtitle
        case .lost:
            return DSColor.danger
        case .frozen:
            return DSColor.warning
        }
    }

    private func submitLossRequest() async {
        await viewModel.reportLoss(cardPassword: cardPassword)
        if case .success = viewModel.submitState {
            showPasswordSheet = false
            resetPasswordInput()
        }
    }

    private func resetPasswordInput() {
        cardPassword = ""
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        CardView(viewModel: CardViewModel(repository: MockCardRepository()))
            .environmentObject(AppContainer.preview)
    }
}
#endif
