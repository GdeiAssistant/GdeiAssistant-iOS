import Foundation
import Observation

/// Requests carry no page of their own, so they count towards the page on screen when they start.
private weak var openPage: PageTranslation?

/// A reload keeps its page, also for requests that start after the reader has left it.
private enum Reload {
    @TaskLocal static var page: PageTranslation?
}

/// What one page shows: machine translated text, or the original the reader asked for.
@Observable
final class PageTranslation {
    private(set) var isTranslated = false
    private(set) var showsOriginal = false
    private(set) var isReloading = false
    /// Rises with every switch, so an answer to an earlier request is recognised.
    @ObservationIgnored private(set) var viewNumber = 0
    /// Requests that answered with translated texts.
    @ObservationIgnored private var translatedPaths: Set<String> = []
    @ObservationIgnored private var reloadFailed = false
    @ObservationIgnored private var reloadBroughtTexts = false
    @ObservationIgnored private var language: String?
    @ObservationIgnored private var reload: (() async -> Void)?

    static var current: PageTranslation? { Reload.page ?? openPage }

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
        translatedPaths = []
        startReload()
    }

    /// The next page may have appeared already.
    func disappeared() {
        if openPage === self { openPage = nil }
    }

    func toggleOriginal() {
        showsOriginal.toggle()
        startReload(isSwitch: true)
    }

    func noteTranslated(viewNumber: Int, path: String) {
        guard viewNumber == self.viewNumber else { return }
        isTranslated = true
        translatedPaths.insert(path)
    }

    func noteAnswer(viewNumber: Int, path: String, succeeded: Bool) {
        guard viewNumber == self.viewNumber, translatedPaths.contains(path) else { return }
        if succeeded { reloadBroughtTexts = true } else { reloadFailed = true }
    }

    private func startReload(isSwitch: Bool = false) {
        viewNumber += 1
        guard let reload else { return }
        let number = viewNumber
        isReloading = true
        reloadFailed = false
        reloadBroughtTexts = false
        Task {
            await Reload.$page.withValue(self) {
                await reload()
            }
            // A later reload has its own end.
            guard number == viewNumber else { return }
            isReloading = false
            // If nothing new came, the page still shows its earlier texts.
            if isSwitch, reloadFailed, !reloadBroughtTexts { showsOriginal.toggle() }
        }
    }
}
