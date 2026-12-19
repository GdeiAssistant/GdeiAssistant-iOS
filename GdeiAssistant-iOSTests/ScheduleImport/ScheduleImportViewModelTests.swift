import Foundation
import XCTest
@testable import GdeiAssistant_iOS

private actor FlowCatalog: ImportCatalog {
    nonisolated let commit = ImportFixture.commit
    private let adapter = ScheduleAdapter(id: "PORTAL", name: "Portal", category: "COURSE",
        importURL: "http://example.edu.cn/", allowedHosts: ["example.edu.cn"], script: "portal.js",
        maintainer: "", description: "")
    private let summary = ImportSchool(id: "A", name: "Example Academy", initial: "E")
    private var failIndex = false
    private var failSchool = false

    func setFailures(index: Bool, school: Bool) {
        failIndex = index
        failSchool = school
    }

    func schools() async throws -> [ImportSchool] {
        if failIndex { throw WarehouseFailure.noNetwork }
        return [summary, ImportSchool(id: "C", name: "College", initial: "C")]
    }

    func openSchool(_ id: String) async throws -> OpenedSchool {
        guard id == "A", !failSchool else { throw WarehouseFailure.verification }
        var school = summary
        school.adapters = [adapter]
        school.hidden = ["B": .emptyURL]
        return OpenedSchool(school: school, scripts: [adapter: "void 0"])
    }
}

@MainActor
private final class FlowPage: ImportController {
    let events: ImportEvents
    var allowed = true
    var closed = 0
    init(_ events: ImportEvents) { self.events = events }
    func runAdapter() -> Bool { allowed }
    func close() { closed += 1 }
}

@MainActor
final class ScheduleImportViewModelTests: XCTestCase {
    private let catalog = FlowCatalog()
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private lazy var store = LocalTimetableStore(directory: root)
    private lazy var mode = LocalModeRepository(store: store, hasAccount: false)

    private func create() -> ScheduleImportViewModel {
        let directory = root
        addTeardownBlock {
            if FileManager.default.fileExists(atPath: directory.path) {
                try FileManager.default.removeItem(at: directory)
            }
        }
        return ScheduleImportViewModel(local: mode, loader: { [catalog] in catalog }, clock: { 1234 })
    }

    private func school() async -> ScheduleImportViewModel {
        let vm = create()
        await vm.operation?.value
        vm.openSchool("A")
        await vm.operation?.value
        XCTAssertEqual(vm.state.phase, .school)
        return vm
    }

    private func start(_ vm: ScheduleImportViewModel) throws -> FlowPage {
        vm.start("PORTAL") { adapter, script, events in
            XCTAssertEqual(adapter.id, "PORTAL")
            XCTAssertEqual(script, "void 0")
            return FlowPage(events)
        }
        return try XCTUnwrap(vm.controller as? FlowPage)
    }

    func testEarlyQueryHiddenAdapterRefusalAndDetach() async throws {
        let vm = create()
        XCTAssertEqual(vm.state.phase, .index)
        vm.search("academy")
        await vm.operation?.value
        XCTAssertEqual(vm.state.phase, .search)
        XCTAssertEqual(vm.state.results.map(\.id), ["A"])
        vm.search("college")
        XCTAssertEqual(vm.state.results.map(\.id), ["C"])
        vm.openSchool("A")
        XCTAssertEqual(vm.state.phase, .search)
        vm.search("academy")
        vm.openSchool("A")
        XCTAssertEqual(vm.state.phase, .opening)
        await vm.operation?.value
        XCTAssertEqual(vm.state.school?.hidden, ["B": .emptyURL])
        vm.start("B") { _, _, _ in
            XCTFail("Hidden adapter opened")
            throw ImportProblem.pageRefused
        }
        XCTAssertEqual(vm.state.phase, .school)
        let page = try start(vm)
        XCTAssertTrue(vm.state.isUnencrypted)
        page.events.pageChanged(isUnencrypted: false)
        XCTAssertFalse(vm.state.isUnencrypted)
        page.allowed = false
        vm.runAdapter()
        XCTAssertEqual(vm.state.phase, .page)
        XCTAssertEqual(vm.state.error, .pageRefused)
        page.events.pageChanged(isUnencrypted: true)
        page.allowed = true
        vm.runAdapter()
        XCTAssertEqual(vm.state.phase, .running)
        XCTAssertNil(vm.state.error)
        vm.detachPage()
        XCTAssertEqual(page.closed, 1)
        XCTAssertEqual(vm.state.error, .cancelled)
    }

    func testOneShotRequestsAndStaleCallbacks() async throws {
        let vm = await school()
        let events = try start(vm).events
        vm.runAdapter()
        var replies: [BridgeValue] = []
        let alert = ImportDialog.alert(title: "Title", content: "Text", confirm: "OK", cancel: "Back")
        events.present(alert) { replies.append($0) }
        let request = try XCTUnwrap(vm.state.dialog)
        events.toast("One")
        let old = try XCTUnwrap(vm.state.toast)
        events.toast("Two")
        old.dismiss()
        XCTAssertEqual(vm.state.toast?.message, "Two")
        vm.state.toast?.dismiss()
        XCTAssertNil(vm.state.toast)
        XCTAssertEqual(vm.state.dialog?.id, request.id)
        request.reply(.boolean(true))
        request.reply(.boolean(false))
        XCTAssertNil(vm.state.dialog)
        events.present(.prompt(title: "Input", tip: "Hint", initial: "Value", validator: "check")) { replies.append($0) }
        vm.state.dialog?.reply(.text("Answer"))
        events.present(.selection(title: "Pick", items: ["A", "B"], selected: 1)) { replies.append($0) }
        vm.state.dialog?.reply(.null)
        events.present(alert) { replies.append($0) }
        let stale = try XCTUnwrap(vm.state.dialog)
        events.pageChanged(isUnencrypted: false)
        vm.runAdapter()
        stale.reply(.boolean(true))
        XCTAssertEqual(replies, [.boolean(true), .text("Answer"), .null])
        vm.cancel()
        events.completed(try ImportFixture.table().session)
        XCTAssertEqual(vm.state.error, .cancelled)
        XCTAssertNil(vm.state.dialog)
        let saved = await store.read()
        XCTAssertNil(saved)
    }

    func testReviewAndSaveOnlyOnce() async throws {
        let vm = await school()
        let page = try start(vm)
        let table = try ImportFixture.table()
        vm.runAdapter()
        page.events.completed(table.session)
        vm.detachPage()
        XCTAssertEqual(page.closed, 1)
        XCTAssertEqual(vm.state.phase, .review)
        let expected = ImportReview(courses: 2, slots: 2, templates: 1, weeks: 1...5,
                                    warnings: [.unencrypted, .combo, .customTimes])
        XCTAssertEqual(vm.state.review, expected)
        let before = await store.read()
        XCTAssertNil(before)
        page.events.completed(ImportSession(completed: true))
        page.events.failed(.noNetwork)
        XCTAssertEqual(vm.state.review, expected)
        vm.save()
        vm.save()
        vm.cancel()
        XCTAssertEqual(vm.state.phase, .saving)
        await vm.operation?.value
        XCTAssertEqual(vm.state.phase, .saved)
        XCTAssertTrue(mode.isLocalMode)
        let saved = await store.read()
        XCTAssertEqual(saved, table)
    }

    func testDiscardKeepsPreviousAndStorageFailureAllowsRetry() async throws {
        var previous = try ImportFixture.table()
        previous.adapterID = "old"
        try await store.replace(previous)
        let vm = await school()
        let first = try start(vm)
        vm.runAdapter()
        first.events.completed(previous.session)
        vm.discard()
        vm.save()
        XCTAssertEqual(vm.state.phase, .school)
        XCTAssertNil(vm.state.review)
        let saved = await store.read()
        XCTAssertEqual(saved, previous)
        try await store.delete()
        let target = root.appendingPathComponent("timetable.json")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let second = try start(vm)
        vm.runAdapter()
        second.events.completed(previous.session)
        vm.save()
        await vm.operation?.value
        XCTAssertEqual(vm.state.error, .storage)
        XCTAssertEqual(vm.state.phase, .review)
        try FileManager.default.removeItem(at: target)
        vm.save()
        await vm.operation?.value
        XCTAssertEqual(vm.state.phase, .saved)
        XCTAssertEqual(mode.timetable, try ImportFixture.table())
    }

    func testInvalidBridgeOrCompletionNeverReplacesData() async throws {
        let vm = await school()
        var previous = try ImportFixture.table()
        previous.adapterID = "old"
        try await store.replace(previous)
        var unfinished = previous.session
        unfinished.completed = false
        for input: ImportSession? in [nil, ImportSession(completed: true), unfinished] {
            let page = try start(vm)
            vm.runAdapter()
            if let input {
                page.events.completed(input)
            } else {
                let core = ImportBridge(ui: page.events)
                core.receive("1\nsaveImportedCourses\n[\"[{}]\"]") { result in
                    XCTAssertNotNil(result.error)
                    if result.error != nil { page.events.failed(.validation) }
                }
            }
            XCTAssertEqual(vm.state.phase, .failed)
            XCTAssertEqual(vm.state.error, .validation)
            XCTAssertEqual(page.closed, 1)
            vm.save()
            let current = await store.read()
            XCTAssertEqual(current, previous)
        }
    }

    func testNetworkAndVerificationErrorsRemainDistinctAcrossRetries() async throws {
        await catalog.setFailures(index: true, school: false)
        let vm = create()
        await vm.operation?.value
        XCTAssertEqual(vm.state.error, .noNetwork)
        await catalog.setFailures(index: false, school: true)
        vm.loadIndex()
        await vm.operation?.value
        vm.openSchool("A")
        await vm.operation?.value
        XCTAssertEqual(vm.state.error, .verification)
        XCTAssertEqual(vm.state.phase, .failed)
        await catalog.setFailures(index: false, school: false)
        vm.openSchool("A")
        await vm.operation?.value
        XCTAssertEqual(vm.state.phase, .school)
        vm.start("PORTAL") { _, _, _ in throw ImportProblem.pageRefused }
        XCTAssertEqual(vm.state.phase, .failed)
        XCTAssertEqual(vm.state.error, .pageRefused)
        let page = try start(vm)
        page.events.failed(.noNetwork)
        XCTAssertEqual(vm.state.error, .noNetwork)
        XCTAssertEqual(page.closed, 1)
    }

    func testCancellationSuppressesLateIndexSuccess() async throws {
        var started = false
        var interrupted = false
        let vm = ScheduleImportViewModel(local: mode, loader: { [catalog] in
            started = true
            do { try await Task.sleep(nanoseconds: 5_000_000_000) }
            catch { interrupted = Task.isCancelled }
            return catalog
        })
        let download = try XCTUnwrap(vm.operation)
        while !started { await Task.yield() }
        vm.cancel()
        await download.value
        XCTAssertTrue(interrupted)
        XCTAssertEqual(vm.state.phase, .failed)
        XCTAssertEqual(vm.state.error, .cancelled)
        XCTAssertTrue(vm.state.results.isEmpty)
    }
}
