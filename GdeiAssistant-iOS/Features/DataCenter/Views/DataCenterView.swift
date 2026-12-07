import SwiftUI

struct DataCenterView: View {
    @EnvironmentObject private var container: AppContainer

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: localizedString("dataCenter.eyebrow"),
                    title: AppDestination.dataCenter.title
                )

                VStack(spacing: 0) {
                    NavigationLink {
                        ElectricityFeesView(viewModel: ElectricityFeesViewModel(repository: container.dataCenterRepository))
                    } label: {
                        serviceRow(
                            icon: "bolt",
                            title: localizedString("dataCenter.electricQuery"),
                            subtitle: localizedString("dataCenter.electric.eyebrow")
                        )
                    }
                    .buttonStyle(DSPressableButtonStyle())

                    DSHairlineDivider()

                    NavigationLink {
                        YellowPageView(viewModel: YellowPageViewModel(repository: container.dataCenterRepository))
                    } label: {
                        serviceRow(
                            icon: "phone",
                            title: localizedString("dataCenter.yellowPage"),
                            subtitle: localizedString("dataCenter.yellowPage.eyebrow")
                        )
                    }
                    .buttonStyle(DSPressableButtonStyle())

                    DSHairlineDivider()
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .navigationTitle(AppDestination.dataCenter.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func serviceRow(icon: String, title: String, subtitle: String) -> some View {
        DSHairlineRow(verticalPadding: 14) {
            HStack(spacing: DSSpacing.sm) {
                Image(systemName: icon)
                    .font(.body)
                    .foregroundStyle(DSColor.primary)
                    .frame(width: 36, height: 36)
                    .background(
                        DSColor.surface,
                        in: RoundedRectangle(cornerRadius: DSRadius.control, style: .continuous)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DSColor.title)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(DSColor.subtitle)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DSColor.subtitle)
                    .accessibilityHidden(true)
            }
        }
    }
}

struct ElectricityFeesView: View {
    @StateObject private var viewModel: ElectricityFeesViewModel

    @ScaledMetric(relativeTo: .largeTitle) private var billAmountSize: CGFloat = 44

    init(viewModel: ElectricityFeesViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: localizedString("dataCenter.electric.eyebrow"),
                    title: localizedString("dataCenter.electricQuery")
                )

                querySection
                resultSection
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(localizedString("dataCenter.electricQuery"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var querySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            DSSectionTitle(title: localizedString("dataCenter.queryCondition"))

            DSFieldBlock(label: localizedString("dataCenter.year")) {
                HStack {
                    Picker(localizedString("dataCenter.year"), selection: $viewModel.query.year) {
                        ForEach(viewModel.availableYears, id: \.self) { year in
                            Text(String(year)).tag(year)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .tint(DSColor.primary)
                    .monospacedDigit()
                    Spacer()
                }
            }

            DSFieldBlock(label: localizedString("dataCenter.name")) {
                TextField(localizedString("dataCenter.name"), text: $viewModel.query.name)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            DSFieldBlock(label: localizedString("dataCenter.studentId")) {
                TextField(localizedString("dataCenter.studentId"), text: $viewModel.query.studentNumber)
                    .keyboardType(.numberPad)
                    .monospacedDigit()
            }

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(DSColor.danger)
            }

            DSButton(
                title: localizedString("dataCenter.queryElec"),
                isLoading: viewModel.isLoading,
                isDisabled: viewModel.isLoading,
                cornerRadius: DSRadius.tile
            ) {
                Task { await viewModel.submit() }
            }
            .padding(.top, 2)
        }
    }

    @ViewBuilder
    private var resultSection: some View {
        if viewModel.isLoading {
            DSLoadingView(text: localizedString("dataCenter.queryingElec"))
                .frame(maxWidth: .infinity, minHeight: 140)
        } else if let bill = viewModel.bill {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                summaryCard(bill)

                DSSectionTitle(title: localizedString("dataCenter.queryResult"))
                    .padding(.top, 4)

                VStack(spacing: 0) {
                    detailRow(localizedString("dataCenter.year"), String(bill.year))
                    detailRow(localizedString("dataCenter.dorm"), "\(bill.buildingNumber) \(bill.roomNumber)")
                    detailRow(localizedString("dataCenter.occupants"), bill.peopleNumber)
                    detailRow(localizedString("dataCenter.college"), bill.department)
                    detailRow(localizedString("dataCenter.usedElec"), bill.usedElectricAmount)
                    detailRow(localizedString("dataCenter.freeElec"), bill.freeElectricAmount)
                    detailRow(localizedString("dataCenter.chargedElec"), bill.feeBasedElectricAmount)
                    detailRow(localizedString("dataCenter.elecPrice"), bill.electricPrice)
                    detailRow(localizedString("dataCenter.totalFee"), bill.totalElectricBill)
                    detailRow(localizedString("dataCenter.avgFee"), bill.averageElectricBill)
                }
            }
        }
    }

    private func summaryCard(_ bill: ElectricityBill) -> some View {
        DSFlatCard(horizontalPadding: 18, verticalPadding: 16, spacing: 6) {
            Text("\(bill.buildingNumber) \(bill.roomNumber) · \(localizedString("dataCenter.totalFee"))")
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(DSColor.subtitle)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(bill.totalElectricBill)
                    .font(DSTypography.keyNumberSerif(billAmountSize, weight: .semibold))
                    .foregroundStyle(DSColor.title)

                Text(localizedString("charge.currencyUnit"))
                    .font(DSTypography.serif(18, weight: .semibold))
                    .foregroundStyle(DSColor.title)
            }

            Text(
                "\(localizedString("dataCenter.avgFee")) \(bill.averageElectricBill) \(localizedString("charge.currencyUnit")) · "
                    + "\(localizedString("dataCenter.usedElec")) \(bill.usedElectricAmount)"
            )
            .font(.footnote)
            .monospacedDigit()
            .foregroundStyle(DSColor.subtitle)
        }
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            DSHairlineRow(verticalPadding: 11) {
                HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                    Text(title)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .frame(width: 96, alignment: .leading)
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
}

#if DEBUG
#Preview {
    NavigationStack {
        DataCenterView()
            .environmentObject(AppContainer.preview)
    }
}
#endif
