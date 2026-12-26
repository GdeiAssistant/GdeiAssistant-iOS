import SwiftUI

struct LoginRecordView: View {
    @StateObject private var viewModel: LoginRecordViewModel
    @Environment(\.locale) private var locale

    init(viewModel: LoginRecordViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if viewModel.isLoading && viewModel.records.isEmpty {
                DSScrollPage {
                    DSLoadingView(text: localizedString("loginRecord.loading"))
                }
            } else if let errorMessage = viewModel.errorMessage, viewModel.records.isEmpty {
                DSScrollPage {
                    DSErrorStateView(message: errorMessage) {
                        Task { await viewModel.load() }
                    }
                }
            } else if viewModel.records.isEmpty {
                DSScrollPage {
                    DSEmptyStateView(
                        title: localizedString("loginRecord.emptyTitle"),
                        message: localizedString("loginRecord.emptyMsg")
                    )
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: DSSpacing.sm) {
                        DSPageHeader()

                        if let errorMessage = viewModel.errorMessage {
                            DSInlineRetryBanner(message: errorMessage) {
                                Task { await viewModel.load() }
                            }
                        }

                        DSHairlineList(viewModel.records) { record in
                            DSHairlineRow(verticalPadding: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                                        Text(record.timeText)
                                            .font(.subheadline.weight(.medium).monospacedDigit())
                                            .foregroundStyle(DSColor.title)
                                        Spacer(minLength: DSSpacing.xs)
                                        Text(record.statusText)
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(DSColor.primary)
                                    }
                                    Text("\(ProfileLocationCatalog.areaDisplayName(record.area, localeIdentifier: locale.identifier)) · \(record.ip)")
                                        .font(.subheadline)
                                        .foregroundStyle(DSColor.subtitle)
                                    Text(record.device)
                                        .font(.caption)
                                        .foregroundStyle(DSColor.tertiaryText)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, DSSpacing.lg)
                    .padding(.top, DSSpacing.sm)
                    .padding(.bottom, DSSpacing.xxl)
                }
                .refreshable {
                    await viewModel.load()
                }
            }
        }
        .dsPage(title: localizedString("loginRecord.title"), scene: .settings)
        .task {
            await viewModel.load()
        }
    }
}
