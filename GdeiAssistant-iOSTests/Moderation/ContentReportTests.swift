import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class ContentReportTests: XCTestCase {
    func testReportUsesServerCodesAndTrimsTheNote() throws {
        let report = ContentReport(module: .lostFound, targetID: "9", reason: .fraud, detail: "  fake \n")
        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(report)) as? [String: String]
        )
        XCTAssertEqual(json, ["module": "lostandfound", "targetId": "9", "reason": "fraud", "detail": "fake"])
    }

    func testNoteStaysWithinTheServerLimit() {
        let report = ContentReport(
            module: .social, targetID: "public-1", reason: .other, detail: String(repeating: "长", count: 400)
        )
        XCTAssertEqual(report.detail.count, 300)
    }
}
