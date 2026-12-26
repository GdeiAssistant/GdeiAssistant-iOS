import SwiftUI

extension View {
    /// Report button in the navigation bar. `targetID` is nil until the content has loaded.
    func reportable(_ module: ReportModule, targetID: String?) -> some View {
        modifier(ReportableModifier(module: module, targetID: targetID))
    }
}

private struct ReportableModifier: ViewModifier {
    let module: ReportModule
    let targetID: String?

    @State private var isReporting = false
    @State private var hasSent = false
    @State private var isThanking = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                if targetID != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            isReporting = true
                        } label: {
                            Image(systemName: "flag")
                        }
                        .accessibilityLabel(localizedString("report.action"))
                        .accessibilityIdentifier("report.open")
                    }
                }
            }
            .sheet(isPresented: $isReporting, onDismiss: {
                // An alert cannot appear while the sheet is still closing.
                isThanking = hasSent
                hasSent = false
            }) {
                if let targetID {
                    ReportSheet(module: module, targetID: targetID) {
                        hasSent = true
                    }
                }
            }
            .alert(localizedString("report.success"), isPresented: $isThanking) {
                Button(localizedString("common.understood")) {}
            }
    }
}

private struct ReportSheet: View {
    let module: ReportModule
    let targetID: String
    let onSent: () -> Void

    @EnvironmentObject private var container: AppContainer
    @Environment(\.dismiss) private var dismiss
    @State private var reason = ReportReason.spam
    @State private var detail = ""
    @State private var isSending = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(localizedString("report.reason"), selection: $reason) {
                        ForEach(ReportReason.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section(localizedString("report.detail")) {
                    TextField(localizedString("report.detailPlaceholder"), text: $detail, axis: .vertical)
                        .lineLimit(3...6)
                        .accessibilityIdentifier("report.detail")
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(DSColor.danger)
                }
            }
            .dsListBackground()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(localizedString(module == .social ? "report.titleUser" : "report.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localizedString("common.cancel")) { dismiss() }
                        .disabled(isSending)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(localizedString("report.submit")) {
                        Task { await send() }
                    }
                    .disabled(isSending)
                    .accessibilityIdentifier("report.submit")
                }
            }
        }
        .tint(DSColor.primary)
        // Closing early would lose the result of a report that is already on its way.
        .interactiveDismissDisabled(isSending)
    }

    private func send() async {
        isSending = true
        errorMessage = nil
        defer { isSending = false }
        do {
            try await container.moderationRepository.submit(
                ContentReport(module: module, targetID: targetID, reason: reason, detail: detail)
            )
            onSent()
            dismiss()
        } catch {
            if error.isCancellationLike { return }
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("report.failed")
        }
    }
}
