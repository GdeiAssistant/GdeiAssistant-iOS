import Combine
import Foundation
import SwiftUI
import UIKit
import WebKit

/// Hosts the engine's web view for one attempt, with a slim top bar and the run action.
/// The engine owns the web view and its navigation rules; this view only displays it.
struct ImportPageView: View {
    let schoolName: String
    let adapterName: String
    let webView: WKWebView
    let isUnencrypted: Bool
    let isRunning: Bool
    let pageRefused: Bool
    let toastMessage: String?
    let onRun: () -> Void
    let onBack: () -> Void
    let onClose: () -> Void
    let onShowTrust: () -> Void

    @State private var canGoBack = false
    @State private var isKeyboardVisible = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
            DSHairlineDivider()

            if isUnencrypted {
                ImportHTTPBanner()
                    .padding(.horizontal, DSSpacing.sm)
                    .padding(.vertical, 6)
            }

            if pageRefused {
                ImportBanner(
                    title: localizedString("scheduleImport.refusedTitle"),
                    message: localizedString("scheduleImport.refusedBody"),
                    systemImage: "doc.text.magnifyingglass"
                )
                .padding(.horizontal, DSSpacing.sm)
                .padding(.vertical, 6)
            }

            if isRunning {
                ProgressView()
                    .progressViewStyle(.linear)
                    .tint(DSColor.primary)
                    .accessibilityLabel(localizedString("scheduleImport.running"))
            }

            ZStack(alignment: .bottom) {
                ImportWebHost(webView: webView)
                    .ignoresSafeArea(.keyboard)

                if let toastMessage {
                    toast(toastMessage)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !isKeyboardVisible {
                actionBar
            }
        }
        .dsScreenBackground()
        .onReceive(webView.publisher(for: \.canGoBack).receive(on: DispatchQueue.main)) { value in
            canGoBack = value
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isKeyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isKeyboardVisible = false
        }
        .onChange(of: pageRefused) { _, refused in
            if refused {
                UIAccessibility.post(notification: .announcement, argument: localizedString("scheduleImport.refusedTitle"))
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: DSSpacing.xxs) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(DSPressableButtonStyle())
            .foregroundStyle(DSColor.primary)
            .accessibilityLabel(localizedString("scheduleImport.pageClose"))

            if canGoBack {
                Button(action: onBack) {
                    Image(systemName: "chevron.backward")
                        .font(.body.weight(.semibold))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(DSPressableButtonStyle())
                .foregroundStyle(DSColor.primary)
                .accessibilityLabel(localizedString("scheduleImport.pageBack"))
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(schoolName)
                    .font(.headline)
                    .foregroundStyle(DSColor.title)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if !adapterName.isEmpty {
                    Text(adapterName)
                        .font(.caption)
                        .foregroundStyle(DSColor.subtitle)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            Button(action: onShowTrust) {
                Image(systemName: "info.circle")
                    .font(.body)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(DSPressableButtonStyle())
            .foregroundStyle(DSColor.primary)
            .accessibilityLabel(localizedString("scheduleImport.trustTitle"))
        }
        .padding(.horizontal, DSSpacing.xs)
        .padding(.vertical, DSSpacing.xxs)
        .background(DSColor.background)
    }

    private var actionBar: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(localizedString("scheduleImport.pageHint"))
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)
                .fixedSize(horizontal: false, vertical: true)

            DSButton(
                title: localizedString(isRunning ? "scheduleImport.running" : "scheduleImport.run"),
                variant: .primary,
                isLoading: isRunning,
                isDisabled: isRunning,
                accessibilityIdentifier: "scheduleImport.run",
                action: onRun
            )
        }
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DSColor.surface)
        .overlay(alignment: .top) {
            DSHairlineDivider()
        }
    }

    private func toast(_ message: String) -> some View {
        Text(message)
            .font(.subheadline)
            .foregroundStyle(DSColor.title)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DSSpacing.md)
            .padding(.vertical, 10)
            .background(DSColor.surfaceRaised, in: Capsule())
            .overlay(Capsule().strokeBorder(DSColor.border, lineWidth: 1))
            .padding(.horizontal, DSSpacing.lg)
            .padding(.bottom, DSSpacing.md)
            .transition(.opacity)
            .accessibilityAddTraits(.isStaticText)
    }
}

/// Displays the web view created by the engine. It never configures navigation itself.
private struct ImportWebHost: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView {
        webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
