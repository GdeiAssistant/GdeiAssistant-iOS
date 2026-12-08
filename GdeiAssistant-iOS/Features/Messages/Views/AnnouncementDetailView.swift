import SwiftUI

struct AnnouncementDetailView: View {
    @EnvironmentObject private var container: AppContainer

    let navigationTitleText: String
    let announcementID: String
    let fallbackTitle: String
    let fallbackContent: String
    let fallbackCreatedAt: String

    @State private var detail: AnnouncementDetailItem?
    @State private var isLoading = false
    @State private var errorMessage: String?

    @ScaledMetric(relativeTo: .title2) private var headlineSize: CGFloat = 23

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                if let errorMessage {
                    DSInlineRetryBanner(message: errorMessage) {
                        Task { await loadDetail(force: true) }
                    }
                }

                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    HStack(spacing: DSSpacing.xs) {
                        Text("\(navigationTitleText) · \(displayedCreatedAt)")
                            .font(.footnote)
                            .monospacedDigit()
                            .foregroundStyle(DSColor.subtitle)

                        if isLoading {
                            ProgressView()
                                .controlSize(.mini)
                        }
                    }

                    Text(displayedTitle)
                        .font(DSTypography.serif(headlineSize, weight: .semibold))
                        .foregroundStyle(DSColor.title)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }

                DSHairlineDivider()

                Text(displayedContent)
                    .font(DSTypography.pullQuoteSerif)
                    .lineSpacing(8)
                    .foregroundStyle(DSColor.title)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.top, DSSpacing.sm)
            .padding(.bottom, DSSpacing.xxl)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .dsScreenBackground()
        .navigationTitle(navigationTitleText)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadDetail(force: false)
        }
    }

    private var displayedTitle: String {
        detail?.title ?? fallbackTitle
    }

    private var displayedContent: String {
        detail?.content ?? fallbackContent
    }

    private var displayedCreatedAt: String {
        detail?.createdAt ?? fallbackCreatedAt
    }

    private func loadDetail(force: Bool) async {
        guard force || detail == nil else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            detail = try await container.messagesRepository.fetchAnnouncementDetail(id: announcementID)
        } catch {
            if error.isCancellationLike { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("messages.announcementLoadFailed")
        }
    }
}
