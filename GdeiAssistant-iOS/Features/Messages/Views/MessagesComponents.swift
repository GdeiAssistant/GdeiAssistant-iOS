import SwiftUI

struct MessagesAvatarChip: View {
    let systemImage: String
    let tint: Color
    let background: Color
    var badgeCount: Int = 0
    var showUnreadDot: Bool = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: DSRadius.control, style: .continuous)
                .fill(background)
                .frame(width: 36, height: 38)
                .overlay {
                    Image(systemName: systemImage)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(tint)
                }

            if badgeCount > 0 {
                Text(badgeCount > 99 ? "99+" : "\(badgeCount)")
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .frame(minWidth: 16, minHeight: 16)
                    .background(DSColor.kapok, in: Capsule())
                    .offset(x: 6, y: -5)
            } else if showUnreadDot {
                Circle()
                    .fill(DSColor.kapok)
                    .frame(width: 8, height: 8)
                    .offset(x: 2, y: -2)
            }
        }
        .accessibilityHidden(true)
    }
}

struct MessagesSectionHeader<Accessory: View>: View {
    let title: String
    let accessibilityIdentifier: String
    private let accessory: Accessory

    init(
        title: String,
        accessibilityIdentifier: String,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.title = title
        self.accessibilityIdentifier = accessibilityIdentifier
        self.accessory = accessory()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
            Text(title)
                .font(DSTypography.sectionTitleSerif)
                .foregroundStyle(DSColor.title)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(accessibilityIdentifier)

            Spacer(minLength: DSSpacing.xs)

            accessory
        }
        .padding(.top, DSSpacing.xs)
    }
}

struct MessagesNewsRow: View {
    let item: NewsItem

    var body: some View {
        DSHairlineRow {
            HStack(alignment: .top, spacing: DSSpacing.sm) {
                MessagesAvatarChip(
                    systemImage: "newspaper",
                    tint: DSColor.primaryInk,
                    background: DSColor.primarySoft
                )
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                        Text(item.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(DSColor.title)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(item.publishDate)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(DSColor.subtitle)
                            .fixedSize()
                    }
                    Text(item.content)
                        .font(.caption)
                        .foregroundStyle(DSColor.subtitle)
                        .lineLimit(2)
                    Text(item.sourceTitle)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(DSColor.primary)
                }
            }
        }
    }
}

struct MessagesSystemNoticeRow: View {
    let item: AppNotificationItem

    var body: some View {
        DSHairlineRow {
            HStack(alignment: .top, spacing: DSSpacing.sm) {
                MessagesAvatarChip(
                    systemImage: "bell",
                    tint: DSColor.warning,
                    background: DSColor.warningSoft
                )
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                        Text(item.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(DSColor.title)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(item.createdAt)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(DSColor.subtitle)
                            .fixedSize()
                    }
                    Text(item.message)
                        .font(.caption)
                        .foregroundStyle(DSColor.subtitle)
                        .lineLimit(2)
                }
            }
        }
    }
}

struct MessagesInteractionRow: View {
    let item: AppNotificationItem

    var body: some View {
        let iconSpec = NotificationIconSpec.resolve(for: item)
        DSHairlineRow {
            HStack(alignment: .top, spacing: DSSpacing.sm) {
                MessagesAvatarChip(
                    systemImage: iconSpec.systemImage,
                    tint: iconSpec.tint,
                    background: iconSpec.background,
                    showUnreadDot: item.isInteractionItem && !item.isRead
                )

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                        Text(item.title)
                            .font(.subheadline.weight(item.isRead ? .medium : .semibold))
                            .foregroundStyle(DSColor.title)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Text(item.createdAt)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(DSColor.subtitle)
                            .fixedSize()
                    }

                    Text(item.message)
                        .font(.caption)
                        .foregroundStyle(DSColor.subtitle)
                        .lineLimit(2)

                    HStack(spacing: DSSpacing.xs) {
                        if let moduleBadgeText = item.moduleBadgeText {
                            metaTag(title: moduleBadgeText, tint: DSColor.subtitle)
                        }
                        if let actionBadgeText = item.actionBadgeText {
                            metaTag(title: actionBadgeText, tint: DSColor.primary)
                        }
                        if let readBadgeText = item.readBadgeText {
                            metaTag(title: readBadgeText, tint: item.isRead ? DSColor.subtitle : DSColor.kapok)
                        }
                    }
                }
            }
        }
    }

    private func metaTag(title: String, tint: Color) -> some View {
        Text(title)
            .font(.caption2.weight(.medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(tint.opacity(0.11), in: Capsule())
    }
}

private struct NotificationIconSpec {
    let systemImage: String
    let tint: Color
    let background: Color

    static func resolve(for item: AppNotificationItem) -> NotificationIconSpec {
        switch item.destination {
        case .announcement:
            return NotificationIconSpec(systemImage: "bell", tint: DSColor.warning, background: DSColor.warningSoft)
        case .news:
            return NotificationIconSpec(systemImage: "newspaper", tint: DSColor.primaryInk, background: DSColor.primarySoft)
        case .marketplace:
            return NotificationIconSpec(systemImage: "bag", tint: DSColor.warning, background: DSColor.warningSoft)
        case .lostFound:
            return NotificationIconSpec(systemImage: "mappin.and.ellipse", tint: DSColor.warning, background: DSColor.warningSoft)
        case .delivery:
            return NotificationIconSpec(systemImage: "shippingbox", tint: DSColor.primaryInk, background: DSColor.primarySoft)
        case .secret:
            return NotificationIconSpec(systemImage: "bubble.left", tint: DSColor.primaryInk, background: DSColor.primarySoft)
        case .express:
            return NotificationIconSpec(systemImage: "heart.text.square", tint: DSColor.kapok, background: DSColor.kapokSoft)
        case .topic:
            return NotificationIconSpec(systemImage: "text.bubble", tint: DSColor.primaryInk, background: DSColor.primarySoft)
        case .photograph:
            return NotificationIconSpec(systemImage: "camera", tint: DSColor.primaryInk, background: DSColor.primarySoft)
        case .datingCenter:
            return NotificationIconSpec(systemImage: "person.2", tint: DSColor.primaryInk, background: DSColor.primarySoft)
        case nil:
            switch item.category {
            case .system:
                return NotificationIconSpec(systemImage: "bell", tint: DSColor.warning, background: DSColor.warningSoft)
            case .service:
                return NotificationIconSpec(systemImage: "book.closed", tint: DSColor.primaryInk, background: DSColor.primarySoft)
            case .comment, .like, .interaction:
                return NotificationIconSpec(systemImage: "person", tint: DSColor.primaryInk, background: DSColor.primarySoft)
            case .all:
                return NotificationIconSpec(systemImage: "bell", tint: DSColor.subtitle, background: DSColor.surface)
            }
        }
    }
}
