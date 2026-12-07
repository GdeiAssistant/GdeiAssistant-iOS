import SwiftUI
import UIKit

struct YellowPageView: View {
    @StateObject private var viewModel: YellowPageViewModel
    @State private var selectedEntry: YellowPageEntry?

    init(viewModel: YellowPageViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if viewModel.isLoading && viewModel.categories.isEmpty {
                DSLoadingView(text: localizedString("dataCenter.ypLoading"))
            } else if let errorMessage = viewModel.errorMessage, viewModel.categories.isEmpty {
                DSErrorStateView(message: errorMessage) {
                    Task { await viewModel.refresh() }
                }
            } else {
                content
            }
        }
        .navigationTitle(localizedString("dataCenter.yellowPage"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.loadIfNeeded()
        }
        .sheet(item: $selectedEntry) { entry in
            NavigationStack {
                YellowPageEntryDetailView(entry: entry)
            }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: localizedString("dataCenter.yellowPage.eyebrow"),
                    title: localizedString("dataCenter.yellowPage")
                )

                searchBar

                if !viewModel.categories.isEmpty {
                    categoryChips
                }

                resultsList
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .refreshable {
            await viewModel.refresh()
        }
    }

    private var searchBar: some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline)
                .foregroundStyle(DSColor.subtitle)
                .accessibilityHidden(true)

            TextField(
                localizedString("dataCenter.yellowPage.searchPlaceholder"),
                text: $viewModel.searchText
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.search)

            if !viewModel.searchText.isEmpty {
                Button {
                    viewModel.searchText = ""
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

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.xs) {
                categoryChip(
                    title: localizedString("dataCenter.yellowPage.allCategories"),
                    isSelected: viewModel.selectedCategoryID == nil
                ) {
                    viewModel.selectedCategoryID = nil
                }

                ForEach(viewModel.categories) { category in
                    categoryChip(
                        title: category.name,
                        isSelected: viewModel.selectedCategoryID == category.id
                    ) {
                        viewModel.selectedCategoryID = category.id
                    }
                }
            }
        }
    }

    private func categoryChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(isSelected ? .medium : .regular))
                .foregroundStyle(isSelected ? DSColor.onPrimary : DSColor.subtitle)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    isSelected ? DSColor.primary : DSColor.surface,
                    in: Capsule()
                )
        }
        .buttonStyle(DSPressableButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var resultsList: some View {
        let categories = viewModel.filteredCategories
        if categories.isEmpty {
            DSEmptyStateView(
                icon: "phone",
                category: viewModel.isFiltering ? .noResults : .life,
                title: localizedString("dataCenter.yellowPage.emptyTitle"),
                message: localizedString("dataCenter.yellowPage.emptyMessage"),
                actionTitle: viewModel.isFiltering ? localizedString("home.allFunctions.clearSearch") : nil,
                action: viewModel.isFiltering ? { viewModel.clearFilters() } : nil
            )
            .frame(maxWidth: .infinity, minHeight: 260)
        } else {
            ForEach(categories) { category in
                VStack(alignment: .leading, spacing: 6) {
                    DSSectionTitle(
                        title: category.name,
                        detail: "\(category.items.count)"
                    )
                    .padding(.top, 4)

                    DSHairlineList(category.items, showsBottomDivider: true) { item in
                        Button {
                            selectedEntry = item
                        } label: {
                            entryRow(item)
                        }
                        .buttonStyle(DSPressableButtonStyle())
                    }
                }
            }
        }
    }

    private func entryRow(_ item: YellowPageEntry) -> some View {
        DSHairlineRow(verticalPadding: 11) {
            HStack(alignment: .center, spacing: DSSpacing.sm) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.section)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DSColor.title)
                    if !item.campus.isEmpty {
                        Text(item.campus)
                            .font(.caption)
                            .foregroundStyle(DSColor.subtitle)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if !item.majorPhone.isEmpty {
                    Text(item.majorPhone)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(DSColor.subtitle)
                        .lineLimit(1)
                }

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(DSColor.subtitle)
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

private struct YellowPageEntryDetailView: View {
    let entry: YellowPageEntry
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var copiedMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: entry.campus.isEmpty ? localizedString("dataCenter.yellowPage") : entry.campus,
                    title: entry.section
                )

                if let copiedMessage {
                    DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 10, cornerRadius: DSRadius.field) {
                        Text(copiedMessage)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(DSColor.primary)
                    }
                }

                VStack(spacing: 0) {
                    infoRow(localizedString("dataCenter.department"), entry.section)
                    if !entry.campus.isEmpty {
                        infoRow(localizedString("dataCenter.campus"), entry.campus)
                    }
                    if !entry.address.isEmpty {
                        infoRow(localizedString("dataCenter.address"), entry.address)
                    }
                }

                if !entry.majorPhone.isEmpty || !entry.minorPhone.isEmpty {
                    VStack(alignment: .leading, spacing: DSSpacing.xs) {
                        DSSectionTitle(title: localizedString("dataCenter.phone"))
                            .padding(.top, 4)

                        if !entry.majorPhone.isEmpty {
                            phoneActionCard(title: localizedString("dataCenter.mainPhone"), value: entry.majorPhone)
                        }
                        if !entry.minorPhone.isEmpty {
                            phoneActionCard(title: localizedString("dataCenter.backupPhone"), value: entry.minorPhone)
                        }
                    }
                }

                if !entry.email.isEmpty || !entry.website.isEmpty {
                    VStack(alignment: .leading, spacing: DSSpacing.xs) {
                        DSSectionTitle(title: localizedString("dataCenter.otherContact"))
                            .padding(.top, 4)

                        VStack(spacing: 0) {
                            if !entry.email.isEmpty {
                                contactActionRow(icon: "envelope", value: entry.email) {
                                    if let url = URL(string: "mailto:\(entry.email)") {
                                        openURL(url)
                                    }
                                }
                            }
                            if !entry.website.isEmpty {
                                contactActionRow(icon: "globe", value: entry.website) {
                                    guard let url = normalizedWebsiteURL(entry.website) else { return }
                                    openURL(url)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .navigationTitle(localizedString("dataCenter.ypDetail"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(localizedString("dataCenter.done")) { dismiss() }
                    .foregroundStyle(DSColor.primary)
            }
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            DSHairlineRow(verticalPadding: 11) {
                HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                    Text(title)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .frame(width: 92, alignment: .leading)
                    Text(value)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.title)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            DSHairlineDivider()
        }
    }

    private func phoneActionCard(title: String, value: String) -> some View {
        DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 14, spacing: DSSpacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(DSColor.subtitle)
                Text(value)
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(DSColor.title)
            }

            HStack(spacing: DSSpacing.xs) {
                Button {
                    guard let url = URL(string: "tel:\(sanitizedPhone(value))") else { return }
                    openURL(url)
                } label: {
                    Label(localizedString("dataCenter.call"), systemImage: "phone")
                        .font(.footnote.weight(.medium))
                }
                .buttonStyle(.borderedProminent)
                .tint(DSColor.primary)
                .foregroundStyle(DSColor.onPrimary)

                Button {
                    guard let url = URL(string: "sms:\(sanitizedPhone(value))") else { return }
                    openURL(url)
                } label: {
                    Label(localizedString("dataCenter.sms"), systemImage: "message")
                        .font(.footnote.weight(.medium))
                }
                .buttonStyle(.bordered)
                .tint(DSColor.primary)

                Button {
                    copyToPasteboard(value)
                } label: {
                    Label(localizedString("dataCenter.copy"), systemImage: "doc.on.doc")
                        .font(.footnote.weight(.medium))
                }
                .buttonStyle(.bordered)
                .tint(DSColor.primary)
            }
        }
    }

    private func contactActionRow(icon: String, value: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            DSHairlineRow(verticalPadding: 11) {
                HStack(spacing: DSSpacing.sm) {
                    Button(action: action) {
                        HStack(spacing: DSSpacing.xs) {
                            Image(systemName: icon)
                                .font(.subheadline)
                                .foregroundStyle(DSColor.primary)
                                .accessibilityHidden(true)
                            Text(value)
                                .font(.subheadline)
                                .foregroundStyle(DSColor.title)
                                .multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(DSPressableButtonStyle())

                    Button {
                        copyToPasteboard(value)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.footnote)
                            .foregroundStyle(DSColor.primary)
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(localizedString("dataCenter.copy"))
                }
            }
            DSHairlineDivider()
        }
    }

    private func copyToPasteboard(_ value: String) {
        UIPasteboard.general.string = value
        copiedMessage = localizedString("dataCenter.copiedToast")
    }

    private func sanitizedPhone(_ value: String) -> String {
        value.filter { $0.isNumber || $0 == "+" }
    }

    private func normalizedWebsiteURL(_ value: String) -> URL? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            return URL(string: trimmed)
        }
        return URL(string: "https://\(trimmed)")
    }
}
