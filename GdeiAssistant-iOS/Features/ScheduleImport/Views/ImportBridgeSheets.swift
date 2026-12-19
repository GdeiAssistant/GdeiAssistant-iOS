import SwiftUI
import UIKit

/// A prompt or selection request from the school page, presented as a sheet.
struct ImportSheetItem: Identifiable {
    let request: ImportState.DialogRequest

    var id: UUID { request.id }
}

/// Text prompt from the school page. Texts come from the page and are shown as plain text.
/// When the page's validator rejects the input, the same prompt is asked again and the
/// validator's message appears under the field.
struct ImportPromptSheet: View {
    let title: String
    let tip: String
    let error: String?
    let onShown: (ImportPromptMemory) -> Void
    let onSubmit: (String) -> Void
    let onCancel: () -> Void

    @State private var text: String
    @FocusState private var isFocused: Bool

    init(
        title: String,
        tip rawTip: String,
        initial: String,
        previous: ImportPromptMemory?,
        onShown: @escaping (ImportPromptMemory) -> Void,
        onSubmit: @escaping (String) -> Void,
        onCancel: @escaping () -> Void
    ) {
        let previousTip = previous?.title == title ? previous?.tip : nil
        let feedback = ImportPresentation.promptFeedback(previousTip: previousTip, tip: rawTip)
        self.title = title
        self.tip = feedback.tip
        self.error = feedback.error
        self.onShown = onShown
        self.onSubmit = onSubmit
        self.onCancel = onCancel
        _text = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.sm) {
                    if !tip.isEmpty {
                        Text(tip)
                            .font(.body)
                            .foregroundStyle(DSColor.title)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    TextField(title, text: $text)
                        .font(.body)
                        .foregroundStyle(DSColor.title)
                        .focused($isFocused)
                        .submitLabel(.done)
                        .onSubmit { onSubmit(text) }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .frame(minHeight: 44)
                        .background(
                            DSColor.surface,
                            in: RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                        )
                        .dsHairlineBorder(DSRadius.field, color: error == nil ? DSColor.border : DSColor.danger)

                    if let error {
                        Label(error, systemImage: "exclamationmark.circle")
                            .font(.footnote)
                            .foregroundStyle(DSColor.danger)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, DSSpacing.lg)
                .padding(.vertical, DSSpacing.md)
            }
            .dsScreenBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localizedString("common.cancel"), action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(localizedString("common.confirm")) {
                        onSubmit(text)
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            onShown(ImportPromptMemory(title: title, tip: tip))
            isFocused = true
            if let error {
                UIAccessibility.post(notification: .announcement, argument: error)
            }
        }
    }
}

/// Single-choice list from the school page. Choosing a row answers immediately.
struct ImportSelectionSheet: View {
    let title: String
    let items: [String]
    let selected: Int
    let onSelect: (Int) -> Void
    let onCancel: () -> Void

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                        Button {
                            onSelect(index)
                        } label: {
                            HStack(spacing: DSSpacing.sm) {
                                Text(item)
                                    .font(.body)
                                    .foregroundStyle(DSColor.title)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                if index == selected {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(DSColor.primary)
                                        .accessibilityHidden(true)
                                }
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .accessibilityAddTraits(index == selected ? .isSelected : [])
                        .id(index)
                    }
                }
                .dsListBackground()
                .onAppear {
                    if items.indices.contains(selected) {
                        proxy.scrollTo(selected, anchor: .center)
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localizedString("common.cancel"), action: onCancel)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
