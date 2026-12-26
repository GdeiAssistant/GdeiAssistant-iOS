import SwiftUI

/// Centred note for empty, failed and finished states.
struct DSEmptyStateView: View {
    var title: String
    var message: String
    var actionTitle: String? = nil
    var actionIcon: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: DSSpacing.xs) {
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(DSColor.title)
                .accessibilityAddTraits(.isHeader)

            if !message.isEmpty {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(DSColor.subtitle)
            }

            if let actionTitle, let action {
                Button(action: action) {
                    if let actionIcon {
                        Label(actionTitle, systemImage: actionIcon)
                    } else {
                        Text(actionTitle)
                    }
                }
                .buttonStyle(.bordered)
                .tint(DSColor.primary)
                .padding(.top, DSSpacing.xs)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, DSSpacing.lg)
        .padding(.vertical, DSSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
