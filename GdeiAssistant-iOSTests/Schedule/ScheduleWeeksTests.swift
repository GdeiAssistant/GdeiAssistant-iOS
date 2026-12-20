import XCTest
@testable import GdeiAssistant_iOS

final class ScheduleWeeksTests: XCTestCase {
    private func localize(_ key: String) -> String {
        switch key {
        case "schedule.allWeeks": return "All Weeks"
        case "schedule.weekUnknown": return "Week unknown"
        case "schedule.weekLabel": return "Week %d"
        case "schedule.weekRange": return "Weeks %@"
        default: return key
        }
    }

    private func course(
        _ id: String,
        day: Int,
        start: Int,
        end: Int,
        weeks: [Int] = []
    ) -> CourseItem {
        CourseItem(
            id: id,
            courseName: id,
            teacherName: "",
            location: "",
            dayOfWeek: day,
            startSection: start,
            endSection: end,
            weekIndices: weeks
        )
    }

    private func schedule(_ courses: [CourseItem], weekIndex: Int = 0) -> WeeklySchedule {
        let days = (1...7).map { dayOfWeek in
            CourseDaySection(
                dayOfWeek: dayOfWeek,
                dayTitle: "Day \(dayOfWeek)",
                dateText: "",
                courses: courses.filter { $0.dayOfWeek == dayOfWeek }
            )
        }
        return WeeklySchedule(weekIndex: weekIndex, termName: "Synthetic", days: days)
    }

    func testOnlyWeekZeroIsAllWeeks() {
        XCTAssertTrue(ScheduleWeeks.isAllWeeks(0))
        XCTAssertFalse(ScheduleWeeks.isAllWeeks(1))
        XCTAssertFalse(ScheduleWeeks.isAllWeeks(20))
        XCTAssertFalse(ScheduleWeeks.isAllWeeks(nil))
    }

    func testPickerOffersAllWeeksFirstOnlyWhileTheWeekIsUnknown() {
        XCTAssertEqual(ScheduleWeeks.pickerOptions(weekCount: 3, includesAllWeeks: true), [0, 1, 2, 3])
        XCTAssertEqual(ScheduleWeeks.pickerOptions(weekCount: 3, includesAllWeeks: false), [1, 2, 3])
        XCTAssertEqual(ScheduleWeeks.pickerOptions(includesAllWeeks: false), Array(1...20))
        XCTAssertEqual(ScheduleWeeks.firstSelectableWeek(weekUnknown: true), 0)
        XCTAssertEqual(ScheduleWeeks.firstSelectableWeek(weekUnknown: false), 1)
    }

    func testSelectionClampsAndKeepsAllWeeksOnlyWhileUnknown() {
        XCTAssertEqual(ScheduleWeeks.resolveSelection(0, weekUnknown: true), 0)
        XCTAssertEqual(ScheduleWeeks.resolveSelection(0, weekUnknown: false), 1)
        XCTAssertEqual(ScheduleWeeks.resolveSelection(5, weekUnknown: true), 5)
        XCTAssertEqual(ScheduleWeeks.resolveSelection(99, weekUnknown: false), 20)
        XCTAssertEqual(ScheduleWeeks.resolveSelection(-3, weekUnknown: true), 1)
    }

    func testRequestWeekOmitsTheParameterForAllWeeks() {
        XCTAssertNil(ScheduleWeeks.requestWeek(for: 0))
        XCTAssertEqual(ScheduleWeeks.requestWeek(for: 1), 1)
        XCTAssertEqual(ScheduleWeeks.requestWeek(for: 12), 12)
    }

    func testTitlesNeverShowWeekZero() {
        XCTAssertEqual(ScheduleWeeks.headerTitle(weekIndex: 0, localize: localize), "All Weeks · Week unknown")
        XCTAssertEqual(ScheduleWeeks.headerTitle(weekIndex: 8, localize: localize), "Week 8")
        XCTAssertEqual(ScheduleWeeks.optionTitle(0, localize: localize), "All Weeks")
        XCTAssertEqual(ScheduleWeeks.optionTitle(3, localize: localize), "Week 3")
    }

    func testWeekRangeTextCompressesConsecutiveWeeks() {
        XCTAssertNil(ScheduleWeeks.weekRangeText([]))
        XCTAssertEqual(ScheduleWeeks.weekRangeText([4]), "4")
        XCTAssertEqual(ScheduleWeeks.weekRangeText(Array(1...8)), "1\u{2013}8")
        XCTAssertEqual(ScheduleWeeks.weekRangeText([12, 1, 2, 3, 10, 13, 2]), "1\u{2013}3, 10, 12\u{2013}13")
        XCTAssertEqual(
            ScheduleWeeks.courseWeeksText(course("a", day: 1, start: 1, end: 2, weeks: Array(9...16)), localize: localize),
            "Weeks 9\u{2013}16"
        )
        XCTAssertEqual(
            ScheduleWeeks.courseWeeksText(course("b", day: 1, start: 1, end: 2), localize: localize),
            "All Weeks"
        )
    }

    func testGridLayoutListsCoursesThatShareASlotBelowTheGrid() {
        let first = course("data", day: 3, start: 3, end: 4, weeks: Array(1...8))
        let second = course("systems", day: 3, start: 3, end: 4, weeks: Array(9...16))
        let overlapping = course("lab", day: 3, start: 4, end: 5, weeks: [2])
        let later = course("evening", day: 3, start: 5, end: 6, weeks: [3])
        let monday = course("calculus", day: 1, start: 1, end: 2, weeks: Array(1...16))

        // List order as the server returns it; `lab` is listed before `data` but starts later.
        let layout = ScheduleWeeks.gridLayout(schedule([first, overlapping, second, later, monday]))

        let placedIDs = layout.placed.days.flatMap(\.courses).map(\.id)
        XCTAssertEqual(placedIDs, ["calculus", "data", "evening"])
        // Visit order: data (3, listed 1st), systems (3, listed 3rd), lab (4), evening (5).
        XCTAssertEqual(layout.stacked.map(\.id), ["systems", "lab"])
        XCTAssertEqual(layout.placed.weekIndex, 0)
        XCTAssertEqual(layout.placed.days.map(\.dayOfWeek), Array(1...7))
    }

    func testGridLayoutDrawsTheFirstListedCourseInASlotRegardlessOfName() {
        // "zeta" sorts after "alpha" by name, but the server lists it first.
        let zeta = course("zeta", day: 2, start: 1, end: 2, weeks: Array(1...8))
        let alpha = course("alpha", day: 2, start: 1, end: 2, weeks: Array(9...16))

        let layout = ScheduleWeeks.gridLayout(schedule([zeta, alpha]))
        XCTAssertEqual(layout.placed.days.flatMap(\.courses).map(\.id), ["zeta"])
        XCTAssertEqual(layout.stacked.map(\.id), ["alpha"])

        let reversed = ScheduleWeeks.gridLayout(schedule([alpha, zeta]))
        XCTAssertEqual(reversed.placed.days.flatMap(\.courses).map(\.id), ["alpha"])
        XCTAssertEqual(reversed.stacked.map(\.id), ["zeta"])
    }

    func testGridLayoutKeepsAKnownWeekWithoutOverlapsUnchanged() {
        let morning = course("morning", day: 1, start: 1, end: 2, weeks: [8])
        let afternoon = course("afternoon", day: 1, start: 5, end: 6, weeks: [8])
        let original = schedule([morning, afternoon], weekIndex: 8)

        let layout = ScheduleWeeks.gridLayout(original)

        XCTAssertTrue(layout.stacked.isEmpty)
        XCTAssertEqual(layout.placed.weekIndex, 8)
        XCTAssertEqual(layout.placed.days, original.days)
    }
}
