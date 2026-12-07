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
    func testKnockoutDateSeasonWindow() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!

        func date(_ month: Int, _ day: Int) -> Date {
            calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: 12))!
        }

        XCTAssertEqual(DSKnockoutDate.motif(for: date(1, 31), calendar: calendar), .qilou)
        XCTAssertEqual(DSKnockoutDate.motif(for: date(2, 1), calendar: calendar), .kapok)
        XCTAssertEqual(DSKnockoutDate.motif(for: date(3, 31), calendar: calendar), .kapok)
        XCTAssertEqual(DSKnockoutDate.motif(for: date(4, 1), calendar: calendar), .qilou)
        XCTAssertEqual(DSSeason.knockoutDateMotif(for: date(1, 31), calendar: calendar), .qilou)
        XCTAssertEqual(DSSeason.knockoutDateMotif(for: date(2, 1), calendar: calendar), .kapok)
        XCTAssertEqual(DSSeason.knockoutDateMotif(for: date(3, 31), calendar: calendar), .kapok)
        XCTAssertEqual(DSSeason.knockoutDateMotif(for: date(4, 1), calendar: calendar), .qilou)

        XCTAssertEqual(DSKnockoutDate.dayText(for: date(12, 7), calendar: calendar), "07")
        XCTAssertEqual(DSKnockoutDate.dayText(for: date(3, 31), calendar: calendar), "31")
    }

    @MainActor
    func testV4DesignComponentsRender() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let sampleDate = calendar.date(from: DateComponents(year: 2027, month: 12, day: 7, hour: 8))!

        XCTAssertNotNil(ImageRenderer(content: DSKnockoutDate(date: sampleDate, calendar: calendar)).uiImage)
        XCTAssertNotNil(ImageRenderer(content: DSRoomSeal(code: "A301")).uiImage)
        XCTAssertNotNil(ImageRenderer(content: DSSectionTitle(title: "待办事项", detail: "3 项")).uiImage)
        XCTAssertNotNil(ImageRenderer(content: DSFlatCard { Text("Card") }.frame(width: 320)).uiImage)
        XCTAssertNotNil(ImageRenderer(content: DSAppIconMark()).uiImage)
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
