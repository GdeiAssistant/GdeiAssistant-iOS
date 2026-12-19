import SwiftUI

/// The saved timetable mapped for one week, plus the facts the local home needs about today.
struct LocalHomeModel {
    let table: LocalTimetable
    let week: Int
    let schedule: LocalSchedule
    let currentWeek: Int?
    let todayDayOfWeek: Int?
    private let today: Date

    init?(table: LocalTimetable, pickedWeek: Int?, today: Date = Date()) {
        let current = ImportPresentation.currentWeek(table, today: today)
        let requested = pickedWeek ?? ImportPresentation.initialWeek(table, today: today)
        guard let initial = try? table.forWeek(max(requested, 1)) else { return nil }
        let week = ImportPresentation.clampWeek(requested, maxWeeks: initial.maxWeeks)
        let schedule: LocalSchedule
        if week == initial.grid.weekIndex {
            schedule = initial
        } else {
            guard let clamped = try? table.forWeek(week) else { return nil }
            schedule = clamped
        }
        self.table = table
        self.week = week
        self.schedule = schedule
        self.currentWeek = current
        self.today = today
        self.todayDayOfWeek = current == week ? SchedulePresentation.weekdayIndex(for: today) : nil
    }

    var isCurrentWeek: Bool {
        currentWeek == week
    }

    /// Dates are only shown for the current teaching week.
    func dayNumber(for dayOfWeek: Int) -> Int? {
        guard isCurrentWeek else { return nil }
        return SchedulePresentation.dayNumber(forWeekday: dayOfWeek, inWeekContaining: today)
    }

    func courses(on dayOfWeek: Int) -> [CourseItem] {
        let courses = schedule.grid.days.first(where: { $0.dayOfWeek == dayOfWeek })?.courses ?? []
        return SchedulePresentation.orderedCourses(courses)
    }
}

/// Where and when the timetable came from, that it lives only on this device, and any HTTP origin.
struct LocalSourceCard: View {
    let table: LocalTimetable

    private var importedDate: String {
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.locale(for: UserPreferences.currentLocale)
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        let date = Date(timeIntervalSince1970: TimeInterval(table.importedAtMillis) / 1000)
        return formatter.string(from: date)
    }

    var body: some View {
        DSFlatCard(spacing: DSSpacing.xxs) {
            Text(String(format: localizedString("localMode.source"), table.schoolName, importedDate))
                .font(.subheadline)
                .foregroundStyle(DSColor.title)
                .fixedSize(horizontal: false, vertical: true)

            Text(localizedString("localMode.deviceOnly"))
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)
                .fixedSize(horizontal: false, vertical: true)

            if table.isUnencrypted {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "lock.open")
                        .font(.footnote)
                        .foregroundStyle(DSColor.warning)
                        .accessibilityHidden(true)
                    Text(localizedString("localMode.httpNote"))
                        .font(.footnote)
                        .foregroundStyle(DSColor.subtitle)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, DSSpacing.xxs)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Small informational note under the source card.
struct LocalNote: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: DSSpacing.xs) {
            Image(systemName: "info.circle")
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)
                .padding(.top, 1)
                .accessibilityHidden(true)
            Text(text)
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Courses that cannot be placed on the section grid this week, listed with their day and time.
struct LocalCourseList: View {
    let title: String
    let courses: [ImportedCourse]

    private var ordered: [ImportedCourse] {
        ImportPresentation.orderedListCourses(courses)
    }

    var body: some View {
        if !courses.isEmpty {
            VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                DSSectionTitle(title: title)

                ForEach(Array(ordered.enumerated()), id: \.offset) { _, course in
                    row(course)
                }
            }
        }
    }

    private func row(_ course: ImportedCourse) -> some View {
        let detail = [
            weekdayText(course.day),
            ImportPresentation.courseTimeText(course, sectionFormat: localizedString("schedule.sectionRange")),
            course.position.trimmingCharacters(in: .whitespacesAndNewlines)
        ]
        .filter { !$0.isEmpty }
        .joined(separator: " · ")

        return VStack(spacing: 0) {
            DSHairlineRow(verticalPadding: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(course.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DSColor.title)
                        .fixedSize(horizontal: false, vertical: true)
                    if !detail.isEmpty {
                        Text(detail)
                            .font(.footnote)
                            .monospacedDigit()
                            .foregroundStyle(DSColor.subtitle)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            DSHairlineDivider()
        }
    }

    private func weekdayText(_ day: Int) -> String {
        switch day {
        case 1: return localizedString("schedule.weekday.mon")
        case 2: return localizedString("schedule.weekday.tue")
        case 3: return localizedString("schedule.weekday.wed")
        case 4: return localizedString("schedule.weekday.thu")
        case 5: return localizedString("schedule.weekday.fri")
        case 6: return localizedString("schedule.weekday.sat")
        case 7: return localizedString("schedule.weekday.sun")
        default: return ""
        }
    }
}
