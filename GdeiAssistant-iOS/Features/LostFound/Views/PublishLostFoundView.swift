import SwiftUI
import PhotosUI
import UIKit

struct PublishLostFoundView: View {
    @ObservedObject var listViewModel: LostFoundViewModel
    @StateObject private var publishViewModel: PublishLostFoundViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var previewAsset: UploadImageAsset?

    init(
        listViewModel: LostFoundViewModel,
        publishViewModel: PublishLostFoundViewModel
    ) {
        self.listViewModel = listViewModel
        _publishViewModel = StateObject(wrappedValue: publishViewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                DSPageHeader(
                    eyebrow: localizedString("lostFound.title"),
                    title: localizedString("lostFound.publishTitle")
                )

                LostFoundModeSegment(selectedType: $publishViewModel.selectedType)

                basicInfoFields
                contactFields
                imagesSection

                if let failureMessage = publishViewModel.failureMessage {
                    Text(failureMessage)
                        .font(.footnote)
                        .foregroundStyle(DSColor.danger)
                }

                DSButton(
                    title: localizedString("lostFound.submitBtn"),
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
        .navigationTitle(localizedString("lostFound.publishTitle"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await publish() }
                } label: {
                    if publishViewModel.submitState.isSubmitting {
                        ProgressView()
                    } else {
                        Text(localizedString("lostFound.submitBtn"))
                    }
                }
                .foregroundStyle(DSColor.primary)
                .disabled(publishViewModel.submitState.isSubmitting || !publishViewModel.isFormValid)
            }
        }
        .onChange(of: selectedPhotoItems) { _, newItems in
            Task { await loadSelectedImages(from: newItems) }
        }
        .sheet(item: $previewAsset) { asset in
            LostFoundLocalImagePreviewSheet(asset: asset)
        }
        .alert(localizedString("lostFound.notice"), isPresented: Binding(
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
            Button(localizedString("lostFound.understood")) {
                publishViewModel.submitState = .idle
                dismiss()
            }
        } message: {
            Text(publishViewModel.submitState.message ?? "")
        }
    }

    private var basicInfoFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            DSFieldBlock(label: localizedString("lostFound.itemCategory")) {
                Picker(localizedString("lostFound.itemCategory"), selection: $publishViewModel.selectedItemTypeID) {
                    ForEach(Array(publishViewModel.itemTypeOptions.enumerated()), id: \.offset) { index, title in
                        Text(title).tag(index)
                    }
                }
                .pickerStyle(.menu)
                .tint(DSColor.title)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            DSFieldBlock(label: localizedString("lostFound.itemName")) {
                TextField(localizedString("lostFound.itemName"), text: $publishViewModel.title)
            }

            DSFieldBlock(
                label: publishViewModel.selectedType == .lost
                    ? localizedString("lostFound.lostLocation")
                    : localizedString("lostFound.foundLocation")
            ) {
                TextField(
                    publishViewModel.selectedType == .lost
                        ? localizedString("lostFound.lostLocation")
                        : localizedString("lostFound.foundLocation"),
                    text: $publishViewModel.location
                )
            }

            DSFieldBlock(label: localizedString("lostFound.itemDescription")) {
                TextField(localizedString("lostFound.itemDescription"), text: $publishViewModel.descriptionText, axis: .vertical)
                    .lineLimit(4...6)
            }
        }
    }

    private var contactFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            DSSectionTitle(title: localizedString("lostFound.contactInfo"))
                .padding(.top, 4)

            DSFieldBlock(label: localizedString("lostFound.qqOptional")) {
                TextField(localizedString("lostFound.qqOptional"), text: $publishViewModel.qq)
                    .keyboardType(.numberPad)
                    .monospacedDigit()
            }

            DSFieldBlock(label: localizedString("lostFound.wechatOptional")) {
                TextField(localizedString("lostFound.wechatOptional"), text: $publishViewModel.wechat)
            }

            DSFieldBlock(label: localizedString("lostFound.phoneOptional")) {
                TextField(localizedString("lostFound.phoneOptional"), text: $publishViewModel.phone)
                    .keyboardType(.numberPad)
                    .monospacedDigit()
            }

            Text(localizedString("lostFound.contactRequired"))
                .font(.caption)
                .foregroundStyle(DSColor.subtitle)
        }
    }

    private var imagesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(localizedString("lostFound.images"))
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)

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
                                Text(localizedString("lostFound.addImage"))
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

            Text(localizedString("lostFound.maxImages"))
                .font(.caption)
                .foregroundStyle(DSColor.subtitle)
        }
    }

    private func publish() async {
        guard let draft = publishViewModel.buildDraft() else { return }

        publishViewModel.submitState = .submitting

        do {
            try await listViewModel.publish(draft: draft)
            publishViewModel.submitState = .success(localizedString("lostFound.publishSuccess"))
        } catch {
            publishViewModel.submitState = .failure((error as? LocalizedError)?.errorDescription ?? localizedString("lostFound.publishFailed"))
        }
    }

    private func loadSelectedImages(from items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }

        for item in items {
            guard publishViewModel.images.count < 4 else { break }
            guard let rawData = try? await item.loadTransferable(type: Data.self),
                  let image = UploadImageAsset.compressedJPEG(from: rawData, fileNamePrefix: "lostfound") else { continue }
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

private struct LostFoundLocalImagePreviewSheet: View {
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
