import SwiftUI

struct SecretView: View {
    @StateObject private var viewModel: SecretViewModel
    @EnvironmentObject private var container: AppContainer
    @State private var selectedTarget: SecretNavigationTarget?
    @State private var isPublishPresented = false

    init(viewModel: SecretViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    DSPageHeader(
                        eyebrow: localizedString("secret.eyebrow"),
                        title: localizedString("secret.title")
                    )

                    if let errorMessage = viewModel.errorMessage, viewModel.displayState == .content {
                        DSInlineRetryBanner(message: errorMessage) {
                            Task { await viewModel.refresh() }
                        }
                    }

                    resultsContent
                }
                .padding(.horizontal, DSSpacing.lg)
                .padding(.top, DSSpacing.sm)
                .padding(.bottom, 88)
            }
            .background(DSColor.background.ignoresSafeArea())
            .refreshable {
                await viewModel.refresh()
            }

            DSPublishFloatingButton(
                systemImage: "pencil",
                accessibilityLabel: localizedString("secret.publish"),
                accessibilityIdentifier: "secret.publishEntry"
            ) {
                isPublishPresented = true
            }
        }
        .navigationTitle(localizedString("secret.title"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $isPublishPresented) {
            PublishSecretView(
                listViewModel: viewModel,
                publishViewModel: container.makePublishSecretViewModel()
            )
        }
        .navigationDestination(item: $selectedTarget) { target in
            SecretDetailView(viewModel: viewModel, postID: target.id)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(localizedString("secret.mine")) {
                    MySecretPostsView(viewModel: viewModel)
                }
                .foregroundStyle(DSColor.primary)
            }
        }
        .task {
            await viewModel.loadIfNeeded()
        }
    }

    @ViewBuilder
    private var resultsContent: some View {
        switch viewModel.displayState {
        case .loading:
            DSLoadingView(text: localizedString("secret.loading"))
                .frame(maxWidth: .infinity, minHeight: 260)
        case .error(let message):
            DSErrorStateView(message: message) {
                Task { await viewModel.refresh() }
            }
            .frame(maxWidth: .infinity, minHeight: 280)
        case .empty:
            DSEmptyStateView(
                icon: "moon.stars",
                category: .community,
                title: localizedString("secret.emptyTitle"),
                message: localizedString("secret.emptyMessage")
            )
            .frame(maxWidth: .infinity, minHeight: 280)
        case .content:
            LazyVStack(alignment: .leading, spacing: DSSpacing.sm) {
                ForEach(viewModel.posts) { post in
                    Button {
                        selectedTarget = SecretNavigationTarget(id: post.id)
                    } label: {
                        SecretPostCard(post: post)
                    }
                    .buttonStyle(DSPressableButtonStyle())
                }
            }
        }
    }
}

struct SecretNavigationTarget: Hashable, Identifiable {
    let id: String
}

struct SecretPostCard: View {
    let post: SecretPost

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(post.isVoice ? localizedString("secret.voiceTitle") : localizedString("secret.textTitle"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(theme.textColor.opacity(0.75))
                Spacer()
                if let timerText = post.timerText {
                    Text(timerText)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(theme.textColor.opacity(0.75))
                }
            }

            if post.isVoice {
                HStack(spacing: DSSpacing.sm) {
                    Image(systemName: "waveform.circle.fill")
                        .font(.title2)
                    VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                        Text(post.title)
                            .font(DSTypography.headlineSerif)
                        Text(post.summary)
                            .font(.subheadline)
                            .lineLimit(2)
                    }
                }
                .foregroundStyle(theme.textColor)
            } else {
                Text(post.summary)
                    .font(DSTypography.pullQuoteSerif)
                    .foregroundStyle(theme.textColor)
                    .lineSpacing(4)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
            }

            HStack(spacing: DSSpacing.md) {
                Text(post.createdAt)
                    .monospacedDigit()
                Spacer(minLength: 0)
                Label("\(post.likeCount)", systemImage: post.isLiked ? "heart.fill" : "heart")
                    .monospacedDigit()
                Label("\(post.commentCount)", systemImage: "bubble.left")
                    .monospacedDigit()
            }
            .font(.caption)
            .foregroundStyle(theme.textColor.opacity(0.8))
        }
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            theme.background,
            in: RoundedRectangle(cornerRadius: DSRadius.tile, style: .continuous)
        )
    }

    private var theme: DSSecretPalette.Palette {
        DSSecretPalette.palette(for: post.themeID)
    }
}

#if DEBUG
#Preview {
    let container = AppContainer.preview
    return NavigationStack {
        SecretView(viewModel: SecretViewModel(repository: MockSecretRepository()))
            .environmentObject(container)
    }
}
#endif
