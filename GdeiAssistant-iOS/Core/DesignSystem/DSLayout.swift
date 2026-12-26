import SwiftUI

enum DSSpacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

/// Two radii for the whole app: cards and controls. Only avatars, dots and the publish button are round.
enum DSRadius {
    static let card: CGFloat = GeneratedDesignTokens.cardRadius
    static let control: CGFloat = 6

    static var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: card, style: .continuous)
    }

    static var controlShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: control, style: .continuous)
    }
}

/// Heavy serif for titles and key numbers, system sans for everything else.
enum DSTypography {
    /// Noto Serif SC Black; see Tools/build_display_font.py. Other scripts fall back to the system font.
    static let displayFontName = "NotoSerifSC-Black"

    static let title2Serif = Font.custom(displayFontName, size: 22, relativeTo: .title2)
    static let title3Serif = Font.custom(displayFontName, size: 20, relativeTo: .title3)
    static let headlineSerif = Font.custom(displayFontName, size: 17, relativeTo: .headline)
    static let barTitle = headlineSerif

    /// Display font at a point size that the caller has already scaled.
    static func serif(_ size: CGFloat) -> Font {
        .custom(displayFontName, fixedSize: size)
    }

    /// Equal-width digits for grades, balances, room codes and counts.
    static func keyNumberSerif(_ size: CGFloat) -> Font {
        serif(size).monospacedDigit()
    }
}

enum DSMotion {
    static let press: Animation = .easeOut(duration: 0.12)
}

extension View {
    func dsScreenBackground() -> some View {
        background(DSColor.background.ignoresSafeArea())
    }

    func dsListBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(DSColor.background.ignoresSafeArea())
    }

    func dsHairlineBorder(
        _ cornerRadius: CGFloat = DSRadius.card,
        color: Color = DSColor.border,
        lineWidth: CGFloat = 1
    ) -> some View {
        overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(color, lineWidth: lineWidth)
        )
    }
}
