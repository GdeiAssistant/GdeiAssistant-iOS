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
        chrome.headerDisappeared()
        XCTAssertTrue(chrome.showsBarTitle)
    }

    func testSharedComponentsRender() {
        XCTAssertNotNil(ImageRenderer(content: DSLandscape().frame(width: 390, height: 340)).uiImage)
        XCTAssertNotNil(ImageRenderer(content: DSLandscape(time: .dusk).frame(width: 1024, height: 340)).uiImage)
        XCTAssertNotNil(ImageRenderer(content: DSWeekRuler(week: 6, weeks: 20).frame(width: 190)).uiImage)
        XCTAssertNotNil(ImageRenderer(content: DSNotchedCard { Text("Card") }.frame(width: 320)).uiImage)
        XCTAssertNotNil(ImageRenderer(content: DSErrorStateView(message: "Failed").frame(width: 320)).uiImage)
    }
}
