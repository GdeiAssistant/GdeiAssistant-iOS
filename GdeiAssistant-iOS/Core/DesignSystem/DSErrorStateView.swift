import SwiftUI

struct DSErrorStateView: View {
    let message: String
    var retryAction: (() -> Void)?

    var body: some View {
        DSEmptyStateView(
            category: .error,
            title: localizedString("common.error"),
            message: message,
            actionTitle: retryAction == nil ? nil : localizedString("common.retry"),
            actionIcon: "arrow.clockwise",
            action: retryAction
        )
    }
}
