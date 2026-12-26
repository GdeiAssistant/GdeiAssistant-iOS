import SwiftUI

/// Text colour for a charge order's status, shared by the charge and payment screens.
extension ChargeOrder {
    var statusTint: Color {
        switch normalizedStatus {
        case "PAYMENT_SESSION_CREATED":
            return DSColor.primaryInk
        case "PROCESSING", "CREATED", "MANUAL_REVIEW", "UNKNOWN":
            return DSColor.warning
        case "FAILED":
            return DSColor.kapok
        default:
            return DSColor.subtitle
        }
    }
}
