import Foundation
import XCTest
@testable import GdeiAssistant_iOS

enum ImportFixture {
    static let course = #"{"name":"Math","teacher":"","position":"","day":7,"weeks":[1,2],"startSection":1,"endSection":2}"#
    static let slot = #"{"number":1,"startTime":"08:00","endTime":"08:45"}"#
    static let second = #"{"number":2,"startTime":"08:45","endTime":"09:30"}"#
    static let template = #"{"name":"Winter","startDate":"2024-12-01","endDate":"2025-02-28","timeSlots":[]}"#
    static let combo = "{\"publicSchedules\":[\(template)]}"
    static let custom = #"{"name":"Lab","teacher":"T","position":"R","day":1,"weeks":[1,3,5],"isCustomTime":true,"customStartTime":"08:05","customEndTime":"09:10","credit":1.5}"#
    static let commit = String(repeating: "a", count: 40)

    static func table() throws -> LocalTimetable {
        let slots = try ImportParser.slots(.parse("[\(slot),\(second)]"))
        let math = course.replacingOccurrences(of: #"teacher":"""#, with: #"teacher":"T""#)
            .replacingOccurrences(of: #"position":"""#, with: #"position":"R""#)
        let delta = second.replacingOccurrences(of: "09:30", with: "09:35")
        let config = try ImportParser.config(.parse(#"{"semesterStartDate":"2024-12-02","firstDayOfWeek":7}"#))
        let schedule = try ImportParser.combo(.parse(combo.replacingOccurrences(of: "[]", with: "[\(delta)]")), base: slots)
        let courses = try ImportParser.courses(.parse("[\(math),\(custom)]"))
        let session = ImportSession(courses: courses, timeSlots: slots, config: config, comboSchedule: schedule, completed: true)
        return LocalTimetable(schoolID: "A", schoolName: "Example Academy", adapterID: "PORTAL",
            catalogCommit: commit, importedAtMillis: 1234, isUnencrypted: true, session: session)
    }
}

final class ImportSessionTests: XCTestCase {
    private let course = ImportFixture.course
    private let slot = ImportFixture.slot
    private let second = ImportFixture.second
    private let combo = ImportFixture.combo

    func testStrictJSONAndBounds() throws {
        for bad in ["", "null true", "{a:1}", "[1,]", "{", #"{"x":1,"x":2}"#, #"{"x":1,"\u0078":2}"#,
                    "NaN", "/*x*/[]", "01", "+1", "1e", "1.", "[true false]", "\"\n\"",
                    String(repeating: "[", count: 20) + String(repeating: "]", count: 20)] {
            XCTAssertThrowsError(try ImportJSON.parse(bad), bad) { XCTAssertEqual($0 as? ImportFailure, .malformedJSON) }
        }
        for value in [String(repeating: " ", count: ImportJSON.limit + 1),
                      "[" + String(repeating: "0,", count: 65_535) + "0]"] {
            XCTAssertThrowsError(try ImportJSON.parse(value)) { XCTAssertEqual($0 as? ImportFailure, .tooLarge) }
        }
        XCTAssertThrowsError(try ImportParser.courses(.list(Array(repeating: .null, count: 2049)))) {
            XCTAssertEqual($0 as? ImportFailure, .tooLarge)
        }
        XCTAssertThrowsError(try ImportParser.slots(.list(Array(repeating: .null, count: 65)))) {
            XCTAssertEqual($0 as? ImportFailure, .tooLarge)
        }
        let templates = ImportJSON.list(Array(repeating: .null, count: 33))
        let slots = try ImportParser.slots(.parse("[\(slot)]"))
        XCTAssertThrowsError(try ImportParser.combo(.object(["publicSchedules": templates]), base: slots)) {
            XCTAssertEqual($0 as? ImportFailure, .tooLarge)
        }
    }

    func testCourseFieldsAndNumbers() throws {
        let extra = String(course.dropLast()) + #","credit":2.5,"color":9,"remark":"ignored"}"#
        let parsed = try ImportParser.courses(.parse("[\(extra)]"))
        XCTAssertEqual(parsed, [ImportedCourse(name: "Math", teacher: "", position: "", day: 7, weeks: [1, 2],
            startSection: 1, endSection: 2, isCustomTime: false, customStartTime: nil, customEndTime: nil, credit: 2.5)])
        let noCredit = extra.replacingOccurrences(of: "2.5", with: "null")
        XCTAssertEqual(try ImportParser.courses(.parse("[\(noCredit)]")), try ImportParser.courses(.parse("[\(course)]")))
        for key in ["name", "teacher", "position", "day", "weeks", "startSection", "endSection"] {
            let bad = course.replacingOccurrences(of: key, with: "missing")
            XCTAssertThrowsError(try ImportParser.courses(.parse("[\(bad)]")))
        }
        let replacements = [
            ("Math", " "), ("Math", String(repeating: "😀", count: 2049)), (":7", ":0"), (":7", ":8"),
            (":7", ":1.5"), (":7", ":2147483648"), (":7", ":\"1\""), (":7", ":true"), ("[1,2]", "[]"),
            ("[1,2]", "[0]"), ("[1,2]", "[1.1]"), ("[1,2]", "[" + String(repeating: "1,", count: 128) + "1]"),
            ("Section\":1", "Section\":0"), ("Section\":1", "Section\":3")
        ]
        for (from, to) in replacements {
            let bad = course.replacingOccurrences(of: from, with: to)
            XCTAssertThrowsError(try ImportParser.courses(.parse("[\(bad)]")))
        }
        for field in [#""isCustomTime":1"#, #""credit":"2.5""#, #""credit":1e100"#] {
            XCTAssertThrowsError(try ImportParser.courses(.parse("[\(course.dropLast()),\(field)}]")))
        }
    }

    func testCustomTimes() throws {
        let custom = ImportFixture.custom.replacingOccurrences(of: "08:05", with: "00:00")
            .replacingOccurrences(of: "09:10", with: "23:59")
        let parsed = try XCTUnwrap(ImportParser.courses(.parse("[\(custom)]")).first)
        XCTAssertTrue(parsed.isCustomTime)
        XCTAssertNil(parsed.startSection)
        XCTAssertNil(parsed.endSection)
        XCTAssertEqual(parsed.customStartTime, "00:00")
        XCTAssertEqual(parsed.customEndTime, "23:59")
        for key in ["customStartTime", "customEndTime"] {
            let bad = custom.replacingOccurrences(of: key, with: "missing")
            XCTAssertThrowsError(try ImportParser.courses(.parse("[\(bad)]")))
        }
        for value in ["", " ", "8:00", "24:00", "12:60", "23:59", "12:12:00", "xx:xx"] {
            let bad = custom.replacingOccurrences(of: "00:00", with: value)
            XCTAssertThrowsError(try ImportParser.courses(.parse("[\(bad)]")))
        }
        let reverse = ImportFixture.custom.replacingOccurrences(of: "08:05", with: "10:00")
        XCTAssertThrowsError(try ImportParser.courses(.parse("[\(reverse)]")))
    }

    func testSlots() throws {
        let data = "[\(second),\(slot)]"
        let result = try ImportParser.slots(.parse(data))
        XCTAssertEqual(result.map(\.number), [1, 2])
        let extra = data.replacingOccurrences(of: "08:00\"", with: "08:00\",\"alias\":\"ignore\"")
        XCTAssertEqual(try ImportParser.slots(.parse(extra)), result)
        for bad in ["[]", "[\(second)]", "[\(slot),\(slot)]"] {
            XCTAssertThrowsError(try ImportParser.slots(.parse(bad)))
        }
        for (from, to) in [(":2,", ":3,"), (":1,", ":0,"), ("08:00", "08:45"), ("08:00", "09:00"),
                           ("08:00", "8:00"), ("09:30", "25:30"), ("number", "missing"),
                           ("startTime", "missing"), ("endTime", "missing")] {
            XCTAssertThrowsError(try ImportParser.slots(.parse(data.replacingOccurrences(of: from, with: to))))
        }
        let clash = second.replacingOccurrences(of: "08:45", with: "08:44")
        XCTAssertThrowsError(try ImportParser.slots(.parse("[\(slot),\(clash)]")))
    }

    func testConfigDefaultsRetainOrClearDate() throws {
        let defaults = try ImportParser.config(.parse("{}"))
        XCTAssertEqual(defaults, CourseConfig(semesterStartDate: nil, dateSpecified: false, semesterTotalWeeks: 20,
            defaultClassDuration: 45, defaultBreakDuration: 10, firstDayOfWeek: 1))
        let json = #"{"semesterStartDate":"2024-02-29","semesterTotalWeeks":18,"defaultClassDuration":40,"defaultBreakDuration":0,"firstDayOfWeek":7}"#
        let previous = try ImportParser.config(.parse(json))
        XCTAssertEqual(previous, CourseConfig(semesterStartDate: "2024-02-29", dateSpecified: true, semesterTotalWeeks: 18,
            defaultClassDuration: 40, defaultBreakDuration: 0, firstDayOfWeek: 7))
        XCTAssertEqual(try ImportParser.config(.parse("{}"), previous: previous).semesterStartDate, "2024-02-29")
        let cleared = try ImportParser.config(.parse(#"{"semesterStartDate":null}"#), previous: previous)
        XCTAssertTrue(cleared.dateSpecified)
        XCTAssertNil(cleared.semesterStartDate)
        for bad in [#"{"semesterStartDate":"2025-02-29"}"#, #"{"semesterStartDate":"2024-2-01"}"#,
                    #"{"semesterTotalWeeks":0}"#, #"{"semesterTotalWeeks":null}"#, #"{"defaultClassDuration":0}"#,
                    #"{"defaultBreakDuration":-1}"#, #"{"firstDayOfWeek":0}"#, #"{"firstDayOfWeek":8}"#] {
            XCTAssertThrowsError(try ImportParser.config(.parse(bad)))
        }
    }

    func testComboInheritsAndDropsExtraSlotsBeforeOverlapCheck() throws {
        let base = try ImportParser.slots(.parse("[\(slot),\(second)]"))
        let delta = second.replacingOccurrences(of: "08:45", with: "08:55")
        let extra = second.replacingOccurrences(of: ":2,", with: ":3,")
        let changed = ImportFixture.template.replacingOccurrences(of: "[]", with: "[\(delta),\(extra)]")
        let json = "{\"name\":\" \",\"publicSchedules\":[\(ImportFixture.template),\(changed)]}"
        let result = try ImportParser.combo(.parse(json), base: base)
        XCTAssertNil(result.name)
        XCTAssertEqual(result.publicSchedules.first?.timeSlots, base)
        XCTAssertEqual(result.publicSchedules.last?.timeSlots.last?.startTime, "08:55")
        XCTAssertEqual(result.publicSchedules.last?.timeSlots.count, 2)
        XCTAssertEqual(result.publicSchedules.last?.defaultClassDuration, 45)
        XCTAssertEqual(result.publicSchedules.last?.defaultBreakDuration, 10)
        XCTAssertThrowsError(try ImportParser.combo(.parse(combo), base: [])) {
            XCTAssertEqual($0 as? ImportFailure, .missingBase)
        }
        let clash = second.replacingOccurrences(of: "08:45", with: "08:44")
        for (from, to) in [("name", "missing"), ("Winter", ""), ("startDate", "missing"), ("endDate", "missing"),
                           ("timeSlots", "missing"), ("02-28", "02-30"), ("2024", "2026"), ("[]", "[\(second),\(second)]"),
                           ("[]", "[\(clash)]"), ("[]", #"[],"defaultClassDuration":0"#),
                           ("[]", #"[],"defaultBreakDuration":-1"#), (ImportFixture.template, "")] {
            XCTAssertThrowsError(try ImportParser.combo(.parse(combo.replacingOccurrences(of: from, with: to)), base: base))
        }
    }
}
