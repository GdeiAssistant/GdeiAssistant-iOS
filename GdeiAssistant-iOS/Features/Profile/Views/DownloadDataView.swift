import SwiftUI

struct DownloadDataView: View {
    @StateObject private var viewModel: DownloadDataViewModel

    init(viewModel: DownloadDataViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                if let errorMessage = viewModel.errorMessage {
                    DSInlineRetryBanner(message: errorMessage) {
                        Task { await viewModel.load() }
                    }
                }

                DSFlatCard(horizontalPadding: 16, verticalPadding: 16, spacing: DSSpacing.sm) {
                    HStack(spacing: DSSpacing.sm) {
                        Image(systemName: iconName)
                            .font(.title3)
                            .foregroundStyle(DSColor.primary)
                            .frame(width: 32, height: 32)
                            .background(DSColor.primarySoft, in: RoundedRectangle(cornerRadius: DSRadius.control, style: .continuous))
                            .accessibilityHidden(true)

                        Text(viewModel.status.state.title)
                            .font(DSTypography.headlineSerif)
                            .foregroundStyle(DSColor.title)
                    }

                    Text(viewModel.status.localizedMessage)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .lineSpacing(3)

                    if let url = viewModel.status.downloadURL, !url.isEmpty {
                        DSHairlineDivider()
                        Text(url)
                            .font(.footnote.monospaced())
                            .foregroundStyle(DSColor.primary)
                            .textSelection(.enabled)
                    }
                }

                actionButton
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.top, DSSpacing.sm)
            .padding(.bottom, DSSpacing.xxl)
        }
        .dsScreenBackground()
        .navigationTitle(localizedString("downloadData.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.load()
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        switch viewModel.status.state {
        case .idle:
            DSButton(title: localizedString("downloadData.startExport"), icon: "archivebox", isLoading: viewModel.isLoading) {
                Task { await viewModel.startExport() }
            }
        case .exporting:
            DSButton(title: localizedString("downloadData.refreshStatus"), icon: "arrow.clockwise", variant: .secondary, isLoading: viewModel.isLoading) {
                Task { await viewModel.load() }
            }
        case .exported:
            DSButton(title: localizedString("downloadData.getURL"), icon: "arrow.down.circle", isLoading: viewModel.isLoading) {
                Task { await viewModel.fetchDownloadURL() }
            }
        }
    }

    private var iconName: String {
        switch viewModel.status.state {
        case .idle:
            return "tray"
        case .exporting:
            return "hourglass"
        case .exported:
            return "checkmark.circle"
        }
    }
}
