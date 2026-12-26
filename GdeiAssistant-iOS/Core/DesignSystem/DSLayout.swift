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
    static let title2Serif = heavySerif(.title2)
    static let title3Serif = heavySerif(.title3)
    static let headlineSerif = heavySerif(.headline)
    static let barTitle = heavySerif(.headline)

    /// Serif display font (New York with Songti SC) at a scaled point size.
    static func serif(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black, design: .serif)
    }

    /// Equal-width digits for grades, balances, room codes and counts.
    static func keyNumberSerif(_ size: CGFloat) -> Font {
        serif(size).monospacedDigit()
    }

    private static func heavySerif(_ style: Font.TextStyle) -> Font {
        .system(style, design: .serif).weight(.black)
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
