import Foundation

/// Which screen of the import flow represents the current view model state.
nonisolated enum ImportStep: Equatable {
    case loading, indexError, search, opening, school, page, review, done
}

/// What the back control does on each step.
nonisolated enum ImportBack: Equatable {
    case leave, toSearch, pageBack, cancelAttempt, confirmDiscard, ignore
}

/// Plain-language buckets for adapters the catalogue hides. Upstream test tools are not for students.
nonisolated enum HiddenGroup: Int, Comparable {
    case unverifiedAddress, missingAddress

    static func < (lhs: HiddenGroup, rhs: HiddenGroup) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// Schools under one catalogue initial.
nonisolated struct SchoolSection: Equatable, Identifiable {
    let letter: String
    let schools: [ImportSchool]

    var id: String { letter }
}

/// Root destination: an account session always wins, then the saved local timetable, then sign-in.
nonisolated enum LocalRootRoute: Equatable {
    case account, local, login
}

/// What the login screen's secondary entry does.
nonisolated enum LocalEntryAction: Equatable {
    case resume, startImport
}

/// Title and base tip of the prompt shown last, used to recognise a re-asked prompt.
nonisolated struct ImportPromptMemory: Equatable {
    let title: String
    let tip: String
}

/// Pure presentation rules for the on-device import screens and local mode.
/// They hold no UI state, so they can be unit tested without UIKit or WebKit.
enum ImportPresentation {
    static let otherLetter = "#"
    static let maxPickerWeek = 128
    /// Section rows drawn by `ScheduleGridView`.
    static let gridSections = 10
    /// Review warnings in a stable reading order: data safety first, then display limits.
    static let warningOrder: [ImportWarning] = [.unencrypted, .customTimes, .combo, .noSlots, .outsideGrid, .beyondTerm]
    private static let letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"

    // MARK: - Flow

    static func step(_ state: ImportState) -> ImportStep {
        switch state.phase {
        case .index: return .loading
        case .search: return .search
        case .opening: return .opening
        case .school: return .school
        case .page, .running: return .page
        case .review, .saving: return .review
        case .saved: return .done
        case .failed:
            // A failed attempt keeps its school; a failed school download keeps the results.
            if state.school != nil { return .school }
            return state.results.isEmpty ? .indexError : .search
        }
    }

    /// Problem worth showing. Cancellation is the student's own action and stays silent.
    static func visibleProblem(_ state: ImportState) -> ImportProblem? {
        state.error == .cancelled ? nil : state.error
    }

    /// On the import page, back first walks the school site's own history; only when the
    /// page cannot go back does it cancel the attempt.
    static func backAction(_ state: ImportState, canGoBackInPage: Bool = false) -> ImportBack {
        switch step(state) {
        case .loading, .indexError, .search, .done: return .leave
        case .opening, .school: return .toSearch
        case .page: return canGoBackInPage ? .pageBack : .cancelAttempt
        case .review: return state.phase == .saving ? .ignore : .confirmDiscard
        }
    }

    static func isPageRefused(_ state: ImportState) -> Bool {
        state.phase == .page && state.error == .pageRefused
    }

    // MARK: - Search

    /// Groups schools under A-Z by their catalogue initial, with anything else last under "#".
    static func groupSchools(_ schools: [ImportSchool], locale: Locale = Locale(identifier: "zh_Hans_CN")) -> [SchoolSection] {
        var buckets: [String: [ImportSchool]] = [:]
        for school in schools {
            buckets[letter(for: school), default: []].append(school)
        }
        let keys = buckets.keys.sorted { lhs, rhs in
            if (lhs == otherLetter) != (rhs == otherLetter) { return rhs == otherLetter }
            return lhs < rhs
        }
        return keys.map { key in
            let members = (buckets[key] ?? []).sorted { lhs, rhs in
                let order = lhs.name.compare(rhs.name, locale: locale)
                return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
            }
            return SchoolSection(letter: key, schools: members)
        }
    }

    static func letter(for school: ImportSchool) -> String {
        guard let first = school.initial.trimmingCharacters(in: .whitespacesAndNewlines).first else {
            return otherLetter
        }
        let upper = String(first).uppercased()
        return upper.count == 1 && letters.contains(upper) ? upper : otherLetter
    }

    static func indexProblemKey(_ problem: ImportProblem?) -> String {
        problem == .verification ? "scheduleImport.errorVerification" : "scheduleImport.errorNetwork"
    }

    static func openProblemKey(_ problem: ImportProblem) -> String {
        problem == .verification ? "scheduleImport.errorVerification" : "scheduleImport.openFailed"
    }

    // MARK: - School

    static func hiddenGroups(_ hidden: [String: HiddenReason]) -> [HiddenGroup] {
        let groups = hidden.values.compactMap { reason -> HiddenGroup? in
            switch reason {
            case .testTool: return nil
            case .emptyURL, .malformedURL: return .missingAddress
            case .credentials, .ipLiteral, .scheme, .httpOutsideEdu: return .unverifiedAddress
            }
        }
        return Set(groups).sorted()
    }

    static func hiddenGroupKey(_ group: HiddenGroup) -> String {
        switch group {
        case .unverifiedAddress: return "scheduleImport.hiddenUnverified"
        case .missingAddress: return "scheduleImport.hiddenMissing"
        }
    }

    /// Message for a problem after an import attempt, shown on the school step.
    static func attemptProblemKey(_ problem: ImportProblem) -> String {
        switch problem {
        case .noNetwork: return "scheduleImport.failedNetwork"
        case .validation: return "scheduleImport.failedValidation"
        case .verification: return "scheduleImport.errorVerification"
        case .storage: return "scheduleImport.saveFailed"
        case .pageRefused, .cancelled: return "scheduleImport.failedRefused"
        }
    }

    static func adapterTitle(_ adapter: ScheduleAdapter) -> String {
        let name = adapter.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? adapter.id : name
    }

    /// Description (or category) and the maintainer line, joined for one row.
    static func adapterSubtitle(_ adapter: ScheduleAdapter, maintainerFormat: String) -> String {
        let description = adapter.description.trimmingCharacters(in: .whitespacesAndNewlines)
        let category = adapter.category.trimmingCharacters(in: .whitespacesAndNewlines)
        let maintainer = adapter.maintainer.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = [
            description.isEmpty ? category : description,
            maintainer.isEmpty ? "" : String(format: maintainerFormat, maintainer)
        ]
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    // MARK: - Bridge dialogs

    /// The bridge shim re-asks a prompt after a validator rejects the input and appends the
    /// message to the original tip after a line break. Returns the tip to show and the message.
    static func promptFeedback(previousTip: String?, tip: String) -> (tip: String, error: String?) {
        guard let previousTip else { return (tip, nil) }
        let prefix = previousTip + "\n"
        guard tip.hasPrefix(prefix) else { return (tip, nil) }
        let message = String(tip.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        return (previousTip, message.isEmpty ? nil : message)
    }

    /// Button labels for an alert from the school page. A blank confirm label falls back; a blank
    /// cancel label means the alert has only one button.
    static func alertButtons(confirm: String?, cancel: String?, fallback: String) -> (confirm: String, cancel: String?) {
        let confirmText = confirm?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cancelText = cancel?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (confirmText.isEmpty ? fallback : confirmText, cancelText.isEmpty ? nil : cancelText)
    }

    // MARK: - Review

    static func orderedWarnings(_ warnings: Set<ImportWarning>) -> [ImportWarning] {
        warningOrder.filter { warnings.contains($0) }
    }

    /// Notes listed in the review card; the unencrypted warning has its own banner.
    static func reviewNotes(_ warnings: Set<ImportWarning>) -> [ImportWarning] {
        orderedWarnings(warnings).filter { $0 != .unencrypted }
    }

    static func warningKey(_ warning: ImportWarning) -> String {
        switch warning {
        case .unencrypted: return "scheduleImport.httpWarning"
        case .customTimes: return "scheduleImport.warning.customTimes"
        case .combo: return "scheduleImport.warning.combo"
        case .noSlots: return "scheduleImport.warning.noSlots"
        case .outsideGrid: return "scheduleImport.warning.outsideGrid"
        case .beyondTerm: return "scheduleImport.warning.beyondTerm"
        }
    }

    static func saveProblemKey(_ problem: ImportProblem) -> String {
        problem == .validation ? "scheduleImport.saveInvalid" : "scheduleImport.saveFailed"
    }

    /// Compact numeric range; the label carries the unit in every language.
    static func weekSpan(_ weeks: ClosedRange<Int>) -> String {
        weeks.lowerBound == weeks.upperBound ? "\(weeks.lowerBound)" : "\(weeks.lowerBound)\u{2013}\(weeks.upperBound)"
    }

    static func reviewSource(schoolName: String?, adapterName: String?) -> String {
        [schoolName, adapterName]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    // MARK: - Local mode

    static func rootRoute(hasAccount: Bool, isLocalMode: Bool) -> LocalRootRoute {
        if hasAccount { return .account }
        return isLocalMode ? .local : .login
    }

    /// The login entry resumes a saved timetable when there is one and starts an import otherwise.
    static func localEntry(hasTimetable: Bool) -> LocalEntryAction {
        hasTimetable ? .resume : .startImport
    }

    /// Teaching week for `today` when the school supplied a term start date, otherwise nil.
    static func currentWeek(
        _ table: LocalTimetable,
        today: Date,
        calendar: Calendar = SchedulePresentation.campusCalendar
    ) -> Int? {
        guard let config = table.session.config, let raw = config.semesterStartDate else { return nil }
        let parts = raw.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let start = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              let days = calendar.dateComponents(
                  [.day],
                  from: calendar.startOfDay(for: start),
                  to: calendar.startOfDay(for: today)
              ).day,
              days >= 0 else { return nil }
        let week = days / 7 + 1
        let lastWeek = max(config.semesterTotalWeeks, table.session.courses.flatMap(\.weeks).max() ?? 0)
        return week <= lastWeek ? week : nil
    }

    /// Opens on the current teaching week when known, otherwise on the first week with any course.
    static func initialWeek(
        _ table: LocalTimetable,
        today: Date,
        calendar: Calendar = SchedulePresentation.campusCalendar
    ) -> Int {
        let week = currentWeek(table, today: today, calendar: calendar)
            ?? table.session.courses.flatMap(\.weeks).min()
            ?? 1
        return min(max(week, 1), maxPickerWeek)
    }

    static func clampWeek(_ week: Int, maxWeeks: Int) -> Int {
        min(max(week, 1), max(maxWeeks, 1))
    }

    /// The fixed ten-row grid can only place courses that end within it.
    static func gridFits(totalSections: Int) -> Bool {
        totalSections <= gridSections
    }

    /// Clock range for a course with its own times, or its section range otherwise.
    static func courseTimeText(_ course: ImportedCourse, sectionFormat: String) -> String {
        if let start = course.customStartTime, let end = course.customEndTime {
            return "\(start)\u{2013}\(end)"
        }
        if let start = course.startSection, let end = course.endSection {
            return String(format: sectionFormat, start, end)
        }
        return ""
    }

    /// Courses listed outside the grid, ordered by day, then time, then name.
    static func orderedListCourses(_ courses: [ImportedCourse]) -> [ImportedCourse] {
        courses.sorted { lhs, rhs in
            if lhs.day != rhs.day { return lhs.day < rhs.day }
            let lhsTime = lhs.customStartTime ?? String(format: "%04d", lhs.startSection ?? 0)
            let rhsTime = rhs.customStartTime ?? String(format: "%04d", rhs.startSection ?? 0)
            if lhsTime != rhsTime { return lhsTime < rhsTime }
            return lhs.name < rhs.name
        }
    }
}
