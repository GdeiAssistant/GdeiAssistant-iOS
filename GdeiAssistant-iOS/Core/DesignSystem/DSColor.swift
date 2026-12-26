import SwiftUI
import UIKit

extension UIColor {
    convenience init(dsHex value: UInt, alpha: CGFloat = 1.0) {
        self.init(
            red: CGFloat((value >> 16) & 0xFF) / 255.0,
            green: CGFloat((value >> 8) & 0xFF) / 255.0,
            blue: CGFloat(value & 0xFF) / 255.0,
            alpha: alpha
        )
    }

    convenience init(dsLight: UInt, dark dsDark: UInt) {
        self.init { trait in
            let value = trait.userInterfaceStyle == .dark ? dsDark : dsLight
            return UIColor(dsHex: value)
        }
    }
}

extension Color {
    init(dsLight: UInt, dark dsDark: UInt) {
        self.init(UIColor(dsLight: dsLight, dark: dsDark))
    }
}

/// Roles of the generated palette shared by every client.
enum DSColor {
    static let primary = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.primary)
            : UIColor(GeneratedDesignTokens.Light.primary)
    })

    static let primarySoft = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.primarySoft)
            : UIColor(GeneratedDesignTokens.Light.primarySoft)
    })

    static let primaryInk = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.primaryInk)
            : UIColor(GeneratedDesignTokens.Light.primaryInk)
    })

    static let onPrimary = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.onPrimary)
            : UIColor(GeneratedDesignTokens.Light.onPrimary)
    })

    static let band = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.band)
            : UIColor(GeneratedDesignTokens.Light.band)
    })

    static let onBand = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.onBand)
            : UIColor(GeneratedDesignTokens.Light.onBand)
    })

    static let onBandMuted = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.onBandMuted)
            : UIColor(GeneratedDesignTokens.Light.onBandMuted)
    })

    static let kapok = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.kapok)
            : UIColor(GeneratedDesignTokens.Light.kapok)
    })

    static let kapokInk = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.kapokInk)
            : UIColor(GeneratedDesignTokens.Light.kapokInk)
    })

    static let background = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.bg)
            : UIColor(GeneratedDesignTokens.Light.bg)
    })

    static let surface = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.surface)
            : UIColor(GeneratedDesignTokens.Light.surface)
    })

    static let surfaceSubtle = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.surfaceSunken)
            : UIColor(GeneratedDesignTokens.Light.surfaceSunken)
    })

    static let surfaceRaised = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.surfaceElevated)
            : UIColor(GeneratedDesignTokens.Light.surfaceElevated)
    })

    static let fieldBackground = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.surfaceSunken)
            : UIColor(GeneratedDesignTokens.Light.surfaceSunken)
    })

    static let title = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.text1)
            : UIColor(GeneratedDesignTokens.Light.text1)
    })

    static let subtitle = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.text2)
            : UIColor(GeneratedDesignTokens.Light.text2)
    })

    static let tertiaryText = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.text3)
            : UIColor(GeneratedDesignTokens.Light.text3)
    })

    static let border = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.border)
            : UIColor(GeneratedDesignTokens.Light.border)
    })

    static let divider = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.divider)
            : UIColor(GeneratedDesignTokens.Light.divider)
    })

    /// Blends two dynamic colors in the current trait collection.
    /// `ratio` is the amount of `other` mixed into `first` (0...1); `darkRatio` replaces it at night.
    static func mix(_ first: Color, with other: Color, ratio: CGFloat, darkRatio: CGFloat? = nil) -> Color {
        let lightAmount = min(max(ratio, 0), 1)
        let darkAmount = min(max(darkRatio ?? ratio, 0), 1)
        return Color(UIColor { trait in
            let clamped = trait.userInterfaceStyle == .dark ? darkAmount : lightAmount
            let firstColor = UIColor(first).resolvedColor(with: trait)
            let otherColor = UIColor(other).resolvedColor(with: trait)
            var firstRed: CGFloat = 0
            var firstGreen: CGFloat = 0
            var firstBlue: CGFloat = 0
            var firstAlpha: CGFloat = 0
            var otherRed: CGFloat = 0
            var otherGreen: CGFloat = 0
            var otherBlue: CGFloat = 0
            var otherAlpha: CGFloat = 0
            guard firstColor.getRed(&firstRed, green: &firstGreen, blue: &firstBlue, alpha: &firstAlpha),
                  otherColor.getRed(&otherRed, green: &otherGreen, blue: &otherBlue, alpha: &otherAlpha) else {
                return firstColor
            }
            return UIColor(
                red: firstRed + (otherRed - firstRed) * clamped,
                green: firstGreen + (otherGreen - firstGreen) * clamped,
                blue: firstBlue + (otherBlue - firstBlue) * clamped,
                alpha: firstAlpha + (otherAlpha - firstAlpha) * clamped
            )
        })
    }

    static let danger = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.danger)
            : UIColor(GeneratedDesignTokens.Light.danger)
    })

    static let warning = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.warning)
            : UIColor(GeneratedDesignTokens.Light.warning)
    })

    static let warningSoft = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.warningSoft)
            : UIColor(GeneratedDesignTokens.Light.warningSoft)
    })

    static let kapokSoft = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(GeneratedDesignTokens.Dark.dangerSoft)
            : UIColor(GeneratedDesignTokens.Light.dangerSoft)
    })

    struct CoursePalette {
        let background: Color
        let ink: Color
        let stripe: Color
    }

    static func coursePalette(for index: Int) -> CoursePalette {
        let bucket = ((index % 8) + 8) % 8
        let light: (Color, Color, Color)
        let dark: (Color, Color, Color)
        switch bucket {
        case 0:
            light = (GeneratedDesignTokens.Light.course1Bg, GeneratedDesignTokens.Light.course1Ink, GeneratedDesignTokens.Light.course1Stripe)
            dark = (GeneratedDesignTokens.Dark.course1Bg, GeneratedDesignTokens.Dark.course1Ink, GeneratedDesignTokens.Dark.course1Stripe)
        case 1:
            light = (GeneratedDesignTokens.Light.course3Bg, GeneratedDesignTokens.Light.course3Ink, GeneratedDesignTokens.Light.course3Stripe)
            dark = (GeneratedDesignTokens.Dark.course3Bg, GeneratedDesignTokens.Dark.course3Ink, GeneratedDesignTokens.Dark.course3Stripe)
        case 2:
            light = (GeneratedDesignTokens.Light.course6Bg, GeneratedDesignTokens.Light.course6Ink, GeneratedDesignTokens.Light.course6Stripe)
            dark = (GeneratedDesignTokens.Dark.course6Bg, GeneratedDesignTokens.Dark.course6Ink, GeneratedDesignTokens.Dark.course6Stripe)
        case 3:
            light = (GeneratedDesignTokens.Light.course2Bg, GeneratedDesignTokens.Light.course2Ink, GeneratedDesignTokens.Light.course2Stripe)
            dark = (GeneratedDesignTokens.Dark.course2Bg, GeneratedDesignTokens.Dark.course2Ink, GeneratedDesignTokens.Dark.course2Stripe)
        case 4:
            light = (GeneratedDesignTokens.Light.course5Bg, GeneratedDesignTokens.Light.course5Ink, GeneratedDesignTokens.Light.course5Stripe)
            dark = (GeneratedDesignTokens.Dark.course5Bg, GeneratedDesignTokens.Dark.course5Ink, GeneratedDesignTokens.Dark.course5Stripe)
        case 5:
            light = (GeneratedDesignTokens.Light.course4Bg, GeneratedDesignTokens.Light.course4Ink, GeneratedDesignTokens.Light.course4Stripe)
            dark = (GeneratedDesignTokens.Dark.course4Bg, GeneratedDesignTokens.Dark.course4Ink, GeneratedDesignTokens.Dark.course4Stripe)
        case 6:
            light = (GeneratedDesignTokens.Light.course7Bg, GeneratedDesignTokens.Light.course7Ink, GeneratedDesignTokens.Light.course7Stripe)
            dark = (GeneratedDesignTokens.Dark.course7Bg, GeneratedDesignTokens.Dark.course7Ink, GeneratedDesignTokens.Dark.course7Stripe)
        default:
            light = (GeneratedDesignTokens.Light.course8Bg, GeneratedDesignTokens.Light.course8Ink, GeneratedDesignTokens.Light.course8Stripe)
            dark = (GeneratedDesignTokens.Dark.course8Bg, GeneratedDesignTokens.Dark.course8Ink, GeneratedDesignTokens.Dark.course8Stripe)
        }
        return CoursePalette(
            background: Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(dark.0) : UIColor(light.0) }),
            ink: Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(dark.1) : UIColor(light.1) }),
            stripe: Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(dark.2) : UIColor(light.2) })
        )
    }
}
