import SwiftUI

/// Local-mode home: the timetable saved on this device, with no account or community features.
struct LocalHomeView: View {
    @ObservedObject var localMode: LocalModeRepository
    let onReimport: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var pickedWeek: Int?
    @State private var pickedDay: Int?
    @State private var showsWeekGrid = false
    @State private var confirmsDelete = false
    @State private var deleteFailed = false
    @State private var selectedCourse: CourseItem?

    private var isCompact: Bool {
        horizontalSizeClass != .regular
    }

    var body: some View {
        NavigationStack {
            Group {
                if let table = localMode.timetable, let model = LocalHomeModel(table: table, pickedWeek: pickedWeek) {
                    content(model)
                } else {
                    DSScrollPage {
                        DSLoadingView()
                    }
                }
            }
            .dsPage(title: localizedString("localMode.title"), scene: .timetable)
            .toolbar {
                if isCompact && gridFits {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(localizedString(showsWeekGrid ? "schedule.dayView" : "schedule.weekView")) {
                            showsWeekGrid.toggle()
                        }
                        .foregroundStyle(DSColor.primary)
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    menu
                }
            }
        }
        .alert(localizedString("localMode.deleteTitle"), isPresented: $confirmsDelete) {
            Button(localizedString("common.cancel"), role: .cancel) {}
            Button(localizedString("common.delete"), role: .destructive) {
                deleteTimetable()
            }
        } message: {
            Text(localizedString("localMode.deleteBody"))
        }
        .alert(localizedString("common.notice"), isPresented: $deleteFailed) {
            Button(localizedString("common.understood"), role: .cancel) {}
        } message: {
            Text(localizedString("localMode.deleteFailed"))
        }
        .sheet(item: $selectedCourse) { course in
            ScheduleCourseDetailView(
                course: course,
                startTimeText: SectionTimesSelection.startTimeText(for: course, in: currentSectionTimes)
            )
        }
    }

    private var currentModel: LocalHomeModel? {
        guard let table = localMode.timetable else { return nil }
        return LocalHomeModel(table: table, pickedWeek: pickedWeek)
    }

    private var currentSectionTimes: SectionTimes? {
        currentModel?.schedule.sectionTimes
    }

    private var gridFits: Bool {
        currentModel.map { ImportPresentation.gridFits(totalSections: $0.schedule.totalSections) } ?? false
    }

    private func showsGrid(_ model: LocalHomeModel) -> Bool {
        ImportPresentation.gridFits(totalSections: model.schedule.totalSections) && (!isCompact || showsWeekGrid)
    }

    private var menu: some View {
        Menu {
            Button {
                onReimport()
            } label: {
                Label(localizedString("localMode.reimport"), systemImage: "square.and.arrow.down")
            }

            Button {
                localMode.leave()
            } label: {
                Label(localizedString("localMode.signIn"), systemImage: "person.crop.circle")
            }

            Button(role: .destructive) {
                confirmsDelete = true
            } label: {
                Label(localizedString("localMode.delete"), systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel(localizedString("common.more"))
    }

    private func content(_ model: LocalHomeModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                header(model)
                LocalSourceCard(table: model.table)

                if model.schedule.comboSchedule?.publicSchedules.isEmpty == false {
                    LocalNote(text: localizedString("scheduleImport.warning.combo"))
                }

                if showsGrid(model) {
                    ScheduleGridView(
                        schedule: model.schedule.grid,
                        backgroundImage: nil,
                        dayDateNumber: { model.dayNumber(for: $0) },
                        todayDayOfWeek: model.todayDayOfWeek,
                        onSelectCourse: { selectedCourse = $0 }
                    )
                } else {
                    dayContent(model)
                }

                LocalCourseList(
                    title: localizedString("localMode.customTitle"),
                    courses: model.schedule.customTimes
                )
                LocalCourseList(
                    title: localizedString("localMode.outsideTitle"),
                    courses: model.schedule.outsideGrid
                )
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
            .frame(maxWidth: isCompact ? .infinity : 900, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private func header(_ model: LocalHomeModel) -> some View {
        DSPageHeader {
            ScheduleWeekStepper(
                canGoBack: model.week > 1,
                canGoForward: model.week < model.schedule.maxWeeks,
                onPrevious: {
                    pickedWeek = ImportPresentation.clampWeek(model.week - 1, maxWeeks: model.schedule.maxWeeks)
                },
                onNext: {
                    pickedWeek = ImportPresentation.clampWeek(model.week + 1, maxWeeks: model.schedule.maxWeeks)
                },
                caption: { Text(weekCaption(model)) }
            )
        }
    }

    private func weekCaption(_ model: LocalHomeModel) -> String {
        let week = String(format: localizedString("schedule.weekLabel"), model.week)
        return model.isCurrentWeek ? "\(week) · \(localizedString("localMode.currentWeek"))" : week
    }

    private func dayContent(_ model: LocalHomeModel) -> some View {
        let selectedDay = pickedDay ?? SchedulePresentation.weekdayIndex(for: Date())
        let courses = model.courses(on: selectedDay)
        return VStack(alignment: .leading, spacing: DSSpacing.md) {
            ScheduleDayStrip(
                days: model.schedule.grid.days,
                selectedDay: selectedDay,
                dayDateNumber: { model.dayNumber(for: $0) },
                hasCourses: { !model.courses(on: $0).isEmpty },
                onSelect: { pickedDay = $0 }
            )

            if courses.isEmpty {
                DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: DSSpacing.lg) {
                    Text(localizedString("localMode.noCoursesDay"))
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(courses) { course in
                        ScheduleCourseRow(
                            course: course,
                            startTimeText: SectionTimesSelection.startTimeText(for: course, in: model.schedule.sectionTimes),
                            isFirstOfToday: false,
                            isHighlighted: false,
                            usesTranslucentFill: false,
                            onTap: { selectedCourse = course }
                        )
                    }
                }
            }
        }
    }

    private func deleteTimetable() {
        Task {
            do {
                try await localMode.delete()
            } catch {
                deleteFailed = true
            }
        }
    }
}
