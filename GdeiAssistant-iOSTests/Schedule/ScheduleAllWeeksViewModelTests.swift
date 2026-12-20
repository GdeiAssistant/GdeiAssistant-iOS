import XCTest
@testable import GdeiAssistant_iOS

/// Timetable state when the server cannot tell the current week (`week: 0`).
@MainActor
final class ScheduleAllWeeksViewModelTests: XCTestCase {
    private func monday() throws -> Date {
        // Monday 2026-10-12 00:30 in Beijing.
        try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-11T16:30:00Z"))
    }

    private func course(_ id: String, day: Int, section: Int, weeks: [Int]) -> CourseItem {
        CourseItem(
            id: id,
            courseName: id,
            teacherName: "",
            location: "",
            dayOfWeek: day,
            startSection: section,
            endSection: section + 1,
            weekIndices: weeks
        )
    }

    private func schedule(weekIndex: Int, courses: [CourseItem]) -> WeeklySchedule {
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

    private var term: [CourseItem] {
        [
            course("calculus", day: 1, section: 1, weeks: Array(1...16)),
            course("data", day: 3, section: 3, weeks: Array(1...8)),
            course("systems", day: 3, section: 3, weeks: Array(9...16))
        ]
    }

    private var weekThree: [CourseItem] {
        [
            course("calculus", day: 1, section: 1, weeks: Array(1...16)),
            course("data", day: 3, section: 3, weeks: Array(1...8))
        ]
    }

    func testUnknownWeekShowsEveryCourseUnderAllWeeksWithoutDates() async throws {
        let repository = AllWeeksScheduleStub(current: schedule(weekIndex: 0, courses: term))
        let date = try monday()
        let viewModel = ScheduleViewModel(repository: repository, now: { date })

        await viewModel.loadIfNeeded()

        XCTAssertEqual(repository.requests, [.currentOrAllWeeks])
        XCTAssertEqual(viewModel.selectedWeekIndex, ScheduleWeeks.allWeeks)
        XCTAssertTrue(viewModel.weekUnknown)
        XCTAssertTrue(viewModel.showsAllWeeks)
        XCTAssertNil(viewModel.errorMessage)
        XCTAssertEqual(viewModel.schedule?.days.flatMap(\.courses).map(\.id), ["calculus", "data", "systems"])
        XCTAssertEqual(viewModel.weekPickerOptions.first, ScheduleWeeks.allWeeks)
        XCTAssertEqual(viewModel.weekPickerOptions.count, SchedulePresentation.weekCount + 1)
        XCTAssertNil(viewModel.serverCurrentWeekIndex)
        XCTAssertNil(viewModel.serverCurrentWeekMonday)
        XCTAssertFalse(viewModel.showsCurrentWeekDates)
        XCTAssertNil(viewModel.dayDateNumber(for: 1))
        XCTAssertNil(viewModel.dayDateText(for: 1))
        XCTAssertNil(viewModel.todayHighlightDayOfWeek)
        XCTAssertNil(viewModel.firstCourseIDOfToday(for: 1))
        XCTAssertNil(viewModel.tomorrowSummary())
        XCTAssertFalse(viewModel.canGoToPreviousWeek)
    }

    func testChoosingAWeekRequestsItAndAllWeeksReturnsToTheRequestWithoutAWeek() async throws {
        let repository = AllWeeksScheduleStub(current: schedule(weekIndex: 0, courses: term))
        repository.weeks[3] = schedule(weekIndex: 3, courses: weekThree)
        let date = try monday()
        let viewModel = ScheduleViewModel(repository: repository, now: { date })
        await viewModel.loadIfNeeded()

        await viewModel.selectWeek(3)
        XCTAssertEqual(viewModel.selectedWeekIndex, 3)
        XCTAssertEqual(viewModel.schedule?.weekIndex, 3)
        XCTAssertFalse(viewModel.showsAllWeeks)
        XCTAssertTrue(viewModel.weekUnknown)
        XCTAssertTrue(viewModel.canGoToPreviousWeek)
        // An explicit week never becomes the current week: no dates or today highlight.
        XCTAssertNil(viewModel.serverCurrentWeekIndex)
        XCTAssertNil(viewModel.dayDateNumber(for: 1))
        XCTAssertNil(viewModel.todayHighlightDayOfWeek)
        XCTAssertEqual(viewModel.schedule?.days.flatMap(\.courses).map(\.id), ["calculus", "data"])

        // A refresh repeats the explicit week.
        await viewModel.loadSchedule()
        XCTAssertEqual(viewModel.selectedWeekIndex, 3)

        await viewModel.selectWeek(ScheduleWeeks.allWeeks)
        XCTAssertEqual(viewModel.selectedWeekIndex, ScheduleWeeks.allWeeks)
        XCTAssertTrue(viewModel.showsAllWeeks)
        XCTAssertTrue(viewModel.weekUnknown)

        XCTAssertEqual(repository.requests, [.currentOrAllWeeks, .week(3), .week(3), .currentOrAllWeeks])
    }

    func testRefreshInAllWeeksAsksWithoutAWeekAgain() async throws {
        let repository = AllWeeksScheduleStub(current: schedule(weekIndex: 0, courses: term))
        let date = try monday()
        let viewModel = ScheduleViewModel(repository: repository, now: { date })
        await viewModel.loadIfNeeded()

        await viewModel.loadSchedule()

        XCTAssertEqual(repository.requests, [.currentOrAllWeeks, .currentOrAllWeeks])
        XCTAssertEqual(viewModel.selectedWeekIndex, ScheduleWeeks.allWeeks)
    }

    func testPreviousAndNextAtTheAllWeeksBoundary() async throws {
        let repository = AllWeeksScheduleStub(current: schedule(weekIndex: 0, courses: term))
        repository.weeks[1] = schedule(weekIndex: 1, courses: weekThree)
        let date = try monday()
        let viewModel = ScheduleViewModel(repository: repository, now: { date })
        await viewModel.loadIfNeeded()

        // "All weeks" is the first entry: previous does nothing.
        await viewModel.previousWeek()
        XCTAssertEqual(repository.requests, [.currentOrAllWeeks])

        await viewModel.nextWeek()
        XCTAssertEqual(viewModel.selectedWeekIndex, 1)

        await viewModel.previousWeek()
        XCTAssertEqual(viewModel.selectedWeekIndex, ScheduleWeeks.allWeeks)
        XCTAssertTrue(viewModel.showsAllWeeks)
        XCTAssertEqual(repository.requests, [.currentOrAllWeeks, .week(1), .currentOrAllWeeks])
    }

    func testAnExplicitWeekAnsweredWithZeroKeepsTheRequestedWeek() async throws {
        let repository = AllWeeksScheduleStub(current: schedule(weekIndex: 0, courses: term))
        repository.weeks[5] = schedule(weekIndex: 0, courses: [])
        let date = try monday()
        let viewModel = ScheduleViewModel(repository: repository, now: { date })
        await viewModel.loadIfNeeded()

        await viewModel.selectWeek(5)

        XCTAssertEqual(viewModel.selectedWeekIndex, 5)
        XCTAssertEqual(viewModel.schedule?.weekIndex, 5)
        XCTAssertFalse(viewModel.showsAllWeeks)
        XCTAssertTrue(viewModel.weekUnknown)
    }

    func testKnownServerWeekKeepsTheOriginalRequestsAndState() async throws {
        let repository = AllWeeksScheduleStub(current: schedule(weekIndex: 12, courses: weekThree))
        repository.weeks[1] = schedule(weekIndex: 1, courses: [])
        repository.weeks[11] = schedule(weekIndex: 11, courses: [])
        repository.weeks[20] = schedule(weekIndex: 20, courses: [])
        let date = try monday()
        let viewModel = ScheduleViewModel(repository: repository, now: { date })
        await viewModel.loadIfNeeded()

        XCTAssertEqual(viewModel.selectedWeekIndex, 12)
        XCTAssertEqual(viewModel.serverCurrentWeekIndex, 12)
        XCTAssertNotNil(viewModel.serverCurrentWeekMonday)
        XCTAssertTrue(viewModel.showsCurrentWeekDates)
        XCTAssertFalse(viewModel.weekUnknown)
        XCTAssertFalse(viewModel.showsAllWeeks)
        // A known week offers no picker: the header keeps its original caption.
        XCTAssertEqual(viewModel.weekPickerOptions, [])
        XCTAssertTrue(viewModel.canGoToPreviousWeek)

        await viewModel.previousWeek()
        XCTAssertEqual(viewModel.selectedWeekIndex, 11)

        // Without an unknown week there is no "All weeks": 0 resolves to week 1.
        await viewModel.selectWeek(ScheduleWeeks.allWeeks)
        XCTAssertEqual(viewModel.selectedWeekIndex, 1)
        XCTAssertFalse(viewModel.showsAllWeeks)

        await viewModel.selectWeek(99)
        XCTAssertEqual(viewModel.selectedWeekIndex, 20)
        XCTAssertEqual(viewModel.serverCurrentWeekIndex, 12)

        XCTAssertEqual(repository.requests, [.currentOrAllWeeks, .week(11), .week(1), .week(20)])
    }

    func testALaterKnownWeekClearsTheUnknownState() async throws {
        let repository = AllWeeksScheduleStub(current: schedule(weekIndex: 0, courses: term))
        let date = try monday()
        let viewModel = ScheduleViewModel(repository: repository, now: { date })
        await viewModel.loadIfNeeded()
        XCTAssertTrue(viewModel.weekUnknown)

        repository.current = schedule(weekIndex: 3, courses: weekThree)
        await viewModel.loadSchedule()

        XCTAssertFalse(viewModel.weekUnknown)
        XCTAssertFalse(viewModel.showsAllWeeks)
        XCTAssertEqual(viewModel.weekPickerOptions, [])
        XCTAssertEqual(viewModel.selectedWeekIndex, 3)
        XCTAssertEqual(viewModel.serverCurrentWeekIndex, 3)
        XCTAssertNotNil(viewModel.serverCurrentWeekMonday)
    }
}

@MainActor
private final class AllWeeksScheduleStub: ScheduleRepository {
    enum Request: Equatable {
        case currentOrAllWeeks
        case strictCurrent
        case week(Int?)
    }

    var current: WeeklySchedule
    var weeks: [Int: WeeklySchedule] = [:]
    private(set) var requests: [Request] = []

    init(current: WeeklySchedule) {
        self.current = current
    }

    nonisolated deinit {}

    func fetchWeeklySchedule(weekIndex: Int?) async throws -> WeeklySchedule {
        requests.append(.week(weekIndex))
        guard let weekIndex, let schedule = weeks[weekIndex] else {
            throw ScheduleSectionTimesError.unavailable
        }
        return schedule
    }

    func fetchCurrentWeeklySchedule() async throws -> WeeklySchedule {
        requests.append(.strictCurrent)
        return current
    }

    func fetchCurrentOrAllWeeksSchedule() async throws -> WeeklySchedule {
        requests.append(.currentOrAllWeeks)
        return current
    }
}
