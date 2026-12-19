import SwiftUI

/// Calm status banner used across the import screens. Text wraps for Dynamic Type.
struct ImportBanner: View {
    let title: String
    var message: String? = nil
    let systemImage: String
    var tint: Color = DSColor.primary
    var fill: Color = DSColor.primarySoft

    var body: some View {
        HStack(alignment: .top, spacing: DSSpacing.sm) {
            Image(systemName: systemImage)
                .font(.body)
                .foregroundStyle(tint)
                .padding(.top, 1)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DSColor.title)
                    .fixedSize(horizontal: false, vertical: true)

                if let message, !message.isEmpty {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(DSColor.subtitle)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(DSSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(fill, in: RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Persistent, factual notice for pages served over plain HTTP. Uses the warning tone, not the error tone.
struct ImportHTTPBanner: View {
    var body: some View {
        ImportBanner(
            title: localizedString("scheduleImport.httpTitle"),
            message: localizedString("scheduleImport.httpWarning"),
            systemImage: "lock.open",
            tint: DSColor.warning,
            fill: DSColor.warningSoft
        )
    }
}

/// Short explanation shown before the student signs in on the school site.
struct ImportTrustCard: View {
    let onLearnMore: () -> Void

    var body: some View {
        DSFlatCard(spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("scheduleImport.trustTitle"))

            Text(localizedString("scheduleImport.trustBody"))
                .font(.subheadline)
                .foregroundStyle(DSColor.subtitle)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: onLearnMore) {
                Text(localizedString("scheduleImport.trustMore"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DSColor.primary)
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(DSPressableButtonStyle())
        }
    }
}

/// Where the scripts come from, what they can see on the school page, and where the result is kept.
struct ImportTrustSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    paragraph("scheduleImport.trustSource")
                    paragraph("scheduleImport.trustPage")
                    paragraph("scheduleImport.trustStorage")
                }
                .padding(.horizontal, DSSpacing.lg)
                .padding(.vertical, DSSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .dsScreenBackground()
            .navigationTitle(localizedString("scheduleImport.trustTitle"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(localizedString("common.done")) {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func paragraph(_ key: String) -> some View {
        Text(localizedString(key))
            .font(.body)
            .foregroundStyle(DSColor.title)
            .fixedSize(horizontal: false, vertical: true)
    }
}
