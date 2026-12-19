import Foundation

struct LocalSchedule {
    let grid: WeeklySchedule
    let sectionTimes: SectionTimes?
    let maxWeeks, totalSections: Int
    let extraWeeks: [Int]
    let customTimes, outsideGrid: [ImportedCourse]
    let comboSchedule: ComboSchedule?
}

enum ImportWarning: Hashable { case unencrypted, customTimes, combo, noSlots, outsideGrid, beyondTerm }

struct ImportReview: Equatable {
    let courses, slots, templates: Int
    let weeks: ClosedRange<Int>
    let warnings: Set<ImportWarning>
}

@MainActor
extension LocalTimetable {
    private static let pickerWeeks = 128
    private static let gridSections = 64

    func review() throws -> ImportReview {
        let courses = session.courses
        let weeks = courses.flatMap(\.weeks)
        guard session.completed, courses.allSatisfy({ !$0.weeks.isEmpty }),
              let first = weeks.min(), let last = weeks.max() else { throw ImportFailure.invalidCourse }
        let templates = session.comboSchedule?.publicSchedules.count ?? 0
        var warnings = Set<ImportWarning>()
        if isUnencrypted { warnings.insert(.unencrypted) }
        if courses.contains(where: \.isCustomTime) { warnings.insert(.customTimes) }
        if templates > 0 { warnings.insert(.combo) }
        if session.timeSlots.isEmpty { warnings.insert(.noSlots) }
        let term = session.config?.semesterTotalWeeks ?? last
        if max(last, term) > Self.pickerWeeks || courses.contains(where: { ($0.endSection ?? 0) > Self.gridSections }) {
            warnings.insert(.outsideGrid)
        }
        if last > term { warnings.insert(.beyondTerm) }
        return ImportReview(courses: courses.count, slots: session.timeSlots.count, templates: templates,
                            weeks: first...last, warnings: warnings)
    }

    func forWeek(_ week: Int) throws -> LocalSchedule {
        try requireImport(week > 0)
        var items: [CourseItem] = []
        var custom: [ImportedCourse] = []
        var outside: [ImportedCourse] = []
        for (index, course) in session.courses.enumerated() where course.weeks.contains(week) {
            guard let start = course.startSection, let end = course.endSection else {
                custom.append(course)
                continue
            }
            guard end <= Self.gridSections else {
                outside.append(course)
                continue
            }
            items.append(CourseItem(id: String(index), courseName: course.name, teacherName: course.teacher,
                location: course.position, dayOfWeek: course.day, startSection: start, endSection: end,
                weekIndices: course.weeks))
        }
        let titles = [
            localizedString("schedule.weekday.mon"), localizedString("schedule.weekday.tue"),
            localizedString("schedule.weekday.wed"), localizedString("schedule.weekday.thu"),
            localizedString("schedule.weekday.fri"), localizedString("schedule.weekday.sat"),
            localizedString("schedule.weekday.sun")
        ]
        let days = titles.enumerated().map { offset, title in
            CourseDaySection(dayOfWeek: offset + 1, dayTitle: title, dateText: "",
                courses: SchedulePresentation.orderedCourses(items.filter { $0.dayOfWeek == offset + 1 }))
        }
        let periods = session.timeSlots.map { SectionPeriodTime(number: $0.number, start: $0.startTime, end: $0.endTime) }
        let times = periods.isEmpty ? nil : SectionTimes(version: "1", effectiveFrom: session.config?.semesterStartDate ?? "",
            reference: false, timeZone: "Asia/Shanghai", defaultCampus: schoolID,
            campuses: [CampusSectionTimes(id: schoolID, name: schoolName, periods: periods)])
        let weeks = Set(session.courses.flatMap(\.weeks))
        let last = max(week, session.config?.semesterTotalWeeks ?? 0, weeks.max() ?? 0)
        let sections = max(1, periods.count, session.courses.compactMap(\.endSection).max() ?? 0)
        return LocalSchedule(grid: WeeklySchedule(weekIndex: week, termName: schoolName, days: days),
            sectionTimes: times, maxWeeks: min(last, Self.pickerWeeks), totalSections: min(sections, Self.gridSections),
            extraWeeks: weeks.filter { $0 > Self.pickerWeeks }.sorted(), customTimes: custom,
            outsideGrid: outside, comboSchedule: session.comboSchedule)
    }
}
