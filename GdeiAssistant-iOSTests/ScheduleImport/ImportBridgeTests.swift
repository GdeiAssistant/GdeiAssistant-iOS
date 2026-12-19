import Foundation
import XCTest
@testable import GdeiAssistant_iOS

@MainActor
private final class BridgeUI: ImportUI {
    var message = ""
    var completions: [ImportSession] = []
    var dialog: ImportDialog?
    var response: BridgeValue?
    var pending: ((BridgeValue) -> Void)?

    func toast(_ text: String) { message = text }
    func completed(_ session: ImportSession) { completions.append(session) }
    func present(_ dialog: ImportDialog, answer: @escaping (BridgeValue) -> Void) {
        self.dialog = dialog
        if let response { answer(response) } else { pending = answer }
    }
}

@MainActor
final class ImportBridgeTests: XCTestCase {
    private let ui = BridgeUI()
    private lazy var bridge = ImportBridge(ui: ui)
    private let alert = #"["Title","Body","OK"]"#
    private let prompt = #"["Title","Hint","Default","check"]"#
    private let selection = #"["Title","[\"A\",\"B\"]",-1]"#

    private func call(_ name: String, _ args: String = "[]") -> BridgeReply {
        var results: [BridgeReply] = []
        bridge.call(name, argsJSON: args, id: 17) { results.append($0) }
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.id, 17)
        return results.first ?? BridgeReply(id: -1)
    }

    private func payload(_ text: String) throws -> String {
        String(decoding: try JSONEncoder().encode([text]), as: UTF8.self)
    }

    func testBothAliasesAndSingleCompletion() throws {
        for prefix in ["window.shiguang", "Android"] {
            bridge = ImportBridge(ui: ui)
            let sync = prefix + "Bridge."
            let promise = prefix + "BridgePromise."
            XCTAssertNil(call(sync + "showToast", #"["Hi"]"#).error)
            XCTAssertEqual(ui.message, "Hi")
            ui.response = .boolean(true)
            XCTAssertEqual(call(promise + "showAlert", alert).value, .boolean(true))
            XCTAssertEqual(ui.dialog, .alert(title: "Title", content: "Body", confirm: "OK", cancel: nil))
            ui.response = .text("value")
            XCTAssertEqual(call(promise + "showPrompt", prompt).value, .text("value"))
            XCTAssertEqual(ui.dialog, .prompt(title: "Title", tip: "Hint", initial: "Default", validator: "check"))
            ui.response = .index(0)
            XCTAssertEqual(call(promise + "showSingleSelection", selection).value, .index(0))
            XCTAssertEqual(ui.dialog, .selection(title: "Title", items: ["A", "B"], selected: -1))
            for (method, text) in [("saveImportedCourses", "[\(ImportFixture.course)]"), ("saveCourseConfig", "{}"),
                                   ("savePresetTimeSlots", "[\(ImportFixture.slot)]"), ("saveComboSchedule", ImportFixture.combo)] {
                XCTAssertEqual(call(promise + method, try payload(text)), BridgeReply(id: 17, value: .boolean(true)))
            }
            XCTAssertFalse(bridge.session.completed)
            XCTAssertNil(call(sync + "notifyTaskCompletion").error)
            let session = try XCTUnwrap(ui.completions.last)
            XCTAssertTrue(session.completed)
            XCTAssertEqual(session.courses.first?.name, "Math")
            XCTAssertEqual(session.config?.semesterTotalWeeks, 20)
            XCTAssertEqual(session.timeSlots, session.comboSchedule?.publicSchedules.first?.timeSlots)
            XCTAssertEqual(call(sync + "notifyTaskCompletion").error, .completed)
            XCTAssertEqual(call(promise + "saveImportedCourses", try payload("[]")).error, .completed)
            XCTAssertEqual(session, bridge.session)
        }
        XCTAssertEqual(ui.completions.count, 2)
    }

    func testDialogVariantsCancellationAndInvalidAnswers() {
        ui.response = .boolean(false)
        XCTAssertEqual(call("showAlert", #"["Title","Body"]"#).value, .boolean(false))
        XCTAssertEqual(ui.dialog, .alert(title: "Title", content: "Body", confirm: nil, cancel: nil))
        XCTAssertNil(call("showAlert", #"["Title","Body","OK","Cancel"]"#).error)
        XCTAssertEqual(ui.dialog, .alert(title: "Title", content: "Body", confirm: "OK", cancel: "Cancel"))
        ui.response = .null
        XCTAssertEqual(call("showPrompt", #"["Title","Hint","Default",null]"#), BridgeReply(id: 17))
        XCTAssertEqual(ui.dialog, .prompt(title: "Title", tip: "Hint", initial: "Default", validator: nil))
        for index in ["", ",1"] {
            let args = selection.replacingOccurrences(of: ",-1", with: index)
            XCTAssertEqual(call("showSingleSelection", args), BridgeReply(id: 17))
        }
        ui.response = .index(2)
        XCTAssertEqual(call("showSingleSelection", selection).error, .invalidArgument)
        ui.response = .text(String(repeating: "x", count: 4097))
        XCTAssertEqual(call("showPrompt", prompt).error, .tooLarge)
    }

    func testDeferredDialogBlocksCompletionButNotToast() throws {
        var replies: [BridgeReply] = []
        bridge.receive("42\nshowAlert\n" + alert) { replies.append($0) }
        XCTAssertTrue(replies.isEmpty)
        XCTAssertEqual(call("notifyTaskCompletion").error, .busy)
        XCTAssertEqual(call("showPrompt", prompt).error, .busy)
        XCTAssertNil(call("showToast", #"["Hi"]"#).error)
        let reply = try XCTUnwrap(ui.pending)
        reply(.boolean(true))
        reply(.boolean(false))
        XCTAssertEqual(replies, [BridgeReply(id: 42, value: .boolean(true))])
        XCTAssertNil(call("notifyTaskCompletion").error)
    }

    func testUnknownMalformedAndOversizedCalls() throws {
        for method in ["unknown", "AndroidBridge.showPrompt", "other.showToast", "shiguangBridgePromise.showToast"] {
            XCTAssertEqual(call(method).error, .unknownMethod)
        }
        XCTAssertEqual(call("showToast", "[").error, .malformedJSON)
        XCTAssertEqual(call("showToast", String(repeating: " ", count: ImportJSON.limit + 1)).error, .tooLarge)
        XCTAssertEqual(call("showToast", "[1,2,3,4,5]").error, .tooLarge)
        XCTAssertEqual(call("notifyTaskCompletion", "[1]").error, .invalidArgument)
        XCTAssertEqual(call("showToast", "[null]").error, .invalidArgument)
        XCTAssertEqual(call("showAlert", "[1,2]").error, .invalidArgument)
        XCTAssertEqual(call("saveCourseConfig", "[{}]").error, .invalidArgument)
        XCTAssertEqual(call("saveCourseConfig", try payload("{")).error, .malformedJSON)
        for bad in [selection.replacingOccurrences(of: "-1", with: "2"), selection.replacingOccurrences(of: "-1", with: "-2"),
                    #"["Title","[]",-1]"#, #"["Title","[1]",0]"#, #"["Title",[],0]"#, #"["Title","{",0]"#] {
            XCTAssertNotNil(call("showSingleSelection", bad).error)
        }
        let items = String(decoding: try JSONEncoder().encode(Array(repeating: "item", count: 257)), as: UTF8.self)
        let args = String(decoding: try JSONEncoder().encode(["Title", items]), as: UTF8.self)
        XCTAssertEqual(call("showSingleSelection", args).error, .tooLarge)
        for wire in ["", "id\nshowToast\n[]", "-1\nshowToast\n[]", String(repeating: "x", count: ImportJSON.limit + 81)] {
            var result: BridgeReply?
            bridge.receive(wire) { result = $0 }
            XCTAssertNotNil(result?.error)
        }
        XCTAssertEqual(bridge.session, ImportSession())
    }

    func testAtomicBatchesAndBaseLock() throws {
        let slot = ImportFixture.slot
        let course = ImportFixture.course
        let second = ImportFixture.second
        let combo = try payload(ImportFixture.combo)
        XCTAssertEqual(call("saveComboSchedule", combo).error, .missingBase)
        XCTAssertNil(call("saveImportedCourses", try payload("[\(course),\(course)]")).error)
        XCTAssertNil(call("saveImportedCourses", try payload("[\(course)]")).error)
        XCTAssertEqual(bridge.session.courses.count, 1)
        XCTAssertNil(call("savePresetTimeSlots", try payload("[\(slot)]")).error)
        XCTAssertNil(call("saveCourseConfig", try payload(#"{"semesterTotalWeeks":18}"#)).error)
        let before = bridge.session
        for (name, data) in [("saveImportedCourses", "[\(course),\(course),{}]"),
                             ("savePresetTimeSlots", "[\(slot),\(second),{}]"),
                             ("saveCourseConfig", #"{"semesterTotalWeeks":10,"firstDayOfWeek":9}"#),
                             ("saveComboSchedule", "{\"publicSchedules\":[\(ImportFixture.template),{}]}")] {
            XCTAssertNotNil(call(name, try payload(data)).error)
            XCTAssertEqual(bridge.session, before)
        }
        XCTAssertNil(call("savePresetTimeSlots", try payload("[\(slot),\(second)]")).error)
        XCTAssertNil(call("saveComboSchedule", combo).error)
        let locked = bridge.session
        XCTAssertEqual(call("savePresetTimeSlots", try payload("[\(slot)]")).error, .baseLocked)
        XCTAssertEqual(bridge.session, locked)
    }
}
