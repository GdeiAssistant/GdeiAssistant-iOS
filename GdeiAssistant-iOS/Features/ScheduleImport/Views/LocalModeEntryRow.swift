import SwiftUI

/// Secondary login-screen action for students of schools supported only through on-device import.
/// It sits below the sign-in form, separated by a hairline, and never competes with the primary action.
struct LocalModeEntryRow: View {
    let hasTimetable: Bool
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            DSHairlineDivider()

            Button(action: action) {
                HStack(spacing: DSSpacing.sm) {
                    Image(systemName: "calendar")
                        .font(.body)
                        .foregroundStyle(DSColor.subtitle)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(localizedString(hasTimetable ? "localMode.entry.resumeTitle" : "localMode.entry.title"))
                            .font(.subheadline)
                            .foregroundStyle(DSColor.primary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(localizedString(hasTimetable ? "localMode.entry.resumeSubtitle" : "localMode.entry.subtitle"))
                            .font(.caption)
                            .foregroundStyle(DSColor.subtitle)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DSColor.tertiaryText)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, DSSpacing.sm)
                .frame(minHeight: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(DSPressableButtonStyle())
            .disabled(!isEnabled)
            .accessibilityIdentifier("login.localMode")
        }
    }
}

/// Signed-out root: the saved local timetable when local mode is active, otherwise the login screen.
/// The import flow is presented above both so that saving can switch the root underneath it.
struct LocalModeRootView: View {
    let container: AppContainer
    @ObservedObject var localMode: LocalModeRepository
    @State private var showsImport = false

    var body: some View {
        Group {
            switch ImportPresentation.rootRoute(hasAccount: localMode.hasAccount, isLocalMode: localMode.isLocalMode) {
            case .local:
                LocalHomeView(localMode: localMode, onReimport: { showsImport = true })
            case .account, .login:
                LoginView(
                    viewModel: container.makeLoginViewModel(),
                    hasLocalTimetable: localMode.timetable != nil,
                    onOtherSchool: { openOtherSchool() }
                )
            }
        }
        .fullScreenCover(isPresented: $showsImport) {
            ScheduleImportFlowView(localMode: localMode) {
                showsImport = false
            }
        }
    }

    private func openOtherSchool() {
        switch ImportPresentation.localEntry(hasTimetable: localMode.timetable != nil) {
        case .resume:
            localMode.enter()
        case .startImport:
            showsImport = true
        }
    }
}
