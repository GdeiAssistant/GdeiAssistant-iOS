import SwiftUI

struct LibraryView: View {
    @StateObject private var viewModel: LibraryViewModel

    init(viewModel: LibraryViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: localizedString("library.eyebrow"),
                    title: localizedString("library.title")
                )

                searchBar
                content

                if viewModel.hasLoadedBorrowRecords && !viewModel.borrowRecords.isEmpty {
                    loadedLoansPreview
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(LocalizedStringKey("library.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(LocalizedStringKey("library.myBorrow")) {
                    MyBorrowView(viewModel: viewModel)
                }
                .foregroundStyle(DSColor.primary)
            }
        }
        .refreshable {
            await viewModel.refreshAll()
        }
        .task {
            await viewModel.loadIfNeeded()
        }
    }

    private var searchBar: some View {
        HStack(spacing: DSSpacing.xs) {
            HStack(spacing: DSSpacing.xs) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline)
                    .foregroundStyle(DSColor.subtitle)
                    .accessibilityHidden(true)

                TextField(LocalizedStringKey("library.searchPlaceholder"), text: $viewModel.keyword)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit {
                        Task { await viewModel.searchBooks() }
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

            Button(LocalizedStringKey("library.search")) {
                Task { await viewModel.searchBooks() }
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: DSRadius.field))
            .tint(DSColor.primary)
            .foregroundStyle(DSColor.onPrimary)
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading && viewModel.books.isEmpty {
            DSLoadingView(text: localizedString("library.loading"))
                .frame(maxWidth: .infinity, minHeight: 160)
        } else if let errorMessage = viewModel.errorMessage, viewModel.books.isEmpty {
            DSErrorStateView(message: errorMessage) {
                Task { await viewModel.refreshAll() }
            }
            .frame(maxWidth: .infinity, minHeight: 200)
        } else if viewModel.books.isEmpty {
            DSEmptyStateView(
                icon: "books.vertical",
                category: .study,
                title: localizedString("library.emptyTitle"),
                message: localizedString("library.emptyMessage")
            )
            .frame(maxWidth: .infinity, minHeight: 220)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                DSSectionTitle(
                    title: localizedString("library.searchResults"),
                    detail: String(format: localizedString("library.resultCount"), viewModel.books.count)
                )

                DSHairlineList(viewModel.books, showsBottomDivider: true) { book in
                    NavigationLink {
                        LibraryBookDetailView(viewModel: viewModel, bookID: book.id)
                    } label: {
                        bookRow(book)
                    }
                    .buttonStyle(DSPressableButtonStyle())
                }

                paginationBar
                    .padding(.top, DSSpacing.xs)
            }
        }
    }

    private func bookRow(_ book: LibraryBook) -> some View {
        DSHairlineRow(verticalPadding: 11) {
            HStack(alignment: .center, spacing: DSSpacing.sm) {
                LibraryBookSpineBar()

                VStack(alignment: .leading, spacing: 3) {
                    Text(book.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DSColor.title)
                        .multilineTextAlignment(.leading)

                    Text("\(book.author) · \(book.location)")
                        .font(.caption)
                        .foregroundStyle(DSColor.subtitle)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(localizedString("library.availableCount") + "\(book.availableCount)")
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(book.availableCount > 0 ? DSColor.primary : DSColor.danger)

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(DSColor.subtitle)
                    .accessibilityHidden(true)
            }
        }
    }

    private var paginationBar: some View {
        HStack(spacing: DSSpacing.md) {
            Button(LocalizedStringKey("library.previousPage")) {
                Task { await viewModel.goToPreviousPage() }
            }
            .disabled(viewModel.currentPage <= 1)

            Spacer()

            Text(localizedString("library.pageIndicator") + "\(viewModel.currentPage)")
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(DSColor.subtitle)

            Spacer()

            Button(LocalizedStringKey("library.nextPage")) {
                Task { await viewModel.goToNextPage() }
            }
        }
        .font(.subheadline)
        .tint(DSColor.primary)
        .padding(.vertical, DSSpacing.xs)
    }

    private var loadedLoansPreview: some View {
        VStack(alignment: .leading, spacing: 6) {
            DSSectionTitle(
                title: localizedString("library.myBorrow"),
                detail: "\(viewModel.borrowRecords.count)"
            )
            .padding(.top, 4)

            DSHairlineList(viewModel.borrowRecords, showsBottomDivider: true) { record in
                NavigationLink {
                    BorrowRecordDetailView(viewModel: viewModel, record: record)
                } label: {
                    LibraryBorrowRowContent(record: record)
                }
                .buttonStyle(DSPressableButtonStyle())
            }
        }
    }
}

struct LibraryBookDetailView: View {
    @ObservedObject var viewModel: LibraryViewModel
    let bookID: String

    @State private var detail: LibraryBookDetail?
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if isLoading {
                DSLoadingView(text: localizedString("library.detailLoading"))
            } else if let errorMessage {
                DSErrorStateView(message: errorMessage) {
                    Task { await loadDetail() }
                }
            } else if let detail {
                ScrollView {
                    VStack(alignment: .leading, spacing: DSSpacing.md) {
                        DSFlatCard(horizontalPadding: 18, verticalPadding: 16, spacing: DSSpacing.xs) {
                            Text(detail.title)
                                .font(DSTypography.title2Serif)
                                .foregroundStyle(DSColor.title)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(localizedString("library.availableCount") + "\(detail.availableCount)")
                                .font(.subheadline.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(detail.availableCount > 0 ? DSColor.primary : DSColor.danger)
                        }

                        VStack(spacing: 0) {
                            detailLine(localizedString("library.detail.author") + detail.author)
                            detailLine(localizedString("library.detail.publisher") + detail.publisher)
                            detailLine(localizedString("library.detail.isbn") + detail.isbn)
                            detailLine(localizedString("library.detail.location") + detail.location)
                        }

                        if !detail.summary.isEmpty {
                            DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 14) {
                                Text(detail.summary)
                                    .font(.subheadline)
                                    .foregroundStyle(DSColor.title)
                                    .lineSpacing(4)
                            }
                        }
                    }
                    .padding(.horizontal, DSSpacing.lg)
                    .padding(.vertical, DSSpacing.sm)
                }
                .background(DSColor.background.ignoresSafeArea())
            }
        }
        .navigationTitle(LocalizedStringKey("library.detail.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadDetail()
        }
    }

    private func detailLine(_ text: String) -> some View {
        VStack(spacing: 0) {
            DSHairlineRow(verticalPadding: 11) {
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(DSColor.title)
                    .textSelection(.enabled)
            }
            DSHairlineDivider()
        }
    }

    private func loadDetail() async {
        isLoading = true
        errorMessage = nil

        defer { isLoading = false }

        do {
            detail = try await viewModel.fetchBookDetail(bookID: bookID)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("library.detail.loadFailed")
        }
    }
}

struct LibraryBookSpineBar: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(DSColor.primary.opacity(0.6))
            .frame(width: 6, height: 40)
            .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        LibraryView(viewModel: LibraryViewModel(repository: MockLibraryRepository()))
    }
}
#endif
