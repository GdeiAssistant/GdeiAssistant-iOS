import SwiftUI

struct HomeAllFunctionsView<Destination: View>: View {
    let school: SchoolAccess
    let destination: (AppDestination) -> Destination

    @State private var selectedDestination: AppDestination?
    @State private var searchText = ""
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(school: SchoolAccess = .gdei, @ViewBuilder destination: @escaping (AppDestination) -> Destination) {
        self.school = school
        self.destination = destination
    }

    private var columns: [GridItem] {
        let count = dynamicTypeSize.isAccessibilitySize ? 1 : 2
        return Array(repeating: GridItem(.flexible(), spacing: DSSpacing.xs, alignment: .top), count: count)
    }

    private var sections: [HomeEntrySection] {
        HomeEntryConfig.filteredSections(matching: searchText, school: school)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: localizedString("home.allFunctions.eyebrow"),
                    title: localizedString("home.allFunctions")
                )

                searchBar

                if sections.isEmpty {
                    DSEmptyStateView(
                        icon: "magnifyingglass",
                        category: .noResults,
                        title: String(format: localizedString("home.allFunctions.emptyTitle"), searchText),
                        message: localizedString("home.allFunctions.emptyMessage"),
                        actionTitle: localizedString("home.allFunctions.clearSearch")
                    ) {
                        searchText = ""
                    }
                    .frame(maxWidth: .infinity, minHeight: 280)
                } else {
                    ForEach(sections) { section in
                        sectionBlock(section)
                    }
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(localizedString("home.allFunctions"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $selectedDestination, destination: destination)
    }

    private var searchBar: some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline)
                .foregroundStyle(DSColor.subtitle)
                .accessibilityHidden(true)

            TextField(
                localizedString("home.allFunctions.searchPlaceholder"),
                text: $searchText
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.search)
            .accessibilityIdentifier("home.allFunctions.search")

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(localizedString("home.allFunctions.clearSearch"))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(
            DSColor.surface,
            in: RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                .strokeBorder(DSColor.border, lineWidth: 1)
        )
    }

    private func sectionBlock(_ section: HomeEntrySection) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: section.section.title)
                .accessibilityIdentifier("home.allFunctions.section.\(section.section.rawValue)")

            LazyVGrid(columns: columns, spacing: DSSpacing.xs) {
                ForEach(section.entries) { entry in
                    Button {
                        selectedDestination = entry.destination
                    } label: {
                        HomeAllFunctionsTile(entry: entry)
                    }
                    .buttonStyle(DSPressableButtonStyle())
                    .accessibilityIdentifier("home.entry.\(entry.destination.featureID)")
                }
            }
        }
        .padding(.top, 4)
    }
}

private struct HomeAllFunctionsTile: View {
    let entry: HomeEntryConfig

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: DSSpacing.xs) {
                Image(systemName: entry.icon)
                    .font(.body)
                    .foregroundStyle(DSColor.primary)
                    .frame(width: 24, height: 24, alignment: .leading)
                    .accessibilityHidden(true)

                Text(entry.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(DSColor.title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            Text(entry.subtitle)
                .font(.caption)
                .foregroundStyle(DSColor.subtitle)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            DSColor.surface,
            in: RoundedRectangle(cornerRadius: DSRadius.tile, style: .continuous)
        )
        .contentShape(Rectangle())
    }
}
