import SwiftUI

/// Says that the page holds machine translated text and lets the reader switch to the original.
struct DSTranslationNotice: View {
    @Environment(PageTranslation.self) private var translation: PageTranslation?

    var body: some View {
        if let translation, translation.isTranslated {
            HStack(spacing: DSSpacing.sm) {
                Text(localizedString(translation.showsOriginal ? "translation.original" : "translation.machine"))
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    translation.toggleOriginal()
                } label: {
                    Text(localizedString(
                        translation.showsOriginal ? "translation.showTranslation" : "translation.showOriginal"
                    ))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DSColor.primary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(translation.isReloading)
                .accessibilityIdentifier("translation.toggle")
            }
        }
    }
}

private struct PageTranslationModifier: ViewModifier {
    let reload: (() async -> Void)?
    @State private var translation = PageTranslation()

    func body(content: Content) -> some View {
        content
            .environment(translation)
            .onAppear {
                guard let reload else { return }
                translation.appeared(language: AppLanguage.currentIdentifier(), reload: reload)
            }
            .onDisappear { translation.disappeared() }
    }
}

extension View {
    /// Counts the requests of this page towards its `DSTranslationNotice`. Without `reload` the
    /// page has no texts that the server translates.
    func pageTranslation(reload: (() async -> Void)?) -> some View {
        modifier(PageTranslationModifier(reload: reload))
    }
}
