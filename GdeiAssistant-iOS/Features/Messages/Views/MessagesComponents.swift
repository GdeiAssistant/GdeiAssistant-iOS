import SwiftUI

/// One entry of a message feed: title and date, two lines of text, and what it belongs to.
struct MessageRow: View {
    let title: String
    let message: String
    let date: String
    var label: String? = nil
    var isUnread = false

    var body: some View {
        DSHairlineRow(verticalPadding: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                    if isUnread {
                        Circle()
                            .fill(DSColor.kapok)
                            .frame(width: 8, height: 8)
                            .accessibilityLabel(localizedString("messages.read.unread"))
                    }
                    Text(title)
                        .font(.body.weight(isUnread ? .semibold : .medium))
                        .foregroundStyle(DSColor.title)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(date)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(DSColor.subtitle)
                        .fixedSize()
                }

                if !message.isEmpty {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .lineLimit(2)
                }

                if let label, !label.isEmpty {
                    Text(label)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(DSColor.primaryInk)
                }
            }
            .multilineTextAlignment(.leading)
        }
    }
}

/// An interaction that opens the post it is about; opening it also marks it read.
struct InteractionMessageLink: View {
    let item: AppNotificationItem
    let school: SchoolAccess
    let onOpen: () async -> Void

    var body: some View {
        Group {
            if item.canNavigate(for: school) {
                NavigationLink {
                    MessageNavigationDestinationView(item: item)
                } label: {
                    row
                }
                .buttonStyle(.plain)
                .simultaneousGesture(TapGesture().onEnded {
                    Task { await onOpen() }
                })
            } else {
                row
            }
        }
        .accessibilityIdentifier("messages.interaction.\(item.id)")
    }

    private var row: some View {
        MessageRow(
            title: item.title,
            message: item.message,
            date: item.createdAt,
            label: [item.moduleBadgeText, item.actionBadgeText].compactMap { $0 }.joined(separator: " · "),
            isUnread: item.isInteractionItem && !item.isRead
        )
    }
}

struct SystemNoticeLink: View {
    let item: AppNotificationItem

    var body: some View {
        NavigationLink {
            AnnouncementDetailView(
                navigationTitleText: localizedString("messages.systemNoticeSection"),
                announcementID: item.targetID ?? item.id,
                fallbackTitle: item.title,
                fallbackContent: item.message,
                fallbackCreatedAt: item.createdAt
            )
        } label: {
            MessageRow(title: item.title, message: item.message, date: item.createdAt)
        }
        .buttonStyle(.plain)
    }
}
