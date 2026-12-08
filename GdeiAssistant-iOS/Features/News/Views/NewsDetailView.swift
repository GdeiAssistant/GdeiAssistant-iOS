import SwiftUI

struct NewsDetailView: View {
    @EnvironmentObject private var container: AppContainer
    @Environment(\.openURL) private var openURL

    let newsID: String
    let fallbackTitle: String
    let fallbackContent: String
    let fallbackPublishDate: String
    let fallbackType: Int
    let fallbackSourceURL: String?

    @State private var detail: NewsItem?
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
                        Text("\(displayedSourceTitle) · \(displayedPublishDate)")
                            .font(.footnote)
                            .monospacedDigit()
                            .foregroundStyle(DSColor.subtitle)

                        if isLoading && detail == nil {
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

                if let sourceURL = displayedSourceURL, let url = URL(string: sourceURL) {
                    Button {
                        openURL(url)
                    } label: {
                        Label(localizedString("news.openOriginal"), systemImage: "safari")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.roundedRectangle(radius: DSRadius.control))
                    .tint(DSColor.primary)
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
        .navigationTitle(displayedSourceTitle)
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

    private var displayedPublishDate: String {
        detail?.publishDate ?? fallbackPublishDate
    }

    private var displayedSourceURL: String? {
        detail?.sourceURL ?? fallbackSourceURL
    }

    private var displayedSourceTitle: String {
        detail?.sourceTitle ?? NewsItem(
            id: newsID,
            type: fallbackType,
            title: fallbackTitle,
            publishDate: fallbackPublishDate,
            content: fallbackContent,
            sourceURL: fallbackSourceURL
        ).sourceTitle
    }

    private func loadDetail(force: Bool) async {
        guard force || detail == nil else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            detail = try await container.newsRepository.fetchNewsDetail(id: newsID)
        } catch {
            if error.isCancellationLike { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("news.loadFailed")
        }
    }
}
