import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class ScheduleViewModelTests: XCTestCase {
    private func beijingDate(_ iso8601: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: iso8601))
    }

    private func course(
        _ id: String,
        day: Int,
        section: Int,
        weeks: [Int] = []
    ) -> CourseItem {
        CourseItem(
            id: id,
            courseName: id,
            teacherName: "Teacher",
            location: "Teaching Building A101",
            dayOfWeek: day,
            startSection: section,
            endSection: section + 1,
            weekIndices: weeks
        )
    }

    private func day(_ dayOfWeek: Int, courses: [CourseItem]) -> CourseDaySection {
        CourseDaySection(
            dayOfWeek: dayOfWeek,
            dayTitle: "Day \(dayOfWeek)",
            dateText: "",
            courses: courses
        )
    }

    private func schedule(weekIndex: Int, days: [CourseDaySection]) -> WeeklySchedule {
        WeeklySchedule(weekIndex: weekIndex, termName: "Synthetic", days: days)
    }

    func testCurrentServerWeekShowsDatesAndTodayHighlight() async throws {
        let monday = try beijingDate("2026-10-11T16:30:00Z")
        let repository = ScheduleViewModelRepositoryStub(
            schedule: schedule(
                weekIndex: 8,
                days: [day(1, courses: [course("monday", day: 1, section: 1)])]
            )
        )
        let viewModel = ScheduleViewModel(repository: repository, now: { monday })

        XCTAssertFalse(viewModel.showsCurrentWeekDates)
        XCTAssertNil(viewModel.dayDateNumber(for: 1))

        await viewModel.loadIfNeeded()

        XCTAssertEqual(viewModel.serverCurrentWeekIndex, 8)
        XCTAssertTrue(viewModel.showsCurrentWeekDates)
        XCTAssertEqual(viewModel.dayDateNumber(for: 1), 12)
        XCTAssertEqual(viewModel.dayDateNumber(for: 7), 18)
        XCTAssertEqual(viewModel.todayHighlightDayOfWeek, 1)
        let dateText = try XCTUnwrap(viewModel.dayDateText(for: 1))
        XCTAssertNotEqual(dateText, "12")
        XCTAssertTrue(dateText.contains("12"), dateText)
    }

    func testAnotherWeekHidesDatesAndTodayHighlight() async throws {
        let monday = try beijingDate("2026-10-11T16:30:00Z")
        let repository = ScheduleViewModelRepositoryStub(
            schedule: schedule(
                weekIndex: 8,
                days: [day(1, courses: [course("monday", day: 1, section: 1)])]
            )
        )
        let viewModel = ScheduleViewModel(
            repository: repository,
            initialWeekIndex: 7,
            currentWeekIndex: 8,
            now: { monday }
        )

        await viewModel.loadIfNeeded()

        XCTAssertEqual(viewModel.schedule?.weekIndex, 7)
        XCTAssertFalse(viewModel.showsCurrentWeekDates)
        XCTAssertNil(viewModel.dayDateNumber(for: 1))
        XCTAssertNil(viewModel.dayDateText(for: 1))
        XCTAssertNil(viewModel.todayHighlightDayOfWeek)
    }

    func testUnknownServerWeekHidesDatesAndTodayHighlight() throws {
        let monday = try beijingDate("2026-10-11T16:30:00Z")
        let repository = ScheduleViewModelRepositoryStub(
            schedule: schedule(weekIndex: 8, days: [])
        )
        let viewModel = ScheduleViewModel(repository: repository, now: { monday })

        XCTAssertNil(viewModel.serverCurrentWeekIndex)
        XCTAssertFalse(viewModel.showsCurrentWeekDates)
        XCTAssertNil(viewModel.dayDateNumber(for: 1))
        XCTAssertNil(viewModel.todayHighlightDayOfWeek)
    }

    func testDatesHideAfterTheBeijingWeekBoundaryPasses() async throws {
        let sundayNight = try beijingDate("2026-10-11T15:30:00Z")
        let mondayMorning = try beijingDate("2026-10-11T16:30:00Z")
        let clock = MutableScheduleClock(sundayNight)
        let repository = ScheduleViewModelRepositoryStub(
            schedule: schedule(
                weekIndex: 8,
                days: [day(1, courses: [course("monday", day: 1, section: 1)])]
            )
        )
        let viewModel = ScheduleViewModel(repository: repository, now: { clock.date })

        await viewModel.loadIfNeeded()
        XCTAssertTrue(viewModel.showsCurrentWeekDates)
        XCTAssertEqual(viewModel.dayDateNumber(for: 1), 5)
        XCTAssertEqual(viewModel.todayHighlightDayOfWeek, 7)

        clock.date = mondayMorning

        XCTAssertFalse(viewModel.showsCurrentWeekDates)
        XCTAssertNil(viewModel.dayDateNumber(for: 1))
        XCTAssertNil(viewModel.todayHighlightDayOfWeek)
    }

    func testWeekCarriedInFromThePreviousWeekStaysHidden() async throws {
        let sundayNight = try beijingDate("2026-10-11T15:30:00Z")
        let mondayMorning = try beijingDate("2026-10-11T16:30:00Z")
        let repository = ScheduleViewModelRepositoryStub(
            schedule: schedule(
                weekIndex: 8,
                days: [day(1, courses: [course("monday", day: 1, section: 1)])]
            )
        )
        let viewModel = ScheduleViewModel(
            repository: repository,
            initialWeekIndex: 8,
            currentWeekIndex: 8,
            currentWeekLearnedAt: sundayNight,
            now: { mondayMorning }
        )

        await viewModel.loadIfNeeded()

        XCTAssertEqual(viewModel.schedule?.weekIndex, 8)
        XCTAssertFalse(viewModel.showsCurrentWeekDates)
        XCTAssertNil(viewModel.dayDateNumber(for: 1))
        XCTAssertNil(viewModel.todayHighlightDayOfWeek)
    }

    func testSelectDayClampsAndSelectedDayCoursesFollowSelection() async throws {
        let monday = try beijingDate("2026-10-11T16:30:00Z")
        let repository = ScheduleViewModelRepositoryStub(
            schedule: schedule(
                weekIndex: 8,
                days: [
                    day(1, courses: [
                        course("late", day: 1, section: 5),
                        course("early", day: 1, section: 1)
                    ]),
                    day(3, courses: [course("wednesday", day: 3, section: 3)])
                ]
            )
        )
        let viewModel = ScheduleViewModel(repository: repository, now: { monday })
        await viewModel.loadIfNeeded()

        viewModel.selectDay(3)
        XCTAssertEqual(viewModel.selectedDayOfWeek, 3)
        XCTAssertEqual(viewModel.selectedDayCourses.map(\.id), ["wednesday"])

        viewModel.selectDay(0)
        XCTAssertEqual(viewModel.selectedDayOfWeek, 1)
        XCTAssertEqual(viewModel.selectedDayCourses.map(\.id), ["early", "late"])

        viewModel.selectDay(99)
        XCTAssertEqual(viewModel.selectedDayOfWeek, 7)
        XCTAssertEqual(viewModel.selectedDayCourses.map(\.id), [])
    }

    func testDefaultSelectedDayIsBeijingToday() throws {
        let mondayInBeijing = try beijingDate("2026-10-11T16:30:00Z")
        let mondayModel = ScheduleViewModel(
            repository: ScheduleViewModelRepositoryStub(schedule: schedule(weekIndex: 8, days: [])),
            now: { mondayInBeijing }
        )
        XCTAssertEqual(mondayModel.selectedDayOfWeek, 1)

        let sundayInBeijing = try beijingDate("2026-10-10T16:30:00Z")
        let sundayModel = ScheduleViewModel(
            repository: ScheduleViewModelRepositoryStub(schedule: schedule(weekIndex: 8, days: [])),
            now: { sundayInBeijing }
        )
        XCTAssertEqual(sundayModel.selectedDayOfWeek, 7)
    }
}

private final class MutableScheduleClock {
    var date: Date

    init(_ date: Date) {
        self.date = date
    }
}

@MainActor
private final class ScheduleViewModelRepositoryStub: ScheduleRepository {
    private let base: WeeklySchedule
    private(set) var requestedWeeks: [Int?] = []

    init(schedule: WeeklySchedule) {
        self.base = schedule
    }

    nonisolated deinit {}

    func fetchWeeklySchedule(weekIndex: Int?) async throws -> WeeklySchedule {
        requestedWeeks.append(weekIndex)
        let resolvedWeek = weekIndex ?? base.weekIndex
        return WeeklySchedule(weekIndex: resolvedWeek, termName: base.termName, days: base.days)
    }

    func fetchCurrentWeeklySchedule() async throws -> WeeklySchedule {
        requestedWeeks.append(nil)
        return base
    }
}
