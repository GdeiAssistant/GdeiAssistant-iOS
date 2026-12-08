import Foundation
import Combine

@MainActor
final class LoginRecordViewModel: ObservableObject {
    @Published var records: [LoginRecordItem] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var hasLoadedOnce = false

    private let repository: any AccountCenterRepository
    private var requestSeq: UInt64 = 0

    init(repository: any AccountCenterRepository) {
        self.repository = repository
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    func load() async {
        requestSeq &+= 1
        let seq = requestSeq
        isLoading = true
        errorMessage = nil
        defer {
            if seq == requestSeq {
                isLoading = false
            }
        }

        do {
            let fetched = try await repository.fetchLoginRecords()
            guard seq == requestSeq else { return }
            records = fetched
            hasLoadedOnce = true
        } catch {
            guard seq == requestSeq, !error.isCancellationLike else { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("security.loginRecordFailed")
        }
    }
}
