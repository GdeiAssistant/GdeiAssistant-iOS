import Foundation

@MainActor
final class RemoteScheduleRepository: ScheduleRepository {
    private let apiClient: APIClient

    init(apiClient: APIClient) {
        self.apiClient = apiClient
    }

    nonisolated deinit {}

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
}
