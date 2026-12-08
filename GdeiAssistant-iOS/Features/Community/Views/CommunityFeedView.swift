import SwiftUI

struct CommunityFeedView: View {
    @StateObject private var viewModel: CommunityFeedViewModel
    @EnvironmentObject private var container: AppContainer

    init(viewModel: CommunityFeedViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if viewModel.isLoading && viewModel.posts.isEmpty {
                DSLoadingView(text: localizedString("community.feed.loading"))
            } else if let errorMessage = viewModel.errorMessage, viewModel.posts.isEmpty {
                DSErrorStateView(message: errorMessage) {
                    Task { await viewModel.loadPosts() }
                }
            } else {
                feedList
            }
        }
        .background(DSColor.background)
        .navigationTitle(AppDestination.community.title)
        .navigationBarTitleDisplayMode(.large)
        .task {
            await viewModel.loadIfNeeded()
        }
    }

    private var sortBinding: Binding<CommunityFeedSort> {
        Binding(
            get: { viewModel.selectedSort },
            set: { newSort in
                Task {
                    await viewModel.changeSort(newSort)
                }
            }
        )
    }

    private var feedList: some View {
        List {
            Section {
                Picker(LocalizedStringKey("community.sort"), selection: sortBinding) {
                    ForEach(CommunityFeedSort.allCases) { sort in
                        Text(sort.title).tag(sort)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section {
                ForEach(HomeEntryConfig.campusLife.map(\.destination), id: \.self) { destination in
                    NavigationLink {
                        destinationView(for: destination)
                    } label: {
                        Label(destination.title, systemImage: destination.icon)
                    }
                }
            } header: {
                Text(localizedString("home.campusLife"))
            }

            if viewModel.posts.isEmpty {
                Section {
                    DSEmptyStateView(
                        icon: "bubble.left.and.bubble.right",
                        category: .community,
                        title: localizedString("community.feed.emptyTitle"),
                        message: localizedString("community.feed.emptyMessage")
                    )
                    .listRowBackground(Color.clear)
                }
            } else {
                Section {
                    ForEach(viewModel.posts) { post in
                        NavigationLink {
                            PostDetailView(viewModel: container.makePostDetailViewModel(postID: post.id))
                        } label: {
                            postRow(post)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .dsListBackground()
        .refreshable {
            await viewModel.refresh()
        }
    }

    private func postRow(_ post: CommunityPost) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            HStack(spacing: DSSpacing.xs) {
                Image(systemName: post.isAnonymous ? "person.crop.circle.badge.questionmark" : "person.crop.circle.fill")
                    .foregroundStyle(DSColor.primary)
                    .accessibilityHidden(true)
                Text(post.isAnonymous ? localizedString("community.anonymousStudent") : post.authorName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DSColor.title)
                Spacer()
                Text(post.createdAt)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(DSColor.tertiaryText)
            }

            Text(post.title)
                .font(DSTypography.headlineSerif)
                .foregroundStyle(DSColor.title)

            Text(post.summary)
                .font(.subheadline)
                .foregroundStyle(DSColor.subtitle)
                .lineLimit(3)

            HStack(spacing: DSSpacing.md) {
                Label("\(post.likeCount)", systemImage: "hand.thumbsup")
                Label("\(post.commentCount)", systemImage: "bubble.left")
            }
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(DSColor.tertiaryText)

            if !post.tags.isEmpty {
                Text(post.tags.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(DSColor.primary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, DSSpacing.xxs)
        .accessibilityElement(children: .combine)
    }

    private func destinationView(for destination: AppDestination) -> some View {
        AnyView(CommunityFeedScreen(destination).makeView(container: container))
    }
}

/// The screen each shared-feed entry opens; the view renders one screen per case.
enum CommunityFeedScreen: Equatable {
    case community
    case topic
    case express
    case delivery
    case photograph
    case marketplace
    case lostFound
    case secret
    case dating
    case schedule
    case grade
    case card
    case library
    case cet
    case evaluate
    case pe
    case spare
    case graduateExam
    case news
    case dataCenter

    init(_ destination: AppDestination) {
        switch destination {
        case .community:
            self = .community
        case .topic:
            self = .topic
        case .express:
            self = .express
        case .delivery:
            self = .delivery
        case .photograph:
            self = .photograph
        case .marketplace:
            self = .marketplace
        case .lostFound:
            self = .lostFound
        case .secret:
            self = .secret
        case .dating:
            self = .dating
        case .schedule:
            self = .schedule
        case .grade:
            self = .grade
        case .card:
            self = .card
        case .library:
            self = .library
        case .cet:
            self = .cet
        case .evaluate:
            self = .evaluate
        case .pe:
            self = .pe
        case .spare:
            self = .spare
        case .graduateExam:
            self = .graduateExam
        case .news:
            self = .news
        case .dataCenter:
            self = .dataCenter
        }
    }
}

extension CommunityFeedScreen {
    /// The single place that maps a screen to its view; the view and the tests both use it.
    @MainActor
    func makeView(container: AppContainer) -> any View {
        switch self {
        case .community:
            return CommunityFeedView(viewModel: container.makeCommunityViewModel())
        case .topic:
            return TopicView(viewModel: container.makeTopicViewModel())
        case .express:
            return ExpressView(viewModel: container.makeExpressViewModel())
        case .delivery:
            return DeliveryView(viewModel: container.makeDeliveryViewModel())
        case .photograph:
            return PhotographView(viewModel: container.makePhotographViewModel())
        case .marketplace:
            return MarketplaceView(viewModel: container.makeMarketplaceViewModel())
        case .lostFound:
            return LostFoundView(viewModel: container.makeLostFoundViewModel())
        case .secret:
            return SecretView(viewModel: container.makeSecretViewModel())
        case .dating:
            return DatingView(viewModel: container.makeDatingViewModel())
        case .schedule:
            return ScheduleView(viewModel: container.makeScheduleViewModel())
        case .grade:
            return GradeView(viewModel: container.makeGradeViewModel())
        case .card:
            return CardView(viewModel: container.makeCardViewModel())
        case .library:
            return LibraryView(viewModel: container.makeLibraryViewModel())
        case .cet:
            return CETView(viewModel: container.makeCETViewModel())
        case .evaluate:
            return EvaluateView(viewModel: container.makeEvaluateViewModel())
        case .pe:
            return PEGuideView()
        case .spare:
            return SpareView(viewModel: container.makeSpareViewModel())
        case .graduateExam:
            return GraduateExamView(viewModel: container.makeGraduateExamViewModel())
        case .news:
            return NewsView(viewModel: container.makeNewsViewModel())
        case .dataCenter:
            return DataCenterView()
        }
    }
}

#if DEBUG
#Preview {
    let container = AppContainer.preview
    return CommunityFeedView(viewModel: CommunityFeedViewModel(repository: MockCommunityRepository()))
        .environmentObject(container)
}
#endif
