import Foundation
import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class LocalTimetableTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var file: URL { root.appendingPathComponent("timetable.json") }

    private func makeStore() -> LocalTimetableStore {
        let directory = root
        addTeardownBlock {
            if FileManager.default.fileExists(atPath: directory.path) {
                try FileManager.default.removeItem(at: directory)
            }
        }
        return LocalTimetableStore(directory: directory)
    }

    func testFullReopenOptionalPayloadsAndDelete() async throws {
        let store = makeStore()
        var table = try ImportFixture.table()
        let initial = await store.read()
        XCTAssertNil(initial)
        try await store.replace(table)
        let reopened = await LocalTimetableStore(directory: root).read()
        XCTAssertEqual(reopened, table)
        XCTAssertEqual(reopened?.session.comboSchedule?.publicSchedules.first?.timeSlots.last?.endTime, "09:35")
        let flags = try root.resourceValues(forKeys: [.isExcludedFromBackupKey])
        XCTAssertEqual(flags.isExcludedFromBackup, true)
        let omitted = try ImportParser.config(.parse("{}"))
        let cleared = try ImportParser.config(.parse(#"{"semesterStartDate":null}"#))
        for config: CourseConfig? in [nil, omitted, cleared] {
            table.session = ImportSession(courses: table.session.courses, config: config, completed: true)
            try await store.replace(table)
            let value = await store.read()
            XCTAssertEqual(value, table)
        }
        try await store.delete()
        try await store.delete()
        let deleted = await store.read()
        XCTAssertNil(deleted)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testRejectsCorruptUnknownOrOversizedFiles() async throws {
        let store = makeStore()
        let table = try ImportFixture.table()
        try await store.replace(table)
        let good = try String(contentsOf: file, encoding: .utf8)
        var invalid = ["", "null", "{}", String(good.dropLast()), good + "{}",
                       String(repeating: "[", count: 30) + String(repeating: "]", count: 30)]
        for (from, to) in [(#""version":1"#, #""version":2"#), (#""version":1"#, #""version":1,"version":1"#),
                           (#""version":1"#, #""version":1,"extra":null"#), (#""day":7"#, #""day":8"#),
                           (#""day":7"#, #""day":"7""#), ("Math", "Path"), (ImportFixture.commit, "main"),
                           (#""isUnencrypted":true"#, #""isUnencrypted":1"#)] {
            invalid.append(good.replacingOccurrences(of: from, with: to))
        }
        for bad in invalid {
            XCTAssertNotEqual(bad, good)
            try Data(bad.utf8).write(to: file)
            let value = await store.read()
            XCTAssertNil(value)
        }
        for data in [Data([0xc3, 0x28]), Data(count: 7 * 1024 * 1024)] {
            try data.write(to: file)
            let value = await store.read()
            XCTAssertNil(value)
        }
        try await store.replace(table)
        let value = await store.read()
        XCTAssertEqual(value, table)
    }

    func testAtomicReplacementAndFailedPublication() async throws {
        let store = makeStore()
        let table = try ImportFixture.table()
        try await store.replace(table)
        let original = try Data(contentsOf: file)
        var bad = table
        bad.session.completed = false
        var invalid = [bad]
        bad = table
        bad.adapterID = " "
        invalid.append(bad)
        bad = table
        bad.importedAtMillis = -1
        invalid.append(bad)
        bad = table
        bad.session.timeSlots = []
        invalid.append(bad)
        bad = table
        bad.session.courses = [ImportedCourse(name: "A", teacher: "", position: "", day: 8, weeks: [1],
            startSection: 1, endSection: 2, isCustomTime: false, customStartTime: nil, customEndTime: nil, credit: nil)]
        invalid.append(bad)
        for value in invalid {
            do {
                try await store.replace(value)
                XCTFail("Invalid replacement")
            } catch {}
            XCTAssertEqual(try Data(contentsOf: file), original)
        }
        var other = table
        other.schoolName = "学院"
        other.importedAtMillis = 3456
        try await store.replace(other)
        let saved = await store.read()
        XCTAssertEqual(saved, other)
        let manager = FileManager.default
        XCTAssertEqual(try manager.contentsOfDirectory(atPath: root.path), [file.lastPathComponent])
        try await store.delete()
        try manager.createDirectory(at: file, withIntermediateDirectories: false)
        do {
            try await store.replace(other)
            XCTFail("Directory collision")
        } catch {}
        XCTAssertEqual(try ImportFiles.type(file), .typeDirectory)
        XCTAssertEqual(try manager.contentsOfDirectory(atPath: root.path), [file.lastPathComponent])
    }

    func testLocalModeAndAccountPrecedence() async throws {
        let store = makeStore()
        let mode = LocalModeRepository(store: store, hasAccount: false)
        await mode.restore()
        mode.enter()
        XCTAssertFalse(mode.isLocalMode)
        var table = try ImportFixture.table()
        try await mode.save(table)
        XCTAssertTrue(mode.isLocalMode)
        mode.leave()
        XCTAssertFalse(mode.isLocalMode)
        XCTAssertEqual(mode.timetable, table)
        mode.hasAccount = true
        mode.enter()
        XCTAssertFalse(mode.isLocalMode)
        mode.hasAccount = false
        XCTAssertTrue(mode.isLocalMode)
        mode.hasAccount = true
        table.adapterID = "B"
        try await mode.save(table)
        XCTAssertFalse(mode.isLocalMode)
        let reopened = LocalModeRepository(store: store, hasAccount: false)
        await reopened.restore()
        XCTAssertEqual(reopened.timetable, table)
        XCTAssertTrue(reopened.isLocalMode)
        try await reopened.delete()
        XCTAssertNil(reopened.timetable)
        XCTAssertFalse(reopened.isLocalMode)
    }

    func testMappingKeepsOneBasedGridAndExactCustomClocks() throws {
        let table = try ImportFixture.table()
        let week = try table.forWeek(2)
        XCTAssertEqual(week.maxWeeks, 20)
        XCTAssertEqual(week.totalSections, 2)
        XCTAssertEqual(week.grid.weekIndex, 2)
        XCTAssertEqual(week.grid.days.count, 7)
        let course = try XCTUnwrap(week.grid.days.last?.courses.first)
        XCTAssertEqual(course.dayOfWeek, 7)
        XCTAssertEqual(course.startSection, 1)
        XCTAssertEqual(course.endSection, 2)
        XCTAssertEqual(course.teacherName, "T")
        XCTAssertEqual(course.location, "R")
        XCTAssertEqual(SectionTimesSelection.startTimeText(for: course, in: week.sectionTimes), "08:00")
        XCTAssertEqual(week.sectionTimes?.period(for: 2)?.end, "09:30")
        XCTAssertTrue(week.customTimes.isEmpty)
        let custom = try table.forWeek(3)
        XCTAssertEqual(custom.customTimes, [table.session.courses[1]])
        XCTAssertEqual(custom.customTimes.first?.customStartTime, "08:05")
        XCTAssertEqual(custom.customTimes.first?.customEndTime, "09:10")
        XCTAssertTrue(custom.grid.days.flatMap(\.courses).isEmpty)
        XCTAssertEqual(custom.comboSchedule, table.session.comboSchedule)
        XCTAssertThrowsError(try table.forWeek(0))
    }

    func testOddEvenGapsAndConflictingIDs() throws {
        var table = try ImportFixture.table()
        let odd = ImportFixture.course.replacingOccurrences(of: "[1,2]", with: "[1,3,7]")
        let even = ImportFixture.course.replacingOccurrences(of: "[1,2]", with: "[2,4,6]")
        table.session.courses = try ImportParser.courses(.parse("[\(odd),\(even),\(odd)]"))
        let ids: [[String]] = [["0", "2"], ["1"], ["0", "2"], ["1"], [], ["1"], ["0", "2"]]
        for (offset, expected) in ids.enumerated() {
            let week = try table.forWeek(offset + 1)
            XCTAssertEqual(week.grid.days.flatMap(\.courses).map(\.id), expected)
        }
        XCTAssertEqual(try table.forWeek(3).grid.days.last?.courses.first?.weekIndices, [1, 3, 7])
    }

    func testExtremeSectionsAndWeeksDoNotAllocateSparseGrids() throws {
        var table = try ImportFixture.table()
        let far = Int(Int32.max)
        let text = ImportFixture.course.replacingOccurrences(of: "[1,2]", with: "[25,\(far)]")
        table.session.timeSlots = []
        table.session.comboSchedule = nil
        table.session.courses = try ImportParser.courses(.parse("[\(text)]"))
        let mapped = try table.forWeek(1)
        XCTAssertNil(mapped.sectionTimes)
        XCTAssertEqual(mapped.maxWeeks, 128)
        XCTAssertEqual(mapped.extraWeeks, [far])
        XCTAssertEqual(try table.forWeek(far).grid.days.last?.courses.first?.courseName, "Math")
        let late = text.replacingOccurrences(of: "endSection\":2", with: "endSection\":\(far)")
        table.session.courses = try ImportParser.courses(.parse("[\(late)]"))
        XCTAssertEqual(try table.forWeek(25).totalSections, 64)
        XCTAssertEqual(try table.forWeek(25).outsideGrid, table.session.courses)
        XCTAssertEqual(try table.review().warnings, [.outsideGrid, .unencrypted, .noSlots, .beyondTerm])
    }
}
