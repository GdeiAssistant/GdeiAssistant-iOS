import SwiftUI
import UIKit

/// White card on the page colour: no border and no shadow.
struct DSFlatCard<Content: View>: View {
    var horizontalPadding: CGFloat
    var verticalPadding: CGFloat
    var cornerRadius: CGFloat
    var spacing: CGFloat
    private let content: Content

    init(
        horizontalPadding: CGFloat = DSSpacing.md,
        verticalPadding: CGFloat = 14,
        cornerRadius: CGFloat = DSRadius.card,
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

/// Card whose corners are cut in by a quarter circle; home uses it for the next class.
struct DSNotchedCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DSColor.surface, in: DSNotchedShape())
    }
}

private struct DSNotchedShape: Shape {
    func path(in rect: CGRect) -> Path {
        let radius: CGFloat = 10
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + radius, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addArc(
            center: CGPoint(x: rect.maxX, y: rect.minY), radius: radius,
            startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
        path.addArc(
            center: CGPoint(x: rect.maxX, y: rect.maxY), radius: radius,
            startAngle: .degrees(270), endAngle: .degrees(180), clockwise: true
        )
        path.addLine(to: CGPoint(x: rect.minX + radius, y: rect.maxY))
        path.addArc(
            center: CGPoint(x: rect.minX, y: rect.maxY), radius: radius,
            startAngle: .degrees(0), endAngle: .degrees(270), clockwise: true
        )
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addArc(
            center: CGPoint(x: rect.minX, y: rect.minY), radius: radius,
            startAngle: .degrees(90), endAngle: .degrees(0), clockwise: true
        )
        path.closeSubpath()
        return path
    }
}

/// Labelled input: muted caption above a white field with a hairline outline.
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
                    in: DSRadius.controlShape
                )
                .overlay(
                    DSRadius.controlShape
                        .strokeBorder(DSColor.border, lineWidth: 1)
                )
        }
    }
}

/// Section heading with an optional muted detail on the same baseline.
struct DSSectionTitle: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
            Text(title)
                .font(.headline.weight(.bold))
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

/// Hairline-separated list row container with standard vertical padding.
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

/// Underlined tabs over a hairline; the selected one carries a kapok-red line.
struct DSUnderlineTabs<Tab: Identifiable & Hashable>: View {
    let tabs: [Tab]
    @Binding var selected: Tab
    var count: (Tab) -> Int = { _ in 0 }
    let title: (Tab) -> String

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: DSSpacing.xl) {
                ForEach(tabs) { tab in
                    let isSelected = selected == tab
                    Button {
                        selected = tab
                    } label: {
                        VStack(spacing: 8) {
                            HStack(spacing: 6) {
                                Text(title(tab))
                                    .font(.subheadline.weight(isSelected ? .bold : .regular))
                                    .foregroundStyle(isSelected ? DSColor.title : DSColor.subtitle)
                                DSCountBadge(count: count(tab))
                            }
                            Rectangle()
                                .fill(isSelected ? DSColor.kapok : Color.clear)
                                .frame(height: 3)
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
        DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 10, cornerRadius: DSRadius.control) {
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

/// Round floating publish button positioned at the bottom-trailing corner of feed screens.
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
