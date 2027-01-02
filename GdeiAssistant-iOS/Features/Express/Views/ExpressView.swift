import SwiftUI

struct ExpressView: View {
    @StateObject private var viewModel: ExpressViewModel
    @EnvironmentObject private var container: AppContainer
    @State private var isPublishPresented = false

    init(viewModel: ExpressViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    DSPageHeader()

                    if let errorMessage = viewModel.errorMessage, viewModel.displayState == .content {
                        DSInlineRetryBanner(message: errorMessage) {
                            Task { await viewModel.retryAfterError() }
                        }
                    }

                    resultsContent
                }
                .padding(.horizontal, DSSpacing.lg)
                .padding(.top, DSSpacing.sm)
                .padding(.bottom, 88)
            }
            .refreshable {
                await viewModel.refresh()
            }

            DSPublishFloatingButton(
                systemImage: "pencil",
                accessibilityLabel: localizedString("express.publish"),
                accessibilityIdentifier: "express.publishEntry"
            ) {
                isPublishPresented = true
            }
        }
        .dsPage(title: localizedString("express.title"), scene: .express) {
            await viewModel.refresh()
        }
        .navigationDestination(isPresented: $isPublishPresented) {
            PublishExpressView(
                viewModel: container.makePublishExpressViewModel(),
                listViewModel: viewModel
            )
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(LocalizedStringKey("express.mine")) {
                    MyExpressPostsView(viewModel: viewModel)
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
            DSLoadingView(text: localizedString("express.loading"))
                .frame(maxWidth: .infinity, minHeight: 200)
        case .error(let message):
            DSErrorStateView(message: message) {
                Task { await viewModel.refresh() }
            }
            .frame(maxWidth: .infinity, minHeight: 200)
        case .empty:
            DSEmptyStateView(
                title: localizedString("express.emptyTitle"),
                message: localizedString("express.emptyMessage")
            )
            .frame(maxWidth: .infinity, minHeight: 200)
        case .content:
            LazyVStack(alignment: .leading, spacing: DSSpacing.sm) {
                ForEach(viewModel.posts) { post in
                    NavigationLink {
                        ExpressDetailView(viewModel: viewModel, postID: post.id)
                    } label: {
                        ExpressPostCard(post: post)
                    }
                    .buttonStyle(DSPressableButtonStyle())
                    .onAppear {
                        if post.id == viewModel.posts.last?.id {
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
        }
    }
}

struct ExpressPostCard: View {
    let post: ExpressPost

    var body: some View {
        DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 14, cornerRadius: DSRadius.card, spacing: 10) {
            HStack(spacing: 6) {
                Text(post.nickname)
                    .font(DSTypography.headlineSerif)
                    .foregroundStyle(DSColor.title)
                    .lineLimit(1)

                Image(systemName: "heart.fill")
                    .font(.caption)
                    .foregroundStyle(DSColor.kapok)
                    .accessibilityHidden(true)

                Text(post.targetName)
                    .font(DSTypography.headlineSerif)
                    .foregroundStyle(DSColor.title)
                    .lineLimit(1)

                Spacer(minLength: DSSpacing.xs)

                Text(post.canGuess ? localizedString("express.canGuess") : localizedString("express.cannotGuess"))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(post.canGuess ? DSColor.primaryInk : DSColor.subtitle)
            }

            Text(post.contentPreview)
                .font(.body)
                .foregroundStyle(DSColor.title)
                .lineSpacing(4)
                .lineLimit(4)
                .multilineTextAlignment(.leading)

            HStack(spacing: DSSpacing.md) {
                Text(post.publishTime)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(DSColor.subtitle)

                Spacer(minLength: 0)

                Label("\(post.likeCount)", systemImage: post.isLiked ? "heart.fill" : "heart")
                    .foregroundStyle(post.isLiked ? DSColor.kapok : DSColor.subtitle)

                Label("\(post.commentCount)", systemImage: "bubble.left")
                    .foregroundStyle(DSColor.subtitle)
            }
            .font(.caption.monospacedDigit())
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        ExpressView(viewModel: ExpressViewModel(repository: MockExpressRepository()))
            .environmentObject(AppContainer.preview)
    }
}
#endif
