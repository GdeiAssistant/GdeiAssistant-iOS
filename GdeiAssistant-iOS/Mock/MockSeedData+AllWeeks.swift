#if DEBUG
import Foundation

/// Synthetic account of a school whose calendar the server does not know.
///
/// Signing in to mock mode with `username` (synthetic password `gdeiassistant`)
/// makes the timetable answer like such a school: week 0 with every course of the
/// term when no week is asked for, and only that week's courses for an explicit
/// week. Two courses share Wednesday sections 3-4 with different week ranges.
@MainActor
enum MockAllWeeksAccount {
    static let username = "allweeks"
    /// Set by the mock sign-in; the mock schedule reads it to pick this dataset.
    static var isSignedIn = false

    private struct Course {
        let id: String
        let names: [String]
        let dayOfWeek: Int
        let startSection: Int
        let length: Int
        let weeks: ClosedRange<Int>
    }

    // Names: simplified Chinese, traditional Chinese, English, Japanese, Korean.
    private static let courses: [Course] = [
        Course(id: "w1", names: ["高等数学", "高等數學", "Calculus", "微分積分", "미적분학"], dayOfWeek: 1, startSection: 1, length: 2, weeks: 1...16),
        Course(id: "w2", names: ["数据结构", "資料結構", "Data Structures", "データ構造", "자료구조"], dayOfWeek: 3, startSection: 3, length: 2, weeks: 1...8),
        Course(id: "w3", names: ["操作系统", "作業系統", "Operating Systems", "オペレーティングシステム", "운영체제"], dayOfWeek: 3, startSection: 3, length: 2, weeks: 9...16),
        Course(id: "w4", names: ["体育", "體育", "Physical Education", "体育", "체육"], dayOfWeek: 4, startSection: 5, length: 2, weeks: 3...12),
        Course(id: "w5", names: ["创新创业实践", "創新創業實踐", "Innovation Workshop", "イノベーション実習", "창업 실습"], dayOfWeek: 5, startSection: 7, length: 3, weeks: 17...18)
    ]

    /// `week` nil or below 1 answers every course with week 0; week N answers that week only.
    static func schedule(week: Int?) -> WeeklySchedule {
        let requested = week.flatMap { $0 >= 1 ? $0 : nil }
        let items = courses
            .filter { course in requested.map { course.weeks.contains($0) } ?? true }
            .map { courseItem($0) }
        let titles = [
            localizedString("schedule.weekday.mon"), localizedString("schedule.weekday.tue"),
            localizedString("schedule.weekday.wed"), localizedString("schedule.weekday.thu"),
            localizedString("schedule.weekday.fri"), localizedString("schedule.weekday.sat"),
            localizedString("schedule.weekday.sun")
        ]
        let days = titles.enumerated().map { offset, title in
            CourseDaySection(
                dayOfWeek: offset + 1,
                dayTitle: title,
                dateText: "",
                // List order, like the server: the dataset is already ordered by day and section.
                courses: items.filter { $0.dayOfWeek == offset + 1 }
            )
        }
        return WeeklySchedule(
            weekIndex: requested ?? ScheduleWeeks.allWeeks,
            termName: mockLocalizedText(
                simplifiedChinese: "合成学校 2025-2026 学年",
                traditionalChinese: "合成學校 2025-2026 學年",
                english: "Synthetic School AY 2025-2026",
                japanese: "合成学校 2025-2026年度",
                korean: "합성 학교 2025-2026학년도"
            ),
            days: days
        )
    }

    private static func courseItem(_ course: Course) -> CourseItem {
        CourseItem(
            id: course.id,
            courseName: mockLocalizedText(
                simplifiedChinese: course.names[0],
                traditionalChinese: course.names[1],
                english: course.names[2],
                japanese: course.names[3],
                korean: course.names[4]
            ),
            teacherName: "",
            location: "",
            dayOfWeek: course.dayOfWeek,
            startSection: course.startSection,
            endSection: course.startSection + course.length - 1,
            weekIndices: Array(course.weeks)
        )
    }
}

/// The home card's strict current-week request has no teaching week for this account.
enum MockAllWeeksError: Error {
    case currentWeekUnknown
}
#endif
