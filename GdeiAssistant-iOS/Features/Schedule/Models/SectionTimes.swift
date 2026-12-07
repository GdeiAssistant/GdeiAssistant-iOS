import Foundation

struct SectionPeriodTime: Codable, Hashable {
    let number: Int
    let start: String
    let end: String
}

struct CampusSectionTimes: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let periods: [SectionPeriodTime]
}

struct SectionTimes: Codable, Hashable {
    let version: String
    let effectiveFrom: String
    let reference: Bool
    let timeZone: String
    let defaultCampus: String
    let campuses: [CampusSectionTimes]

    var defaultCampusEntry: CampusSectionTimes? {
        campuses.first(where: { $0.id == defaultCampus })
    }

    func period(for number: Int, campusID: String? = nil) -> SectionPeriodTime? {
        let targetID = campusID ?? defaultCampus
        return campuses.first(where: { $0.id == targetID })?
            .periods.first(where: { $0.number == number })
    }
}

enum HomeNextClassSelection: Equatable {
    case next(course: CourseItem, startTimeText: String?, remaining: [CourseItem], nextEvaluationDate: Date)
    case allEnded
    case fallbackFirst(course: CourseItem, remaining: [CourseItem])
    case noCourses
}

enum SectionTimesSelection {
    /// Selects today's "next class" in Beijing time using the default campus periods.
    /// A course spans periods `startSection...endSection`, and its end time is the
    /// end of its last period (`endSection`). Falls back to "today's first class"
    /// for the whole card if section times are unavailable or any period of any
    /// course today has no valid configured time.
    static func selectNextClass(
        courses: [CourseItem],
        sectionTimes: SectionTimes?,
        now: Date,
        calendar: Calendar? = nil
    ) -> HomeNextClassSelection {
        let resolvedCalendar = calendar ?? SchedulePresentation.campusCalendar
        let ordered = SchedulePresentation.orderedCourses(courses)
        guard let first = ordered.first else {
            return .noCourses
        }
        let fallback = HomeNextClassSelection.fallbackFirst(
            course: first,
            remaining: Array(ordered.dropFirst())
        )

        guard let sectionTimes,
              let campus = sectionTimes.defaultCampusEntry else {
            return fallback
        }

        let periodsByNumber = Dictionary(
            campus.periods.map { ($0.number, $0) },
            uniquingKeysWith: { firstPeriod, _ in firstPeriod }
        )

        var resolvedWindows: [(course: CourseItem, startText: String, endDate: Date)] = []
        resolvedWindows.reserveCapacity(ordered.count)

        for course in ordered {
            guard course.startSection >= 1,
                  course.endSection >= course.startSection else {
                return fallback
            }
            for section in course.startSection...course.endSection {
                guard let period = periodsByNumber[section],
                      parseClockTime(period.start) != nil,
                      parseClockTime(period.end) != nil else {
                    return fallback
                }
            }
            guard let startPeriod = periodsByNumber[course.startSection],
                  let endPeriod = periodsByNumber[course.endSection],
                  let endClock = parseClockTime(endPeriod.end),
                  let endDate = dateOnSameCampusDay(
                      as: now,
                      hour: endClock.hour,
                      minute: endClock.minute,
                      calendar: resolvedCalendar
                  ) else {
                return fallback
            }
            let startText = startPeriod.start.trimmingCharacters(in: .whitespacesAndNewlines)
            resolvedWindows.append((course: course, startText: startText, endDate: endDate))
        }

        let upcoming = resolvedWindows.filter { $0.endDate > now }
        guard let nextEntry = upcoming.first,
              let earliestEndDate = upcoming.map(\.endDate).min() else {
            return .allEnded
        }

        return .next(
            course: nextEntry.course,
            startTimeText: nextEntry.startText,
            remaining: Array(upcoming.dropFirst().map(\.course)),
            nextEvaluationDate: earliestEndDate
        )
    }

    /// Returns the HH:mm start time of a course's first period in the default campus, if known.
    static func startTimeText(for course: CourseItem, in sectionTimes: SectionTimes?) -> String? {
        guard let period = sectionTimes?.period(for: course.startSection),
              parseClockTime(period.start) != nil else {
            return nil
        }
        return period.start.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Parses a strict `HH:mm` clock string (00:00...23:59).
    static func parseClockTime(_ raw: String) -> (hour: Int, minute: Int)? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2,
              parts[0].count == 2,
              parts[1].count == 2,
              let hour = Int(parts[0]),
              let minute = Int(parts[1]),
              (0...23).contains(hour),
              (0...59).contains(minute) else {
            return nil
        }
        return (hour, minute)
    }

    static func dateOnSameCampusDay(
        as reference: Date,
        hour: Int,
        minute: Int,
        calendar: Calendar? = nil
    ) -> Date? {
        let resolvedCalendar = calendar ?? SchedulePresentation.campusCalendar
        var components = resolvedCalendar.dateComponents([.year, .month, .day], from: reference)
        components.timeZone = resolvedCalendar.timeZone
        components.hour = hour
        components.minute = minute
        components.second = 0
        components.nanosecond = 0
        return resolvedCalendar.date(from: components)
    }
}
