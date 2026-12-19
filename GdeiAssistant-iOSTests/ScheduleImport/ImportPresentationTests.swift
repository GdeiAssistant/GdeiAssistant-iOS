import Foundation
import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class ImportPresentationTests: XCTestCase {
    private let school = ImportSchool(id: "A", name: "Example Academy", initial: "E")

    private func course(
        _ name: String,
        day: Int,
        weeks: [Int],
        sections: ClosedRange<Int>? = 1...2,
        times: (String, String)? = nil
    ) -> ImportedCourse {
        ImportedCourse(name: name, teacher: "", position: "", day: day, weeks: weeks,
            startSection: times == nil ? sections?.lowerBound : nil,
            endSection: times == nil ? sections?.upperBound : nil,
            isCustomTime: times != nil, customStartTime: times?.0, customEndTime: times?.1, credit: nil)
    }

    private func table(courses: [ImportedCourse], start: String? = nil, totalWeeks: Int = 20) -> LocalTimetable {
        var session = ImportSession()
        session.courses = courses
        session.completed = true
        if let start {
            session.config = CourseConfig(semesterStartDate: start, dateSpecified: true, semesterTotalWeeks: totalWeeks,
                defaultClassDuration: 45, defaultBreakDuration: 10, firstDayOfWeek: 1)
        }
        return LocalTimetable(schoolID: "A", schoolName: "Example Academy", adapterID: "PORTAL",
            catalogCommit: String(repeating: "a", count: 40), importedAtMillis: 0, isUnencrypted: false,
            session: session)
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        let calendar = SchedulePresentation.campusCalendar
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
    }

    func testStepMapping() {
        XCTAssertEqual(ImportPresentation.step(ImportState()), .loading)
        XCTAssertEqual(ImportPresentation.step(ImportState(phase: .search)), .search)
        XCTAssertEqual(ImportPresentation.step(ImportState(phase: .opening)), .opening)
        XCTAssertEqual(ImportPresentation.step(ImportState(phase: .school)), .school)
        XCTAssertEqual(ImportPresentation.step(ImportState(phase: .page)), .page)
        XCTAssertEqual(ImportPresentation.step(ImportState(phase: .running)), .page)
        XCTAssertEqual(ImportPresentation.step(ImportState(phase: .review)), .review)
        XCTAssertEqual(ImportPresentation.step(ImportState(phase: .saving)), .review)
        XCTAssertEqual(ImportPresentation.step(ImportState(phase: .saved)), .done)
        XCTAssertEqual(ImportPresentation.step(ImportState(phase: .failed, error: .noNetwork)), .indexError)
        XCTAssertEqual(ImportPresentation.step(ImportState(phase: .failed, results: [school], error: .verification)), .search)
        XCTAssertEqual(ImportPresentation.step(ImportState(phase: .failed, results: [school], school: school,
                                                           error: .pageRefused)), .school)
    }

    func testVisibleProblemHidesCancellation() {
        XCTAssertNil(ImportPresentation.visibleProblem(ImportState(phase: .failed, school: school, error: .cancelled)))
        XCTAssertEqual(ImportPresentation.visibleProblem(ImportState(phase: .failed, school: school, error: .noNetwork)),
                       .noNetwork)
        XCTAssertNil(ImportPresentation.visibleProblem(ImportState(phase: .search)))
    }

    func testBackActions() {
        XCTAssertEqual(ImportPresentation.backAction(ImportState()), .leave)
        XCTAssertEqual(ImportPresentation.backAction(ImportState(phase: .search)), .leave)
        XCTAssertEqual(ImportPresentation.backAction(ImportState(phase: .saved)), .leave)
        XCTAssertEqual(ImportPresentation.backAction(ImportState(phase: .opening)), .toSearch)
        XCTAssertEqual(ImportPresentation.backAction(ImportState(phase: .school)), .toSearch)
        XCTAssertEqual(ImportPresentation.backAction(ImportState(phase: .page)), .cancelAttempt)
        XCTAssertEqual(ImportPresentation.backAction(ImportState(phase: .running), canGoBackInPage: true), .pageBack)
        XCTAssertEqual(ImportPresentation.backAction(ImportState(phase: .review)), .confirmDiscard)
        XCTAssertEqual(ImportPresentation.backAction(ImportState(phase: .saving)), .ignore)
    }

    func testPageRefusedOnlyWhileOnPage() {
        XCTAssertTrue(ImportPresentation.isPageRefused(ImportState(phase: .page, error: .pageRefused)))
        XCTAssertFalse(ImportPresentation.isPageRefused(ImportState(phase: .running, error: .pageRefused)))
        XCTAssertFalse(ImportPresentation.isPageRefused(ImportState(phase: .page, error: .noNetwork)))
    }

    func testSchoolGroupingSortsLettersAndPutsOthersLast() {
        let schools = [
            ImportSchool(id: "3", name: "Beta", initial: "b"),
            ImportSchool(id: "1", name: "Zeta", initial: "1"),
            ImportSchool(id: "2", name: "Alpha", initial: "A"),
            ImportSchool(id: "5", name: "Bear", initial: "B"),
            ImportSchool(id: "4", name: "Empty", initial: "  "),
            ImportSchool(id: "6", name: "Bear", initial: "B")
        ]
        let sections = ImportPresentation.groupSchools(schools, locale: Locale(identifier: "en_US"))
        XCTAssertEqual(sections.map(\.letter), ["A", "B", "#"])
        XCTAssertEqual(sections[1].schools.map(\.id), ["5", "6", "3"])
        XCTAssertEqual(sections[2].schools.map(\.id), ["4", "1"])
        XCTAssertTrue(ImportPresentation.groupSchools([]).isEmpty)
    }

    func testHiddenReasonsCollapseIntoCalmGroups() {
        XCTAssertEqual(ImportPresentation.hiddenGroups([:]), [])
        XCTAssertEqual(ImportPresentation.hiddenGroups(["a": .testTool]), [])
        XCTAssertEqual(ImportPresentation.hiddenGroups(["a": .malformedURL, "b": .emptyURL]), [.missingAddress])
        XCTAssertEqual(ImportPresentation.hiddenGroups(["a": .emptyURL, "b": .httpOutsideEdu, "c": .ipLiteral,
                                                        "d": .credentials, "e": .scheme]),
                       [.unverifiedAddress, .missingAddress])
    }

    func testProblemKeys() {
        XCTAssertEqual(ImportPresentation.indexProblemKey(.verification), "scheduleImport.errorVerification")
        XCTAssertEqual(ImportPresentation.indexProblemKey(.noNetwork), "scheduleImport.errorNetwork")
        XCTAssertEqual(ImportPresentation.indexProblemKey(nil), "scheduleImport.errorNetwork")
        XCTAssertEqual(ImportPresentation.openProblemKey(.noNetwork), "scheduleImport.openFailed")
        XCTAssertEqual(ImportPresentation.attemptProblemKey(.cancelled), "scheduleImport.failedRefused")
        XCTAssertEqual(ImportPresentation.attemptProblemKey(.storage), "scheduleImport.saveFailed")
        XCTAssertEqual(ImportPresentation.saveProblemKey(.validation), "scheduleImport.saveInvalid")
        XCTAssertEqual(ImportPresentation.saveProblemKey(.storage), "scheduleImport.saveFailed")
    }

    func testAdapterTexts() {
        let adapter = ScheduleAdapter(id: "PORTAL", name: " ", category: "COURSE", importURL: "https://example.edu.cn/",
            allowedHosts: ["example.edu.cn"], script: "portal.js", maintainer: "Lin", description: "")
        XCTAssertEqual(ImportPresentation.adapterTitle(adapter), "PORTAL")
        XCTAssertEqual(ImportPresentation.adapterSubtitle(adapter, maintainerFormat: "by %@"), "COURSE · by Lin")
    }

    func testPromptFeedbackRecognisesReaskedPrompt() {
        let first = ImportPresentation.promptFeedback(previousTip: nil, tip: "Student ID")
        XCTAssertEqual(first.tip, "Student ID")
        XCTAssertNil(first.error)
        let again = ImportPresentation.promptFeedback(previousTip: "Student ID", tip: "Student ID\nDigits only")
        XCTAssertEqual(again.tip, "Student ID")
        XCTAssertEqual(again.error, "Digits only")
        let blank = ImportPresentation.promptFeedback(previousTip: "Student ID", tip: "Student ID\n  ")
        XCTAssertNil(blank.error)
        let other = ImportPresentation.promptFeedback(previousTip: "Name", tip: "Student ID")
        XCTAssertEqual(other.tip, "Student ID")
        XCTAssertNil(other.error)
    }

    func testAlertButtons() {
        let defaults = ImportPresentation.alertButtons(confirm: nil, cancel: " ", fallback: "OK")
        XCTAssertEqual(defaults.confirm, "OK")
        XCTAssertNil(defaults.cancel)
        let custom = ImportPresentation.alertButtons(confirm: "Yes", cancel: "No", fallback: "OK")
        XCTAssertEqual(custom.confirm, "Yes")
        XCTAssertEqual(custom.cancel, "No")
    }

    func testReviewFormatting() {
        let warnings: Set<ImportWarning> = [.beyondTerm, .unencrypted, .noSlots, .customTimes]
        XCTAssertEqual(ImportPresentation.orderedWarnings(warnings), [.unencrypted, .customTimes, .noSlots, .beyondTerm])
        XCTAssertEqual(ImportPresentation.reviewNotes(warnings), [.customTimes, .noSlots, .beyondTerm])
        XCTAssertEqual(ImportPresentation.weekSpan(3...3), "3")
        XCTAssertEqual(ImportPresentation.weekSpan(1...18), "1\u{2013}18")
        XCTAssertEqual(ImportPresentation.reviewSource(schoolName: "Example", adapterName: " "), "Example")
        XCTAssertEqual(ImportPresentation.reviewSource(schoolName: "Example", adapterName: "Portal"), "Example · Portal")
        XCTAssertEqual(ImportPresentation.warningKey(.combo), "scheduleImport.warning.combo")
        XCTAssertEqual(ImportPresentation.warningKey(.unencrypted), "scheduleImport.httpWarning")
    }

    func testRootRouteAccountWinsThenLocalThenLogin() {
        XCTAssertEqual(ImportPresentation.rootRoute(hasAccount: true, isLocalMode: true), .account)
        XCTAssertEqual(ImportPresentation.rootRoute(hasAccount: true, isLocalMode: false), .account)
        XCTAssertEqual(ImportPresentation.rootRoute(hasAccount: false, isLocalMode: true), .local)
        XCTAssertEqual(ImportPresentation.rootRoute(hasAccount: false, isLocalMode: false), .login)
        XCTAssertEqual(ImportPresentation.localEntry(hasTimetable: true), .resume)
        XCTAssertEqual(ImportPresentation.localEntry(hasTimetable: false), .startImport)
    }

    func testWeeksFollowTermStartOrFirstCourse() {
        let dated = table(courses: [course("Math", day: 1, weeks: [3, 4])], start: "2026-09-07", totalWeeks: 18)
        XCTAssertNil(ImportPresentation.currentWeek(dated, today: date(2026, 9, 6)))
        XCTAssertEqual(ImportPresentation.currentWeek(dated, today: date(2026, 9, 7)), 1)
        XCTAssertEqual(ImportPresentation.currentWeek(dated, today: date(2026, 9, 20)), 2)
        XCTAssertNil(ImportPresentation.currentWeek(dated, today: date(2027, 3, 1)))
        XCTAssertEqual(ImportPresentation.initialWeek(dated, today: date(2026, 9, 14)), 2)
        XCTAssertEqual(ImportPresentation.initialWeek(dated, today: date(2027, 3, 1)), 3)
        let undated = table(courses: [course("Art", day: 2, weeks: [5, 7])])
        XCTAssertEqual(ImportPresentation.initialWeek(undated, today: date(2026, 9, 14)), 5)
        XCTAssertEqual(ImportPresentation.initialWeek(table(courses: []), today: date(2026, 9, 14)), 1)
        XCTAssertEqual(ImportPresentation.clampWeek(0, maxWeeks: 18), 1)
        XCTAssertEqual(ImportPresentation.clampWeek(30, maxWeeks: 18), 18)
        XCTAssertEqual(ImportPresentation.clampWeek(3, maxWeeks: 0), 1)
    }

    func testListedCourses() {
        XCTAssertTrue(ImportPresentation.gridFits(totalSections: 10))
        XCTAssertFalse(ImportPresentation.gridFits(totalSections: 11))
        let custom = course("Lab", day: 3, weeks: [1], times: ("19:00", "20:30"))
        let sectioned = course("Gym", day: 1, weeks: [1], sections: 70...71)
        XCTAssertEqual(ImportPresentation.courseTimeText(custom, sectionFormat: "S%d-%d"), "19:00\u{2013}20:30")
        XCTAssertEqual(ImportPresentation.courseTimeText(sectioned, sectionFormat: "S%d-%d"), "S70-71")
        let early = course("Choir", day: 3, weeks: [1], times: ("08:00", "09:00"))
        XCTAssertEqual(ImportPresentation.orderedListCourses([custom, sectioned, early]).map(\.name), ["Gym", "Choir", "Lab"])
    }
}
