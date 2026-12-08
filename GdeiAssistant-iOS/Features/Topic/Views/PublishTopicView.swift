import SwiftUI
import PhotosUI
import UIKit

struct PublishTopicView: View {
    @StateObject private var viewModel: PublishTopicViewModel
    @ObservedObject var listViewModel: TopicViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var previewAsset: UploadImageAsset?

    init(viewModel: PublishTopicViewModel, listViewModel: TopicViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.listViewModel = listViewModel
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                DSPageHeader(
                    eyebrow: localizedString("topic.title"),
                    title: localizedString("topic.publishTitle")
                )

                DSFieldBlock(label: localizedString("topic.topicTag")) {
                    TextField(localizedString("topic.topicTag"), text: $viewModel.topic)
                }

                DSFieldBlock(label: localizedString("topic.contentSection")) {
                    TextField(localizedString("topic.topicContent"), text: $viewModel.content, axis: .vertical)
                        .lineLimit(5...8)
                }

                imagesSection

                if let message = viewModel.submitState.message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(viewModel.submitState.isSuccess ? DSColor.primary : DSColor.danger)
                }

                DSButton(
                    title: viewModel.submitState.isSubmitting
                        ? localizedString("topic.submitting")
                        : localizedString("topic.submitBtn"),
                    isLoading: viewModel.submitState.isSubmitting,
                    isDisabled: viewModel.submitState.isSubmitting || !viewModel.isFormValid,
                    cornerRadius: DSRadius.tile
                ) {
                    Task { await submit() }
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(localizedString("topic.publishTitle"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(
                    viewModel.submitState.isSubmitting
                        ? localizedString("topic.submitting")
                        : localizedString("topic.submitBtn")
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

    private var imagesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(localizedString("topic.imageSection"))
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

                    if viewModel.images.count < 9 {
                        PhotosPicker(
                            selection: $selectedPhotoItems,
                            maxSelectionCount: 9 - viewModel.images.count,
                            matching: .images
                        ) {
                            VStack(spacing: 4) {
                                Image(systemName: "plus")
                                    .font(.title3.weight(.medium))
                                Text(localizedString("topic.addImage"))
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

            Text(localizedString("topic.imageHint"))
                .font(.caption)
                .foregroundStyle(DSColor.subtitle)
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
            guard viewModel.images.count < 9 else { break }
            guard let rawData = try? await item.loadTransferable(type: Data.self),
                  let image = UploadImageAsset.compressedJPEG(from: rawData, fileNamePrefix: "topic") else { continue }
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
        .clipShape(RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous))
    }
}
