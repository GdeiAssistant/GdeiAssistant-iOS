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

    func testScheduleViewModelHighlightsNextCourseAndComputesTomorrowSummary() async throws {
        // 2026-10-12 Monday 11:00 Beijing (03:00Z): period 1-2 ended at 10:00, period 5-6 starts at 14:30.
        let mondayLateMorning = try beijingDate("2026-10-12T03:00:00Z")
        let morning = course("morning", day: 1, section: 1)
        let afternoon = course("afternoon", day: 1, section: 5)
        let tuesdayFirst = course("tuesday", day: 2, section: 3)
        let repository = ScheduleViewModelRepositoryStub(
            schedule: schedule(
                weekIndex: 8,
                days: [
                    day(1, courses: [morning, afternoon]),
                    day(2, courses: [tuesdayFirst])
                ]
            ),
            sectionTimes: MockFactory.makeSectionTimes()
        )
        let viewModel = ScheduleViewModel(repository: repository, now: { mondayLateMorning })
        await viewModel.loadIfNeeded()

        XCTAssertEqual(viewModel.startTimeText(for: morning), "08:30")
        XCTAssertEqual(viewModel.startTimeText(for: afternoon), "14:30")
        XCTAssertEqual(viewModel.firstCourseIDOfToday(for: 1), "morning")
        XCTAssertNil(viewModel.firstCourseIDOfToday(for: 2))
        XCTAssertEqual(viewModel.highlightedCourseID(for: 1), "afternoon")
        XCTAssertNil(viewModel.highlightedCourseID(for: 2))

        let tomorrow = try XCTUnwrap(viewModel.tomorrowSummary())
        XCTAssertEqual(tomorrow.count, 1)
        XCTAssertEqual(tomorrow.firstStartTime, "10:20")
    }

    func testTodayMarkersSkipCoursesNotRunningThisWeek() async throws {
        // Monday 07:00 Beijing, week 8: "elective" only runs in week 9.
        let mondayMorning = try beijingDate("2026-10-11T23:00:00Z")
        let elective = course("elective", day: 1, section: 1, weeks: [9])
        let maths = course("maths", day: 1, section: 1, weeks: [8])
        let repository = ScheduleViewModelRepositoryStub(
            schedule: schedule(weekIndex: 8, days: [day(1, courses: [elective, maths])]),
            sectionTimes: MockFactory.makeSectionTimes()
        )
        let viewModel = ScheduleViewModel(repository: repository, now: { mondayMorning })
        await viewModel.loadIfNeeded()

        XCTAssertEqual(viewModel.firstCourseIDOfToday(for: 1), "maths")
        XCTAssertEqual(viewModel.highlightedCourseID(for: 1), "maths")
    }

    func testTomorrowSummarySkipsCoursesNotRunningThisWeek() async throws {
        // Monday 07:00 Beijing, week 8: on Tuesday only "physics" runs this week.
        let mondayMorning = try beijingDate("2026-10-11T23:00:00Z")
        let earlyElective = course("elective", day: 2, section: 1, weeks: [9])
        let physics = course("physics", day: 2, section: 3, weeks: [8])
        let repository = ScheduleViewModelRepositoryStub(
            schedule: schedule(weekIndex: 8, days: [day(1, courses: []), day(2, courses: [earlyElective, physics])]),
            sectionTimes: MockFactory.makeSectionTimes()
        )
        let viewModel = ScheduleViewModel(repository: repository, now: { mondayMorning })
        await viewModel.loadIfNeeded()

        let tomorrow = try XCTUnwrap(viewModel.tomorrowSummary())
        XCTAssertEqual(tomorrow.count, 1)
        XCTAssertEqual(tomorrow.firstStartTime, "10:20")
    }

    func testScheduleViewModelReusesSessionCachedSectionTimes() async throws {
        let monday = try beijingDate("2026-10-12T03:00:00Z")
        let repository = ScheduleViewModelRepositoryStub(
            schedule: schedule(
                weekIndex: 8,
                days: [day(1, courses: [course("morning", day: 1, section: 1)])]
            ),
            sectionTimes: MockFactory.makeSectionTimes(),
            cachesSectionTimes: true
        )

        let firstViewModel = ScheduleViewModel(repository: repository, now: { monday })
        await firstViewModel.loadIfNeeded()
        XCTAssertEqual(repository.sectionTimesRequests, 1)

        let secondViewModel = ScheduleViewModel(repository: repository, now: { monday })
        XCTAssertNotNil(secondViewModel.sectionTimes)
        await secondViewModel.loadIfNeeded()
        XCTAssertEqual(repository.sectionTimesRequests, 1)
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
    private let sectionTimes: SectionTimes?
    private let cachesSectionTimes: Bool
    private(set) var cachedSectionTimes: SectionTimes?
    private(set) var sectionTimesRequests = 0
    private(set) var requestedWeeks: [Int?] = []

    init(
        schedule: WeeklySchedule,
        sectionTimes: SectionTimes? = nil,
        cachesSectionTimes: Bool = false
    ) {
        self.base = schedule
        self.sectionTimes = sectionTimes
        self.cachesSectionTimes = cachesSectionTimes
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

    func fetchSectionTimes() async throws -> SectionTimes {
        if cachesSectionTimes, let cachedSectionTimes {
            return cachedSectionTimes
        }
        sectionTimesRequests += 1
        guard let sectionTimes else {
            throw ScheduleSectionTimesError.unavailable
        }
        if cachesSectionTimes {
            cachedSectionTimes = sectionTimes
        }
        return sectionTimes
    }
}
