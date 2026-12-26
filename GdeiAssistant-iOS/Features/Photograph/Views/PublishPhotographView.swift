import SwiftUI
import PhotosUI
import UIKit

struct PublishPhotographView: View {
    @StateObject private var viewModel: PublishPhotographViewModel
    @ObservedObject var listViewModel: PhotographViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var previewAsset: UploadImageAsset?

    init(viewModel: PublishPhotographViewModel, listViewModel: PhotographViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.listViewModel = listViewModel
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                DSPageHeader()

                categorySelector

                DSFieldBlock(label: localizedString("photograph.titleField")) {
                    TextField(localizedString("photograph.titleField"), text: $viewModel.title)
                }

                DSFieldBlock(label: localizedString("photograph.descriptionField")) {
                    TextField(localizedString("photograph.descriptionField"), text: $viewModel.content, axis: .vertical)
                        .lineLimit(3...5)
                }

                imagesSection

                if let message = viewModel.submitState.message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(viewModel.submitState.isSuccess ? DSColor.primary : DSColor.danger)
                }

                DSButton(
                    title: viewModel.submitState.isSubmitting
                        ? localizedString("photograph.submitting")
                        : localizedString("common.submit"),
                    isLoading: viewModel.submitState.isSubmitting,
                    isDisabled: viewModel.submitState.isSubmitting || !viewModel.isFormValid,
                    cornerRadius: DSRadius.card
                ) {
                    Task { await submit() }
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .scrollDismissesKeyboard(.interactively)
        .dsPage(title: localizedString("photograph.publishTitle"), scene: .photograph)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(
                    viewModel.submitState.isSubmitting
                        ? localizedString("photograph.submitting")
                        : localizedString("common.submit")
                ) {
                    Task { await submit() }
                }
                .foregroundStyle(DSColor.primary)
                .disabled(viewModel.submitState.isSubmitting || !viewModel.isFormValid)
            }
        }
        .onChange(of: selectedPhotoItems) { _, newItems in
            Task { await loadSelectedImages(from: newItems) }
        }
        .sheet(item: $previewAsset) { asset in
            DSLocalImagePreviewSheet(asset: asset)
        }
    }

    private var categorySelector: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(localizedString("photograph.category"))
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)

            HStack(spacing: DSSpacing.xs) {
                ForEach(PhotographCategory.allCases) { category in
                    let isSelected = viewModel.category == category
                    Button {
                        viewModel.category = category
                    } label: {
                        DSChoiceChip(title: category.title, isSelected: isSelected)
                    }
                    .buttonStyle(DSPressableButtonStyle())
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var imagesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(localizedString("photograph.imageSection"))
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DSSpacing.sm) {
                    ForEach(viewModel.images) { image in
                        ZStack(alignment: .topTrailing) {
                            Button {
                                previewAsset = image
                            } label: {
                                previewImageView(image)
                            }
                            .buttonStyle(.plain)

                            Button {
                                viewModel.removeImage(id: image.id)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.white, DSColor.danger)
                            }
                            .offset(x: 6, y: -6)
                        }
                        .padding(.top, 6)
                        .padding(.trailing, 6)
                    }

                    if viewModel.images.count < 4 {
                        PhotosPicker(
                            selection: $selectedPhotoItems,
                            maxSelectionCount: 4 - viewModel.images.count,
                            matching: .images
                        ) {
                            VStack(spacing: 4) {
                                Image(systemName: "plus")
                                    .font(.title3.weight(.medium))
                                Text(localizedString("photograph.addImage"))
                                    .font(.caption2)
                            }
                            .foregroundStyle(DSColor.subtitle)
                            .frame(width: 80, height: 80)
                            .overlay(
                                DSRadius.controlShape
                                    .stroke(DSColor.border, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            )
                        }
                        .padding(.top, 6)
                    }
                }
            }
        }
    }

    private func submit() async {
        let success = await viewModel.submit()
        if success {
            await listViewModel.didPublish()
            dismiss()
        }
    }

    private func loadSelectedImages(from items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }
        for item in items {
            guard viewModel.images.count < 4 else { break }
            guard let rawData = try? await item.loadTransferable(type: Data.self),
                  let image = UploadImageAsset.compressedJPEG(from: rawData, fileNamePrefix: "photograph") else { continue }
            viewModel.addImage(image)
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
        .clipShape(DSRadius.controlShape)
    }
}
