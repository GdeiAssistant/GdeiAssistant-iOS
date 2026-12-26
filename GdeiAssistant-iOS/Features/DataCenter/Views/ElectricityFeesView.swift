import SwiftUI

struct ElectricityFeesView: View {
    @StateObject private var viewModel: ElectricityFeesViewModel

    @ScaledMetric(relativeTo: .largeTitle) private var billAmountSize: CGFloat = 44

    init(viewModel: ElectricityFeesViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader()

                querySection
                resultSection
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .scrollDismissesKeyboard(.interactively)
        .dsPage(title: localizedString("dataCenter.electricQuery"), scene: .services)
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
                cornerRadius: DSRadius.card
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
                    .font(DSTypography.keyNumberSerif(billAmountSize))
                    .foregroundStyle(DSColor.title)

                Text(localizedString("charge.currencyUnit"))
                    .font(DSTypography.serif(18))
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
        ElectricityFeesView(viewModel: ElectricityFeesViewModel(repository: MockDataCenterRepository()))
    }
}
#endif
