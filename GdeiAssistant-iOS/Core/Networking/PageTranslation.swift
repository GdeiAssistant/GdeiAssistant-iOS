import Foundation
import Observation

/// Requests carry no page of their own, so they count towards the page on screen when they start.
private weak var openPage: PageTranslation?

/// What one page shows: machine translated text, or the original the reader asked for.
@Observable
final class PageTranslation {
    private(set) var isTranslated = false
    private(set) var showsOriginal = false
    private(set) var isReloading = false
    /// Rises with every switch, so an answer to an earlier request is recognised.
    @ObservationIgnored private(set) var viewNumber = 0
    @ObservationIgnored private var language: String?
    @ObservationIgnored private var reload: (() async -> Void)?

    static var current: PageTranslation? { openPage }

    // No actor-bound cleanup; see AppRouter.
    nonisolated deinit {}

    /// `reload` fetches the texts of the page again. It runs at once if the app language changed
    /// while the page was covered, because its content is still in the previous language.
    func appeared(language: String, reload: @escaping () async -> Void) {
        openPage = self
        self.reload = reload
        let languageChanged = self.language != nil && self.language != language
        self.language = language
        guard languageChanged else { return }
        isTranslated = false
        showsOriginal = false
        startReload()
    }

    /// The next page may have appeared already.
    func disappeared() {
        if openPage === self { openPage = nil }
    }

    func toggleOriginal() {
        showsOriginal.toggle()
        startReload()
    }

    func noteTranslated(viewNumber: Int) {
        if viewNumber == self.viewNumber { isTranslated = true }
    }

    private func startReload() {
        viewNumber += 1
        guard let reload else { return }
        isReloading = true
        Task {
            await reload()
            isReloading = false
        }
    }
}
