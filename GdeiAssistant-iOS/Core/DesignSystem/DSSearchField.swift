import SwiftUI

/// Search box over a list: white field, hairline outline and a clear button.
struct DSSearchField: View {
    let placeholder: String
    @Binding var text: String
    var accessibilityIdentifier = "search"
    var onSubmit: () -> Void = {}
    /// Runs instead of emptying the text when clearing also has to reload.
    var onClear: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(DSColor.subtitle)
                .accessibilityHidden(true)

            TextField(placeholder, text: $text)
                .foregroundStyle(DSColor.title)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit(onSubmit)
                .accessibilityIdentifier(accessibilityIdentifier)

            if !text.isEmpty {
                Button {
                    if let onClear { onClear() } else { text = "" }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(DSColor.subtitle)
                        .frame(minWidth: 32, minHeight: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(localizedString("home.allFunctions.clearSearch"))
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 46)
        .background(DSColor.surface, in: DSRadius.controlShape)
        .overlay(DSRadius.controlShape.strokeBorder(DSColor.border, lineWidth: 1))
    }
}
