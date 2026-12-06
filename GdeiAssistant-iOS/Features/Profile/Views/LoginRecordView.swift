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
                DSLoadingView(text: localizedString("loginRecord.loading"))
            } else if let errorMessage = viewModel.errorMessage, viewModel.records.isEmpty {
                DSErrorStateView(message: errorMessage) {
                    Task { await viewModel.load() }
                }
            } else if viewModel.records.isEmpty {
                DSEmptyStateView(icon: "clock.arrow.circlepath", category: .messages, title: localizedString("loginRecord.emptyTitle"), message: localizedString("loginRecord.emptyMsg"))
            } else {
                List(viewModel.records) { record in
                    VStack(alignment: .leading, spacing: DSSpacing.xs) {
                        HStack {
                            Text(record.timeText)
                                .font(.headline)
                            Spacer()
                            Text(record.statusText)
                                .font(.caption)
                                .foregroundStyle(DSColor.primary)
                        }
                        Text("\(ProfileLocationCatalog.areaDisplayName(record.area, localeIdentifier: locale.identifier)) · \(record.ip)")
                            .font(.subheadline)
                            .foregroundStyle(DSColor.subtitle)
                        Text(record.device)
                            .font(.caption)
                            .foregroundStyle(DSColor.subtitle)
                    }
                    .padding(.vertical, DSSpacing.xxs)
                }
                .dsListBackground()
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle(localizedString("loginRecord.title"))
        .task {
            await viewModel.load()
        }
    }
}
