import SwiftUI

struct DSErrorStateView: View {
    let message: String
    var retryAction: (() -> Void)?

    var body: some View {
        let unavailable = message == localizedString("school.featureUnavailable")
        let action = unavailable ? nil : retryAction
        DSEmptyStateView(
            category: unavailable ? .study : .error,
            title: unavailable ? localizedString("school.unavailableTitle") : localizedString("common.error"),
            message: message,
            actionTitle: action == nil ? nil : localizedString("common.retry"),
            actionIcon: "arrow.clockwise",
            action: action
        )
    }
}
