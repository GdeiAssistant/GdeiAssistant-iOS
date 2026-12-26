import SwiftUI

/// Status in words; the colour carries the tone, without a filled badge.
struct DSTag: View {
    let text: String
    var tint: Color = DSColor.primaryInk

    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(tint)
            .lineLimit(1)
    }
}

/// One choice out of a few, for filters and short option lists.
struct DSChoiceChip: View {
    let title: String
    let isSelected: Bool

    var body: some View {
        Text(title)
            .font(.subheadline.weight(isSelected ? .semibold : .regular))
            .foregroundStyle(isSelected ? DSColor.primaryInk : DSColor.subtitle)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(isSelected ? DSColor.primarySoft : DSColor.surface, in: DSRadius.controlShape)
            .overlay(
                DSRadius.controlShape
                    .strokeBorder(isSelected ? DSColor.primary : DSColor.divider, lineWidth: 1)
            )
            .contentShape(DSRadius.controlShape)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Kapok-red number of unread items; nothing when there is none.
struct DSCountBadge: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Text(count > 99 ? "99+" : "\(count)")
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .frame(minWidth: 18, minHeight: 18)
                .background(DSColor.kapok, in: Capsule())
        }
    }
}

/// 1pt hairline rule between sections, lists and feed rows.
struct DSHairlineDivider: View {
    var leadingInset: CGFloat = 0
    var trailingInset: CGFloat = 0
    var thickness: CGFloat = 1
    var color: Color = DSColor.divider

    var body: some View {
        Rectangle()
            .fill(color)
            .frame(height: thickness)
            .padding(.leading, leadingInset)
            .padding(.trailing, trailingInset)
    }
}

/// Title / value row with native 44pt minimum height and tabular numerals.
struct DSValueRow: View {
    let title: String
    let value: String
    var valueColor: Color = DSColor.subtitle

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
            Text(title)
                .font(.body)
                .foregroundStyle(DSColor.title)
            Spacer(minLength: DSSpacing.xs)
            Text(value)
                .font(.body)
                .foregroundStyle(valueColor)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}
