import SwiftUI

/// Badge colours for a charge order's status, shared by the charge and payment screens.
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

    var statusBackground: Color {
        switch normalizedStatus {
        case "PAYMENT_SESSION_CREATED":
            return DSColor.primarySoft
        case "PROCESSING", "CREATED", "MANUAL_REVIEW", "UNKNOWN":
            return DSColor.warningSoft
        case "FAILED":
            return DSColor.kapokSoft
        default:
            return DSColor.surface
        }
    }
}
