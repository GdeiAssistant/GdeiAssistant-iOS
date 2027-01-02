import SwiftUI
import UIKit

struct LostFoundDetailView: View {
    @ObservedObject var viewModel: LostFoundViewModel
    let itemID: String
    @EnvironmentObject private var container: AppContainer
    @Environment(\.dismiss) private var dismiss

    @State private var detail: LostFoundDetail?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var resultMessage: String?
    @State private var copiedMessage: String?
    @State private var isSubmitting = false
    @State private var editingDetail: LostFoundDetail?
    @State private var confirmDidFound = false
    @State private var showCopyContactDialog = false
    @State private var previewImageItem: LostFoundPreviewImage?

    @ScaledMetric(relativeTo: .title3) private var titleSize: CGFloat = 21

    var body: some View {
        Group {
            if isLoading {
                DSScrollPage {
                    DSLoadingView(text: localizedString("lostFound.detailLoading"))
                }
            } else if let errorMessage {
                DSScrollPage {
                    DSErrorStateView(message: errorMessage) {
                        Task { await loadDetail() }
                    }
                }
            } else if let detail {
                detailContent(detail)
            }
        }
        .dsPage(title: localizedString("lostFound.detail"), scene: .lostFound) {
            await loadDetail()
        }
        .reportable(.lostFound, targetID: itemID)
        .confirmationDialog(localizedString("lostFound.confirmMarkFound"), isPresented: $confirmDidFound) {
            Button(localizedString("lostFound.confirmMarkFoundBtn")) {
                Task { await markDidFound() }
            }
            Button(localizedString("common.cancel"), role: .cancel) {}
        }
        .confirmationDialog(localizedString("lostFound.chooseContactToCopy"), isPresented: $showCopyContactDialog) {
            if let qq = detail?.qq, !qq.isEmpty {
                Button(localizedString("lostFound.copyQQ")) {
                    copyContact(qq)
                }
            }
            if let wechat = detail?.wechat, !wechat.isEmpty {
                Button(localizedString("lostFound.copyWechat")) {
                    copyContact(wechat)
                }
            }
            if let phone = detail?.phone, !phone.isEmpty {
                Button(localizedString("lostFound.copyPhone")) {
                    copyContact(phone)
                }
            }
            Button(localizedString("common.cancel"), role: .cancel) {}
        }
        .sheet(item: $editingDetail) { detail in
            NavigationStack {
                EditLostFoundView(
                    listViewModel: viewModel,
                    viewModel: EditLostFoundViewModel(detail: detail)
                ) {
                    await loadDetail()
                    await viewModel.refresh()
                }
            }
        }
        .sheet(item: $previewImageItem) { imageItem in
            LostFoundRemoteImagePreviewSheet(urlString: imageItem.urlString)
        }
        .task {
            await loadDetail()
        }
    }

    private func detailContent(_ detail: LostFoundDetail) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DSPageHeader()
                    .padding(.horizontal, DSSpacing.lg)

                if !detail.imageURLs.isEmpty {
                    imageGallery(detail.imageURLs)
                }

                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    headerSection(detail)

                    Text(detail.description)
                        .font(.body)
                        .foregroundStyle(DSColor.title)
                        .lineSpacing(5)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    DSHairlineDivider()

                    publisherRow(detail)

                    infoSection(detail)

                    if let copiedMessage {
                        feedbackBanner(copiedMessage)
                    }

                    if let resultMessage {
                        feedbackBanner(resultMessage)
                    }

                    if isOwnedByCurrentUser(detail) {
                        ownerActionsSection(detail)
                    } else if !copyableContacts(detail).isEmpty {
                        DSButton(
                            title: localizedString("lostFound.copyContact"),
                            icon: "doc.on.doc",
                            cornerRadius: DSRadius.card
                        ) {
                            triggerCopyContact(detail)
                        }
                    }
                }
                .padding(.horizontal, DSSpacing.lg)
                .padding(.vertical, DSSpacing.md)
            }
        }
        .background(DSColor.surface)
    }

    private func imageGallery(_ imageURLs: [String]) -> some View {
        TabView {
            ForEach(imageURLs, id: \.self) { imageURL in
                Button {
                    previewImageItem = LostFoundPreviewImage(urlString: imageURL)
                } label: {
                    DSRemoteImageView(urlString: imageURL, cornerRadius: 0)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: imageURLs.count > 1 ? .automatic : .never))
        .frame(height: 280)
        .background(DSColor.surface)
    }

    private func headerSection(_ detail: LostFoundDetail) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: DSSpacing.xs) {
                LostFoundTypePill(type: detail.item.type)
                LostFoundStatePill(state: detail.item.state, customTitle: detail.statusText)
                Spacer(minLength: 0)
            }

            Text(detail.item.title)
                .font(DSTypography.serif(titleSize))
                .foregroundStyle(DSColor.title)
                .fixedSize(horizontal: false, vertical: true)

            Text(metaLine(detail))
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)
        }
    }

    private func publisherRow(_ detail: LostFoundDetail) -> some View {
        HStack(spacing: DSSpacing.sm) {
            SocialAvatarView(urlString: detail.ownerAvatarURL, size: 42)

            VStack(alignment: .leading, spacing: 2) {
                if let authorId = detail.authorId {
                    NavigationLink {
                        SocialPublicProfileRoute(userID: authorId)
                    } label: {
                        HStack(spacing: 4) {
                            Text(detail.ownerNickname ?? localizedString("lostFound.publisher"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(DSColor.primary)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(DSColor.primary)
                        }
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(detail.ownerNickname ?? localizedString("lostFound.publisher"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DSColor.title)
                }

                Text(detail.ownerUsername ?? localizedString("lostFound.publisher"))
                    .font(.caption)
                    .foregroundStyle(DSColor.subtitle)
            }

            Spacer(minLength: 0)
        }
    }

    private func infoSection(_ detail: LostFoundDetail) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("lostFound.basicInfo"))
                .padding(.top, 4)

            VStack(spacing: 0) {
                detailRow(title: localizedString("lostFound.type"), value: detail.item.type.displayName)
                detailRow(title: localizedString("lostFound.itemCategory"), value: detail.item.itemTypeDisplayName())
                detailRow(title: localizedString("lostFound.location"), value: detail.item.location)
                contactInfoRow(detail)
                detailRow(title: localizedString("lostFound.status"), value: detail.statusText)
            }
        }
    }

    private func detailRow(title: String, value: String) -> some View {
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

    private func contactInfoRow(_ detail: LostFoundDetail) -> some View {
        VStack(spacing: 0) {
            DSHairlineRow(verticalPadding: 11) {
                HStack(alignment: .center, spacing: DSSpacing.sm) {
                    Text(localizedString("lostFound.contactHint"))
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .frame(width: 92, alignment: .leading)

                    Text(detail.contactHint)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.title)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if !copyableContacts(detail).isEmpty {
                        Button {
                            triggerCopyContact(detail)
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.footnote)
                                .foregroundStyle(DSColor.primary)
                                .frame(width: 32, height: 32)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(localizedString("lostFound.copyContact"))
                    }
                }
            }
            DSHairlineDivider()
        }
    }

    private func ownerActionsSection(_ detail: LostFoundDetail) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            if detail.item.state == .active {
                DSButton(
                    title: isSubmitting ? localizedString("lostFound.processing") : localizedString("lostFound.markFound"),
                    isLoading: isSubmitting,
                    isDisabled: isSubmitting,
                    cornerRadius: DSRadius.card
                ) {
                    confirmDidFound = true
                }

                DSButton(
                    title: localizedString("lostFound.editInfo"),
                    variant: .secondary,
                    cornerRadius: DSRadius.card
                ) {
                    editingDetail = detail
                }
            } else {
                Text(localizedString("lostFound.itemCompleted"))
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)
            }
        }
    }

    private func feedbackBanner(_ message: String) -> some View {
        DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 10, cornerRadius: DSRadius.control) {
            Text(message)
                .font(.footnote.weight(.medium))
                .foregroundStyle(DSColor.primary)
        }
    }
}

private extension LostFoundDetailView {
    func loadDetail() async {
        isLoading = true
        errorMessage = nil

        defer { isLoading = false }

        do {
            detail = try await viewModel.fetchDetail(itemID: itemID)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("lostFound.detailLoadFailed")
        }
    }

    func isOwnedByCurrentUser(_ detail: LostFoundDetail) -> Bool {
        guard let currentUsername = container.sessionState.currentUser?.username else { return false }
        return detail.ownerUsername == currentUsername
    }

    func copyableContacts(_ detail: LostFoundDetail) -> [String] {
        [detail.qq, detail.wechat, detail.phone].compactMap { value in
            guard let value, !value.isEmpty else { return nil }
            return value
        }
    }

    func triggerCopyContact(_ detail: LostFoundDetail) {
        let contacts = copyableContacts(detail)
        if contacts.count == 1, let single = contacts.first {
            copyContact(single)
        } else if contacts.count > 1 {
            showCopyContactDialog = true
        }
    }

    func copyContact(_ value: String) {
        UIPasteboard.general.string = value
        copiedMessage = localizedString("lostFound.contactCopied")
    }

    func markDidFound() async {
        isSubmitting = true
        defer {
            isSubmitting = false
            confirmDidFound = false
        }

        do {
            try await viewModel.markDidFound(itemID: itemID)
            resultMessage = localizedString("lostFound.statusUpdated")
            dismiss()
        } catch {
            resultMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("lostFound.updateFailed")
        }
    }

    func metaLine(_ detail: LostFoundDetail) -> String {
        [
            detail.item.createdAt,
            detail.item.location,
            detail.item.itemTypeDisplayName()
        ]
        .filter { !$0.isEmpty }
        .joined(separator: " · ")
    }
}

private struct LostFoundPreviewImage: Identifiable {
    let id = UUID()
    let urlString: String
}

private struct LostFoundRemoteImagePreviewSheet: View {
    let urlString: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                DSColor.background.ignoresSafeArea()
                DSRemoteImageView(urlString: urlString, cornerRadius: 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle(localizedString("lostFound.imagePreview"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(localizedString("common.done")) {
                        dismiss()
                    }
                    .foregroundStyle(DSColor.primary)
                }
            }
        }
    }
}
