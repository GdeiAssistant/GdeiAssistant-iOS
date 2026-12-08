import SwiftUI

private let fontScaleLabels = [
    "appearance.font.small",
    "appearance.font.standard",
    "appearance.font.large",
    "appearance.font.xlarge"
]

struct AppearanceView: View {
    @EnvironmentObject private var preferences: UserPreferences
    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                DSPageHeader(
                    eyebrow: localizedString("appearance.eyebrow", locale: locale.identifier),
                    title: localizedString("appearance.title", locale: locale.identifier)
                )

                themeSection
                fontScaleSection
                languageSection
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.top, DSSpacing.xs)
            .padding(.bottom, DSSpacing.xxl)
        }
        .dsScreenBackground()
        .navigationTitle(localizedString("appearance.title", locale: locale.identifier))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var themeSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            DSSectionTitle(title: localizedString("appearance.theme.label", locale: locale.identifier))

            HStack(spacing: 10) {
                ForEach(UserPreferences.ThemeMode.allCases, id: \.self) { mode in
                    let isSelected = preferences.selectedTheme == mode
                    Button {
                        preferences.selectedTheme = mode
                    } label: {
                        VStack(spacing: 8) {
                            themeSwatch(for: mode)
                            Text(localizedString(mode.localizationKey, locale: locale.identifier))
                                .font(.footnote.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? DSColor.primary : DSColor.title)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .padding(.vertical, 12)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity)
                        .background(
                            DSColor.background,
                            in: RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                                .strokeBorder(isSelected ? DSColor.primary : DSColor.border, lineWidth: isSelected ? 2 : 1)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(DSPressableButtonStyle())
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityIdentifier("appearance.theme.\(mode.rawValue)")
                }
            }
        }
    }

    @ViewBuilder
    private func themeSwatch(for mode: UserPreferences.ThemeMode) -> some View {
        let swatchShape = RoundedRectangle(cornerRadius: DSRadius.compact, style: .continuous)
        let lightPaper = Color(dsLight: 0xFBF4EC, dark: 0xFBF4EC)
        let darkInk = Color(dsLight: 0x15130F, dark: 0x15130F)

        Group {
            switch mode {
            case .system:
                LinearGradient(
                    stops: [
                        .init(color: lightPaper, location: 0.499),
                        .init(color: darkInk, location: 0.501)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            case .light:
                lightPaper
            case .dark:
                darkInk
            }
        }
        .frame(width: 44, height: 28)
        .clipShape(swatchShape)
        .overlay(
            swatchShape
                .strokeBorder(DSColor.border, lineWidth: 1)
        )
        .accessibilityHidden(true)
    }

    private var fontScaleSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            DSSectionTitle(title: localizedString("appearance.font.label", locale: locale.identifier))

            VStack(alignment: .leading, spacing: 10) {
                Slider(
                    value: Binding(
                        get: { Double(preferences.fontScaleStep) },
                        set: { preferences.fontScaleStep = Int($0) }
                    ),
                    in: 0...3,
                    step: 1
                )
                .tint(DSColor.primary)

                HStack {
                    ForEach(fontScaleLabels.indices, id: \.self) { index in
                        Text(localizedString(fontScaleLabels[index], locale: locale.identifier))
                            .font(.caption)
                            .foregroundStyle(DSColor.subtitle)
                            .frame(maxWidth: .infinity)
                    }
                }

                DSFlatCard(horizontalPadding: 12, verticalPadding: 10, cornerRadius: DSRadius.control) {
                    Text(localizedString("appearance.font.preview", locale: locale.identifier))
                        .font(.system(size: 16 * preferences.fontScale, design: .serif))
                        .foregroundStyle(DSColor.title)
                }
            }
        }
    }

    private var languageSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("appearance.language.label", locale: locale.identifier))

            DSHairlineList(AppLanguage.allCases) { option in
                let isSelected = preferences.selectedLocale == option.localeIdentifier
                Button {
                    preferences.selectedLocale = option.localeIdentifier
                } label: {
                    DSHairlineRow(verticalPadding: 13) {
                        HStack(spacing: DSSpacing.sm) {
                            Text(option.nativeName)
                                .font(.body)
                                .foregroundStyle(DSColor.title)
                            Spacer(minLength: DSSpacing.xs)
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(DSColor.primary)
                            }
                        }
                    }
                }
                .buttonStyle(DSPressableButtonStyle())
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("appearance.language.\(option.localeIdentifier)")
            }
        }
    }
}

extension UserPreferences.ThemeMode {
    var localizationKey: String {
        switch self {
        case .system:
            return "appearance.theme.system"
        case .light:
            return "appearance.theme.light"
        case .dark:
            return "appearance.theme.dark"
        }
    }
}
