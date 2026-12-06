import SwiftUI

struct DSEmptyStateView: View {
    var icon: String = "tray"
    var category: DSEmptyCategory? = nil
    var title: String
    var message: String
    var actionTitle: String? = nil
    var actionIcon: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        if let category {
            motifBody(category)
        } else {
            iconBody
        }
    }

    private var iconBody: some View {
        ContentUnavailableView {
            Label(title, systemImage: icon)
        } description: {
            Text(message)
        } actions: {
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.bordered)
                    .tint(DSColor.primary)
            }
        }
        .symbolRenderingMode(.hierarchical)
        .foregroundStyle(DSColor.title, DSColor.primary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func motifBody(_ category: DSEmptyCategory) -> some View {
        VStack(spacing: DSSpacing.sm) {
            DSMotifSpot(category: category)

            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(DSColor.title)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(DSColor.subtitle)
                .multilineTextAlignment(.center)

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
            }
        }
        .padding(.horizontal, DSSpacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
