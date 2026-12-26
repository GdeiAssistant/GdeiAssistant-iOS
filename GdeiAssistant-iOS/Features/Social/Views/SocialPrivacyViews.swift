import SwiftUI

struct SocialBlockListView: View {
    @StateObject private var viewModel: SocialBlockListViewModel

    init(viewModel: SocialBlockListViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if viewModel.isLoading && viewModel.users.isEmpty {
                DSScrollPage {
                    DSLoadingView(text: localizedString("common.loading"))
                }
            } else if let errorMessage = viewModel.errorMessage, viewModel.users.isEmpty {
                DSScrollPage {
                    DSErrorStateView(message: errorMessage) {
                        Task { await viewModel.reload() }
                    }
                }
            } else if viewModel.users.isEmpty {
                DSScrollPage {
                    DSEmptyStateView(
                        title: localizedString("social.blockList.empty"),
                        message: localizedString("social.blockList.emptyHint")
                    )
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: DSSpacing.sm) {
                        DSPageHeader()

                        if let bannerMessage = viewModel.errorMessage ?? viewModel.loadMoreErrorMessage {
                            DSInlineRetryBanner(message: bannerMessage) {
                                Task {
                                    if viewModel.loadMoreErrorMessage != nil {
                                        await viewModel.loadMore()
                                    } else {
                                        await viewModel.reload()
                                    }
                                }
                            }
                        }

                        DSHairlineList(viewModel.users) { user in
                            DSHairlineRow {
                                HStack(spacing: DSSpacing.sm) {
                                    SocialUserRow(user: user)
                                    Spacer(minLength: DSSpacing.xs)
                                    Button(localizedString("social.action.unblock")) {
                                        Task { await viewModel.unblock(user) }
                                    }
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(DSColor.primary)
                                    .frame(minHeight: 44)
                                }
                            }
                            .onAppear {
                                if user.id == viewModel.users.last?.id {
                                    Task { await viewModel.loadMore() }
                                }
                            }
                        }

                        DSPaginationFooter(
                            isLoadingMore: viewModel.isLoadingMore,
                            hasMore: viewModel.hasMore
                        ) {
                            Task { await viewModel.loadMore() }
                        }
                    }
                    .padding(.horizontal, DSSpacing.lg)
                    .padding(.top, DSSpacing.sm)
                    .padding(.bottom, DSSpacing.xxl)
                }
                .refreshable {
                    await viewModel.reload()
                }
            }
        }
        .dsPage(title: localizedString("social.blockList.title"), scene: .settings)
        .task { await viewModel.reload() }
    }
}

struct DirectMessagePrivacyView: View {
    @StateObject private var viewModel: DirectMessagePrivacyViewModel

    init(viewModel: DirectMessagePrivacyViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if viewModel.isLoading && !viewModel.hasLoaded {
                DSScrollPage {
                    DSLoadingView(text: localizedString("common.loading"))
                }
            } else if let errorMessage = viewModel.errorMessage, !viewModel.hasLoaded {
                DSScrollPage {
                    DSErrorStateView(message: errorMessage) {
                        Task { await viewModel.load() }
                    }
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: DSSpacing.md) {
                        DSPageHeader()

                        if let errorMessage = viewModel.errorMessage {
                            DSInlineRetryBanner(message: errorMessage) {
                                Task { await viewModel.load() }
                            }
                        }

                        DSSectionTitle(title: localizedString("social.dmPolicy.section"))

                        DSHairlineList(DirectMessagePolicy.allCases) { policy in
                            Button {
                                Task { await viewModel.update(policy) }
                            } label: {
                                DSHairlineRow(verticalPadding: 13) {
                                    HStack(alignment: .top, spacing: DSSpacing.sm) {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(policy.title)
                                                .font(.body)
                                                .foregroundStyle(DSColor.title)
                                            Text(policy.subtitle)
                                                .font(.caption)
                                                .foregroundStyle(DSColor.subtitle)
                                        }
                                        Spacer(minLength: DSSpacing.xs)
                                        if viewModel.policy == policy {
                                            Image(systemName: "checkmark")
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(DSColor.primary)
                                        }
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(viewModel.isSaving)
                        }
                    }
                    .padding(.horizontal, DSSpacing.lg)
                    .padding(.top, DSSpacing.sm)
                    .padding(.bottom, DSSpacing.xxl)
                }
            }
        }
        .dsPage(title: localizedString("social.dmPolicy.title"), scene: .settings)
        .task { await viewModel.load() }
        .alert(localizedString("common.notice"), isPresented: Binding(
            get: { viewModel.successMessage != nil },
            set: { if !$0 { viewModel.successMessage = nil } }
        )) {
            Button(localizedString("common.understood"), role: .cancel) {}
        } message: {
            Text(viewModel.successMessage ?? "")
        }
    }
}
