import SwiftUI
import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class DSPageSceneTests: XCTestCase {
    func testEveryCommunityModuleHasItsOwnLandmarkAndColour() {
        let modules: [DSPageScene] = [
            .marketplace, .delivery, .lostFound, .secret, .express, .topic, .photograph, .dating
        ]
        XCTAssertEqual(Set(modules.compactMap(\.landmark)).count, modules.count)
        XCTAssertEqual(Set(modules.map(\.tintHex)).count, modules.count)
    }

    func testOnlyThePlainSceneHasNoLandmark() {
        XCTAssertEqual(DSPageScene.allCases.filter { $0.landmark == nil }, [.plain])
    }

    func testSceneryExistsInTheBundle() {
        var names = DSLandmark.allCases.map(\.assetName) + ["street-line", "avatar-default"]
        for time in [DSSceneTime.followsAppearance, .dusk] {
            names += ["street", "temple", "rams", "tower"].map(time.asset)
        }
        for name in names {
            XCTAssertNotNil(UIImage(named: name), name)
        }
    }

    func testDuskSkyCarriesABlackAndAWhiteStatusBar() {
        var (red, green, blue): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
        UIColor(DSSceneTime.dusk.sky[0]).getRed(&red, green: &green, blue: &blue, alpha: nil)
        let linear = [red, green, blue].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        let luminance = 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        XCTAssertGreaterThanOrEqual((luminance + 0.05) / 0.05, 4.5, "Black text")
        XCTAssertGreaterThanOrEqual(1.05 / (luminance + 0.05), 4.5, "White text")
    }

    func testBarTitleReplacesTheHeaderOnlyOnceItHasScrolledAway() {
        let chrome = DSPageChrome()
        chrome.barBottom = 100
        XCTAssertTrue(chrome.showsBarTitle, "A page without a header shows its title in the bar")

        chrome.headerAppeared()
        chrome.titleMoved(bottom: 160)
        XCTAssertFalse(chrome.showsBarTitle)

        chrome.titleMoved(bottom: 90)
        XCTAssertTrue(chrome.showsBarTitle)

        chrome.titleMoved(bottom: 160)
        XCTAssertFalse(chrome.showsBarTitle)

        // The loaded page replaces the loading page: its header appears first.
        chrome.headerAppeared()
        chrome.headerDisappeared()
        XCTAssertFalse(chrome.showsBarTitle)
        chrome.headerDisappeared()
        XCTAssertTrue(chrome.showsBarTitle)
    }

    func testTodayCardShowsTheNextClassAndItsRoom() throws {
        let courses = [("a", "数据结构", 3), ("b", "大学英语", 7)].map { id, name, section in
            CourseItem(
                id: id, courseName: name, teacherName: "陈老师", location: "教学楼 D202",
                dayOfWeek: 1, startSection: section, endSection: section + 1, weekIndices: [6]
            )
        }
        let card = HomeTodayCourseCard(
            showsSkeleton: false, loadFailed: false, weekUnknown: false,
            selection: .fallbackFirst(course: courses[0], remaining: [courses[1]]),
            onOpenSchedule: {}, onRetry: {}
        )
        let renderer = ImageRenderer(content: card.frame(width: 362).padding().background(DSColor.background))
        renderer.scale = 3
        let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
        attachment.name = "component-today-card"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testDisplayFontIsBundled() {
        XCTAssertNotNil(UIFont(name: DSTypography.displayFontName, size: 20))
    }

    func testSharedComponentsRender() {
        XCTAssertNotNil(ImageRenderer(content: DSLandscape().frame(width: 390, height: 340)).uiImage)
        XCTAssertNotNil(ImageRenderer(content: DSLandscape(time: .dusk).frame(width: 1024, height: 340)).uiImage)
        XCTAssertNotNil(ImageRenderer(content: DSWeekRuler(week: 6, weeks: 20).frame(width: 190)).uiImage)
        XCTAssertNotNil(ImageRenderer(content: DSNotchedCard { Text("Card") }.frame(width: 320)).uiImage)
        XCTAssertNotNil(ImageRenderer(content: DSErrorStateView(message: "Failed").frame(width: 320)).uiImage)
    }
}
