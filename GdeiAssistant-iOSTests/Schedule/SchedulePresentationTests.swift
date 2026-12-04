import XCTest
@testable import GdeiAssistant_iOS

final class SchedulePresentationTests: XCTestCase {
    private func localize(_ key: String) -> String {
        switch key {
        case "home.schedule.headline.none": return "今天没有课"
        case "home.schedule.headline.one": return "今天 1 节课，第一节在%@"
        case "home.schedule.headline.oneNoRoom": return "今天 1 节课"
        case "home.schedule.headline.many": return "今天 %d 节课，第一节在%@"
        case "home.schedule.headline.manyNoRoom": return "今天 %d 节课"
        default: return key
        }
    }

    private func course(
        _ id: String,
        section: Int,
        location: String,
        day: Int = 1
    ) -> CourseItem {
        CourseItem(
            id: id,
            courseName: id,
            teacherName: "Teacher",
            location: location,
            dayOfWeek: day,
            startSection: section,
            endSection: section + 1,
            weekIndices: []
        )
    }

    func testHeadlineWithoutRoom() {
        XCTAssertEqual(
            SchedulePresentation.headline(courses: [], localize: localize),
            "今天没有课"
        )
        XCTAssertEqual(
            SchedulePresentation.headline(
                courses: [course("one", section: 1, location: "")],
                localize: localize
            ),
            "今天 1 节课"
        )
        XCTAssertEqual(
            SchedulePresentation.headline(
                courses: [
                    course("late", section: 5, location: ""),
                    course("early", section: 1, location: "")
                ],
                localize: localize
            ),
            "今天 2 节课"
        )
    }

    func testHeadlineJoinsFirstRoomAndOrdersSections() {
        XCTAssertEqual(
            SchedulePresentation.headline(
                courses: [course("one", section: 3, location: "教学楼 D202")],
                localize: localize
            ),
            "今天 1 节课，第一节在教学楼 D202"
        )
        XCTAssertEqual(
            SchedulePresentation.headline(
                courses: [
                    course("late", section: 5, location: "实验楼 B204"),
                    course("early", section: 1, location: "教学楼 D202")
                ],
                localize: localize
            ),
            "今天 2 节课，第一节在教学楼 D202"
        )
    }

    func testSectionLabelComesFromZeroBasedRowAndLength() {
        XCTAssertEqual(SchedulePresentation.sectionLabel(startRow: 0, length: 2), "1–2")
        XCTAssertEqual(SchedulePresentation.sectionLabel(startRow: 2, length: 1), "3")
        XCTAssertEqual(SchedulePresentation.sectionLabel(startRow: 8, length: 2), "9–10")
        XCTAssertEqual(SchedulePresentation.sectionLabel(startSection: 1, endSection: 2), "1–2")
    }

    func testRoomPlateSplitsAtLastSpace() {
        XCTAssertEqual(
            SchedulePresentation.roomPlate(location: "教学楼 D202", roomFallback: "教室"),
            RoomPlate(label: "教学楼", code: "D202")
        )
        XCTAssertEqual(
            SchedulePresentation.roomPlate(location: "海珠校区 教学楼 A101", roomFallback: "教室"),
            RoomPlate(label: "海珠校区 教学楼", code: "A101")
        )
        XCTAssertEqual(
            SchedulePresentation.roomPlate(location: "D202", roomFallback: "教室"),
            RoomPlate(label: "教室", code: "D202")
        )
        XCTAssertNil(SchedulePresentation.roomPlate(location: "", roomFallback: "教室"))
        XCTAssertNil(SchedulePresentation.roomPlate(location: "   ", roomFallback: "教室"))
    }

    func testBeijingTodayDiffersFromUTCDay() throws {
        let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-11T16:30:00Z"))

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        XCTAssertEqual(utc.component(.day, from: instant), 11)
        XCTAssertEqual(utc.component(.weekday, from: instant), 1)

        XCTAssertEqual(SchedulePresentation.weekdayIndex(for: instant), 1)
        XCTAssertEqual(SchedulePresentation.dayNumber(forWeekday: 1, inWeekContaining: instant), 12)
        XCTAssertEqual(SchedulePresentation.dayNumber(forWeekday: 7, inWeekContaining: instant), 18)
    }

    func testMonthDayUsesBeijingDateAndSelectedLocale() throws {
        // 16:30 UTC on Dec 3 is already Dec 4 in Beijing.
        let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-03T16:30:00Z"))

        XCTAssertEqual(
            SchedulePresentation.monthDay(
                forWeekday: 5,
                inWeekContaining: instant,
                locale: Locale(identifier: "zh-CN")
            ),
            "12月4日"
        )
        XCTAssertEqual(
            SchedulePresentation.monthDay(
                forWeekday: 5,
                inWeekContaining: instant,
                locale: Locale(identifier: "en")
            ),
            "Dec 4"
        )
    }

    func testMonthDayStaysLocalizedForEveryAppLanguage() throws {
        let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-03T16:30:00Z"))

        for language in AppLanguage.allCases {
            let text = SchedulePresentation.monthDay(
                forWeekday: 5,
                inWeekContaining: instant,
                locale: AppLanguage.locale(for: language.rawValue)
            )
            XCTAssertFalse(text.isEmpty, language.rawValue)
            // Never a bare day-of-month that could read like a course count.
            XCTAssertNotEqual(text, "4", language.rawValue)
            XCTAssertTrue(text.contains("4"), "\(language.rawValue): \(text)")
        }
    }

    @MainActor
    func testDayDatesStayHiddenUntilServerWeekIsKnown() async throws {
        let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-11T16:30:00Z"))
        let schedule = WeeklySchedule(
            weekIndex: 8,
            termName: "Synthetic",
            days: [
                CourseDaySection(dayOfWeek: 1, dayTitle: "周一", dateText: "", courses: [])
            ]
        )
        let repository = SchedulePresentationStub(schedule: schedule)

        let implicitCurrentWeek = ScheduleViewModel(repository: repository, now: { instant })
        XCTAssertFalse(implicitCurrentWeek.showsCurrentWeekDates)
        XCTAssertNil(implicitCurrentWeek.dayDateNumber(for: 1))

        await implicitCurrentWeek.loadIfNeeded()
        XCTAssertTrue(implicitCurrentWeek.showsCurrentWeekDates)
        XCTAssertEqual(implicitCurrentWeek.dayDateNumber(for: 1), 12)
        XCTAssertEqual(implicitCurrentWeek.todayHighlightDayOfWeek, 1)

        let explicitWeek = ScheduleViewModel(
            repository: repository,
            initialWeekIndex: 8,
            now: { instant }
        )
        await explicitWeek.loadIfNeeded()
        XCTAssertFalse(explicitWeek.showsCurrentWeekDates)
        XCTAssertNil(explicitWeek.dayDateNumber(for: 1))
        XCTAssertNil(explicitWeek.todayHighlightDayOfWeek)
    }
}

@MainActor
private final class SchedulePresentationStub: ScheduleRepository {
    let schedule: WeeklySchedule

    init(schedule: WeeklySchedule) {
        self.schedule = schedule
    }

    nonisolated deinit {}

    func fetchWeeklySchedule(weekIndex: Int?) async throws -> WeeklySchedule {
        schedule
    }

    func fetchCurrentWeeklySchedule() async throws -> WeeklySchedule {
        schedule
    }
}
