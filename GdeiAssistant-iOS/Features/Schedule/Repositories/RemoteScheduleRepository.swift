import Foundation

@MainActor
final class RemoteScheduleRepository: ScheduleRepository {
    private let apiClient: APIClient
    private(set) var cachedSectionTimes: SectionTimes?
    private var inFlightSectionTimesTask: Task<SectionTimes, Error>?
    private var sectionTimesCacheGeneration = 0

    init(apiClient: APIClient) {
        self.apiClient = apiClient
    }

    nonisolated deinit {}

    func clearSectionTimesCache() {
        sectionTimesCacheGeneration += 1
        cachedSectionTimes = nil
        inFlightSectionTimesTask?.cancel()
        inFlightSectionTimesTask = nil
    }

    func fetchWeeklySchedule(weekIndex: Int?) async throws -> WeeklySchedule {
        let query = weekIndex.map { [URLQueryItem(name: "week", value: String($0))] } ?? []
        let responseDTO: ScheduleQueryResultDTO = try await apiClient.get("/schedule", queryItems: query, requiresAuth: true)
        return ScheduleRemoteMapper.mapSchedule(responseDTO, requestedWeekIndex: weekIndex ?? 1)
    }

    func fetchCurrentWeeklySchedule() async throws -> WeeklySchedule {
        // The backend resolves the current academic week when `week` is omitted.
        let responseDTO: ScheduleQueryResultDTO = try await apiClient.get("/schedule", requiresAuth: true)
        return try ScheduleRemoteMapper.mapCurrentSchedule(responseDTO)
    }

    func fetchCurrentOrAllWeeksSchedule() async throws -> WeeklySchedule {
        // Same request as the current week; `week: 0` means the school calendar is unknown.
        let responseDTO: ScheduleQueryResultDTO = try await apiClient.get("/schedule", requiresAuth: true)
        if ScheduleWeeks.isAllWeeks(responseDTO.week) {
            return ScheduleRemoteMapper.mapAllWeeksSchedule(responseDTO)
        }
        return try ScheduleRemoteMapper.mapCurrentSchedule(responseDTO)
    }

    func fetchSectionTimes() async throws -> SectionTimes {
        if let cachedSectionTimes {
            return cachedSectionTimes
        }
        if let inFlightSectionTimesTask {
            return try await inFlightSectionTimesTask.value
        }
        let generation = sectionTimesCacheGeneration
        let apiClient = self.apiClient
        let task = Task<SectionTimes, Error> { @MainActor in
            let responseDTO: SectionTimesDTO = try await apiClient.get("/schedule/section-times", requiresAuth: true)
            return ScheduleRemoteMapper.mapSectionTimes(responseDTO)
        }
        inFlightSectionTimesTask = task
        do {
            let result = try await task.value
            if generation == sectionTimesCacheGeneration {
                cachedSectionTimes = result
                inFlightSectionTimesTask = nil
            }
            return result
        } catch {
            if generation == sectionTimesCacheGeneration {
                inFlightSectionTimesTask = nil
            }
            throw error
        }
    }
}
