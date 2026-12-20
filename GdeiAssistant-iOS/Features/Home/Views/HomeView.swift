import SwiftUI
import Combine

struct HomeView: View {
    @StateObject private var viewModel: HomeViewModel
    /// The overview that drives the tab badge; interaction lists opened here report read changes to it.
    private let messagesViewModel: MessagesViewModel
    @State private var isSchedulePresented = false
    @State private var isAllFunctionsPresented = false
    @State private var selectedDestination: AppDestination?
    @State private var selectedChecklistRoute: HomeChecklistRoute?
    @EnvironmentObject private var container: AppContainer
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.locale) private var locale

    @ScaledMetric(relativeTo: .title2) private var weekdaySize: CGFloat = 24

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
                .navigationDestination(isPresented: $isAllFunctionsPresented) {
                    HomeAllFunctionsView(school: viewModel.school) { destination in
                        destinationView(for: destination)
                    }
                }
                .navigationDestination(item: $selectedDestination) { destination in
                    destinationView(for: destination)
                }
                .navigationDestination(item: $selectedChecklistRoute) { route in
                    checklistDestination(for: route)
                }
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

    private var isCompact: Bool {
        horizontalSizeClass != .regular
    }

    private var showsSkeleton: Bool {
        viewModel.currentSchedule == nil && !viewModel.scheduleLoadFailed && !viewModel.scheduleWeekUnknown
    }

    private var userDisplayName: String? {
        guard let user = container.sessionState.currentUser else { return nil }
        let nickname = user.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        if !nickname.isEmpty { return nickname }
        let username = user.username.trimmingCharacters(in: .whitespacesAndNewlines)
        return username.isEmpty ? nil : username
    }

    private var greetingText: String {
        let courseCount = viewModel.currentSchedule != nil ? viewModel.todayCourses.count : nil
        return HomeViewModel.greetingLine(
            on: viewModel.todayDate,
            displayName: userDisplayName,
            courseCount: courseCount
        )
    }

    private var tileColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
    }

    private var contentView: some View {
        ScrollView {
            HStack(spacing: 0) {
                Spacer(minLength: 0)

                VStack(alignment: .leading, spacing: 0) {
                    todayHeader

                    Text(greetingText)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.top, 14)
                        .accessibilityIdentifier("home.greeting")

                    if viewModel.scheduleUnavailable {
                        DSFlatCard {
                            Text(localizedString("school.featureUnavailable"))
                                .foregroundStyle(DSColor.subtitle)
                        }
                        .padding(.top, 16)
                    } else if viewModel.school.allows(.schedule) {
                        HomeTodayCourseCard(
                            showsSkeleton: showsSkeleton,
                            loadFailed: viewModel.scheduleLoadFailed,
                            weekUnknown: viewModel.scheduleWeekUnknown,
                            selection: viewModel.nextClassSelection,
                            onOpenSchedule: { isSchedulePresented = true },
                            onRetry: { Task { await viewModel.refresh() } }
                        )
                        .padding(.top, 16)
                    }

                    if viewModel.isChecklistLoading || !viewModel.checklistItems.isEmpty {
                        HomeChecklistSection(
                            isLoading: viewModel.isChecklistLoading,
                            items: viewModel.checklistItems,
                            onSelect: { selectedChecklistRoute = $0 }
                        )
                        .padding(.top, 20)
                    }

                    servicesSection
                        .padding(.top, 20)
                }
                .padding(.horizontal, DSSpacing.lg)
                .padding(.top, DSSpacing.xs)
                .padding(.bottom, DSSpacing.xl)
                .frame(maxWidth: isCompact ? .infinity : 680, alignment: .leading)

                Spacer(minLength: 0)
            }
        }
        .background(DSColor.background.ignoresSafeArea())
        .refreshable {
            await viewModel.refresh()
        }
    }

    // MARK: - Today Hero

    private var todayHeader: some View {
        HStack(alignment: .bottom, spacing: 14) {
            DSKnockoutDate(
                date: viewModel.todayDate,
                calendar: HomeViewModel.campusCalendar,
                fontSize: isCompact ? 132 : 148
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(HomeViewModel.campusMonthDescription(on: viewModel.todayDate, locale: locale))
                    .font(.subheadline)
                    .foregroundStyle(DSColor.subtitle)

                Text(HomeViewModel.campusWeekdayDescription(on: viewModel.todayDate, locale: locale))
                    .font(DSTypography.serif(weekdaySize, weight: .semibold))
                    .foregroundStyle(DSColor.title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                if let schedule = viewModel.currentSchedule {
                    Text(String(
                        format: localizedString("home.weekOfTotal"),
                        schedule.weekIndex,
                        SchedulePresentation.weekCount
                    ))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(DSColor.subtitle)
                    .padding(.top, 2)
                }
            }
            .padding(.bottom, 8)

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(headerAccessibilityLabel)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("home.todayHeader")
    }

    private var headerAccessibilityLabel: String {
        let dateText = HomeViewModel.campusDateDescription(on: viewModel.todayDate, locale: locale)
        guard let schedule = viewModel.currentSchedule else { return dateText }
        let weekText = String(
            format: localizedString("home.weekOfTotal"),
            schedule.weekIndex,
            SchedulePresentation.weekCount
        )
        return "\(dateText), \(weekText)"
    }

    // MARK: - Common Services

    private var servicesSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: localizedString("home.commonServices"))

            LazyVGrid(columns: tileColumns, spacing: 10) {
                ForEach(HomeEntryConfig.homeTileEntries.filter { viewModel.school.allows($0.destination) }) { entry in
                    Button {
                        selectedDestination = entry.destination
                    } label: {
                        HomeServiceTile(entry: entry)
                    }
                    .buttonStyle(DSPressableButtonStyle())
                    .accessibilityIdentifier("home.entry.\(entry.destination.featureID)")
                }
            }

            Button {
                isAllFunctionsPresented = true
            } label: {
                HStack(spacing: DSSpacing.sm) {
                    Text(localizedString("home.allFunctions"))
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(DSColor.primary)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, DSSpacing.md)
                .padding(.vertical, 13)
                .background(
                    DSColor.surface,
                    in: RoundedRectangle(cornerRadius: DSRadius.tile, style: .continuous)
                )
            }
            .buttonStyle(DSPressableButtonStyle())
            .accessibilityIdentifier("home.allFunctions")
            .padding(.top, 4)
        }
    }

    // MARK: - Destinations

    @ViewBuilder
    private func checklistDestination(for route: HomeChecklistRoute) -> some View {
        switch route {
        case .delivery:
            destinationView(for: .delivery)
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
        case .community:
            CommunityFeedView(viewModel: container.makeCommunityViewModel())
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
        case .dataCenter:
            DataCenterView()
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
