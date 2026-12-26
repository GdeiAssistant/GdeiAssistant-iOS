#if DEBUG
import Foundation

@MainActor
final class MockModerationRepository: ModerationRepository {
    nonisolated deinit {}

    func submit(_ report: ContentReport) async throws {
        try await Task.sleep(nanoseconds: 200_000_000)
    }
}
#endif
