import SwiftUI

/// Lingnan line-art motifs. Each case maps to a template-rendered SVG in `Assets.xcassets/Motifs`.
enum DSMotif: String, CaseIterable {
    case rams
    case qilou
    case frangipani
    case tower
    case chenjiaci
    case diaolou
    case lion
    case kapok
    case skyline
    case skylineKapok = "skyline-kapok"

    var assetName: String { "motif-\(rawValue)" }
}

/// Empty-state categories and the motif each one draws.
enum DSEmptyCategory: CaseIterable {
    case study
    case life
    case community
    case messages
    case noResults
    case error
    case done

    var motif: DSMotif {
        switch self {
        case .study: return .rams
        case .life: return .qilou
        case .community: return .frangipani
        case .messages: return .tower
        case .noResults: return .chenjiaci
        case .error: return .diaolou
        case .done: return .lion
        }
    }

    /// Display size inside the 200x170 spot, matching the web motif sizes.
    var motifSize: CGSize {
        switch self {
        case .study: return CGSize(width: 104, height: 105)
        case .life: return CGSize(width: 148, height: 93)
        case .community: return CGSize(width: 110, height: 104)
        case .messages: return CGSize(width: 40, height: 150)
        case .noResults: return CGSize(width: 150, height: 111)
        case .error: return CGSize(width: 70, height: 138)
        case .done: return CGSize(width: 104, height: 120)
        }
    }
}

/// The kapok accent is shown from 1 Feb to 31 Mar inclusive.
enum DSSeason {
    static func isKapokSeason(_ date: Date = Date(), calendar: Calendar = .current) -> Bool {
        let month = calendar.component(.month, from: date)
        return month == 2 || month == 3
    }

    /// Motif revealed inside the home knockout date: kapok in Feb–Mar, qilou all year.
    static func knockoutDateMotif(for date: Date = Date(), calendar: Calendar = .current) -> DSMotif {
        isKapokSeason(date, calendar: calendar) ? .kapok : .qilou
    }
}

private extension Color {
    init(rgb: UInt32) {
        self.init(
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }
}

struct DSMotifImage: View {
    let motif: DSMotif

    var body: some View {
        Image(motif.assetName)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
    }
}

/// Qilou-arch shape from the shared design (path `M20 170V80a80 70 0 01160 0v90z` in a 200x170 box).
private struct DSArchShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 200
        let sy = rect.height / 170
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        let k: CGFloat = 0.5523
        var path = Path()
        path.move(to: point(20, 170))
        path.addLine(to: point(20, 80))
        path.addCurve(to: point(100, 10), control1: point(20, 80 - 70 * k), control2: point(100 - 80 * k, 10))
        path.addCurve(to: point(180, 80), control1: point(100 + 80 * k, 10), control2: point(180, 80 - 70 * k))
        path.addLine(to: point(180, 170))
        path.closeSubpath()
        return path
    }
}

/// Soft arch with the category motif on top. Decorative: hidden from accessibility.
struct DSMotifSpot: View {
    let category: DSEmptyCategory
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let size = category.motifSize
        ZStack(alignment: .bottom) {
            DSArchShape()
                .fill(DSColor.illustration.opacity(colorScheme == .dark ? 0.12 : 0.13))
            DSMotifImage(motif: category.motif)
                .foregroundStyle(DSColor.illustration)
                .opacity(0.85)
                .frame(width: size.width, height: size.height)
                .padding(.bottom, 12)
        }
        .frame(width: 200, height: 170)
        .accessibilityHidden(true)
    }
}

/// Faint skyline for the login background, bleeding off the bottom edge.
/// Never hit-tests and is hidden from accessibility.
struct DSLoginSkyline: View {
    @Environment(\.colorScheme) private var colorScheme

    private var lineColor: Color { colorScheme == .dark ? Color(rgb: 0x3E5A4A) : Color(rgb: 0x9DB8A6) }
    private var kapokColor: Color { colorScheme == .dark ? Color(rgb: 0x7A4436) : Color(rgb: 0xE2A493) }

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width * 1.16, 420)
            let height = width * 88 / 360
            ZStack {
                DSMotifImage(motif: .skyline).foregroundStyle(lineColor)
                DSMotifImage(motif: .skylineKapok).foregroundStyle(kapokColor)
            }
            .opacity(0.9)
            .frame(width: width, height: height)
            .position(x: proxy.size.width / 2, y: proxy.size.height - height / 2 + 10)
        }
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Spring kapok sprig for a card's top-right corner. Attach with `.overlay(alignment: .topTrailing)`
/// and clip the card; renders nothing outside the 1 Feb to 31 Mar window.
struct DSSeasonalAccent: View {
    var now: Date = Date()
    var calendar: Calendar = .current
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if DSSeason.isKapokSeason(now, calendar: calendar) {
            DSMotifImage(motif: .kapok)
                .foregroundStyle(DSColor.kapok)
                .opacity(colorScheme == .dark ? 0.2 : 0.16)
                .frame(width: 184, height: 184)
                .offset(x: 32, y: -32)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
