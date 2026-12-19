import Foundation
import XCTest
@testable import GdeiAssistant_iOS

private actor FixtureHTTP: WarehouseHTTP {
    private(set) var calls: [String] = []
    private(set) var limits: [Int] = []
    private var responses: [Data?]
    private let files: [String: Data]

    init(_ responses: [Data?] = [], files: [String: Data] = [:]) {
        self.responses = responses
        self.files = files
    }

    func get(_ url: URL, size: Int) async throws -> Data {
        calls.append(url.absoluteString)
        limits.append(size)
        let path = url.absoluteString.components(separatedBy: ImportFixture.commit + "/").last ?? ""
        let body = responses.isEmpty ? files[path] : responses.removeFirst()
        guard let body else { throw URLError(.notConnectedToInternet) }
        return body
    }
}

final class WarehouseTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let raw = Data("schools:\r\n- name: \"示例\"\r\n".utf8)
    private let index = WarehousePin.index
    private let commit = ImportFixture.commit
    private var target: URL { root.appendingPathComponent(commit).appendingPathComponent(index) }

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }

    private func pinJSON(_ files: [String: Data]) throws -> String {
        var items: [String: Any] = [:]
        for (path, data) in files {
            items[path] = ["size": data.count, "sha256": ImportFiles.digest(data)] as [String: Any]
        }
        let json: [String: Any] = ["repository": WarehousePin.repository, "files": items, "license": "MIT", "commit": commit]
        return String(decoding: try JSONSerialization.data(withJSONObject: json), as: UTF8.self)
    }

    private func source(_ http: FixtureHTTP) throws -> WarehouseSource {
        try WarehouseSource(pin: WarehousePin(pinJSON([index: raw])), directory: root, http: http)
    }

    func testBundledPinShimAndNarrowException() throws {
        let pin = try WarehousePin.bundled()
        XCTAssertNotNil(pin.files[index])
        XCTAssertNotNil(Bundle.main.url(forResource: "schedule-import-bridge", withExtension: "txt"))
        let ats = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "NSAppTransportSecurity") as? [String: Any])
        let domains = try XCTUnwrap(ats["NSExceptionDomains"] as? [String: [String: Bool]])
        XCTAssertEqual(domains, ["edu.cn": ["NSIncludesSubdomains": true, "NSExceptionAllowsInsecureHTTPLoads": true]])
        XCTAssertNil(ats["NSAllowsArbitraryLoads"])
        XCTAssertNil(ats["NSAllowsArbitraryLoadsInWebContent"])
    }

    func testPinRequiresBoundedExactFields() throws {
        let text = try pinJSON([index: raw])
        let pin = try WarehousePin(text)
        XCTAssertEqual(pin.commit, commit)
        XCTAssertTrue(pin.files[index]?.matches(raw) == true)
        let size = "\"size\":\(raw.count)"
        for (from, to) in [("ShiGuangSchedule", "other"), ("MIT", "unknown"), (commit, "main"), (commit, "../other"),
                           ("sha256", "digest"), (ImportFiles.digest(raw), "x"), (size, "\"size\":-1"),
                           (size, "\"size\":4194305"), (size, "\"size\":\"1\""), (size, size + ",\"other\":1"),
                           ("\"files\":", "\"files\":{},\"files\":")] {
            let bad = text.replacingOccurrences(of: from, with: to)
            XCTAssertNotEqual(text, bad)
            XCTAssertThrowsError(try WarehousePin(bad))
        }
        XCTAssertThrowsError(try WarehousePin(pinJSON([:])))
        XCTAssertThrowsError(try WarehousePin(text + "{}"))
    }

    func testUnsafeAndUnknownPathsNeverTouchDiskOrNetwork() async throws {
        let http = FixtureHTTP([raw])
        let warehouse = try source(http)
        for path in ["../outside.js", "/absolute", "resources/../a.js", "resources/A/../a.js",
                     "resources/A/%2e.js", "resources/A/a.js?x", "resources/A\\B/a.js", "resources/A/a.txt",
                     "resources/OTHER/a.js"] {
            if path != "resources/OTHER/a.js" {
                XCTAssertThrowsError(try WarehousePin(pinJSON([index: raw, path: raw])))
            }
            do {
                _ = try await warehouse.open(path)
                XCTFail(path)
            } catch {}
        }
        let calls = await http.calls
        XCTAssertTrue(calls.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }

    func testRechecksCacheAndPublishesOnlyVerifiedBytes() async throws {
        let http = FixtureHTTP([raw, raw])
        let warehouse = try source(http)
        for iteration in 0...2 {
            if iteration == 2 { try Data(count: raw.count).write(to: target) }
            let value = try await warehouse.open(index)
            XCTAssertEqual(value, raw)
            XCTAssertEqual(try Data(contentsOf: target), raw)
            let files = try FileManager.default.contentsOfDirectory(atPath: target.deletingLastPathComponent().path)
            XCTAssertEqual(files, [target.lastPathComponent])
            let calls = await http.calls
            XCTAssertEqual(calls.count, iteration == 2 ? 2 : 1)
        }
        let flags = try root.resourceValues(forKeys: [.isExcludedFromBackupKey])
        XCTAssertEqual(flags.isExcludedFromBackup, true)
    }

    func testMirrorOrderAndRecovery() async throws {
        let cdn = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "ScheduleImportCDN") as? String)
        let fallback = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "ScheduleImportRaw") as? String)
        for first: Data? in [nil, Data(count: raw.count)] {
            let http = FixtureHTTP([first, raw])
            let value = try await source(http).open(index)
            let calls = await http.calls
            let limits = await http.limits
            XCTAssertEqual(value, raw)
            XCTAssertEqual(limits, [raw.count, raw.count])
            XCTAssertEqual(calls, ["\(cdn)/\(WarehousePin.repository)@\(commit)/\(index)",
                                   "\(fallback)/\(WarehousePin.repository)/\(commit)/\(index)"])
            try FileManager.default.removeItem(at: target)
        }
    }

    func testFailedBodiesNeverPublishedAndIntegrityFailureWins() async throws {
        for first: Data? in [nil, Data(count: raw.count), Data(raw.dropLast()), raw + raw] {
            let http = FixtureHTTP([first, nil])
            do {
                _ = try await source(http).open(index)
                XCTFail("Expected failure")
            } catch {
                XCTAssertEqual(error as? WarehouseFailure, first == nil ? .noNetwork : .verification)
            }
            let calls = await http.calls
            XCTAssertEqual(calls.count, 2)
            XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
        }
    }

    func testStreamingLimitStopsAtFirstExtraByte() throws {
        var body = WarehouseBody(size: raw.count)
        XCTAssertThrowsError(try body.finish())
        for byte in raw { try body.append(byte) }
        XCTAssertEqual(try body.finish(), raw)
        XCTAssertThrowsError(try body.append(0))
        XCTAssertEqual(body.data, raw)
    }

    func testRejectsDirectorySymlinksAndNonRegularTargets() async throws {
        let manager = FileManager.default
        let folder = root.appendingPathComponent(commit)
        let other = root.appendingPathComponent("other")
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        try manager.createDirectory(at: other, withIntermediateDirectories: true)
        let link = folder.appendingPathComponent("index")
        try manager.createSymbolicLink(at: link, withDestinationURL: other)
        let http = FixtureHTTP([raw])
        let warehouse = try source(http)
        do {
            _ = try await warehouse.open(index)
            XCTFail("Indirect path")
        } catch {}
        let calls = await http.calls
        XCTAssertTrue(calls.isEmpty)
        XCTAssertTrue(try manager.contentsOfDirectory(atPath: other.path).isEmpty)
        try manager.removeItem(at: link)
        try manager.createDirectory(at: target, withIntermediateDirectories: true)
        do {
            _ = try await warehouse.open(index)
            XCTFail("Directory target")
        } catch {}
        XCTAssertTrue(try manager.contentsOfDirectory(atPath: target.path).isEmpty)
    }

    private func rows(_ text: String) throws -> [[String: String]] {
        var reader = WarehouseYAML(text)
        return try reader.rows("adapters")
    }

    func testYAMLSubset() throws {
        let text = #"""
        # Test
        adapters: # header
        - name: "A \"quoted\" # name" # comment
          category: GENERAL_TOOL
          description: |
            First line
            Second: # literal
        - name: "B"
          description: "line\nnext"
        """#
        XCTAssertEqual(try rows(text.replacingOccurrences(of: "\n", with: "\r\n")), [
            ["name": "A \"quoted\" # name", "category": "GENERAL_TOOL", "description": "First line\nSecond: # literal\n"],
            ["name": "B", "description": "line\nnext"]
        ])
        XCTAssertEqual(try rows("adapters: []\n  # disabled"), [])
        let block = "\u{FEFF}# header\nadapters:\n  - body: |\n      one\n\n        two\n    id: A"
        XCTAssertEqual(try rows(block), [["body": "one\n\n  two\n", "id": "A"]])
        for bad in ["schools:\n", "adapters:\n", "adapters: []\n- key: A", "adapters:\n  key: A",
                    "adapters:\n- key: []", "adapters:\n- key: A\n  key: B", "adapters:\n- key: \"A\" junk",
                    "adapters:\n- key: A\n   name: B", "adapters:\n- key: \"open", "adapters:\n- key: &ref",
                    "adapters:\n- key: 'single'", "adapters:\n- key: A # comment", "adapters:\n- key: \"\\x\""] {
            XCTAssertThrowsError(try rows(bad), bad)
        }
    }

    func testLazyCatalogAndEligibleScriptsOnly() async throws {
        let sample = "resources/SAMPLE/adapters.yaml"
        let script = "resources/SAMPLE/portal.js"
        let tools = "resources/GLOBAL_TOOLS/adapters.yaml"
        let fixtures = [index: "root-index", sample: "sample-adapters", script: "portal-script",
                        "resources/OTHER/adapters.yaml": "other-adapters", "resources/OTHER/other.js": "other-script",
                        tools: "global-tools-adapters"]
        var files: [String: Data] = [:]
        for (path, name) in fixtures {
            let url = try XCTUnwrap(Bundle(for: WarehouseTests.self).url(forResource: name, withExtension: "txt"))
            files[path] = try Data(contentsOf: url)
        }
        let pin = try WarehousePin(pinJSON(files))
        let http = FixtureHTTP(files: files)
        let catalog = WarehouseCatalog(source: WarehouseSource(pin: pin, directory: root, http: http))
        let summaries = try await catalog.schools()
        XCTAssertEqual(summaries.filter { $0.matches("e") }.map(\.id), ["A", "B", "T"])
        XCTAssertEqual(summaries.filter { $0.matches(" academy ") }.map(\.id), ["A"])
        var calls = await http.calls
        XCTAssertEqual(calls, [pin.mirrors[0] + index])
        let opened = try await catalog.openSchool("A")
        XCTAssertEqual(opened.school.hidden, ["PRIVATE": .httpOutsideEdu])
        let adapter = try XCTUnwrap(opened.school.adapters.first)
        XCTAssertEqual(adapter.name, "Course portal")
        XCTAssertEqual(adapter.description, "Local fixture\nSecond line\n")
        XCTAssertTrue(adapter.isUnencrypted)
        XCTAssertEqual(adapter.allowedHosts, ["example.edu.cn"])
        XCTAssertTrue(try opened.script(for: adapter).contains("showToast"))
        var changed = adapter
        changed.importURL = "https://example.edu.cn"
        XCTAssertThrowsError(try opened.script(for: changed))
        let repeated = try await catalog.openSchool("A")
        XCTAssertEqual(repeated.school, opened.school)
        let hidden = try await catalog.openSchool("T")
        XCTAssertTrue(hidden.school.adapters.isEmpty)
        XCTAssertEqual(hidden.school.hidden, ["GENERAL_TOOL_01": .testTool, "GENERAL_TOOL_02": .testTool])
        calls = await http.calls
        XCTAssertEqual(calls, [index, sample, script, tools].map { pin.mirrors[0] + $0 })
        let offline = FixtureHTTP()
        let reopened = WarehouseCatalog(source: WarehouseSource(pin: pin, directory: root, http: offline))
        let cached = try await reopened.openSchool("A")
        XCTAssertEqual(cached.school, opened.school)
        XCTAssertEqual(cached.scripts, opened.scripts)
        let requests = await offline.calls
        XCTAssertTrue(requests.isEmpty)
        let other = try await catalog.openSchool("B")
        let exact = try XCTUnwrap(other.school.adapters.first)
        XCTAssertEqual(exact.allowedHosts, ["portal.example.invalid"])
        XCTAssertFalse(exact.isUnencrypted)
        XCTAssertNil(exact.allowedOrigin("https://other.example.invalid"))
    }

    func testUnsafeOrDuplicateEntriesFailBeforeAnyScriptRequest() async throws {
        let summary = "schools:\n- id: A\n  name: Academy\n  initial: A\n  resource_folder: SAMPLE\n"
        let adapter = """
        - adapter_id: A
          adapter_name: Portal
          import_url: "https://example.edu.cn/"
          asset_js_path: "portal.js"
          maintainer: Example
          category: COURSE
          description: Portal
        """
        let metadata = "resources/SAMPLE/adapters.yaml"
        let normal = "adapters:\n" + adapter
        let cases = [
            (summary, normal + "\n" + adapter),
            (summary, normal.replacingOccurrences(of: "portal.js", with: "../outside.js")),
            (summary, normal.replacingOccurrences(of: "maintainer", with: "other")),
            (summary, normal.replacingOccurrences(of: "portal.js", with: "unlisted.js")),
            (summary + String(summary.dropFirst("schools:\n".count)), normal),
            (summary.replacingOccurrences(of: "SAMPLE", with: "\"../outside\""), normal)
        ]
        for (text, adapters) in cases {
            let files = [index: Data(text.utf8), metadata: Data(adapters.utf8),
                         "resources/SAMPLE/portal.js": Data("void 0".utf8)]
            let pin = try WarehousePin(pinJSON(files))
            let http = FixtureHTTP(files: files)
            let source = WarehouseSource(pin: pin, directory: root.appendingPathComponent(UUID().uuidString), http: http)
            do {
                _ = try await WarehouseCatalog(source: source).openSchool("A")
                XCTFail("Invalid school accepted")
            } catch {}
            let calls = await http.calls
            XCTAssertFalse(calls.contains { $0.hasSuffix(".js") })
        }
    }
}
