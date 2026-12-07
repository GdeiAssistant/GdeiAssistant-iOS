import SwiftUI
import PhotosUI
import UIKit

struct PublishMarketplaceView: View {
    @ObservedObject var listViewModel: MarketplaceViewModel
    @StateObject private var publishViewModel: PublishMarketplaceViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var previewAsset: UploadImageAsset?

    init(
        listViewModel: MarketplaceViewModel,
        publishViewModel: PublishMarketplaceViewModel
    ) {
        self.listViewModel = listViewModel
        _publishViewModel = StateObject(wrappedValue: publishViewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                DSPageHeader(
                    eyebrow: AppDestination.marketplace.title,
                    title: localizedString("marketplace.publishTitle")
                )

                imagesSection
                itemInfoFields
                contactFields

                Text(localizedString("marketplace.formHint"))
                    .font(.caption)
                    .foregroundStyle(DSColor.subtitle)

                if let failureMessage = publishViewModel.failureMessage {
                    Text(failureMessage)
                        .font(.footnote)
                        .foregroundStyle(DSColor.danger)
                }

                DSButton(
                    title: localizedString("marketplace.submit"),
                    isLoading: publishViewModel.submitState.isSubmitting,
                    isDisabled: publishViewModel.submitState.isSubmitting || !publishViewModel.isFormValid,
                    cornerRadius: DSRadius.tile
                ) {
                    Task { await publish() }
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(localizedString("marketplace.publishTitle"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await publish() }
                } label: {
                    if publishViewModel.submitState.isSubmitting {
                        ProgressView()
                    } else {
                        Text(localizedString("marketplace.submit"))
                    }
                }
                .foregroundStyle(DSColor.primary)
                .accessibilityIdentifier("marketplace.publish.submit")
                .disabled(publishViewModel.submitState.isSubmitting || !publishViewModel.isFormValid)
            }
        }
        .onChange(of: selectedPhotoItems) { _, newItems in
            Task { await loadSelectedImages(from: newItems) }
        }
        .sheet(item: $previewAsset) { asset in
            MarketplaceLocalImagePreviewSheet(asset: asset)
        }
        .alert(localizedString("marketplace.notice"), isPresented: Binding(
            get: {
                if case .success = publishViewModel.submitState {
                    return true
                }
                return false
            },
            set: { isPresented in
                if !isPresented {
                    publishViewModel.submitState = .idle
                }
            }
        )) {
            Button(localizedString("marketplace.understood")) {
                publishViewModel.submitState = .idle
                dismiss()
            }
        } message: {
            Text(publishViewModel.submitState.message ?? "")
        }
    }

    private var imagesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(localizedString("marketplace.itemImages"))
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)
                .accessibilityIdentifier("marketplace.publish.images")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DSSpacing.sm) {
                    ForEach(publishViewModel.images) { image in
                        ZStack(alignment: .topTrailing) {
                            Button {
                                previewAsset = image
                            } label: {
                                previewImageView(image)
                            }
                            .buttonStyle(.plain)

                            Button {
                                publishViewModel.removeImage(id: image.id)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.white, DSColor.danger)
                            }
                            .offset(x: 6, y: -6)
                        }
                        .padding(.top, 6)
                        .padding(.trailing, 6)
                    }

                    if publishViewModel.images.count < 4 {
                        PhotosPicker(
                            selection: $selectedPhotoItems,
                            maxSelectionCount: 4 - publishViewModel.images.count,
                            matching: .images
                        ) {
                            VStack(spacing: 4) {
                                Image(systemName: "plus")
                                    .font(.title3.weight(.medium))
                                Text(localizedString("marketplace.addImage"))
                                    .font(.caption2)
                            }
                            .foregroundStyle(DSColor.subtitle)
                            .frame(width: 80, height: 80)
                            .overlay(
                                RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                                    .stroke(DSColor.border, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            )
                        }
                        .padding(.top, 6)
                    }
                }
            }

            Text(localizedString("marketplace.imageHint"))
                .font(.caption)
                .foregroundStyle(DSColor.subtitle)
        }
    }

    private var itemInfoFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            DSFieldBlock(label: localizedString("marketplace.itemCategory")) {
                Picker(localizedString("marketplace.itemCategory"), selection: $publishViewModel.selectedTypeID) {
                    ForEach(Array(publishViewModel.typeOptions.enumerated()), id: \.offset) { index, title in
                        Text(title).tag(index)
                    }
                }
                .pickerStyle(.menu)
                .tint(DSColor.title)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            DSFieldBlock(label: localizedString("marketplace.itemName")) {
                TextField(localizedString("marketplace.itemName"), text: $publishViewModel.title)
            }

            DSFieldBlock(label: localizedString("marketplace.price")) {
                TextField(localizedString("marketplace.pricePlaceholder"), text: $publishViewModel.priceText)
                    .keyboardType(.decimalPad)
                    .monospacedDigit()
            }

            DSFieldBlock(label: localizedString("marketplace.tradeLocation")) {
                TextField(localizedString("marketplace.tradeLocation"), text: $publishViewModel.location)
            }

            DSFieldBlock(label: localizedString("marketplace.itemDescription")) {
                TextField(localizedString("marketplace.itemDescription"), text: $publishViewModel.descriptionText, axis: .vertical)
                    .lineLimit(4...6)
            }

            DSFieldBlock(label: localizedString("marketplace.tags")) {
                TextField(localizedString("marketplace.tags"), text: $publishViewModel.tagsText)
            }
        }
    }

    private var contactFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            DSSectionTitle(title: localizedString("marketplace.contact"))
                .padding(.top, 4)

            DSFieldBlock(label: localizedString("marketplace.qq")) {
                TextField(localizedString("marketplace.qq"), text: $publishViewModel.qq)
                    .keyboardType(.numberPad)
                    .monospacedDigit()
            }

            DSFieldBlock(label: localizedString("marketplace.phoneOptional")) {
                TextField(localizedString("marketplace.phoneOptional"), text: $publishViewModel.phone)
                    .keyboardType(.numberPad)
                    .monospacedDigit()
            }
        }
    }

    private func publish() async {
        guard let draft = publishViewModel.buildDraft() else { return }

        publishViewModel.submitState = .submitting

        do {
            try await listViewModel.publish(draft: draft)
            publishViewModel.submitState = .success(localizedString("marketplace.publishSuccess"))
        } catch {
            publishViewModel.submitState = .failure((error as? LocalizedError)?.errorDescription ?? localizedString("marketplace.publishFailed"))
        }
    }

    private func loadSelectedImages(from items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }

        for item in items {
            guard publishViewModel.images.count < 4 else { break }
            guard let rawData = try? await item.loadTransferable(type: Data.self),
                  let image = UploadImageAsset.compressedJPEG(from: rawData, fileNamePrefix: "market") else { continue }
            publishViewModel.addImage(image)
        }

        selectedPhotoItems = []
    }

    private func previewImageView(_ image: UploadImageAsset) -> some View {
        Group {
            if let uiImage = UIImage(data: image.data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle()
                    .fill(DSColor.surface)
                    .overlay {
                        Image(systemName: "photo")
                            .foregroundStyle(DSColor.subtitle)
                    }
            }
        }
        .frame(width: 80, height: 80)
        .background(DSColor.surface)
        .clipShape(RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous))
    }
}

private struct MarketplaceLocalImagePreviewSheet: View {
    let asset: UploadImageAsset
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                DSColor.background.ignoresSafeArea()
                if let uiImage = UIImage(data: asset.data) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .padding(DSSpacing.md)
                }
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
