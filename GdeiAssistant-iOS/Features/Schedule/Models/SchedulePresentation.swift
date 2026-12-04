import Foundation

/// A room location split into the small building label and the large room code.
struct RoomPlate: Equatable {
    let label: String
    let code: String
}

/// Pure presentation rules shared by the home page and the timetable.
/// Keeping these here makes the layout independent from SwiftUI so the
/// formatting can be unit tested on its own.
enum SchedulePresentation {
    static let weekCount = 20
    static let weekLabelWeeks = [1, 5, 10, 15, 20]

    // MARK: - Calendar (always Beijing time)

    static var campusCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        return calendar
    }

    /// Monday = 1 ... Sunday = 7, evaluated in Beijing time.
    static func weekdayIndex(for date: Date, calendar: Calendar = campusCalendar) -> Int {
        let weekday = calendar.component(.weekday, from: date)
        return ((weekday + 5) % 7) + 1
    }

    /// The Monday 00:00 (Beijing) of the week containing `date`.
    static func mondayOfWeek(containing date: Date, calendar: Calendar = campusCalendar) -> Date {
        let startOfDay = calendar.startOfDay(for: date)
        let offset = weekdayIndex(for: date, calendar: calendar) - 1
        return calendar.date(byAdding: .day, value: -offset, to: startOfDay) ?? startOfDay
    }

    /// The date of a 1-based weekday inside the week containing `date`.
    static func date(
        forWeekday dayOfWeek: Int,
        inWeekContaining date: Date,
        calendar: Calendar = campusCalendar
    ) -> Date {
        let monday = mondayOfWeek(containing: date, calendar: calendar)
        let clamped = min(max(dayOfWeek, 1), 7)
        return calendar.date(byAdding: .day, value: clamped - 1, to: monday) ?? monday
    }

    /// Day-of-month for a weekday in the week containing `date`.
    static func dayNumber(
        forWeekday dayOfWeek: Int,
        inWeekContaining containing: Date,
        calendar: Calendar = campusCalendar
    ) -> Int {
        calendar.component(.day, from: date(forWeekday: dayOfWeek, inWeekContaining: containing, calendar: calendar))
    }

    /// Localized month and day ("12月4日", "Dec 4") for a weekday in the week
    /// containing `date`. The date is always evaluated in Beijing time and
    /// rendered in the app's selected language, so the section title never
    /// shows a bare day-of-month that could be mistaken for a course count.
    static func monthDay(
        forWeekday dayOfWeek: Int,
        inWeekContaining containing: Date,
        locale: Locale = AppLanguage.locale(for: UserPreferences.currentLocale),
        calendar: Calendar = campusCalendar
    ) -> String {
        let target = date(forWeekday: dayOfWeek, inWeekContaining: containing, calendar: calendar)
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        return formatter.string(from: target)
    }

    // MARK: - Headline

    /// "今天 2 节课，第一节在教学楼 D202" / "2 classes today, the first in Teaching Building D202".
    /// `localize` is injectable so the sentence can be asserted without depending on the
    /// current app language.
    static func headline(
        courses: [CourseItem],
        localize: (String) -> String = { localizedString($0) }
    ) -> String {
        let ordered = orderedCourses(courses)
        guard !ordered.isEmpty else {
            return localize("home.schedule.headline.none")
        }
        let location = ordered[0].location.trimmingCharacters(in: .whitespacesAndNewlines)
        if ordered.count == 1 {
            if location.isEmpty {
                return localize("home.schedule.headline.oneNoRoom")
            }
            return String(format: localize("home.schedule.headline.one"), location)
        }
        if location.isEmpty {
            return String(format: localize("home.schedule.headline.manyNoRoom"), ordered.count)
        }
        return String(format: localize("home.schedule.headline.many"), ordered.count, location)
    }

    static func orderedCourses(_ courses: [CourseItem]) -> [CourseItem] {
        courses.sorted {
            if $0.startSection != $1.startSection { return $0.startSection < $1.startSection }
            if $0.endSection != $1.endSection { return $0.endSection < $1.endSection }
            if $0.courseName != $1.courseName { return $0.courseName < $1.courseName }
            return $0.id < $1.id
        }
    }

    // MARK: - Sections

    /// 1-based section range such as "1–2". Backend rows are zero-based.
    static func sectionLabel(startRow: Int, length: Int) -> String {
        let start = startRow + 1
        let span = max(length, 1)
        return sectionLabel(startSection: start, endSection: start + span - 1)
    }

    static func sectionLabel(startSection: Int, endSection: Int) -> String {
        let start = max(startSection, 1)
        let end = max(endSection, start)
        return start == end ? "\(start)" : "\(start)–\(end)"
    }

    // MARK: - Room plate

    /// Splits "教学楼 D202" at the last space into ("教学楼", "D202").
    /// "D202" has no building, so the label falls back to the localized word for "Room".
    /// A blank location has no plate at all.
    static func roomPlate(location: String, roomFallback: String) -> RoomPlate? {
        let trimmed = location.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        guard let separator = trimmed.range(of: " ", options: .backwards) else {
            return RoomPlate(label: roomFallback, code: trimmed)
        }

        let label = String(trimmed[..<separator.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let code = String(trimmed[separator.upperBound...])
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !label.isEmpty, !code.isEmpty else {
            return RoomPlate(label: roomFallback, code: trimmed)
        }
        return RoomPlate(label: label, code: code)
    }
}
