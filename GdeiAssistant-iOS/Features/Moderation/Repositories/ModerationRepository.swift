import Foundation

@MainActor
protocol ModerationRepository {
    func submit(_ report: ContentReport) async throws
}

@MainActor
final class RemoteModerationRepository: ModerationRepository {
    private let apiClient: APIClient

    init(apiClient: APIClient) {
        self.apiClient = apiClient
    }

    nonisolated deinit {}

    func submit(_ report: ContentReport) async throws {
        let _: EmptyPayload = try await apiClient.post("/moderation/report", body: report, requiresAuth: true)
    }
}
