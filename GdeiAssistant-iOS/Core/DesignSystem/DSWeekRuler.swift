import SwiftUI

/// One tick per teaching week. Decorative: the text next to it says the same in words.
struct DSWeekRuler: View {
    let week: Int
    let weeks: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...max(weeks, 1), id: \.self) { index in
                Rectangle()
                    .fill(colour(for: index))
                    .frame(maxWidth: 7)
                    .frame(height: 5)
            }
        }
        .accessibilityHidden(true)
    }

    private func colour(for index: Int) -> Color {
        if index == week { return DSColor.kapok }
        return index < week ? DSColor.primary.opacity(0.65) : DSColor.title.opacity(0.2)
    }
}
