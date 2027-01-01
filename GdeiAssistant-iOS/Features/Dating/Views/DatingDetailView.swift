import SwiftUI

struct DatingDetailView: View {
    @ObservedObject var viewModel: DatingHallViewModel
    let profileID: String

    @StateObject private var loader: DatingDetailViewModel
    @State private var pickContent = ""
    @State private var isSubmittingPick = false
    @State private var actionMessage: String?
    @State private var previewImageItem: DSRemotePreviewImageItem?

    @ScaledMetric(relativeTo: .title3) private var titleSize: CGFloat = 22

    init(viewModel: DatingHallViewModel, profileID: String, loader: DatingDetailViewModel) {
        _viewModel = ObservedObject(wrappedValue: viewModel)
        self.profileID = profileID
        _loader = StateObject(wrappedValue: loader)
    }

    var body: some View {
        Group {
            switch loader.screen {
            case .loading:
                DSScrollPage {
                    DSLoadingView(text: localizedString("dating.detailLoading"))
                }
            case .error(let message):
                DSScrollPage {
                    DSErrorStateView(message: message) {
                        Task { await loadDetail() }
                    }
                }
            case .content(let banner):
                if let detail = loader.detail {
                    detailContent(detail, banner: banner)
                }
            }
        }
        .dsPage(title: localizedString("dating.detailTitle"), scene: .dating) {
            await loadDetail()
        }
        .reportable(.dating, targetID: profileID)
        .sheet(item: $previewImageItem) { imageItem in
            DSRemoteImagePreviewSheet(urlString: imageItem.urlString)
        }
        .task {
            await loadDetail()
        }
    }

    private func detailContent(_ detail: DatingProfileDetail, banner: String?) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DSPageHeader()
                    .padding(.horizontal, DSSpacing.lg)

                if let banner {
                    DSInlineRetryBanner(message: banner) {
                        Task { await loadDetail() }
                    }
                    .padding(.horizontal, DSSpacing.lg)
                    .padding(.top, DSSpacing.sm)
                }

                if let imageURL = detail.profile.imageURL {
                    Button {
                        previewImageItem = DSRemotePreviewImageItem(urlString: imageURL)
                    } label: {
                        DSRemoteImageView(
                            urlString: imageURL,
                            cornerRadius: 0,
                            fallbackSystemImage: "person.crop.rectangle",
                            accessibilityLabel: detail.profile.nickname
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 280)
                    }
                    .buttonStyle(.plain)
                }

                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    headerSection(detail)

                    Text(detail.profile.bio)
                        .font(.body)
                        .foregroundStyle(DSColor.title)
                        .lineSpacing(5)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if let authorId = detail.profile.authorId {
                        DSHairlineDivider()

                        NavigationLink {
                            SocialPublicProfileRoute(userID: authorId)
                        } label: {
                            HStack(spacing: DSSpacing.xs) {
                                Image(systemName: "person.crop.circle")
                                    .foregroundStyle(DSColor.primary)
                                Text(localizedString("dating.publisherProfile"))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(DSColor.primary)
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(DSColor.primary)
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    DSHairlineDivider()

                    contactSection(detail)

                    pickSection(detail)

                    if let actionMessage {
                        DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 10, cornerRadius: DSRadius.control) {
                            Text(actionMessage)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(DSColor.primary)
                        }
                    }
                }
                .padding(.horizontal, DSSpacing.lg)
                .padding(.vertical, DSSpacing.md)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable {
            await loadDetail()
        }
    }

    private func headerSection(_ detail: DatingProfileDetail) -> some View {
        HStack(alignment: .top, spacing: DSSpacing.md) {
            if detail.profile.imageURL == nil {
                DSRemoteImageView(
                    urlString: nil,
                    cornerRadius: DSRadius.control,
                    fallbackSystemImage: "person.crop.rectangle",
                    accessibilityLabel: detail.profile.nickname
                )
                .frame(width: 96, height: 120)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: DSSpacing.xs) {
                    Text(detail.profile.nickname)
                        .font(DSTypography.serif(titleSize))
                        .foregroundStyle(DSColor.title)

                    Spacer(minLength: 4)

                    Text(detail.profile.area.title)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(DSColor.primaryInk)
                }

                Text(detail.profile.headline)
                    .font(.subheadline)
                    .foregroundStyle(DSColor.subtitle)

                Text(String(format: localizedString("dating.from"), detail.profile.hometown))
                    .font(.footnote)
                    .foregroundStyle(DSColor.tertiaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func contactSection(_ detail: DatingProfileDetail) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("dating.contactSection"))

            DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 12, cornerRadius: DSRadius.control, spacing: 6) {
                if detail.profile.isContactVisible {
                    if let qq = detail.profile.qq, !qq.isEmpty {
                        Text(String(format: localizedString("dating.qqLabel"), qq))
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(DSColor.title)
                    }
                    if let wechat = detail.profile.wechat, !wechat.isEmpty {
                        Text(String(format: localizedString("dating.wechatLabel"), wechat))
                            .font(.subheadline)
                            .foregroundStyle(DSColor.title)
                    }
                    if (detail.profile.qq ?? "").isEmpty && (detail.profile.wechat ?? "").isEmpty {
                        Text(localizedString("dating.noContact"))
                            .font(.footnote)
                            .foregroundStyle(DSColor.subtitle)
                    }
                } else {
                    Text(localizedString("dating.contactHidden"))
                        .font(.footnote)
                        .foregroundStyle(DSColor.subtitle)
                }
            }
        }
    }

    private func pickSection(_ detail: DatingProfileDetail) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            DSSectionTitle(title: localizedString("dating.pickSection"))
                .padding(.top, 4)

            if detail.isPickNotAvailable && !detail.profile.isContactVisible {
                DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 12, cornerRadius: DSRadius.control) {
                    Text(localizedString("dating.alreadyPicked"))
                        .font(.footnote)
                        .foregroundStyle(DSColor.subtitle)
                }
            } else if detail.profile.isContactVisible {
                DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 12, cornerRadius: DSRadius.control) {
                    Text(localizedString("dating.mutualConfirmed"))
                        .font(.footnote)
                        .foregroundStyle(DSColor.primary)
                }
            } else {
                DSFieldBlock(label: localizedString("dating.pickSection")) {
                    TextField(localizedString("dating.pickPlaceholder"), text: $pickContent, axis: .vertical)
                        .lineLimit(3...5)
                }

                DSButton(
                    title: localizedString("dating.sendRequest"),
                    isLoading: isSubmittingPick,
                    isDisabled: isSubmittingPick || pickContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                    cornerRadius: DSRadius.card
                ) {
                    Task { await submitPick() }
                }
            }
        }
    }

    private func loadDetail() async {
        await loader.load()
    }

    private func submitPick() async {
        let normalizedContent = pickContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedContent.isEmpty else {
            actionMessage = localizedString("dating.pickContentRequired")
            return
        }
        guard normalizedContent.count <= 50 else {
            actionMessage = localizedString("dating.pickContentTooLong")
            return
        }

        isSubmittingPick = true
        defer { isSubmittingPick = false }

        do {
            try await viewModel.submitPick(profileID: profileID, content: normalizedContent)
            loader.markPickSent()
            actionMessage = localizedString("dating.requestSent")
            pickContent = ""
            await loadDetail()
        } catch {
            actionMessage = (error as? LocalizedError)?.errorDescription ?? localizedString("dating.sendFailed")
        }
    }
}
