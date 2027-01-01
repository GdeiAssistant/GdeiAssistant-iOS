import Observation
import SwiftUI

/// Title and scenery of the current page, declared once by `dsPage(title:scene:)`.
nonisolated struct DSPageInfo {
    var title = ""
    var scene = DSPageScene.plain
}

private nonisolated struct DSPageInfoKey: EnvironmentKey {
    static let defaultValue = DSPageInfo()
}

extension EnvironmentValues {
    var dsPageInfo: DSPageInfo {
        get { self[DSPageInfoKey.self] }
        set { self[DSPageInfoKey.self] = newValue }
    }
}

/// Decides whether the navigation bar repeats the title of the page header.
@Observable
final class DSPageChrome {
    private(set) var showsBarTitle = true
    @ObservationIgnored var barBottom: CGFloat = 0
    @ObservationIgnored private var titleBottom: CGFloat = .infinity
    /// Loading and loaded states each bring a header, and both exist while one replaces the other.
    @ObservationIgnored private var headerCount = 0

    // No actor-bound cleanup; see AppRouter.
    nonisolated deinit {}

    func headerAppeared() {
        headerCount += 1
        update()
    }

    func headerDisappeared() {
        headerCount -= 1
        update()
    }

    func titleMoved(bottom: CGFloat) {
        titleBottom = bottom
        update()
    }

    private func update() {
        let shows = headerCount <= 0 || titleBottom <= barBottom
        if shows != showsBarTitle { showsBarTitle = shows }
    }
}

private struct DSBarTitle: View {
    let title: String
    let chrome: DSPageChrome

    var body: some View {
        Text(title)
            .font(DSTypography.barTitle)
            .foregroundStyle(DSColor.title)
            .lineLimit(1)
            .opacity(chrome.showsBarTitle ? 1 : 0)
            .animation(.easeOut(duration: 0.15), value: chrome.showsBarTitle)
            .accessibilityHidden(!chrome.showsBarTitle)
    }
}

private struct DSPageModifier: ViewModifier {
    let info: DSPageInfo
    let reload: (() async -> Void)?
    @State private var chrome = DSPageChrome()

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.frame(in: .global).minY
            } action: { top in
                chrome.barBottom = top
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                DSTranslationNotice()
                    .padding(.horizontal, DSSpacing.lg)
                    .frame(maxWidth: .infinity)
                    .background(info.scene.sky)
            }
            .pageTranslation(reload: reload)
            .environment(chrome)
            .environment(\.dsPageInfo, info)
            .background(DSColor.background.ignoresSafeArea())
            .navigationTitle(info.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    DSBarTitle(title: info.title, chrome: chrome)
                }
            }
            .toolbarBackground(info.scene.sky, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }
}

extension View {
    /// Page chrome: one title, one landmark, and a navigation bar in the colour of the sky.
    /// The bar shows the title only while no `DSPageHeader` shows it.
    /// Pages with texts that the server translates pass `reload`, see `pageTranslation(reload:)`.
    func dsPage(title: String, scene: DSPageScene, reload: (() async -> Void)? = nil) -> some View {
        modifier(DSPageModifier(info: DSPageInfo(title: title, scene: scene), reload: reload))
    }
}

/// Page title under a pale sky with the landmark of the page on the horizon. First item of the
/// scroll content; the sky reaches both screen edges whatever the padding around it.
struct DSPageHeader<Accessory: View>: View {
    private let subtitle: String?
    private let accessory: Accessory

    @Environment(\.dsPageInfo) private var page
    @Environment(DSPageChrome.self) private var chrome: DSPageChrome?
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 30

    init(subtitle: String? = nil, @ViewBuilder accessory: () -> Accessory) {
        self.subtitle = subtitle
        self.accessory = accessory()
    }

    var body: some View {
        let landmark = page.scene.landmark
        // The text column stops before the landmark.
        let reserved = landmark.map { max($0.size.width + $0.trailingInset - DSSpacing.sm, 0) } ?? 0

        VStack(alignment: .leading, spacing: 4) {
            Text(page.title)
                .font(DSTypography.serif(titleSize))
                .foregroundStyle(DSColor.title)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.frame(in: .global).maxY
                } action: { bottom in
                    chrome?.titleMoved(bottom: bottom)
                }

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(DSColor.subtitle)
                    .fixedSize(horizontal: false, vertical: true)
            }

            accessory
        }
        .padding(.trailing, reserved)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, minHeight: landmark.map { max($0.size.height + 6, 96) } ?? 64, alignment: .leading)
        .background(alignment: .bottom) {
            DSPageSky(scene: page.scene)
                .containerRelativeFrame(.horizontal)
        }
        .padding(.bottom, DSSpacing.xs)
        .onAppear { chrome?.headerAppeared() }
        .onDisappear { chrome?.headerDisappeared() }
    }
}

extension DSPageHeader where Accessory == EmptyView {
    init(subtitle: String? = nil) {
        self.init(subtitle: subtitle) { EmptyView() }
    }
}

/// Sky, two ridges, horizon and landmark. Decorative.
private struct DSPageSky: View {
    let scene: DSPageScene

    var body: some View {
        LinearGradient(
            stops: [.init(color: scene.sky, location: 0), .init(color: DSColor.background, location: 0.94)],
            startPoint: .top,
            endPoint: .bottom
        )
        .overlay(alignment: .bottom) {
            ZStack {
                DSRidge(isNear: false).fill(fading(scene.farHill))
                DSRidge(isNear: true).fill(fading(scene.nearHill))
            }
            .frame(height: 86)
        }
        .overlay(alignment: .bottom) {
            DSHairlineDivider(color: DSColor.border)
        }
        .overlay(alignment: .bottomTrailing) {
            if let landmark = scene.landmark {
                Image(landmark.assetName)
                    .resizable()
                    .frame(width: landmark.size.width, height: landmark.size.height)
                    .padding(.trailing, landmark.trailingInset)
            }
        }
        .dsSkyAbove(scene.sky)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The ridges fade out towards the title, so they never run behind the text.
    private func fading(_ color: Color) -> LinearGradient {
        LinearGradient(
            stops: [.init(color: color.opacity(0), location: 0.17), .init(color: color, location: 0.69)],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}

private struct DSRidge: Shape {
    let isNear: Bool

    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x / 750 * rect.width, y: rect.minY + y / 170 * rect.height)
        }
        var path = Path()
        if isNear {
            path.move(to: point(170, 170))
            path.addCurve(to: point(470, 132), control1: point(270, 128), control2: point(380, 118))
            path.addCurve(to: point(750, 110), control1: point(560, 146), control2: point(640, 88))
        } else {
            path.move(to: point(0, 170))
            path.addCurve(to: point(330, 86), control1: point(120, 108), control2: point(230, 66))
            path.addCurve(to: point(600, 28), control1: point(430, 106), control2: point(520, 40))
            path.addCurve(to: point(750, 36), control1: point(680, 16), control2: point(700, 58))
        }
        path.addLine(to: point(750, 170))
        path.closeSubpath()
        return path
    }
}

extension View {
    /// Continues the sky upwards, behind the bars and into the pull-to-refresh area.
    func dsSkyAbove(_ color: Color) -> some View {
        background(alignment: .top) {
            Rectangle()
                .fill(color)
                .frame(height: 800)
                .offset(y: -800)
        }
    }
}

/// A page that is only a header and one column of content.
struct DSScrollPage<Content: View>: View {
    private let subtitle: String?
    private let content: Content

    init(subtitle: String? = nil, @ViewBuilder content: () -> Content) {
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(subtitle: subtitle)
                content
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.bottom, DSSpacing.xxl)
        }
    }
}
