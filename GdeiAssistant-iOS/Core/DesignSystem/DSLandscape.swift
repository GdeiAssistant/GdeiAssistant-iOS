import SwiftUI

/// Time of day of the full scenery. Home follows the appearance; the sign-in page is always at dusk.
enum DSSceneTime {
    case followsAppearance
    case dusk

    var sky: [Color] {
        switch self {
        case .followsAppearance:
            return [
                Color(dsLight: 0xBFDCDD, dark: 0x0B1A28),
                Color(dsLight: 0xDCEAE4, dark: 0x15303F),
                Color(dsLight: 0xFBE3CD, dark: 0x2B4C5A)
            ]
        case .dusk:
            // Brighter than on the web: the status bar is black in light appearance and white in
            // dark, and both must read on this blue.
            return [fixed(0x497B9E), fixed(0xB97E7C), fixed(0xF8C48B)]
        }
    }

    /// How far down the first sky colour stays flat. At dusk the brand text sits on it.
    var skyHold: CGFloat { self == .dusk ? 0.25 : 0 }

    var sun: Color { colour(day: 0xFFF6E4, night: 0xF3E8C8, dusk: 0xFFE3AE) }
    var farHill: Color { colour(day: 0xBCD6D3, night: 0x1B3A48, dusk: 0x8D7683) }
    var nearHill: Color { colour(day: 0xA3C6C3, night: 0x16303D, dusk: 0x6E6A80) }
    var water: Color { colour(day: 0xA9CDCC, night: 0x122A39, dusk: 0x6E7F92) }
    var ripple: Color { colour(day: 0xD3E7E3, night: 0x2C5262, dusk: 0xE8B48F) }

    func asset(_ name: String) -> String {
        self == .dusk ? "scene-\(name)-dusk" : "scene-\(name)"
    }

    private func colour(day: UInt, night: UInt, dusk: UInt) -> Color {
        self == .dusk ? fixed(dusk) : Color(dsLight: day, dark: night)
    }

    private func fixed(_ hex: UInt) -> Color {
        Color(dsLight: hex, dark: hex)
    }
}

/// Old town by the water: temple and arcades in front, the tower and the rams far behind.
/// Decorative. Wider windows keep the size of the houses and repeat the street.
struct DSLandscape: View {
    /// Space the town and the water take at the foot; keep text above it.
    static let townHeight: CGFloat = 196

    var time: DSSceneTime = .followsAppearance

    private static let shore: CGFloat = 105
    private static let waterHeight: CGFloat = 50

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let sky = time.sky
            ZStack(alignment: .bottom) {
                LinearGradient(
                    stops: [
                        .init(color: sky[0], location: time.skyHold),
                        .init(color: sky[1], location: 0.55),
                        .init(color: sky[2], location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                far(width: width)
                VStack(spacing: 0) {
                    town(width: width)
                    water(width: width)
                }
            }
            .frame(width: width, height: proxy.size.height)
            .clipped()
        }
        .dsSkyAbove(time.sky[0])
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func far(width: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            Circle()
                .fill(time.sun)
                .frame(width: 54, height: 54)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, width * 0.21)
                .offset(y: -198)

            ZStack {
                DSHillRange(isNear: false).fill(time.farHill)
                DSHillRange(isNear: true).fill(time.nearHill)
            }
            .frame(height: 122)
            .offset(y: -Self.waterHeight)

            Image(time.asset("rams"))
                .resizable()
                .frame(width: 71, height: 72)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 4)
                .offset(y: -133)

            Image(time.asset("tower"))
                .resizable()
                .frame(width: 52, height: 206)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 20)
                .offset(y: -Self.waterHeight)
        }
        .frame(width: width)
    }

    private func town(width: CGFloat) -> some View {
        let streetWidth: CGFloat = 407
        let templeWidth: CGFloat = 141
        return ZStack(alignment: .bottomLeading) {
            HStack(spacing: 0) {
                ForEach(0..<max(Int((width / streetWidth).rounded(.up)), 1), id: \.self) { _ in
                    Image(time.asset("street"))
                        .resizable()
                        .frame(width: streetWidth, height: 90)
                }
            }
            .frame(width: width, alignment: .leading)
            .clipped()

            Image(time.asset("temple"))
                .resizable()
                .frame(width: templeWidth, height: Self.shore)
                .offset(x: (width - templeWidth) * 0.42)
        }
        .frame(width: width, height: Self.shore, alignment: .bottomLeading)
    }

    private func water(width: CGFloat) -> some View {
        time.water
            .overlay(alignment: .top) {
                town(width: width)
                    .scaleEffect(x: 1, y: -1)
                    .compositingGroup()
                    .opacity(0.4)
            }
            .overlay { ripples }
            // The reflection dissolves into the page.
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: DSColor.background.opacity(0), location: 0.2),
                        .init(color: DSColor.background, location: 0.94)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(width: width, height: Self.waterHeight)
            .clipped()
    }

    private var ripples: some View {
        let colour = time.ripple.opacity(0.75)
        return Canvas { context, size in
            let unit: CGFloat = 0.52
            let rows: [(x: CGFloat, y: CGFloat, length: CGFloat)] = [
                (20, 8, 118), (214, 8, 74), (96, 21, 92), (262, 21, 60),
                (8, 35, 70), (150, 35, 128), (72, 50, 104), (236, 50, 88)
            ]
            var path = Path()
            for left in stride(from: CGFloat(0), to: size.width, by: 340 * unit) {
                for row in rows {
                    let start = CGPoint(x: left + row.x * unit, y: row.y * unit * 1.5)
                    path.move(to: start)
                    path.addLine(to: CGPoint(x: start.x + row.length * unit, y: start.y))
                }
            }
            context.stroke(path, with: .color(colour), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
        }
    }
}

private struct DSHillRange: Shape {
    let isNear: Bool

    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x / 750 * rect.width, y: rect.minY + y / 200 * rect.height)
        }
        var path = Path()
        if isNear {
            path.move(to: point(0, 160))
            path.addCurve(to: point(302, 146), control1: point(78, 120), control2: point(188, 170))
            path.addCurve(to: point(750, 150), control1: point(416, 122), control2: point(526, 108))
        } else {
            path.move(to: point(0, 120))
            path.addCurve(to: point(260, 90), control1: point(90, 20), control2: point(172, 10))
            path.addCurve(to: point(542, 74), control1: point(348, 170), control2: point(453, 130))
            path.addCurve(to: point(750, 92), control1: point(631, 18), control2: point(693, 40))
        }
        path.addLine(to: point(750, 200))
        path.addLine(to: point(0, 200))
        path.closeSubpath()
        return path
    }
}
