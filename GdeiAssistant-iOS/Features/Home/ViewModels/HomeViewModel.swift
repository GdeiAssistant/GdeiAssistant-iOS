import Foundation
import Combine

@MainActor
final class HomeViewModel: ObservableObject {
    @Published private(set) var currentSchedule: WeeklySchedule?
    @Published private(set) var sectionTimes: SectionTimes?
    @Published private(set) var isScheduleLoading = false
    @Published private(set) var scheduleLoadFailed = false
    /// The school calendar is unknown, so today's classes cannot be picked out.
    /// Retrying gives the same answer; the card opens the timetable instead.
    @Published private(set) var scheduleWeekUnknown = false
    @Published private(set) var checklistItems: [HomeChecklistItem] = []
    @Published private(set) var isChecklistLoading = false
    @Published private(set) var todayDate: Date

    let school: SchoolAccess
    @Published private(set) var scheduleUnavailable = false

    private var scheduleRepository: any ScheduleRepository
    private var messagesRepository: (any MessagesRepository)?
    private var deliveryRepository: (any DeliveryRepository)?
    private let now: () -> Date
    private let sleep: (TimeInterval) async throws -> Void
    private var scheduleLoadGeneration = 0
    private var sectionTimesLoadGeneration = 0
    private var checklistLoadGeneration = 0
    private var checklistLoadTask: Task<Void, Never>?
    private var sectionTimesLoadTask: Task<Void, Never>?
    private var nextCourseEndTask: Task<Void, Never>?
    private var scheduledEvaluationDate: Date?
    private var loadedScheduleDay: Date?
    private var sectionTimesLoadFailed = false
    private var isHomeVisible = false
    private var checklistLoaded = false
    private var sessionObservation: AnyCancellable?
    private var sessionEnded = false

    init(
        school: SchoolAccess = .gdei,
        scheduleRepository: any ScheduleRepository,
        messagesRepository: (any MessagesRepository)? = nil,
        deliveryRepository: (any DeliveryRepository)? = nil,
        now: @escaping () -> Date = Date.init,
        sleep: @escaping (TimeInterval) async throws -> Void = { interval in
            guard interval > 0 else { return }
            try await Task.sleep(nanoseconds: UInt64(ceil(interval * 1_000_000_000)))
        }
    ) {
        self.school = school
        self.scheduleRepository = scheduleRepository
        self.messagesRepository = messagesRepository
        self.deliveryRepository = deliveryRepository
        self.now = now
        self.sleep = sleep
        self.sectionTimes = school.isDefault ? scheduleRepository.cachedSectionTimes : nil
        self.todayDate = now()
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    func observeSessionEnd(_ session: SessionState) {
        sessionObservation = session.$sessionGeneration.dropFirst().first().sink { [weak self] _ in
            self?.sessionEnded = true
            self?.clearSessionState()
        }
    }

    func updateRepository(_ scheduleRepository: any ScheduleRepository) {
        updateRepositories(
            scheduleRepository: scheduleRepository,
            messagesRepository: messagesRepository,
            deliveryRepository: deliveryRepository
        )
    }

    func updateRepositories(
        scheduleRepository: any ScheduleRepository,
        messagesRepository: (any MessagesRepository)?,
        deliveryRepository: (any DeliveryRepository)?
    ) {
        self.scheduleRepository = scheduleRepository
        self.messagesRepository = messagesRepository
        self.deliveryRepository = deliveryRepository
        clearSessionState()
        sectionTimes = school.isDefault ? scheduleRepository.cachedSectionTimes : nil
    }

    private func clearSessionState() {
        scheduleLoadGeneration += 1
        sectionTimesLoadGeneration += 1
        sectionTimesLoadTask?.cancel()
        sectionTimesLoadTask = nil
        loadedScheduleDay = nil
        currentSchedule = nil
        sectionTimes = nil
        scheduleUnavailable = false
        sectionTimesLoadFailed = false
        cancelNextCourseEndTimer()
        isScheduleLoading = false
        scheduleLoadFailed = false
        scheduleWeekUnknown = false

        checklistLoadGeneration += 1
        checklistLoadTask?.cancel()
        checklistLoadTask = nil
        checklistLoaded = false
        checklistItems = []
        isChecklistLoading = false
        todayDate = now()
    }

    func loadIfNeeded() async {
        let currentNow = now()
        if todayDate != currentNow {
            todayDate = currentNow
        }
        if shouldReloadSchedule(for: currentNow) {
            await loadTodaySchedule()
        }
        await loadSectionTimesIfNeeded()
        rescheduleNextCourseEndTimer()
        await loadChecklistIfNeeded()
    }

    var todayCourses: [CourseItem] {
        guard let currentSchedule else { return [] }
        return Self.todayCourses(in: currentSchedule, on: todayDate)
    }

    var nextClassSelection: HomeNextClassSelection {
        SectionTimesSelection.selectNextClass(
            courses: todayCourses,
            sectionTimes: sectionTimes,
            now: todayDate
        )
    }

    func handleAppear() {
        guard !sessionEnded else { return }
        isHomeVisible = true
        if school.isDefault, sectionTimes == nil, let cached = scheduleRepository.cachedSectionTimes {
            sectionTimes = cached
            sectionTimesLoadFailed = false
        }
        reevaluateNow()
        if sectionTimes == nil, sectionTimesLoadFailed, sectionTimesLoadTask == nil {
            _ = startSectionTimesLoadTask()
        }
    }

    func handleDisappear() {
        isHomeVisible = false
        cancelNextCourseEndTimer()
    }

    func handleSceneDidBecomeActive() {
        guard isHomeVisible else { return }
        cancelNextCourseEndTimer()
        reevaluateNow()
    }

    private func reevaluateNow() {
        rescheduleNextCourseEndTimer()
    }

    private func cancelNextCourseEndTimer() {
        nextCourseEndTask?.cancel()
        nextCourseEndTask = nil
        scheduledEvaluationDate = nil
    }

    private func rescheduleNextCourseEndTimer(at evaluationDate: Date? = nil) {
        let currentNow = evaluationDate ?? now()
        if todayDate != currentNow {
            todayDate = currentNow
        }
        guard isHomeVisible else {
            cancelNextCourseEndTimer()
            return
        }
        guard case .next(_, _, _, let nextEvaluationDate) = nextClassSelection else {
            cancelNextCourseEndTimer()
            return
        }
        let delay = nextEvaluationDate.timeIntervalSince(currentNow)
        guard delay > 0 else {
            cancelNextCourseEndTimer()
            return
        }
        if nextCourseEndTask != nil, scheduledEvaluationDate == nextEvaluationDate {
            return
        }

        cancelNextCourseEndTimer()
        scheduledEvaluationDate = nextEvaluationDate
        nextCourseEndTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await self.sleep(delay)
            } catch {
                return
            }
            guard !Task.isCancelled, self.isHomeVisible else { return }
            self.nextCourseEndTask = nil
            self.scheduledEvaluationDate = nil
            let wakeupNow = self.now()
            let effectiveNow = wakeupNow >= nextEvaluationDate ? wakeupNow : nextEvaluationDate
            self.rescheduleNextCourseEndTimer(at: effectiveNow)
        }
    }

    private func loadSectionTimesIfNeeded() async {
        guard !sessionEnded, school.isDefault, !scheduleUnavailable else { return }
        if let cached = scheduleRepository.cachedSectionTimes {
            sectionTimes = cached
            sectionTimesLoadFailed = false
            return
        }
        guard sectionTimes == nil else { return }
        let task = sectionTimesLoadTask ?? startSectionTimesLoadTask()
        await task.value
    }

    private func startSectionTimesLoadTask() -> Task<Void, Never> {
        sectionTimesLoadGeneration += 1
        let generation = sectionTimesLoadGeneration
        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                if generation == self.sectionTimesLoadGeneration {
                    self.sectionTimesLoadTask = nil
                }
            }
            do {
                let fetched = try await self.scheduleRepository.fetchSectionTimes()
                guard generation == self.sectionTimesLoadGeneration, !Task.isCancelled else { return }
                self.sectionTimes = fetched
                self.sectionTimesLoadFailed = false
                self.reevaluateNow()
            } catch {
                guard generation == self.sectionTimesLoadGeneration, !Task.isCancelled else { return }
                self.sectionTimes = nil
                self.sectionTimesLoadFailed = true
            }
        }
        sectionTimesLoadTask = task
        return task
    }

    private func shouldReloadSchedule(for date: Date) -> Bool {
        guard currentSchedule != nil, let loadedScheduleDay else {
            return true
        }
        return SchedulePresentation.mondayOfWeek(containing: loadedScheduleDay)
            != SchedulePresentation.mondayOfWeek(containing: date)
    }

    /// The campus day on which the current schedule was loaded, used to keep the
    /// timetable's server-week dates aligned with the week they were learned in.
    var scheduleLoadedDay: Date? { loadedScheduleDay }

    func loadTodaySchedule() async {
        guard !sessionEnded, school.allows(.schedule), !scheduleUnavailable else { return }
        scheduleLoadGeneration += 1
        let generation = scheduleLoadGeneration
        let currentNow = now()
        if todayDate != currentNow {
            todayDate = currentNow
        }
        let requestedDay = Self.campusCalendar.startOfDay(for: currentNow)
        isScheduleLoading = true
        scheduleLoadFailed = false
        scheduleWeekUnknown = false
        currentSchedule = nil
        loadedScheduleDay = nil
        defer { if generation == scheduleLoadGeneration { isScheduleLoading = false } }

        do {
            let result = try await scheduleRepository.fetchCurrentWeeklySchedule()
            guard generation == scheduleLoadGeneration, !Task.isCancelled else { return }
            let latestNow = now()
            guard requestedDay == Self.campusCalendar.startOfDay(for: latestNow) else {
                // Do not show yesterday's response or turn unknown data into "no courses".
                await loadTodaySchedule()
                return
            }
            if todayDate != latestNow {
                todayDate = latestNow
            }
            currentSchedule = result
            loadedScheduleDay = requestedDay
            rescheduleNextCourseEndTimer()
        } catch NetworkError.schoolFeatureUnavailable {
            guard generation == scheduleLoadGeneration, !Task.isCancelled else { return }
            scheduleUnavailable = true
        } catch CurrentScheduleError.weekUnknown {
            guard generation == scheduleLoadGeneration, !Task.isCancelled else { return }
            loadedScheduleDay = nil
            scheduleWeekUnknown = true
        } catch {
            guard generation == scheduleLoadGeneration, !Task.isCancelled else { return }
            loadedScheduleDay = nil
            scheduleLoadFailed = true
        }
    }

    /// Only real pending work is listed. The client's message API exposes an
    /// interaction unread count; service and announcement unread counts are not
    /// available, so those rows stay hidden instead of guessing a number.
    func loadChecklistIfNeeded() async {
        await refreshChecklist()
    }

    func refreshChecklist() async {
        guard !sessionEnded, !Task.isCancelled else { return }
        checklistLoadGeneration += 1
        let generation = checklistLoadGeneration
        checklistLoadTask?.cancel()

        if !checklistLoaded {
            isChecklistLoading = true
        }

        let task = Task { [weak self] in
            guard let self else { return }
            await self.performChecklistRefresh(generation: generation)
        }
        checklistLoadTask = task
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private func performChecklistRefresh(generation: Int) async {
        defer {
            if generation == checklistLoadGeneration {
                isChecklistLoading = false
                checklistLoadTask = nil
            }
        }

        var input = HomeChecklistInput()
        if let deliveryRepository,
           let summary = try? await deliveryRepository.fetchMine() {
            input.deliveryPending = HomeChecklist.pendingDeliveryCount(in: summary)
        }
        guard generation == checklistLoadGeneration, !Task.isCancelled else { return }
        if let messagesRepository,
           let unread = try? await messagesRepository.fetchInteractionUnreadCount() {
            input.interactionUnread = unread
        }
        guard generation == checklistLoadGeneration, !Task.isCancelled else { return }
        checklistItems = HomeChecklist.items(input: input)
        checklistLoaded = true
    }

    func refresh() async {
        await loadTodaySchedule()
        if sectionTimes == nil {
            await loadSectionTimesIfNeeded()
        }
        rescheduleNextCourseEndTimer()
        await refreshChecklist()
    }
}

extension HomeViewModel {
    static func campusDateDescription(on date: Date, locale: Locale) -> String {
        date.formatted(Date.FormatStyle(
            locale: locale,
            calendar: campusCalendar,
            timeZone: campusCalendar.timeZone
        ).weekday(.wide).month(.wide).day())
    }

    static func campusMonthDescription(on date: Date, locale: Locale) -> String {
        date.formatted(Date.FormatStyle(
            locale: locale,
            calendar: campusCalendar,
            timeZone: campusCalendar.timeZone
        ).month(.wide))
    }

    static func campusWeekdayDescription(on date: Date, locale: Locale) -> String {
        date.formatted(Date.FormatStyle(
            locale: locale,
            calendar: campusCalendar,
            timeZone: campusCalendar.timeZone
        ).weekday(.wide))
    }

    static func greetingLine(
        on date: Date,
        displayName: String?,
        courseCount: Int?,
        calendar: Calendar = campusCalendar,
        localize: (String) -> String = { localizedString($0) }
    ) -> String {
        let hour = calendar.component(.hour, from: date)
        let salutationKey: String
        switch hour {
        case 5..<12:
            salutationKey = "home.greeting.morning"
        case 12..<18:
            salutationKey = "home.greeting.afternoon"
        default:
            salutationKey = "home.greeting.evening"
        }
        let salutation = localize(salutationKey)
        let trimmedName = displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let courseSummary: String?
        if let courseCount {
            if courseCount <= 0 {
                courseSummary = localize("home.greeting.courses.none")
            } else if courseCount == 1 {
                courseSummary = localize("home.greeting.courses.one")
            } else {
                courseSummary = String(format: localize("home.greeting.courses.count"), courseCount)
            }
        } else {
            courseSummary = nil
        }

        switch (trimmedName.isEmpty, courseSummary) {
        case (false, let summary?):
            return String(format: localize("home.greeting.namedWithCourses"), salutation, trimmedName, summary)
        case (true, let summary?):
            return String(format: localize("home.greeting.unnamedWithCourses"), salutation, summary)
        case (false, nil):
            return String(format: localize("home.greeting.namedOnly"), salutation, trimmedName)
        case (true, nil):
            return salutation
        }
    }

    nonisolated static var campusCalendar: Calendar {
        SchedulePresentation.campusCalendar
    }

    static func todayCourses(in schedule: WeeklySchedule, on date: Date) -> [CourseItem] {
        let weekday = campusCalendar.component(.weekday, from: date)
        let dayOfWeek = ((weekday + 5) % 7) + 1
        let courses = schedule.days.flatMap(\.courses)
            .filter {
                $0.dayOfWeek == dayOfWeek &&
                    ($0.weekIndices.isEmpty || $0.weekIndices.contains(schedule.weekIndex))
            }
        return SchedulePresentation.orderedCourses(courses)
    }
}
