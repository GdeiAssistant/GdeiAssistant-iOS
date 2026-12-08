import SwiftUI

struct DatingCenterView: View {
    @StateObject private var viewModel: DatingCenterViewModel

    init(viewModel: DatingCenterViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        DatingCenterContent(viewModel: viewModel, navigationTitle: localizedString("dating.interactionCenter"))
    }
}

private struct DatingCenterContent: View {
    @ObservedObject var viewModel: DatingCenterViewModel
    let navigationTitle: String

    @State private var confirmHideID: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: localizedString("dating.title"),
                    title: navigationTitle
                )

                DSUnderlineTabs(
                    tabs: DatingCenterTab.allCases,
                    selected: tabBinding,
                    title: { $0.title }
                )

                if let actionMessage = viewModel.actionMessage {
                    DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 10, cornerRadius: DSRadius.field) {
                        Text(actionMessage)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(DSColor.primary)
                    }
                }

                if let errorMessage = viewModel.errorMessage, viewModel.displayState == .content {
                    DSInlineRetryBanner(message: errorMessage) {
                        Task { await viewModel.loadData() }
                    }
                }

                contentSection
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.loadData()
        }
        .refreshable {
            await viewModel.loadData()
        }
        .confirmationDialog(
            localizedString("dating.confirmHide"),
            isPresented: Binding(
                get: { confirmHideID != nil },
                set: { if !$0 { confirmHideID = nil } }
            )
        ) {
            Button(localizedString("dating.confirmHideButton"), role: .destructive) {
                guard let confirmHideID else { return }
                Task { await viewModel.hideProfile(id: confirmHideID) }
            }
            Button(localizedString("common.cancel"), role: .cancel) {}
        }
    }

    private var tabBinding: Binding<DatingCenterTab> {
        Binding(
            get: { viewModel.selectedTab },
            set: { newTab in
                Task { await viewModel.selectTab(newTab) }
            }
        )
    }

    @ViewBuilder
    private var contentSection: some View {
        switch viewModel.displayState {
        case .loading:
            DSLoadingView(text: localizedString("dating.loadingGeneric"))
                .frame(maxWidth: .infinity, minHeight: 260)
        case .error(let message):
            DSErrorStateView(message: message) {
                Task { await viewModel.loadData() }
            }
            .frame(maxWidth: .infinity, minHeight: 280)
        case .empty:
            emptyView
                .frame(maxWidth: .infinity, minHeight: 280)
        case .content:
            tabItemsList
        }
    }

    @ViewBuilder
    private var emptyView: some View {
        switch viewModel.selectedTab {
        case .received:
            DSEmptyStateView(
                icon: "tray",
                category: .community,
                title: localizedString("dating.noReceived"),
                message: localizedString("dating.noReceivedMessage")
            )
        case .sent:
            DSEmptyStateView(
                icon: "paperplane",
                category: .community,
                title: localizedString("dating.noSent"),
                message: localizedString("dating.noSentMessage")
            )
        case .posts:
            DSEmptyStateView(
                icon: "person.crop.square",
                category: .community,
                title: localizedString("dating.noPosts"),
                message: localizedString("dating.noPostsMessage")
            )
        }
    }

    @ViewBuilder
    private var tabItemsList: some View {
        switch viewModel.selectedTab {
        case .received:
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                DSSectionTitle(
                    title: localizedString("dating.receivedHeader"),
                    detail: "\(viewModel.receivedItems.count)"
                )

                DSHairlineList(viewModel.receivedItems, showsBottomDivider: true) { item in
                    DSHairlineRow(verticalPadding: 12) {
                        VStack(alignment: .leading, spacing: DSSpacing.sm) {
                            HStack(spacing: DSSpacing.sm) {
                                DSAvatarView(urlString: item.avatarURL, size: 40)
                                Text(item.senderName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(DSColor.title)
                                Spacer()
                                Text(item.time)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(DSColor.subtitle)
                            }

                            Text(item.content)
                                .font(.subheadline)
                                .foregroundStyle(DSColor.title)

                            if item.status == .pending {
                                HStack(spacing: DSSpacing.xs) {
                                    Button(localizedString("dating.approve")) {
                                        Task { await viewModel.updatePickState(id: item.id, state: .accepted) }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(DSColor.primary)
                                    .foregroundStyle(DSColor.onPrimary)

                                    Button(localizedString("dating.reject")) {
                                        Task { await viewModel.updatePickState(id: item.id, state: .rejected) }
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(DSColor.primary)
                                }
                                .controlSize(.small)
                                .buttonBorderShape(.roundedRectangle(radius: DSRadius.control))
                            } else {
                                statusPill(for: item.status)
                            }
                        }
                    }
                }
            }
        case .sent:
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                DSSectionTitle(
                    title: localizedString("dating.sentHeader"),
                    detail: "\(viewModel.sentItems.count)"
                )

                DSHairlineList(viewModel.sentItems, showsBottomDivider: true) { item in
                    DSHairlineRow(verticalPadding: 12) {
                        VStack(alignment: .leading, spacing: DSSpacing.xs) {
                            HStack(spacing: DSSpacing.sm) {
                                DSAvatarView(urlString: item.targetAvatarURL, size: 40)
                                Text(item.targetName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(DSColor.title)
                                Spacer()
                                statusPill(for: item.status)
                            }

                            Text(item.content)
                                .font(.subheadline)
                                .foregroundStyle(DSColor.title)

                            if item.status == .accepted {
                                VStack(alignment: .leading, spacing: 2) {
                                    if let qq = item.targetQq, !qq.isEmpty {
                                        Text(String(format: localizedString("dating.qqLabel"), qq))
                                    }
                                    if let wechat = item.targetWechat, !wechat.isEmpty {
                                        Text(String(format: localizedString("dating.wechatLabel"), wechat))
                                    }
                                }
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(DSColor.subtitle)
                            }
                        }
                    }
                }
            }
        case .posts:
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                DSSectionTitle(
                    title: localizedString("dating.myPostsHeader"),
                    detail: "\(viewModel.myPosts.count)"
                )

                DSHairlineList(viewModel.myPosts, showsBottomDivider: true) { item in
                    DSHairlineRow(verticalPadding: 12) {
                        HStack(spacing: DSSpacing.sm) {
                            DSAvatarView(urlString: item.imageURL, size: 44)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(DSColor.title)
                                Text("\(item.grade) · \(item.faculty) · \(String(format: localizedString("dating.from"), item.hometown))")
                                    .font(.caption)
                                    .foregroundStyle(DSColor.subtitle)
                                Text(item.publishTime)
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(DSColor.tertiaryText)
                            }
                            Spacer(minLength: DSSpacing.xs)
                            Button(localizedString("dating.hideButton"), role: .destructive) {
                                confirmHideID = item.id
                            }
                            .buttonStyle(.bordered)
                            .tint(DSColor.danger)
                            .controlSize(.small)
                            .buttonBorderShape(.roundedRectangle(radius: DSRadius.control))
                        }
                    }
                }
            }
        }
    }

    private func statusPill(for status: DatingPickStatus) -> some View {
        let foreground: Color
        let background: Color
        switch status {
        case .accepted:
            foreground = DSColor.primaryInk
            background = DSColor.primarySoft
        case .rejected:
            foreground = DSColor.kapok
            background = DSColor.kapokSoft
        case .pending:
            foreground = DSColor.subtitle
            background = DSColor.surface
        }

        return Text(status.title)
            .font(.caption.weight(.medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(background, in: Capsule())
    }
}
