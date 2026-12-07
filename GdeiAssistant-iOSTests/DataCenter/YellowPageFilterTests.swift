import XCTest
@testable import GdeiAssistant_iOS

final class YellowPageFilterTests: XCTestCase {
    private func entry(
        _ id: String,
        section: String,
        campus: String = "",
        majorPhone: String = "",
        minorPhone: String = "",
        address: String = "",
        email: String = "",
        website: String = ""
    ) -> YellowPageEntry {
        YellowPageEntry(
            id: id,
            section: section,
            campus: campus,
            majorPhone: majorPhone,
            minorPhone: minorPhone,
            address: address,
            email: email,
            website: website
        )
    }

    private var categories: [YellowPageCategory] {
        [
            YellowPageCategory(id: "teaching", name: "教学单位", items: [
                entry("t1", section: "教务处", campus: "海珠校区", majorPhone: "020-00000001"),
                entry("t2", section: "考务办公室", campus: "花都校区", majorPhone: "020-00000002", minorPhone: "020-00000003")
            ]),
            YellowPageCategory(id: "service", name: "后勤服务", items: [
                entry("s1", section: "宿管中心", address: "北区 3 栋", email: "dorm@example.edu", website: "https://example.edu/dorm")
            ])
        ]
    }

    private func filter(_ text: String, category: String? = nil) -> [YellowPageCategory] {
        YellowPageViewModel.filter(categories: categories, searchText: text, selectedCategoryID: category)
    }

    func testEmptyOrWhitespaceSearchReturnsScopedCategoriesUnchanged() {
        XCTAssertEqual(filter(""), categories)
        XCTAssertEqual(filter("  \n "), categories)
        XCTAssertEqual(filter(" ", category: "service").map(\.id), ["service"])
    }

    func testCategoryNameMatchKeepsWholeCategory() {
        let result = filter("后勤")
        XCTAssertEqual(result.map(\.id), ["service"])
        XCTAssertEqual(result.first?.items.map(\.id), ["s1"])
    }

    func testKeywordMatchesEveryEntryField() {
        XCTAssertEqual(filter("教务").flatMap { $0.items.map(\.id) }, ["t1"])
        XCTAssertEqual(filter("花都").flatMap { $0.items.map(\.id) }, ["t2"])
        XCTAssertEqual(filter("00000001").flatMap { $0.items.map(\.id) }, ["t1"])
        XCTAssertEqual(filter("00000003").flatMap { $0.items.map(\.id) }, ["t2"])
        XCTAssertEqual(filter("3 栋").flatMap { $0.items.map(\.id) }, ["s1"])
        XCTAssertEqual(filter("DORM@").flatMap { $0.items.map(\.id) }, ["s1"])
        XCTAssertEqual(filter("example.edu/dorm").flatMap { $0.items.map(\.id) }, ["s1"])
    }

    func testMatchedCategoryKeepsOnlyMatchingEntries() {
        let result = filter("考务")
        XCTAssertEqual(result.map(\.id), ["teaching"])
        XCTAssertEqual(result.first?.name, "教学单位")
        XCTAssertEqual(result.first?.items.map(\.id), ["t2"])
    }

    func testSelectedCategoryScopesBeforeKeyword() {
        XCTAssertEqual(filter("宿管", category: "teaching"), [])
        XCTAssertEqual(filter("宿管", category: "service").flatMap { $0.items.map(\.id) }, ["s1"])
    }

    func testNoMatchReturnsEmpty() {
        XCTAssertEqual(filter("不存在的部门"), [])
    }
}
