import SwiftUI

struct HomeView: View {
    @StateObject private var viewModel: HomeViewModel
    @State private var isSchedulePresented = false
    @State private var isAllFunctionsPresented = false
    @State private var selectedDestination: AppDestination?
    @EnvironmentObject private var container: AppContainer
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.locale) private var locale
    private var design = ScheduleDesign()

    init(viewModel: HomeViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            contentView
            .navigationTitle(localizedString("home.title"))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $isSchedulePresented) {
                if let currentWeek = viewModel.currentSchedule?.weekIndex {
                    ScheduleView(viewModel: ScheduleViewModel(
                        repository: container.scheduleRepository,
                        initialWeekIndex: currentWeek,
                        currentWeekIndex: currentWeek,
                        currentWeekLearnedAt: viewModel.scheduleLoadedDay
                    ))
                } else {
                    ScheduleView(viewModel: container.makeScheduleViewModel())
                }
            }
            .navigationDestination(isPresented: $isAllFunctionsPresented) {
                HomeAllFunctionsView { destination in
                    destinationView(for: destination)
                }
            }
            .navigationDestination(item: $selectedDestination) { destination in
                destinationView(for: destination)
            }
            .task {
                await viewModel.loadIfNeeded()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task { await viewModel.loadIfNeeded() }
                }
            }
        }
    }

    private var isCompact: Bool {
        horizontalSizeClass != .regular
    }

    private var showsSkeleton: Bool {
        viewModel.currentSchedule == nil && !viewModel.scheduleLoadFailed
    }

    private var contentView: some View {
        ScrollView {
            HStack(spacing: 0) {
                Spacer(minLength: 0)

                VStack(alignment: .leading, spacing: 0) {
                    header

                    if let schedule = viewModel.currentSchedule {
                        weekRuler(weekIndex: schedule.weekIndex)
                    }

                    todaySection
                        .padding(.top, DSSpacing.xl)

                    servicesSection
                        .padding(.top, DSSpacing.xxl)

                    footer
                        .padding(.top, DSSpacing.xl)
                }
                .padding(.horizontal, design.pageSpacing)
                .padding(.vertical, DSSpacing.sm)
                .frame(maxWidth: horizontalSizeClass == .regular ? 680 : .infinity, alignment: .leading)

                Spacer(minLength: 0)
            }
        }
        .background(design.background.ignoresSafeArea())
        .refreshable {
            await viewModel.refresh()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            if showsSkeleton {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(DSColor.divider)
                    .frame(width: 232, height: 30)
                    .accessibilityLabel(localizedString("schedule.loading"))
                    .accessibilityIdentifier("home.todayCourses.loading")

                Text(HomeViewModel.campusDateDescription(on: viewModel.todayDate, locale: locale))
                    .font(design.bodyText)
                    .monospacedDigit()
                    .foregroundStyle(design.text2)
            } else if viewModel.scheduleLoadFailed {
                Text(HomeViewModel.campusDateDescription(on: viewModel.todayDate, locale: locale))
                    .font(design.bodyText)
                    .monospacedDigit()
                    .foregroundStyle(design.text2)

                DSErrorStateView(message: localizedString("schedule.loadFailed")) {
                    Task { await viewModel.refresh() }
                }
                .frame(maxWidth: .infinity, minHeight: 220)
                .accessibilityIdentifier("home.todayCourses.failed")
            } else {
                Text(SchedulePresentation.headline(courses: viewModel.todayCourses))
                    .font(isCompact ? design.homeTitleCompact : design.homeTitle)
                    .foregroundStyle(design.text1)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("home.headline")

                Text(HomeViewModel.campusDateDescription(on: viewModel.todayDate, locale: locale))
                    .font(design.bodyText)
                    .monospacedDigit()
                    .foregroundStyle(design.text2)
            }
        }
    }

    private func weekRuler(weekIndex: Int) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(localizedString("schedule.teachingWeek"))
                .font(design.label)
                .tracking(0.6)
                .foregroundStyle(DSColor.tertiaryText)

            WeekRulerView(weekIndex: weekIndex)
        }
        .padding(.top, 40)
    }

    @ViewBuilder
    private var todaySection: some View {
        if viewModel.currentSchedule != nil {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                    Text(localizedString("schedule.todayCourses"))
                        .font(design.sectionTitle)
                        .foregroundStyle(design.text1)
                        .accessibilityAddTraits(.isHeader)

                    Spacer(minLength: DSSpacing.sm)

                    Button {
                        isSchedulePresented = true
                    } label: {
                        HStack(spacing: 2) {
                            Text(localizedString("home.scheduleAction"))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .accessibilityHidden(true)
                        }
                        .font(design.secondary)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(design.primary)
                    .layoutPriority(1)
                    .accessibilityIdentifier("home.todayCourses.schedule")
                }

                todayCoursesCard
            }
        }
    }

    private var todayCoursesCard: some View {
        let courses = SchedulePresentation.orderedCourses(viewModel.todayCourses)
        return VStack(spacing: 0) {
            if courses.isEmpty {
                Text(localizedString("schedule.noCourses"))
                    .font(design.bodyText)
                    .foregroundStyle(design.text2)
                    .frame(maxWidth: .infinity, minHeight: 88)
                    .accessibilityIdentifier("home.todayCourses.empty")
            } else {
                ForEach(courses) { course in
                    TodayCourseRow(
                        course: course,
                        isFirstOfDay: course.id == courses.first?.id,
                        highlightFirstOfDay: true,
                        layout: isCompact ? .compact : .wide,
                        onTap: { isSchedulePresented = true }
                    )
                    .accessibilityIdentifier("home.todayCourses.course.\(course.id)")

                    if course.id != courses.last?.id {
                        DSHairlineDivider()
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .background(design.surface, in: RoundedRectangle(cornerRadius: design.cardRadius, style: .continuous))
        .overlay(alignment: .topTrailing) {
            DSSeasonalAccent(now: viewModel.todayDate, calendar: HomeViewModel.campusCalendar)
        }
        .clipShape(RoundedRectangle(cornerRadius: design.cardRadius, style: .continuous))
        .dsHairlineBorder(design.cardRadius, color: DSColor.border)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.todayCourses")
    }

    private var servicesSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(localizedString("home.commonServices"))
                .font(design.sectionTitle)
                .foregroundStyle(design.text1)
                .accessibilityAddTraits(.isHeader)

            DSHairlineDivider(thickness: 1, color: DSColor.border)

            VStack(spacing: 0) {
                ForEach(HomeEntryConfig.commonEntries) { entry in
                    Button {
                        selectedDestination = entry.destination
                    } label: {
                        HomeServiceRow(entry: entry, showsSubtitle: false)
                            .padding(.vertical, DSSpacing.sm)
                    }
                    .buttonStyle(DSPressableButtonStyle())
                    .accessibilityIdentifier("home.entry.\(entry.destination.featureID)")

                    if entry.id != HomeEntryConfig.commonEntries.last?.id {
                        DSHairlineDivider(leadingInset: design.iconSide + DSSpacing.sm)
                    }
                }
            }

            Button {
                isAllFunctionsPresented = true
            } label: {
                HStack(spacing: DSSpacing.sm) {
                    Text(localizedString("home.allFunctions"))
                        .font(design.courseName)
                    Spacer()
                    Image(systemName: "arrow.right")
                        .font(.subheadline.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(design.primary)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, design.pageSpacing)
                .padding(.vertical, design.pageSpacing)
                .background(design.surface, in: RoundedRectangle(cornerRadius: design.cardRadius, style: .continuous))
                .dsHairlineBorder(design.cardRadius, color: DSColor.border)
            }
            .buttonStyle(DSPressableButtonStyle())
            .accessibilityIdentifier("home.allFunctions")
            .padding(.top, DSSpacing.sm)
        }
    }

    private var footer: some View {
        VStack(spacing: DSSpacing.xs) {
            DSHairlineDivider()
            Text(localizedString("home.footer.colophon"))
                .font(design.smallText)
                .foregroundStyle(DSColor.tertiaryText)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .padding(.top, DSSpacing.xs)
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
            ScheduleView(viewModel: container.makeScheduleViewModel())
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

private struct HomeServiceRow: View {
    let entry: HomeEntryConfig
    let showsSubtitle: Bool
    private var design = ScheduleDesign()

    init(entry: HomeEntryConfig, showsSubtitle: Bool) {
        self.entry = entry
        self.showsSubtitle = showsSubtitle
    }

    var body: some View {
        HStack(spacing: DSSpacing.sm) {
            DSIconTile(
                systemName: entry.icon,
                size: design.iconSide,
                tint: design.primary,
                background: design.primarySoft
            )
            .dsHairlineBorder(7, color: design.primary.opacity(0.2))
            VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                Text(entry.title)
                    .font(design.bodyText.weight(.medium))
                    .foregroundStyle(design.text1)
                if showsSubtitle {
                    Text(entry.subtitle)
                        .font(design.secondary)
                        .foregroundStyle(design.text2)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(DSColor.tertiaryText)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

private struct HomeAllFunctionsView<Destination: View>: View {
    let destination: (AppDestination) -> Destination
    @State private var selectedDestination: AppDestination?
    private var design = ScheduleDesign()

    init(@ViewBuilder destination: @escaping (AppDestination) -> Destination) {
        self.destination = destination
    }

    var body: some View {
        List {
            ForEach(HomeEntryConfig.allSections) { section in
                Section {
                    ForEach(section.entries) { entry in
                        Button {
                            selectedDestination = entry.destination
                        } label: {
                            HomeServiceRow(entry: entry, showsSubtitle: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("home.entry.\(entry.destination.featureID)")
                        .listRowBackground(design.surface)
                    }
                } header: {
                    Text(section.section.title)
                        .font(design.courseName)
                        .foregroundStyle(design.text1)
                        .textCase(nil)
                } footer: {
                    Text(section.section.subtitle)
                        .font(design.smallText)
                        .foregroundStyle(design.text2)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(design.background.ignoresSafeArea())
        .contentMargins(.horizontal, design.pageSpacing, for: .scrollContent)
        .navigationTitle(localizedString("home.allFunctions"))
        .navigationDestination(item: $selectedDestination, destination: destination)
    }
}

#if DEBUG
#Preview {
    let container = AppContainer.preview
    return HomeView(viewModel: HomeViewModel(scheduleRepository: MockScheduleRepository()))
        .environmentObject(container)
}
#endif
