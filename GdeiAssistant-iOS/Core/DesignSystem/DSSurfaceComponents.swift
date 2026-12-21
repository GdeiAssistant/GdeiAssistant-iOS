import SwiftUI
import UIKit

/// Flat surface card for the v4 mobile design: surface fill, 16pt continuous radius,
/// no border and no shadow.
struct DSFlatCard<Content: View>: View {
    var horizontalPadding: CGFloat
    var verticalPadding: CGFloat
    var cornerRadius: CGFloat
    var spacing: CGFloat
    private let content: Content

    init(
        horizontalPadding: CGFloat = DSSpacing.md,
        verticalPadding: CGFloat = 14,
        cornerRadius: CGFloat = DSRadius.surfaceCard,
        spacing: CGFloat = 0,
        @ViewBuilder content: () -> Content
    ) {
        self.horizontalPadding = horizontalPadding
        self.verticalPadding = verticalPadding
        self.cornerRadius = cornerRadius
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            content
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.vertical, verticalPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            DSColor.surface,
            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        )
    }
}

/// Editorial page header (v4 plaque): optional muted eyebrow over a semibold serif title.
struct DSPageHeader<Eyebrow: View>: View {
    let title: String
    private let eyebrow: Eyebrow

    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 28

    init(title: String, @ViewBuilder eyebrow: () -> Eyebrow) {
        self.title = title
        self.eyebrow = eyebrow()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            eyebrow
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)

            Text(title)
                .font(DSTypography.serif(titleSize, weight: .semibold))
                .foregroundStyle(DSColor.title)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }
}

extension DSPageHeader where Eyebrow == Text? {
    init(eyebrow: String? = nil, title: String) {
        self.title = title
        if let eyebrow, !eyebrow.isEmpty {
            self.eyebrow = Text(eyebrow)
        } else {
            self.eyebrow = nil
        }
    }
}

/// Labeled v4 input surface container: muted caption above a flat 12pt rounded field.
struct DSFieldBlock<Content: View>: View {
    let label: String
    private let content: Content

    init(label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)

            content
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    DSColor.surface,
                    in: RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                        .strokeBorder(DSColor.border, lineWidth: 1)
                )
        }
    }
}

/// Editorial section title: 17pt semibold serif with optional muted baseline detail.
struct DSSectionTitle: View {
    let title: String
    var detail: String? = nil

    @ScaledMetric(relativeTo: .headline) private var titleSize: CGFloat = 17

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
            Text(title)
                .font(DSTypography.serif(titleSize, weight: .semibold))
                .foregroundStyle(DSColor.title)
                .accessibilityAddTraits(.isHeader)

            if let detail, !detail.isEmpty {
                Text(detail)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(DSColor.subtitle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Hairline-separated list row container with standard editorial vertical padding.
struct DSHairlineRow<Content: View>: View {
    var verticalPadding: CGFloat
    private let content: Content

    init(
        verticalPadding: CGFloat = 11,
        @ViewBuilder content: () -> Content
    ) {
        self.verticalPadding = verticalPadding
        self.content = content()
    }

    var body: some View {
        content
            .padding(.vertical, verticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
    }
}

/// Vertical list of rows separated by hairline rules directly on the canvas.
struct DSHairlineList<Items: RandomAccessCollection, RowContent: View>: View
where Items.Element: Identifiable {
    let items: Items
    var showsBottomDivider: Bool
    var dividerLeadingInset: CGFloat
    private let rowContent: (Items.Element) -> RowContent

    init(
        _ items: Items,
        showsBottomDivider: Bool = true,
        dividerLeadingInset: CGFloat = 0,
        @ViewBuilder rowContent: @escaping (Items.Element) -> RowContent
    ) {
        self.items = items
        self.showsBottomDivider = showsBottomDivider
        self.dividerLeadingInset = dividerLeadingInset
        self.rowContent = rowContent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                rowContent(item)

                if showsBottomDivider || index < items.count - 1 {
                    DSHairlineDivider(
                        leadingInset: dividerLeadingInset,
                        thickness: 1,
                        color: DSColor.divider
                    )
                }
            }
        }
    }
}

/// Room seal badge: kapok 1.5pt outline, 4pt radius, semibold serif room code.
struct DSRoomSeal: View {
    let code: String

    @ScaledMetric(relativeTo: .headline) private var fontSize: CGFloat = 17

    var body: some View {
        Text(code)
            .font(DSTypography.keyNumberSerif(fontSize, weight: .semibold))
            .foregroundStyle(DSColor.kapok)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(DSColor.kapok, lineWidth: 1.5)
            )
    }
}

/// Displays the app's primary icon asset clipped to a continuous rounded square,
/// with a faithful brand fallback when running outside a full app bundle.
struct DSAppIconMark: View {
    var size: CGFloat = 72

    private var cornerRadius: CGFloat {
        size * 224 / 1024
    }

    private static var bundleAppIcon: UIImage? {
        guard let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any],
              let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
              let files = primary["CFBundleIconFiles"] as? [String],
              let lastName = files.last else {
            return nil
        }
        return UIImage(named: lastName)
    }

    var body: some View {
        Group {
            if let icon = Self.bundleAppIcon {
                Image(uiImage: icon)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    LinearGradient(
                        colors: [
                            Color(red: 16 / 255, green: 160 / 255, blue: 123 / 255),
                            Color(red: 10 / 255, green: 117 / 255, blue: 89 / 255)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    Image(systemName: "graduationcap.fill")
                        .font(.system(size: size * 0.48, weight: .medium))
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Editorial underline tab strip (v4 `seg u`): semibold active label with a 2pt primary underline
/// and a full-width hairline rule underneath.
struct DSUnderlineTabs<Tab: Identifiable & Hashable>: View {
    let tabs: [Tab]
    @Binding var selected: Tab
    let title: (Tab) -> String

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: DSSpacing.md) {
                ForEach(tabs) { tab in
                    let isSelected = selected == tab
                    Button {
                        selected = tab
                    } label: {
                        VStack(spacing: 8) {
                            Text(title(tab))
                                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? DSColor.title : DSColor.subtitle)
                            Rectangle()
                                .fill(isSelected ? DSColor.primary : Color.clear)
                                .frame(height: 2)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }
            DSHairlineDivider()
        }
    }
}

/// Inline error retry banner shown above existing content when a refresh or load-more fails.
struct DSInlineRetryBanner: View {
    let message: String
    let retryAction: () -> Void

    var body: some View {
        let unavailable = message == localizedString("school.featureUnavailable")
        DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 10, cornerRadius: DSRadius.field) {
            HStack(spacing: DSSpacing.sm) {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(unavailable ? DSColor.subtitle : DSColor.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if !unavailable {
                    Button(localizedString("common.retry"), action: retryAction)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DSColor.primary)
                }
            }
        }
    }
}

/// Circular v4 floating publish button positioned at the bottom-trailing corner of feed screens.
struct DSPublishFloatingButton: View {
    var systemImage: String = "plus"
    let accessibilityLabel: String
    var accessibilityIdentifier: String? = nil
    let action: () -> Void

    var body: some View {
        Group {
            if let accessibilityIdentifier {
                buttonBody
                    .accessibilityIdentifier(accessibilityIdentifier)
            } else {
                buttonBody
            }
        }
        .padding(.trailing, DSSpacing.lg)
        .padding(.bottom, DSSpacing.md)
    }

    private var buttonBody: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(DSColor.onPrimary)
                .frame(width: 56, height: 56)
                .background(DSColor.primary, in: Circle())
                .shadow(color: Color.black.opacity(0.16), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(DSPressableButtonStyle())
        .accessibilityLabel(accessibilityLabel)
    }
}

/// Footer row for paginated feeds: loading indicator, explicit load-more button, or end-of-list caption.
struct DSPaginationFooter: View {
    let isLoadingMore: Bool
    let hasMore: Bool
    let loadMoreAction: () -> Void

    var body: some View {
        HStack {
            Spacer()
            if isLoadingMore {
                HStack(spacing: DSSpacing.xs) {
                    ProgressView()
                        .controlSize(.small)
                    Text(localizedString("common.loadingMore"))
                        .font(.caption)
                        .foregroundStyle(DSColor.subtitle)
                }
            } else if hasMore {
                Button(localizedString("common.loadMore"), action: loadMoreAction)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(DSColor.primary)
            } else {
                Text(localizedString("common.noMore"))
                    .font(.caption)
                    .foregroundStyle(DSColor.tertiaryText)
            }
            Spacer()
        }
        .padding(.vertical, DSSpacing.sm)
    }
}

struct DSRemotePreviewImageItem: Identifiable {
    let id = UUID()
    let urlString: String
}

/// Full-screen remote image preview sheet shared by social detail screens.
struct DSRemoteImagePreviewSheet: View {
    let urlString: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                DSColor.background.ignoresSafeArea()
                DSRemoteImageView(urlString: urlString, cornerRadius: 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle(localizedString("common.imagePreview"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(localizedString("common.done")) {
                        dismiss()
                    }
                    .foregroundStyle(DSColor.primary)
                }
            }
        }
    }
}

/// Full-screen local upload image preview sheet shared by social publish forms.
struct DSLocalImagePreviewSheet: View {
    let asset: UploadImageAsset
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                DSColor.background.ignoresSafeArea()
                if let uiImage = UIImage(data: asset.data) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .padding(DSSpacing.md)
                }
            }
            .navigationTitle(localizedString("common.imagePreview"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(localizedString("common.done")) {
                        dismiss()
                    }
                    .foregroundStyle(DSColor.primary)
                }
            }
        }
    }
}
