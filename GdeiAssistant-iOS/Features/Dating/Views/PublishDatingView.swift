import SwiftUI
import PhotosUI
import UIKit

struct PublishDatingView: View {
    @ObservedObject var listViewModel: DatingHallViewModel
    @StateObject private var viewModel: PublishDatingViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var previewAsset: UploadImageAsset?

    init(
        listViewModel: DatingHallViewModel,
        viewModel: PublishDatingViewModel
    ) {
        self.listViewModel = listViewModel
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                DSPageHeader(
                    eyebrow: localizedString("dating.title"),
                    title: localizedString("dating.publishTitle")
                )

                areaSelector

                photoSection

                DSSectionTitle(title: localizedString("dating.infoSection"))
                    .padding(.top, 2)

                DSFieldBlock(label: localizedString("dating.nickname")) {
                    TextField(localizedString("dating.nickname"), text: $viewModel.nickname)
                }

                DSFieldBlock(label: localizedString("dating.grade")) {
                    Picker(localizedString("dating.grade"), selection: $viewModel.selectedGrade) {
                        ForEach(1 ..< 5) { grade in
                            Text(gradeText(grade)).tag(grade)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(DSColor.title)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                DSFieldBlock(label: localizedString("dating.faculty")) {
                    Picker(localizedString("dating.faculty"), selection: $viewModel.selectedFaculty) {
                        ForEach(viewModel.facultyOptions, id: \.self) { faculty in
                            Text(faculty).tag(faculty)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(DSColor.title)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                DSFieldBlock(label: localizedString("dating.hometown")) {
                    TextField(localizedString("dating.hometown"), text: $viewModel.hometown)
                }

                DSFieldBlock(label: localizedString("dating.qqOptional")) {
                    TextField(localizedString("dating.qqOptional"), text: $viewModel.qq)
                        .keyboardType(.numberPad)
                        .monospacedDigit()
                }

                DSFieldBlock(label: localizedString("dating.wechatOptional")) {
                    TextField(localizedString("dating.wechatOptional"), text: $viewModel.wechat)
                }

                DSFieldBlock(label: localizedString("dating.bioPlaceholder")) {
                    TextField(localizedString("dating.bioPlaceholder"), text: $viewModel.content, axis: .vertical)
                        .lineLimit(4...6)
                }

                if let message = viewModel.submitState.message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(viewModel.submitState.isSuccess ? DSColor.primary : DSColor.danger)
                }

                DSButton(
                    title: localizedString("common.submit"),
                    isLoading: viewModel.submitState.isSubmitting,
                    isDisabled: viewModel.submitState.isSubmitting || !viewModel.isFormValid,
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
        .navigationTitle(localizedString("dating.publishTitle"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await publish() }
                } label: {
                    if viewModel.submitState.isSubmitting {
                        ProgressView()
                    } else {
                        Text(localizedString("common.submit"))
                    }
                }
                .foregroundStyle(DSColor.primary)
                .disabled(viewModel.submitState.isSubmitting || !viewModel.isFormValid)
            }
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            Task { await loadSelectedImage(from: newItem) }
        }
        .sheet(item: $previewAsset) { asset in
            DSLocalImagePreviewSheet(asset: asset)
        }
        .alert(localizedString("dating.alertTitle"), isPresented: Binding(
            get: { viewModel.submitState.isSuccess },
            set: { isPresented in
                if !isPresented {
                    viewModel.submitState = .idle
                }
            }
        )) {
            Button(localizedString("dating.understood")) {
                viewModel.submitState = .idle
                dismiss()
            }
        } message: {
            Text(viewModel.submitState.message ?? "")
        }
        .task {
            await viewModel.loadFacultyOptionsIfNeeded()
        }
    }

    private var areaSelector: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(localizedString("dating.areaFilter"))
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)

            HStack(spacing: DSSpacing.xs) {
                ForEach(DatingArea.allCases) { area in
                    let isSelected = viewModel.selectedArea == area
                    Button {
                        viewModel.selectedArea = area
                    } label: {
                        Text(area.title)
                            .font(.subheadline.weight(isSelected ? .medium : .regular))
                            .foregroundStyle(isSelected ? DSColor.onPrimary : DSColor.subtitle)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(
                                isSelected ? DSColor.primary : DSColor.background,
                                in: Capsule()
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(isSelected ? DSColor.primary : DSColor.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(DSPressableButtonStyle())
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var photoSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(localizedString("dating.photoSection"))
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)

            if let image = viewModel.image {
                ZStack(alignment: .topTrailing) {
                    Button {
                        previewAsset = image
                    } label: {
                        previewImageView(image)
                    }
                    .buttonStyle(.plain)

                    Button {
                        viewModel.image = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.white, DSColor.danger)
                    }
                    .offset(x: 6, y: -6)
                }
                .padding(.top, 6)
                .padding(.trailing, 6)
            } else {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    VStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.title3.weight(.medium))
                        Text(localizedString("dating.addPhoto"))
                            .font(.caption2)
                    }
                    .foregroundStyle(DSColor.subtitle)
                    .frame(width: 96, height: 96)
                    .overlay(
                        RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
                            .stroke(DSColor.border, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    )
                }
                .padding(.top, 6)
            }

            Text(localizedString("dating.photoTip"))
                .font(.caption)
                .foregroundStyle(DSColor.subtitle)
        }
    }

    private func publish() async {
        guard let draft = viewModel.buildDraft() else { return }

        viewModel.submitState = .submitting

        do {
            try await listViewModel.publish(draft: draft)
            viewModel.submitState = .success(localizedString("dating.profilePublished"))
        } catch {
            viewModel.submitState = .failure((error as? LocalizedError)?.errorDescription ?? localizedString("delivery.publishFailed"))
        }
    }

    private func loadSelectedImage(from item: PhotosPickerItem?) async {
        guard let item else { return }
        guard let rawData = try? await item.loadTransferable(type: Data.self),
              let image = UploadImageAsset.compressedJPEG(from: rawData, fileNamePrefix: "dating") else { return }
        viewModel.image = image
        selectedPhotoItem = nil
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
        .frame(width: 96, height: 96)
        .background(DSColor.surface)
        .clipShape(RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous))
    }

    private func gradeText(_ grade: Int) -> String {
        switch grade {
        case 1:
            return localizedString("dating.grade1")
        case 2:
            return localizedString("dating.grade2")
        case 3:
            return localizedString("dating.grade3")
        default:
            return localizedString("dating.grade4")
        }
    }
}
