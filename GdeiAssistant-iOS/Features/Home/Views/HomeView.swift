import SwiftUI
import Combine

struct HomeView: View {
    private static let directoryID = "home.directory"

    @StateObject private var viewModel: HomeViewModel
    /// The overview that drives the tab badge; interaction lists opened here report read changes to it.
    private let messagesViewModel: MessagesViewModel
    @State private var isSchedulePresented = false
    @State private var searchText = ""
    @State private var statusBarBottom: CGFloat = 0
    @State private var isSceneryGone = false
    @State private var selectedDestination: AppDestination?
    @State private var selectedChecklistRoute: HomeChecklistRoute?
    @EnvironmentObject private var container: AppContainer
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.locale) private var locale

    init(viewModel: HomeViewModel, messagesViewModel: MessagesViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.messagesViewModel = messagesViewModel
    }

    var body: some View {
        NavigationStack {
            contentView
                .navigationTitle(localizedString("home.title"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(isPresented: $isSchedulePresented) {
                    if let currentWeek = viewModel.currentSchedule?.weekIndex {
                        ScheduleView(viewModel: ScheduleViewModel(
                            repository: container.scheduleRepository,
                            initialWeekIndex: currentWeek,
                            currentWeekIndex: currentWeek,
                            currentWeekLearnedAt: viewModel.scheduleLoadedDay,
                            initialSectionTimes: viewModel.sectionTimes,
                            usesDefaultSectionTimes: viewModel.school.isDefault
                        ))
                    } else {
                        ScheduleView(viewModel: container.makeScheduleViewModel(
                            initialSectionTimes: viewModel.sectionTimes
                        ))
                    }
                }
                .navigationDestination(item: $selectedDestination) { destination in
                    destinationView(for: destination)
                }
                .navigationDestination(item: $selectedChecklistRoute) { route in
                    checklistDestination(for: route)
                }
                .pageTranslation(reload: viewModel.refresh)
                .onAppear {
                    viewModel.handleAppear()
                }
                .onDisappear {
                    viewModel.handleDisappear()
                }
                .task {
                    await viewModel.loadIfNeeded()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        viewModel.handleSceneDidBecomeActive()
                        Task { await viewModel.loadIfNeeded() }
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                    viewModel.handleSceneDidBecomeActive()
                    Task { await viewModel.loadIfNeeded() }
                }
        }
    }

    private var showsSkeleton: Bool {
        viewModel.currentSchedule == nil && !viewModel.scheduleLoadFailed && !viewModel.scheduleWeekUnknown
    }

    private var contentView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    HomeHero(date: viewModel.todayDate, week: viewModel.currentSchedule?.weekIndex, locale: locale)
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.frame(in: .global).maxY
                        } action: { bottom in
                            let isGone = bottom <= statusBarBottom
                            if isGone != isSceneryGone { isSceneryGone = isGone }
                        }

                    VStack(alignment: .leading, spacing: DSSpacing.xl) {
                        todayCard

                        DSTranslationNotice()

                        if viewModel.isChecklistLoading || !viewModel.checklistItems.isEmpty {
                            HomeChecklistSection(
                                isLoading: viewModel.isChecklistLoading,
                                items: viewModel.checklistItems,
                                onSelect: { selectedChecklistRoute = $0 }
                            )
                        }

                        HomeDirectory(
                            sections: HomeEntryConfig.filteredSections(matching: searchText, school: viewModel.school),
                            searchText: $searchText,
                            onSelect: { selectedDestination = $0 }
                        )
                        .id(Self.directoryID)
                    }
                    .padding(.horizontal, DSSpacing.lg)
                    .padding(.top, DSSpacing.xs)
                    .padding(.bottom, DSSpacing.xxl)
                    .frame(maxWidth: horizontalSizeClass == .regular ? 680 : .infinity)
                }
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.frame(in: .global).minY
            } action: { top in
                statusBarBottom = top
            }
            .overlay(alignment: .top) {
                // Without a navigation bar, text would run behind the clock.
                Color.clear
                    .frame(height: 0)
                    .background(DSColor.background, ignoresSafeAreaEdges: .top)
                    .opacity(isSceneryGone ? 1 : 0)
            }
            .background(DSColor.background.ignoresSafeArea())
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                await viewModel.refresh()
            }
            .onChange(of: searchText) { previous, _ in
                // The results would otherwise start behind the keyboard.
                if previous.isEmpty {
                    withAnimation { proxy.scrollTo(Self.directoryID, anchor: .top) }
                }
            }
        }
    }

    @ViewBuilder
    private var todayCard: some View {
        if viewModel.scheduleUnavailable {
            DSNotchedCard {
                Text(localizedString("school.featureUnavailable"))
                    .font(.subheadline)
                    .foregroundStyle(DSColor.subtitle)
            }
        } else if viewModel.school.allows(.schedule) {
            HomeTodayCourseCard(
                showsSkeleton: showsSkeleton,
                loadFailed: viewModel.scheduleLoadFailed,
                weekUnknown: viewModel.scheduleWeekUnknown,
                selection: viewModel.nextClassSelection,
                onOpenSchedule: { isSchedulePresented = true },
                onRetry: { Task { await viewModel.refresh() } }
            )
        }
    }

    // MARK: - Destinations

    @ViewBuilder
    private func checklistDestination(for route: HomeChecklistRoute) -> some View {
        switch route {
        case .delivery:
            // The count covers the reader's own errands, so open those rather than the hall.
            MyDeliveryView(viewModel: container.makeDeliveryViewModel())
        case .interaction:
            InteractionMessagesListView(
                viewModel: messagesViewModel.makeInteractionListViewModel(using: container.makeInteractionMessageListViewModel)
            )
        case .systemNotice:
            SystemNoticeListView(viewModel: container.makeSystemNoticeListViewModel())
        }
    }

    @ViewBuilder
    private func destinationView(for destination: AppDestination) -> some View {
        switch destination {
        case .topic:
            TopicView(viewModel: container.makeTopicViewModel())
        case .express:
            ExpressView(viewModel: container.makeExpressViewModel())
        case .delivery:
            DeliveryView(viewModel: container.makeDeliveryViewModel())
        case .photograph:
            PhotographView(viewModel: container.makePhotographViewModel())
        case .schedule:
            ScheduleView(viewModel: container.makeScheduleViewModel(
                initialSectionTimes: viewModel.sectionTimes
            ))
        case .grade:
            GradeView(viewModel: container.makeGradeViewModel())
        case .card:
            CardView(viewModel: container.makeCardViewModel())
        case .library:
            LibraryView(viewModel: container.makeLibraryViewModel())
        case .cet:
            CETView(viewModel: container.makeCETViewModel())
        case .evaluate:
            EvaluateView(viewModel: container.makeEvaluateViewModel())
        case .pe:
            PEGuideView()
        case .spare:
            SpareView(viewModel: container.makeSpareViewModel())
        case .graduateExam:
            GraduateExamView(viewModel: container.makeGraduateExamViewModel())
        case .news:
            NewsView(viewModel: container.makeNewsViewModel())
        case .electricity:
            ElectricityFeesView(viewModel: ElectricityFeesViewModel(repository: container.dataCenterRepository))
        case .yellowPage:
            YellowPageView(viewModel: YellowPageViewModel(repository: container.dataCenterRepository))
        case .marketplace:
            MarketplaceView(viewModel: container.makeMarketplaceViewModel())
        case .lostFound:
            LostFoundView(viewModel: container.makeLostFoundViewModel())
        case .secret:
            SecretView(viewModel: container.makeSecretViewModel())
        case .dating:
            DatingView(viewModel: container.makeDatingViewModel())
        }
    }
}

#if DEBUG
#Preview {
    let container = AppContainer.preview
    return HomeView(viewModel: HomeViewModel(
        scheduleRepository: MockScheduleRepository(),
        messagesRepository: MockMessagesRepository(),
        deliveryRepository: MockDeliveryRepository()
    ), messagesViewModel: container.makeMessagesViewModel())
    .environmentObject(container)
}
#endif
