import SwiftUI
import UIKit

struct MarketplaceDetailView: View {
    @ObservedObject var viewModel: MarketplaceViewModel
    let itemID: String
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    @State private var detail: MarketplaceDetail?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var resultMessage: String?
    @State private var copiedMessage: String?
    @State private var isSubmitting = false
    @State private var editingDetail: MarketplaceDetail?
    @State private var confirmState: MarketplaceItemState?
    @State private var showCopyContactDialog = false
    @State private var previewImageItem: MarketplacePreviewImage?

    @ScaledMetric(relativeTo: .title) private var priceSize: CGFloat = 30
    @ScaledMetric(relativeTo: .title3) private var titleSize: CGFloat = 21

    var body: some View {
        Group {
            if isLoading {
                DSScrollPage {
                    DSLoadingView(text: localizedString("marketplace.detailLoading"))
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
        .dsPage(title: localizedString("marketplace.detailTitle"), scene: .marketplace) {
            await loadDetail()
        }
        .reportable(.marketplace, targetID: itemID)
        .confirmationDialog(localizedString("marketplace.confirmUpdateState"), isPresented: Binding(
            get: { confirmState != nil },
            set: { if !$0 { confirmState = nil } }
        )) {
            if let confirmState {
                Button(confirmState.title, role: confirmState == .offShelf ? .destructive : nil) {
                    Task { await updateState(confirmState) }
                }
            }
            Button(localizedString("common.cancel"), role: .cancel) {}
        }
        .confirmationDialog(localizedString("marketplace.chooseContactToCopy"), isPresented: $showCopyContactDialog) {
            if let qq = detail?.qq, !qq.isEmpty {
                Button(localizedString("marketplace.copyQQ")) {
                    copyContact(qq)
                }
            }
            if let phone = detail?.phone, !phone.isEmpty {
                Button(localizedString("marketplace.copyPhone")) {
                    copyContact(phone)
                }
            }
            Button(localizedString("common.cancel"), role: .cancel) {}
        }
        .sheet(item: $editingDetail) { detail in
            NavigationStack {
                EditMarketplaceView(
                    listViewModel: viewModel,
                    viewModel: EditMarketplaceViewModel(detail: detail)
                ) {
                    await loadDetail()
                    await viewModel.refresh()
                }
            }
        }
        .sheet(item: $previewImageItem) { imageItem in
            MarketplaceRemoteImagePreviewSheet(urlString: imageItem.urlString)
        }
        .task {
            await loadDetail()
        }
    }

    private func detailContent(_ detail: MarketplaceDetail) -> some View {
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
                        .accessibilityIdentifier("marketplace.detail.description")

                    DSHairlineDivider()

                    sellerRow(detail)

                    infoSection(detail)

                    if let copiedMessage {
                        feedbackBanner(copiedMessage)
                    }

                    if let resultMessage {
                        feedbackBanner(resultMessage)
                    }

                    if isOwnedByCurrentUser(detail) {
                        ownerActionsSection(detail)
                    } else if hasCopyableContact(detail) {
                        DSButton(
                            title: localizedString("marketplace.copyContact"),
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
                    previewImageItem = MarketplacePreviewImage(urlString: imageURL)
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

    private func headerSection(_ detail: MarketplaceDetail) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: DSSpacing.sm) {
                Text(String(format: "\u{00A5}%.2f", detail.item.price))
                    .font(DSTypography.keyNumberSerif(priceSize))
                    .foregroundStyle(DSColor.kapok)

                Spacer(minLength: DSSpacing.xs)

                MarketplaceStatusPill(state: detail.item.state)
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

    private func sellerRow(_ detail: MarketplaceDetail) -> some View {
        HStack(spacing: DSSpacing.sm) {
            SocialAvatarView(urlString: detail.item.sellerAvatarURL, size: 42)

            VStack(alignment: .leading, spacing: 2) {
                if let authorId = detail.item.authorId {
                    NavigationLink {
                        SocialPublicProfileRoute(userID: authorId)
                    } label: {
                        HStack(spacing: 4) {
                            Text(detail.sellerNickname ?? detail.item.sellerName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(DSColor.primary)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(DSColor.primary)
                        }
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(detail.sellerNickname ?? detail.item.sellerName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DSColor.title)
                }

                let meta = sellerMetaText(detail)
                if !meta.isEmpty {
                    Text(meta)
                        .font(.caption)
                        .foregroundStyle(DSColor.subtitle)
                }
            }

            Spacer(minLength: 0)
        }
    }

    private func infoSection(_ detail: MarketplaceDetail) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("marketplace.itemInfo"))
                .padding(.top, 4)

            VStack(spacing: 0) {
                infoRow(title: localizedString("marketplace.seller"), value: detail.item.sellerName)
                infoRow(title: localizedString("marketplace.status"), value: detail.item.state.title)
                infoRow(title: localizedString("marketplace.category"), value: detail.categoryDisplayName(localeIdentifier: locale.identifier))
                infoRow(title: localizedString("marketplace.location"), value: detail.item.location)
                contactInfoRow(detail)
            }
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
                        .foregroundStyle(DSColor.title)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            DSHairlineDivider()
        }
    }

    private func contactInfoRow(_ detail: MarketplaceDetail) -> some View {
        VStack(spacing: 0) {
            DSHairlineRow(verticalPadding: 11) {
                HStack(alignment: .center, spacing: DSSpacing.sm) {
                    Text(localizedString("marketplace.contactHint"))
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .frame(width: 92, alignment: .leading)

                    Text(detail.contactHint)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.title)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if hasCopyableContact(detail) {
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
                        .accessibilityLabel(localizedString("marketplace.copyContact"))
                    }
                }
            }
            DSHairlineDivider()
        }
    }

    private func ownerActionsSection(_ detail: MarketplaceDetail) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            if detail.item.state == .selling {
                DSButton(
                    title: isSubmitting ? localizedString("marketplace.processing") : localizedString("marketplace.markSold"),
                    isLoading: isSubmitting,
                    isDisabled: isSubmitting,
                    cornerRadius: DSRadius.card
                ) {
                    confirmState = .sold
                }

                HStack(spacing: DSSpacing.sm) {
                    DSButton(
                        title: localizedString("marketplace.editItemInfo"),
                        variant: .secondary,
                        cornerRadius: DSRadius.card
                    ) {
                        editingDetail = detail
                    }

                    DSButton(
                        title: localizedString("marketplace.removeItem"),
                        variant: .destructive,
                        isDisabled: isSubmitting,
                        cornerRadius: DSRadius.card
                    ) {
                        confirmState = .offShelf
                    }
                }
            } else {
                Text(localizedString("marketplace.itemNotInHall"))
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

private extension MarketplaceDetailView {
    func loadDetail() async {
        isLoading = true
        errorMessage = nil

        defer { isLoading = false }

        do {
            detail = try await viewModel.fetchDetail(itemID: itemID)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("marketplace.detailLoadFailed")
        }
    }

    func isOwnedByCurrentUser(_ detail: MarketplaceDetail) -> Bool {
        detail.ownedByCurrentUser
    }

    func hasCopyableContact(_ detail: MarketplaceDetail) -> Bool {
        let hasQQ = !(detail.qq?.isEmpty ?? true)
        let hasPhone = !(detail.phone?.isEmpty ?? true)
        return hasQQ || hasPhone
    }

    func triggerCopyContact(_ detail: MarketplaceDetail) {
        let qq = detail.qq?.isEmpty == false ? detail.qq : nil
        let phone = detail.phone?.isEmpty == false ? detail.phone : nil
        if qq != nil, phone != nil {
            showCopyContactDialog = true
        } else if let qq {
            copyContact(qq)
        } else if let phone {
            copyContact(phone)
        }
    }

    func copyContact(_ value: String) {
        UIPasteboard.general.string = value
        copiedMessage = localizedString("marketplace.contactCopied")
    }

    func updateState(_ state: MarketplaceItemState) async {
        isSubmitting = true
        defer {
            isSubmitting = false
            confirmState = nil
        }

        do {
            try await viewModel.updateState(itemID: itemID, state: state)
            resultMessage = localizedString("marketplace.itemStatusUpdated")
            dismiss()
        } catch {
            resultMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("marketplace.updateFailed")
        }
    }

    func metaLine(_ detail: MarketplaceDetail) -> String {
        [
            detail.item.postedAt,
            detail.item.location,
            detail.categoryDisplayName(localeIdentifier: locale.identifier)
        ]
        .filter { !$0.isEmpty }
        .joined(separator: " · ")
    }

    func sellerMetaText(_ detail: MarketplaceDetail) -> String {
        [detail.sellerCollege, detail.sellerMajor, detail.sellerGrade]
            .compactMap { value in
                guard let value, !value.isEmpty else { return nil }
                return value
            }
            .joined(separator: " · ")
    }
}

private struct MarketplacePreviewImage: Identifiable {
    let id = UUID()
    let urlString: String
}

private struct MarketplaceRemoteImagePreviewSheet: View {
    let urlString: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                DSColor.background.ignoresSafeArea()
                DSRemoteImageView(urlString: urlString, cornerRadius: 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle(localizedString("marketplace.imagePreview"))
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
