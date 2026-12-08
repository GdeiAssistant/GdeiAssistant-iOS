import SwiftUI

struct MySecretPostsView: View {
    @ObservedObject var viewModel: SecretViewModel
    @State private var selectedTarget: SecretNavigationTarget?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: localizedString("secret.title"),
                    title: localizedString("secret.myTitle")
                )

                if let errorMessage = viewModel.myPostsErrorMessage, viewModel.myPostsDisplayState == .content {
                    DSInlineRetryBanner(message: errorMessage) {
                        Task { await viewModel.retryMyPostsAfterError() }
                    }
                }

                resultsContent
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .refreshable {
            await viewModel.loadMyPosts()
        }
        .navigationTitle(localizedString("secret.myTitle"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $selectedTarget) { target in
            SecretDetailView(viewModel: viewModel, postID: target.id)
        }
        .task {
            await viewModel.loadMyPostsIfNeeded()
        }
    }

    @ViewBuilder
    private var resultsContent: some View {
        switch viewModel.myPostsDisplayState {
        case .loading:
            DSLoadingView(text: localizedString("secret.loading"))
                .frame(maxWidth: .infinity, minHeight: 260)
        case .error(let message):
            DSErrorStateView(message: message) {
                Task { await viewModel.loadMyPosts() }
            }
            .frame(maxWidth: .infinity, minHeight: 280)
        case .empty:
            DSEmptyStateView(
                icon: "moon.stars",
                category: .community,
                title: localizedString("secret.myEmpty"),
                message: localizedString("secret.myEmptyMsg")
            )
            .frame(maxWidth: .infinity, minHeight: 280)
        case .content:
            LazyVStack(alignment: .leading, spacing: DSSpacing.sm) {
                ForEach(viewModel.myPosts) { post in
                    Button {
                        selectedTarget = SecretNavigationTarget(id: post.id)
                    } label: {
                        SecretPostCard(post: post)
                    }
                    .buttonStyle(DSPressableButtonStyle())
                    .onAppear {
                        if post.id == viewModel.myPosts.last?.id {
                            Task { await viewModel.loadMoreMyPosts() }
                        }
                    }
                }

                if viewModel.isLoadingMoreMyPosts {
                    HStack(spacing: DSSpacing.xs) {
                        Spacer()
                        ProgressView()
                            .controlSize(.small)
                        Text(localizedString("secret.loadingMore"))
                            .font(.caption)
                            .foregroundStyle(DSColor.subtitle)
                        Spacer()
                    }
                    .padding(.vertical, DSSpacing.sm)
                } else if viewModel.hasMoreMyPosts {
                    HStack {
                        Spacer()
                        Button(localizedString("common.loadMore")) {
                            Task { await viewModel.loadMoreMyPosts() }
                        }
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(DSColor.primary)
                        Spacer()
                    }
                    .padding(.vertical, DSSpacing.sm)
                } else {
                    HStack {
                        Spacer()
                        Text(localizedString("secret.noMore"))
                            .font(.caption)
                            .foregroundStyle(DSColor.tertiaryText)
                        Spacer()
                    }
                    .padding(.vertical, DSSpacing.sm)
                }
            }
        }
    }
}
