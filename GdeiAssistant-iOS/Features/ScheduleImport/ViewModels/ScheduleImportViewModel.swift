import Combine
import Foundation

enum ImportPhase { case index, search, opening, school, page, running, review, saving, saved, failed }
nonisolated enum ImportProblem: Error { case noNetwork, verification, pageRefused, validation, cancelled, storage }

struct ImportState {
    var phase: ImportPhase = .index
    var query = ""
    var results: [ImportSchool] = []
    var school: ImportSchool?
    var adapter: ScheduleAdapter?
    var isUnencrypted = false
    var dialog: DialogRequest?
    var toast: ToastRequest?
    var review: ImportReview?
    var error: ImportProblem?

    struct DialogRequest {
        let id: UUID
        let dialog: ImportDialog
        let reply: (BridgeValue) -> Void
    }

    struct ToastRequest {
        let id: UUID
        let message: String
        let dismiss: () -> Void
    }
}

private actor CatalogLoader {
    func load() throws -> ImportCatalog {
        try WarehouseCatalog(source: WarehouseSource(pin: WarehousePin.bundled()))
    }
}

@MainActor
final class ScheduleImportViewModel: ObservableObject {
    typealias Factory = @MainActor (ScheduleAdapter, String, ImportEvents) throws -> ImportController
    @Published private(set) var state = ImportState()
    private(set) var operation: Task<Void, Never>?
    private(set) var controller: ImportController?
    private let loader: @MainActor () async throws -> ImportCatalog
    private let local: LocalModeRepository
    private let clock: () -> Int64
    private var catalog: ImportCatalog?
    private var schools: [ImportSchool] = []
    private var opened: OpenedSchool?
    private var attempt: Attempt?
    private var pending: LocalTimetable?

    init(local: LocalModeRepository, loader: (@MainActor () async throws -> ImportCatalog)? = nil,
         clock: @escaping () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) }) {
        self.local = local
        self.loader = loader ?? { try await CatalogLoader().load() }
        self.clock = clock
        loadIndex()
    }

    nonisolated deinit {
        operation?.cancel()
        if let controller { Task { @MainActor in controller.close() } }
    }

    func loadIndex() {
        guard state.phase != .saving else { return }
        reset()
        opened = nil
        catalog = nil
        schools = []
        state = ImportState(query: state.query)
        operation = Task { [weak self, loader] in
            do {
                let catalog = try await loader()
                let schools = try await catalog.schools()
                guard let self, !Task.isCancelled else { return }
                self.catalog = catalog
                self.schools = schools
                let query = self.state.query
                self.state = ImportState(phase: .search, query: query, results: schools.filter { $0.matches(query) })
            } catch {
                if !Task.isCancelled { self?.downloadFailed(error) }
            }
        }
    }

    func search(_ query: String) {
        guard state.phase != .saving else { return }
        guard catalog != nil else {
            state.query = query
            return
        }
        reset()
        opened = nil
        state = ImportState(phase: .search, query: query, results: schools.filter { $0.matches(query) })
    }

    func openSchool(_ id: String) {
        guard let catalog, state.phase != .saving, state.results.contains(where: { $0.id == id }) else { return }
        reset()
        opened = nil
        state = ImportState(phase: .opening, query: state.query, results: state.results)
        operation = Task { [weak self] in
            do {
                let result = try await catalog.openSchool(id)
                guard let self, !Task.isCancelled else { return }
                self.opened = result
                self.state.school = result.school
                self.state.phase = .school
            } catch {
                if !Task.isCancelled { self?.downloadFailed(error) }
            }
        }
    }

    private func downloadFailed(_ error: Error) {
        state.phase = .failed
        state.error = (error as? WarehouseFailure) == .noNetwork || error is URLError ? .noNetwork : .verification
    }

    func start(_ id: String, factory: Factory? = nil) {
        guard state.phase == .school || state.phase == .failed, let opened,
              let adapter = opened.school.adapters.first(where: { $0.id == id }) else { return }
        let next = Attempt(self)
        attempt = next
        state.adapter = adapter
        state.isUnencrypted = adapter.isUnencrypted
        state.error = nil
        state.phase = .page
        do {
            let script = try opened.script(for: adapter)
            let page: ImportController
            if let factory { page = try factory(adapter, script, next) }
            else { page = try ImportWebView(adapter: adapter, script: script, events: next) }
            if attempt === next { controller = page } else { page.close() }
        } catch {
            next.failed(.pageRefused)
        }
    }

    func runAdapter() {
        guard let attempt, state.phase == .page else { return }
        state.phase = .running
        state.error = nil
        if controller?.runAdapter() != true { attempt.failed(.pageRefused) }
    }

    func detachPage() {
        if attempt != nil { cancel() }
    }

    @MainActor
    private final class Attempt: ImportEvents {
        private weak var model: ScheduleImportViewModel?
        init(_ model: ScheduleImportViewModel) { self.model = model }
        nonisolated deinit {}
        private var active: ScheduleImportViewModel? { model?.attempt === self ? model : nil }

        func pageChanged(isUnencrypted: Bool) {
            guard let vm = active else { return }
            vm.state.phase = .page
            vm.state.dialog = nil
            vm.state.toast = nil
            vm.state.isUnencrypted = isUnencrypted
            vm.state.error = nil
        }

        func failed(_ problem: ImportProblem) {
            guard let vm = active else { return }
            if problem == .pageRefused && vm.controller != nil {
                vm.state.phase = .page
            } else {
                vm.reset()
                vm.state.phase = .failed
            }
            vm.state.dialog = nil
            vm.state.toast = nil
            vm.state.error = problem
        }

        func completed(_ session: ImportSession) {
            guard let vm = active, vm.state.phase == .running, let school = vm.state.school,
                  let adapter = vm.state.adapter, let catalog = vm.catalog else { return }
            let table = LocalTimetable(schoolID: school.id, schoolName: school.name, adapterID: adapter.id,
                catalogCommit: catalog.commit, importedAtMillis: vm.clock(), isUnencrypted: adapter.isUnencrypted,
                session: session)
            guard let review = try? table.review() else {
                failed(.validation)
                return
            }
            vm.reset()
            vm.pending = table
            vm.state.phase = .review
            vm.state.review = review
            vm.state.dialog = nil
            vm.state.isUnencrypted = table.isUnencrypted
        }

        func toast(_ text: String) {
            guard let vm = active, vm.state.phase == .running else { return }
            let id = UUID()
            vm.state.toast = ImportState.ToastRequest(id: id, message: text) { [weak vm] in
                if vm?.state.toast?.id == id { vm?.state.toast = nil }
            }
        }

        func present(_ dialog: ImportDialog, answer: @escaping (BridgeValue) -> Void) {
            guard let vm = active, vm.state.phase == .running, vm.state.dialog == nil else { return }
            let id = UUID()
            vm.state.dialog = ImportState.DialogRequest(id: id, dialog: dialog) { [weak self] value in
                guard let vm = self?.active, vm.state.phase == .running, vm.state.dialog?.id == id else { return }
                vm.state.dialog = nil
                answer(value)
            }
        }
    }

    func save() {
        guard state.phase == .review, let pending else { return }
        state.phase = .saving
        state.error = nil
        operation = Task {
            do {
                try await local.save(pending)
                self.pending = nil
                state.phase = .saved
                state.review = nil
                state.toast = nil
            } catch {
                state.phase = .review
                state.error = error is ImportFailure ? .validation : .storage
            }
        }
    }

    func discard() {
        guard state.phase == .review else { return }
        reset()
        state = ImportState(phase: .school, query: state.query, results: state.results, school: state.school)
    }

    func cancel() {
        guard state.phase != .saving && state.phase != .saved else { return }
        reset()
        state = ImportState(phase: .failed, query: state.query, results: state.results, school: state.school, error: .cancelled)
    }

    private func reset() {
        operation?.cancel()
        operation = nil
        pending = nil
        attempt = nil
        controller?.close()
        controller = nil
    }
}
