import SwiftUI
import XCTest
@testable import GdeiAssistant_iOS

final class DSMotifTests: XCTestCase {
    func testCategoryMapsToMotif() {
        XCTAssertEqual(DSEmptyCategory.study.motif, .rams)
        XCTAssertEqual(DSEmptyCategory.life.motif, .qilou)
        XCTAssertEqual(DSEmptyCategory.community.motif, .frangipani)
        XCTAssertEqual(DSEmptyCategory.messages.motif, .tower)
        XCTAssertEqual(DSEmptyCategory.noResults.motif, .chenjiaci)
        XCTAssertEqual(DSEmptyCategory.error.motif, .diaolou)
        XCTAssertEqual(DSEmptyCategory.done.motif, .lion)
    }

    func testMotifAssetNamesAreUnique() {
        let names = DSMotif.allCases.map(\.assetName)
        XCTAssertEqual(Set(names).count, DSMotif.allCases.count)
        XCTAssertEqual(DSMotif.skylineKapok.assetName, "motif-skyline-kapok")
    }

    func testMotifAssetsExistInBundle() {
        for motif in DSMotif.allCases {
            XCTAssertNotNil(UIImage(named: motif.assetName), motif.assetName)
        }
    }

    func testKapokSeasonWindow() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!

        func date(_ month: Int, _ day: Int) -> Date {
            calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: 12))!
        }

        XCTAssertFalse(DSSeason.isKapokSeason(date(1, 31), calendar: calendar))
        XCTAssertTrue(DSSeason.isKapokSeason(date(2, 1), calendar: calendar))
        XCTAssertTrue(DSSeason.isKapokSeason(date(3, 31), calendar: calendar))
        XCTAssertFalse(DSSeason.isKapokSeason(date(4, 1), calendar: calendar))
    }

    @MainActor
    func testDefaultEmptyStateStillRenders() {
        let view = DSEmptyStateView(title: "Title", message: "Message")
        XCTAssertNil(view.category)
        XCTAssertNotNil(ImageRenderer(content: view.frame(width: 320, height: 480)).uiImage)
    }

    @MainActor
    func testCategorisedStatesRender() {
        for category in DSEmptyCategory.allCases {
            let view = DSEmptyStateView(category: category, title: "Title", message: "Message")
            XCTAssertNotNil(ImageRenderer(content: view.frame(width: 320, height: 480)).uiImage)
        }
        XCTAssertNotNil(ImageRenderer(content: DSErrorStateView(message: "Failed").frame(width: 320, height: 480)).uiImage)
    }
}
