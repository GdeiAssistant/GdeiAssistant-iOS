import Foundation

/// Courses drawn on the timetable grid, and courses that would sit under an
/// earlier block in the same day and section, so they are listed below the grid
/// instead of being hidden behind it.
struct ScheduleGridLayout {
    let placed: WeeklySchedule
    let stacked: [CourseItem]
}

/// Week rules for the timetable when the server cannot tell the current week.
///
/// `GET /schedule` without a `week` answers `week: 0` for a school whose calendar
/// is unknown, with every course of the term. The timetable reuses 0 as its
/// "All weeks" selection. It is never a teaching week, so no dates or today
/// highlight are derived from it.
enum ScheduleWeeks {
    static let allWeeks = 0

    static func isAllWeeks(_ week: Int?) -> Bool {
        week == allWeeks
    }

    /// Picker entries. "All weeks" comes first only while the current week is unknown.
    static func pickerOptions(
        weekCount: Int = SchedulePresentation.weekCount,
        includesAllWeeks: Bool
    ) -> [Int] {
        let weeks = Array(1...max(weekCount, 1))
        return includesAllWeeks ? [allWeeks] + weeks : weeks
    }

    /// Lowest selection the previous-week button can reach.
    static func firstSelectableWeek(weekUnknown: Bool) -> Int {
        weekUnknown ? allWeeks : 1
    }

    /// The selection a picked week resolves to. "All weeks" only exists while the
    /// current week is unknown; any other value is clamped to a teaching week.
    static func resolveSelection(
        _ week: Int,
        weekCount: Int = SchedulePresentation.weekCount,
        weekUnknown: Bool
    ) -> Int {
        if weekUnknown && isAllWeeks(week) {
            return allWeeks
        }
        return min(max(week, 1), max(weekCount, 1))
    }

    /// The `week` query for a selection: none for "All weeks", so the server returns every course.
    static func requestWeek(for selection: Int) -> Int? {
        isAllWeeks(selection) ? nil : selection
    }

    /// Picker entry title: "All Weeks" or "Week 3".
    static func optionTitle(
        _ week: Int,
        localize: (String) -> String = { localizedString($0) }
    ) -> String {
        if isAllWeeks(week) {
            return localize("schedule.allWeeks")
        }
        return String(format: localize("schedule.weekLabel"), week)
    }

    /// Header caption for a loaded timetable. Week 0 reads "All Weeks · Week unknown", never "Week 0".
    static func headerTitle(
        weekIndex: Int,
        localize: (String) -> String = { localizedString($0) }
    ) -> String {
        if isAllWeeks(weekIndex) {
            return "\(localize("schedule.allWeeks")) · \(localize("schedule.weekUnknown"))"
        }
        return String(format: localize("schedule.weekLabel"), weekIndex)
    }

    /// Compact week list such as "1–8, 10, 12–16"; nil when the course has no week list.
    static func weekRangeText(_ weeks: [Int]) -> String? {
        let sorted = Array(Set(weeks)).sorted()
        guard var start = sorted.first else { return nil }
        var end = start
        var parts: [String] = []
        for week in sorted.dropFirst() {
            if week == end + 1 {
                end = week
            } else {
                parts.append(rangePart(start, end))
                start = week
                end = week
            }
        }
        parts.append(rangePart(start, end))
        return parts.joined(separator: ", ")
    }

    /// "Weeks 1–8" for a course row; every-week courses read "All Weeks".
    static func courseWeeksText(
        _ course: CourseItem,
        localize: (String) -> String = { localizedString($0) }
    ) -> String {
        guard let range = weekRangeText(course.weekIndices) else {
            return localize("schedule.allWeeks")
        }
        return String(format: localize("schedule.weekRange"), range)
    }

    /// Splits each day into courses that fit on the grid and courses whose sections
    /// overlap a course already placed on that day. Courses are visited by start
    /// section and then by their position in the day's list (server order), so the
    /// first listed course in a slot is drawn and later ones are stacked.
    static func gridLayout(_ schedule: WeeklySchedule) -> ScheduleGridLayout {
        var stacked: [CourseItem] = []
        let days = schedule.days.map { day -> CourseDaySection in
            var placed: [CourseItem] = []
            let visitOrder = day.courses.enumerated().sorted { lhs, rhs in
                if lhs.element.startSection != rhs.element.startSection {
                    return lhs.element.startSection < rhs.element.startSection
                }
                return lhs.offset < rhs.offset
            }
            for (_, course) in visitOrder {
                let overlaps = placed.contains { other in
                    course.startSection <= other.endSection && other.startSection <= course.endSection
                }
                if overlaps {
                    stacked.append(course)
                } else {
                    placed.append(course)
                }
            }
            return CourseDaySection(
                dayOfWeek: day.dayOfWeek,
                dayTitle: day.dayTitle,
                dateText: day.dateText,
                courses: placed
            )
        }
        let placedSchedule = WeeklySchedule(
            weekIndex: schedule.weekIndex,
            termName: schedule.termName,
            days: days
        )
        // Days are visited in their given order and courses in the explicit visit
        // order above, so `stacked` lists courses by day, then section, then list position.
        return ScheduleGridLayout(placed: placedSchedule, stacked: stacked)
    }

    private static func rangePart(_ start: Int, _ end: Int) -> String {
        start == end ? "\(start)" : "\(start)\u{2013}\(end)"
    }
}
