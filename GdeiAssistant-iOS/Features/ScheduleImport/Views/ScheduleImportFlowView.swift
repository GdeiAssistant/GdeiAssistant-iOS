import SwiftUI
import UIKit
import WebKit

/// One presentation for the whole import flow. The view model state decides the step;
/// this host only maps controls and bridge requests onto view model calls.
struct ScheduleImportFlowView: View {
    @StateObject private var viewModel: ScheduleImportViewModel
    let onClose: () -> Void

    @State private var pendingHTTP: ScheduleAdapter?
    @State private var showsHTTPWarning = false
    @State private var showsTrust = false
    @State private var confirmsDiscard = false
    @State private var lastPrompt: ImportPromptMemory?
    @State private var openingID: String?

    init(localMode: LocalModeRepository, onClose: @escaping () -> Void) {
        _viewModel = StateObject(wrappedValue: ScheduleImportViewModel(local: localMode))
        self.onClose = onClose
    }

    private var state: ImportState { viewModel.state }
    private var step: ImportStep { ImportPresentation.step(viewModel.state) }

    private var pageWebView: WKWebView? {
        (viewModel.controller as? ImportWebView)?.webView
    }

    var body: some View {
        content
            .tint(DSColor.primary)
            .onChange(of: step) { _, newStep in
                if newStep != .review { confirmsDiscard = false }
                if newStep == .done { onClose() }
            }
            .onDisappear {
                viewModel.detachPage()
            }
            .task(id: state.toast?.id) {
                await showToast()
            }
            .sheet(isPresented: $showsTrust) {
                ImportTrustSheet()
            }
            .sheet(item: sheetBinding) { item in
                bridgeSheet(item)
            }
            .alert(
                alertTitle,
                isPresented: Binding(get: { alertRequest != nil }, set: { _ in }),
                presenting: alertRequest
            ) { request in
                Button(alertConfirm(request)) {
                    request.reply(.boolean(true))
                }
                if let cancel = alertCancel(request) {
                    Button(cancel, role: .cancel) {
                        request.reply(.boolean(false))
                    }
                }
            } message: { request in
                Text(alertContent(request))
            }
            .alert(
                localizedString("scheduleImport.httpTitle"),
                isPresented: $showsHTTPWarning,
                presenting: pendingHTTP
            ) { adapter in
                Button(localizedString("common.cancel"), role: .cancel) {
                    pendingHTTP = nil
                }
                Button(localizedString("scheduleImport.httpContinue")) {
                    pendingHTTP = nil
                    viewModel.start(adapter.id)
                }
            } message: { _ in
                Text(localizedString("scheduleImport.httpWarning"))
            }
            .alert(localizedString("scheduleImport.discardTitle"), isPresented: $confirmsDiscard) {
                Button(localizedString("scheduleImport.keep"), role: .cancel) {}
                Button(localizedString("scheduleImport.discard"), role: .destructive) {
                    viewModel.discard()
                }
            } message: {
                Text(localizedString("scheduleImport.discardBody"))
            }
    }

    @ViewBuilder
    private var content: some View {
        if step == .page, let school = state.school, let adapter = state.adapter, let webView = pageWebView {
            ImportPageView(
                schoolName: school.name,
                adapterName: adapter.name.trimmingCharacters(in: .whitespacesAndNewlines),
                webView: webView,
                isUnencrypted: state.isUnencrypted,
                isRunning: state.phase == .running,
                pageRefused: ImportPresentation.isPageRefused(state),
                toastMessage: state.toast?.message,
                onRun: { viewModel.runAdapter() },
                onBack: { goBack(in: webView) },
                onClose: { viewModel.cancel() },
                onShowTrust: { showsTrust = true }
            )
            .id(ObjectIdentifier(webView))
        } else {
            NavigationStack {
                stepContent
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            leadingButton
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case .school:
            if let school = state.school {
                ImportSchoolView(
                    school: school,
                    problem: ImportPresentation.visibleProblem(state),
                    onChoose: { choose($0) },
                    onShowTrust: { showsTrust = true }
                )
            }
        case .review, .done:
            if let review = state.review {
                ImportReviewView(
                    source: ImportPresentation.reviewSource(schoolName: state.school?.name, adapterName: state.adapter?.name),
                    review: review,
                    isSaving: state.phase == .saving,
                    problem: ImportPresentation.visibleProblem(state),
                    onSave: { viewModel.save() },
                    onDiscard: { confirmsDiscard = true }
                )
            } else {
                DSLoadingView()
            }
        case .page:
            DSLoadingView()
        case .loading, .indexError, .search, .opening:
            ImportSearchView(
                step: step,
                query: state.query,
                results: state.results,
                problem: ImportPresentation.visibleProblem(state),
                openingID: openingID,
                onQueryChange: { viewModel.search($0) },
                onOpen: { school in
                    openingID = school.id
                    viewModel.openSchool(school.id)
                },
                onRetryIndex: { viewModel.loadIndex() },
                onRetryOpen: {
                    if let openingID { viewModel.openSchool(openingID) }
                }
            )
        }
    }

    @ViewBuilder
    private var leadingButton: some View {
        switch ImportPresentation.backAction(state) {
        case .leave:
            Button(localizedString("schedule.close")) {
                onClose()
            }
            .accessibilityIdentifier("scheduleImport.close")
        case .toSearch:
            Button {
                viewModel.search(state.query)
            } label: {
                Label(localizedString("scheduleImport.back"), systemImage: "chevron.backward")
            }
        case .confirmDiscard, .ignore:
            Button {
                confirmsDiscard = true
            } label: {
                Label(localizedString("scheduleImport.back"), systemImage: "chevron.backward")
            }
            .disabled(state.phase == .saving)
        case .pageBack, .cancelAttempt:
            Button(localizedString("scheduleImport.pageClose")) {
                viewModel.cancel()
            }
        }
    }

    // MARK: - Actions

    /// The engine requires a warning before loading an unencrypted entry page.
    private func choose(_ adapter: ScheduleAdapter) {
        if adapter.isUnencrypted {
            pendingHTTP = adapter
            showsHTTPWarning = true
        } else {
            viewModel.start(adapter.id)
        }
    }

    /// Back walks the school site's history first; the engine's navigation rules still apply.
    private func goBack(in webView: WKWebView) {
        switch ImportPresentation.backAction(viewModel.state, canGoBackInPage: webView.canGoBack) {
        case .pageBack:
            webView.goBack()
        case .cancelAttempt:
            viewModel.cancel()
        case .leave, .toSearch, .confirmDiscard, .ignore:
            break
        }
    }

    private func showToast() async {
        guard let toast = viewModel.state.toast else { return }
        UIAccessibility.post(notification: .announcement, argument: toast.message)
        try? await Task.sleep(nanoseconds: 3_000_000_000)
        if !Task.isCancelled {
            toast.dismiss()
        }
    }

    // MARK: - Bridge requests

    private var alertRequest: ImportState.DialogRequest? {
        guard let request = viewModel.state.dialog, case .alert = request.dialog else { return nil }
        return request
    }

    private var alertTitle: String {
        guard let request = alertRequest, case let .alert(title, _, _, _) = request.dialog else { return "" }
        return title
    }

    private func alertContent(_ request: ImportState.DialogRequest) -> String {
        guard case let .alert(_, content, _, _) = request.dialog else { return "" }
        return content
    }

    private func alertConfirm(_ request: ImportState.DialogRequest) -> String {
        guard case let .alert(_, _, confirm, cancel) = request.dialog else { return localizedString("common.confirm") }
        return ImportPresentation.alertButtons(confirm: confirm, cancel: cancel, fallback: localizedString("common.confirm")).confirm
    }

    private func alertCancel(_ request: ImportState.DialogRequest) -> String? {
        guard case let .alert(_, _, confirm, cancel) = request.dialog else { return nil }
        return ImportPresentation.alertButtons(confirm: confirm, cancel: cancel, fallback: "").cancel
    }

    private var sheetItem: ImportSheetItem? {
        guard let request = viewModel.state.dialog else { return nil }
        switch request.dialog {
        case .prompt, .selection:
            return ImportSheetItem(request: request)
        case .alert:
            return nil
        }
    }

    /// Swiping a request sheet away answers it with null, exactly once.
    private var sheetBinding: Binding<ImportSheetItem?> {
        Binding(
            get: { sheetItem },
            set: { newValue in
                if newValue == nil, let item = sheetItem {
                    item.request.reply(.null)
                }
            }
        )
    }

    @ViewBuilder
    private func bridgeSheet(_ item: ImportSheetItem) -> some View {
        switch item.request.dialog {
        case let .prompt(title, tip, initial, _):
            ImportPromptSheet(
                title: title,
                tip: tip,
                initial: initial,
                previous: lastPrompt,
                onShown: { lastPrompt = $0 },
                onSubmit: { item.request.reply(.text($0)) },
                onCancel: { item.request.reply(.null) }
            )
        case let .selection(title, items, selected):
            ImportSelectionSheet(
                title: title,
                items: items,
                selected: selected,
                onSelect: { item.request.reply(.index($0)) },
                onCancel: { item.request.reply(.null) }
            )
        case .alert:
            EmptyView()
        }
    }
}
