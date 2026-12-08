import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct AvatarEditView: View {
    @StateObject private var viewModel: AvatarEditViewModel
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedImageData: Data?
    @State private var showDeleteConfirmation = false

    init(viewModel: AvatarEditViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                DSFlatCard(horizontalPadding: 16, verticalPadding: 20, spacing: DSSpacing.sm) {
                    VStack(spacing: DSSpacing.sm) {
                        avatarPreview
                        Text(localizedString("avatar.hint"))
                            .font(.footnote)
                            .foregroundStyle(DSColor.subtitle)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                }

                VStack(spacing: 0) {
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        DSHairlineRow(verticalPadding: 12) {
                            HStack(spacing: DSSpacing.sm) {
                                Image(systemName: "photo.badge.plus")
                                    .foregroundStyle(DSColor.primary)
                                    .frame(width: 24, height: 24)
                                Text(localizedString("avatar.selectNew"))
                                    .font(.body)
                                    .foregroundStyle(DSColor.title)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(DSColor.tertiaryText)
                            }
                        }
                    }

                    DSHairlineDivider()

                    if viewModel.avatarState.url != nil || selectedImageData != nil {
                        Button(role: .destructive) {
                            showDeleteConfirmation = true
                        } label: {
                            DSHairlineRow(verticalPadding: 12) {
                                HStack(spacing: DSSpacing.sm) {
                                    Image(systemName: "trash")
                                        .foregroundStyle(DSColor.kapok)
                                        .frame(width: 24, height: 24)
                                    Text(localizedString("avatar.restoreDefault"))
                                        .font(.body)
                                        .foregroundStyle(DSColor.kapok)
                                    Spacer()
                                }
                            }
                        }
                        .buttonStyle(.plain)

                        DSHairlineDivider()
                    }
                }

                if case .failure(let message) = viewModel.submitState {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(DSColor.danger)
                }

                if let data = selectedImageData {
                    DSButton(
                        title: localizedString("avatar.upload"),
                        icon: "arrow.up.circle",
                        isLoading: viewModel.submitState.isSubmitting
                    ) {
                        let asset = UploadImageAsset(
                            fileName: "avatar-\(UUID().uuidString).jpg",
                            mimeType: UTType.jpeg.preferredMIMEType ?? "image/jpeg",
                            data: data
                        )
                        Task { await viewModel.uploadAvatar(asset) }
                    }
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.top, DSSpacing.sm)
            .padding(.bottom, DSSpacing.xxl)
        }
        .dsScreenBackground()
        .navigationTitle(localizedString("avatar.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.load()
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let rawData = try? await newItem.loadTransferable(type: Data.self),
                   let asset = UploadImageAsset.compressedJPEG(from: rawData, fileNamePrefix: "avatar") {
                    selectedImageData = asset.data
                } else {
                    selectedImageData = nil
                }
            }
        }
        .confirmationDialog(localizedString("avatar.confirmDelete"), isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
            Button(localizedString("avatar.restoreDefault"), role: .destructive) {
                Task { await viewModel.deleteAvatar() }
            }
            Button(localizedString("common.cancel"), role: .cancel) {}
        }
        .alert(localizedString("common.notice"), isPresented: Binding(
            get: {
                if case .success = viewModel.submitState { return true }
                return false
            },
            set: { if !$0 { viewModel.submitState = .idle } }
        )) {
            Button(localizedString("common.understood")) { viewModel.submitState = .idle }
        } message: {
            Text(viewModel.submitState.message ?? "")
        }
    }

    @ViewBuilder
    private var avatarPreview: some View {
        if let data = selectedImageData, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 120, height: 120)
                .clipShape(Circle())
        } else if let url = viewModel.avatarState.url {
            DSAvatarView(urlString: url, size: 120)
        } else {
            DSAvatarView(urlString: nil, size: 120)
        }
    }
}
