import SwiftUI

struct LibraryBorrowRowContent: View {
    let record: BorrowRecord

    var body: some View {
        DSHairlineRow(verticalPadding: 11) {
            HStack(alignment: .center, spacing: DSSpacing.sm) {
                LibraryBookSpineBar()

                VStack(alignment: .leading, spacing: 3) {
                    Text(record.bookTitle)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DSColor.title)
                        .multilineTextAlignment(.leading)

                    Text(
                        localizedString("library.borrow.borrowDate") + record.borrowDate
                            + " · "
                            + localizedString("library.borrow.dueDate") + record.dueDate
                    )
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(DSColor.subtitle)

                    Text(record.status)
                        .font(.caption)
                        .foregroundStyle(DSColor.subtitle)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(record.renewable ? LocalizedStringKey("library.borrow.renewable") : LocalizedStringKey("library.borrow.notRenewable"))
                    .font(.footnote.weight(record.renewable ? .medium : .regular))
                    .foregroundStyle(record.renewable ? DSColor.primary : DSColor.kapok)

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(DSColor.subtitle)
                    .accessibilityHidden(true)
            }
        }
    }
}

struct MyBorrowView: View {
    @ObservedObject var viewModel: LibraryViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: localizedString("library.title"),
                    title: localizedString("library.myBorrow")
                )

                VStack(alignment: .leading, spacing: DSSpacing.sm) {
                    DSFieldBlock(label: localizedString("library.borrow.passwordPlaceholder")) {
                        SecureField(LocalizedStringKey("library.borrow.passwordPlaceholder"), text: $viewModel.borrowPassword)
                            .textContentType(.password)
                    }

                    Text(LocalizedStringKey("library.borrow.hint"))
                        .font(.caption)
                        .foregroundStyle(DSColor.subtitle)

                    DSButton(
                        title: viewModel.hasLoadedBorrowRecords
                            ? localizedString("library.borrow.refresh")
                            : localizedString("library.borrow.query"),
                        isLoading: viewModel.isBorrowLoading,
                        cornerRadius: DSRadius.tile
                    ) {
                        Task { await viewModel.fetchBorrowRecords() }
                    }
                }

                if let borrowErrorMessage = viewModel.borrowErrorMessage {
                    DSErrorStateView(message: borrowErrorMessage) {
                        Task { await viewModel.fetchBorrowRecords() }
                    }
                    .frame(maxWidth: .infinity, minHeight: 180)
                } else if viewModel.isBorrowLoading && viewModel.borrowRecords.isEmpty {
                    DSLoadingView(text: localizedString("library.borrow.loading"))
                        .frame(maxWidth: .infinity, minHeight: 140)
                } else if !viewModel.hasLoadedBorrowRecords {
                    DSEmptyStateView(
                        icon: "book.closed",
                        category: .study,
                        title: localizedString("library.borrow.notQueried"),
                        message: localizedString("library.borrow.notQueriedMessage")
                    )
                    .frame(maxWidth: .infinity, minHeight: 220)
                } else if viewModel.borrowRecords.isEmpty {
                    DSEmptyStateView(
                        icon: "book.closed",
                        category: .study,
                        title: localizedString("library.borrow.emptyTitle"),
                        message: localizedString("library.borrow.emptyMessage")
                    )
                    .frame(maxWidth: .infinity, minHeight: 220)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        DSSectionTitle(
                            title: localizedString("library.borrow.list"),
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
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(LocalizedStringKey("library.myBorrow"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct BorrowRecordDetailView: View {
    @ObservedObject var viewModel: LibraryViewModel
    let record: BorrowRecord

    @State private var showPasswordSheet = false
    @State private var password = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSFlatCard(horizontalPadding: 18, verticalPadding: 16, spacing: DSSpacing.xs) {
                    Text(record.bookTitle)
                        .font(DSTypography.title2Serif)
                        .foregroundStyle(DSColor.title)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(record.status)
                        .font(.footnote)
                        .foregroundStyle(DSColor.subtitle)
                }

                VStack(spacing: 0) {
                    infoRow(title: localizedString("library.renew.borrowDate"), value: record.borrowDate)
                    infoRow(title: localizedString("library.renew.dueDate"), value: record.dueDate)
                    infoRow(title: localizedString("library.renew.status"), value: record.status)
                    infoRow(
                        title: localizedString("library.renew.token"),
                        value: record.renewable
                            ? localizedString("library.renew.tokenAcquired")
                            : localizedString("library.borrow.notRenewable")
                    )
                }

                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    DSSectionTitle(title: localizedString("library.renew.instructions"))

                    Text(LocalizedStringKey("library.renew.instructionsDetail"))
                        .font(.footnote)
                        .foregroundStyle(DSColor.subtitle)
                        .fixedSize(horizontal: false, vertical: true)
                }

                DSButton(
                    title: localizedString("library.renew.button"),
                    isLoading: viewModel.submitState.isSubmitting,
                    isDisabled: !record.renewable,
                    cornerRadius: DSRadius.tile
                ) {
                    viewModel.clearSubmitState()
                    password = viewModel.borrowPassword
                    showPasswordSheet = true
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .navigationTitle(LocalizedStringKey("library.renew.detailTitle"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPasswordSheet, onDismiss: {
            password = ""
            viewModel.clearSubmitState()
        }) {
            PasswordInputSheet(
                title: localizedString("library.renew.sheetTitle"),
                message: localizedString("library.renew.sheetMessage"),
                placeholder: localizedString("library.borrow.passwordPlaceholder"),
                confirmTitle: localizedString("library.renew.confirmButton"),
                keyboardType: .default,
                isSubmitting: viewModel.submitState.isSubmitting,
                errorMessage: {
                    if case .failure(let message) = viewModel.submitState { return message }
                    return nil
                }(),
                password: $password,
                onCancel: {
                    viewModel.clearSubmitState()
                    showPasswordSheet = false
                },
                onConfirm: {
                    Task {
                        await viewModel.renewBorrow(record: record, password: password)
                        if case .success = viewModel.submitState {
                            showPasswordSheet = false
                            password = ""
                        }
                    }
                }
            )
            .presentationDetents([.medium])
        }
        .alert(LocalizedStringKey("library.notice"), isPresented: Binding(
            get: {
                if case .success = viewModel.submitState {
                    return true
                }
                return false
            },
            set: { isPresented in
                if !isPresented {
                    viewModel.clearSubmitState()
                }
            }
        )) {
            Button(LocalizedStringKey("library.understood")) {
                viewModel.clearSubmitState()
            }
        } message: {
            Text(viewModel.submitState.message ?? "")
        }
    }

    private func infoRow(title: String, value: String) -> some View {
        VStack(spacing: 0) {
            DSHairlineRow(verticalPadding: 11) {
                HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                    Text(title)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .frame(width: 92, alignment: .leading)
                    Text(value)
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(DSColor.title)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            DSHairlineDivider()
        }
    }
}
