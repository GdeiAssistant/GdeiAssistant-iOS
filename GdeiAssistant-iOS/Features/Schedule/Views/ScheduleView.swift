import SwiftUI
import Combine
import PhotosUI
import UIKit

struct ScheduleView: View {
    @StateObject private var viewModel: ScheduleViewModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var selectedBackgroundItem: PhotosPickerItem?
    @State private var backgroundImage: UIImage?
    @State private var selectedCourse: CourseItem?
    @State private var showsCompactWeekGrid = false

    init(viewModel: ScheduleViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    private var isCompact: Bool {
        horizontalSizeClass != .regular
    }

    var body: some View {
        Group {
            if viewModel.isLoading && viewModel.schedule == nil {
                DSLoadingView(text: localizedString("schedule.loading"))
            } else if let errorMessage = viewModel.errorMessage, viewModel.schedule == nil {
                DSErrorStateView(message: errorMessage) {
                    Task { await viewModel.loadSchedule() }
                }
            } else if let schedule = viewModel.schedule {
                content(schedule)
            } else {
                DSEmptyStateView(
                    icon: "calendar",
                    category: .study,
                    title: localizedString("schedule.emptyTitle"),
                    message: localizedString("schedule.emptyMessage")
                )
            }
        }
        .navigationTitle(localizedString("schedule.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isCompact {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(localizedString(showsCompactWeekGrid ? "schedule.dayView" : "schedule.weekView")) {
                        showsCompactWeekGrid.toggle()
                    }
                    .foregroundStyle(DSColor.primary)
                }
            }

            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    PhotosPicker(selection: $selectedBackgroundItem, matching: .images) {
                        Label(
                            backgroundImage == nil
                                ? localizedString("schedule.selectBackground")
                                : localizedString("schedule.changeBackground"),
                            systemImage: "photo"
                        )
                    }

                    if backgroundImage != nil {
                        Button(localizedString("schedule.clearBackground"), role: .destructive) {
                            clearBackground()
                        }
                    }
                } label: {
                    Image(systemName: backgroundImage == nil ? "photo.on.rectangle.angled" : "photo.on.rectangle.angled.fill")
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            viewModel.objectWillChange.send()
        }
        .task {
            await viewModel.loadIfNeeded()
            backgroundImage = ScheduleBackgroundStore.loadImage()
        }
        .onChange(of: selectedBackgroundItem) { _, newValue in
            Task { await importBackground(from: newValue) }
        }
        .sheet(item: $selectedCourse) { course in
            ScheduleCourseDetailView(
                course: course,
                startTimeText: viewModel.startTimeText(for: course)
            )
        }
    }

    private func content(_ schedule: WeeklySchedule) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                weekHeader(schedule)

                if isCompact && !showsCompactWeekGrid {
                    compactContent(schedule)
                } else {
                    gridContent(schedule)
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
            .frame(maxWidth: horizontalSizeClass == .regular ? 900 : .infinity, alignment: .leading)
        }
        .background(DSColor.background.ignoresSafeArea())
        .refreshable {
            await viewModel.loadSchedule()
        }
    }

    private func gridContent(_ schedule: WeeklySchedule) -> some View {
        // Courses sharing a slot (common in the all-weeks view) are listed below the
        // grid instead of being drawn on top of each other.
        let layout = ScheduleWeeks.gridLayout(schedule)
        return VStack(alignment: .leading, spacing: DSSpacing.md) {
            ScheduleGridView(
                schedule: layout.placed,
                backgroundImage: backgroundImage,
                dayDateNumber: { viewModel.dayDateNumber(for: $0) },
                todayDayOfWeek: viewModel.todayHighlightDayOfWeek,
                onSelectCourse: { selectedCourse = $0 }
            )

            ScheduleStackedCourseList(
                courses: layout.stacked,
                onSelectCourse: { selectedCourse = $0 }
            )
        }
    }

    private func weekHeader(_ schedule: WeeklySchedule) -> some View {
        HStack(alignment: .bottom, spacing: DSSpacing.sm) {
            DSPageHeader(title: localizedString("schedule.title")) {
                HStack(spacing: 4) {
                    if viewModel.weekUnknown {
                        weekMenu(schedule)
                            .accessibilityIdentifier("schedule.weekMenu")
                    } else {
                        Text(String(format: localizedString("schedule.weekLabel"), schedule.weekIndex))
                            .monospacedDigit()
                    }
                    Text("·")
                    Text(schedule.termName)
                        .lineLimit(1)
                }
            }

            HStack(spacing: DSSpacing.xs) {
                Button {
                    Task { await viewModel.previousWeek() }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(viewModel.canGoToPreviousWeek ? DSColor.primary : DSColor.tertiaryText)
                        .frame(width: 40, height: 40)
                        .background(
                            DSColor.surface,
                            in: RoundedRectangle(cornerRadius: DSRadius.control, style: .continuous)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(DSPressableButtonStyle())
                .disabled(!viewModel.canGoToPreviousWeek)
                .accessibilityLabel(localizedString("schedule.previousWeek"))

                Button {
                    Task { await viewModel.nextWeek() }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DSColor.primary)
                        .frame(width: 40, height: 40)
                        .background(
                            DSColor.surface,
                            in: RoundedRectangle(cornerRadius: DSRadius.control, style: .continuous)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(DSPressableButtonStyle())
                .accessibilityLabel(localizedString("schedule.nextWeek"))
            }
            .padding(.bottom, 8)
        }
    }

    /// Week picker on the header caption, offered only while the server cannot tell
    /// the current week; "All Weeks" is its first entry.
    private func weekMenu(_ schedule: WeeklySchedule) -> some View {
        Menu {
            ForEach(viewModel.weekPickerOptions, id: \.self) { week in
                Button {
                    Task { await viewModel.selectWeek(week) }
                } label: {
                    if week == viewModel.selectedWeekIndex {
                        Label(ScheduleWeeks.optionTitle(week), systemImage: "checkmark")
                    } else {
                        Text(ScheduleWeeks.optionTitle(week))
                    }
                }
            }
        } label: {
            HStack(spacing: 2) {
                Text(ScheduleWeeks.headerTitle(weekIndex: schedule.weekIndex))
                    .monospacedDigit()
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(DSColor.subtitle)
        }
    }

    private func compactContent(_ schedule: WeeklySchedule) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            ScheduleDayStrip(
                days: sortedDays(schedule),
                selectedDay: viewModel.selectedDayOfWeek,
                dayDateNumber: { viewModel.dayDateNumber(for: $0) },
                hasCourses: { hasCourses($0, in: schedule) },
                showsBackgroundImage: backgroundImage != nil,
                onSelect: { viewModel.selectDay($0) }
            )

            selectedDaySection(schedule)
        }
        .background {
            if let backgroundImage {
                GeometryReader { proxy in
                    Image(uiImage: backgroundImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                        .overlay {
                            DSColor.surface.opacity(0.2)
                        }
                        .opacity(0.52)
                }
            }
        }
    }

    private func selectedDaySection(_ schedule: WeeklySchedule) -> some View {
        let day = schedule.days.first(where: { $0.dayOfWeek == viewModel.selectedDayOfWeek })
        let courses = SchedulePresentation.orderedCourses(viewModel.selectedDayCourses)
        let firstOfTodayID = viewModel.firstCourseIDOfToday(for: viewModel.selectedDayOfWeek)
        let highlightedID = viewModel.highlightedCourseID(for: viewModel.selectedDayOfWeek)
        let title = selectedDayTitle(day: day)
        let countDetail = courses.isEmpty
            ? nil
            : String(format: localizedString(courses.count == 1 ? "schedule.courseCount.one" : "schedule.courseCount"), courses.count)

        return VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSectionTitle(title: title, detail: countDetail)

            if courses.isEmpty {
                DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: DSSpacing.lg) {
                    Text(localizedString(viewModel.showsAllWeeks ? "localMode.noCoursesDay" : "schedule.noCourses"))
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(courses) { course in
                        ScheduleV4CourseRow(
                            course: course,
                            startTimeText: viewModel.startTimeText(for: course),
                            isFirstOfToday: course.id == firstOfTodayID,
                            isHighlighted: course.id == highlightedID,
                            usesTranslucentFill: backgroundImage != nil,
                            weeksText: viewModel.showsAllWeeks ? ScheduleWeeks.courseWeeksText(course) : nil,
                            onTap: { selectedCourse = course }
                        )
                    }
                }
            }

            if let tomorrow = viewModel.tomorrowSummary() {
                tomorrowFooterRow(count: tomorrow.count, firstStartTime: tomorrow.firstStartTime)
                    .padding(.top, DSSpacing.xs)
            }
        }
    }

    private func selectedDayTitle(day: CourseDaySection?) -> String {
        let dayLabel = day?.dayTitle ?? localizedString("schedule.todayCourses")
        if let dateText = viewModel.dayDateText(for: viewModel.selectedDayOfWeek) {
            return "\(dateText) · \(dayLabel)"
        }
        return viewModel.todayHighlightDayOfWeek == viewModel.selectedDayOfWeek
            ? localizedString("schedule.todayCourses")
            : dayLabel
    }

    private func tomorrowFooterRow(count: Int, firstStartTime: String?) -> some View {
        VStack(spacing: 0) {
            DSHairlineDivider()
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                Text(localizedString("schedule.tomorrow"))
                    .font(.subheadline)
                    .foregroundStyle(DSColor.subtitle)

                Text(String(
                    format: localizedString(count == 1 ? "schedule.courseCount.one" : "schedule.courseCount"),
                    count
                ))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(DSColor.title)

                Spacer(minLength: DSSpacing.xs)

                if let firstStartTime {
                    Text(String(format: localizedString("schedule.firstPeriodAt"), firstStartTime))
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(DSColor.subtitle)
                }
            }
            .padding(.vertical, 12)
            DSHairlineDivider()
        }
    }

    private func sortedDays(_ schedule: WeeklySchedule) -> [CourseDaySection] {
        schedule.days.sorted { $0.dayOfWeek < $1.dayOfWeek }
    }

    private func hasCourses(_ dayOfWeek: Int, in schedule: WeeklySchedule) -> Bool {
        schedule.days.first(where: { $0.dayOfWeek == dayOfWeek })?.courses.isEmpty == false
    }

    private func importBackground(from item: PhotosPickerItem?) async {
        guard let item else { return }
        defer { selectedBackgroundItem = nil }

        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data),
                  let storedImage = ScheduleBackgroundStore.save(image: image) else {
                return
            }
            backgroundImage = storedImage
        } catch {
            // Keep current state when background image loading fails
        }
    }

    private func clearBackground() {
        ScheduleBackgroundStore.clear()
        backgroundImage = nil
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        ScheduleView(viewModel: ScheduleViewModel(repository: MockScheduleRepository()))
    }
}
#endif
