import SwiftUI

/// Today over the old town: weekday, date and teaching week. The sky runs behind the status bar.
struct HomeHero: View {
    let date: Date
    let week: Int?
    let locale: Locale

    @ScaledMetric(relativeTo: .largeTitle) private var weekdaySize: CGFloat = 48

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(HomeViewModel.campusWeekdayDescription(on: date, locale: locale))
                .font(DSTypography.serif(weekdaySize))
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            HStack(spacing: 14) {
                Text(HomeViewModel.campusDayDescription(on: date, locale: locale))
                if let weekText {
                    Text(weekText)
                }
            }
            .font(.subheadline)
            .monospacedDigit()

            if let week {
                DSWeekRuler(week: week, weeks: SchedulePresentation.weekCount)
                    .frame(maxWidth: 190, alignment: .leading)
                    .padding(.top, 6)
            }
        }
        .foregroundStyle(DSColor.title)
        .padding(.horizontal, 22)
        .padding(.top, DSSpacing.lg)
        .padding(.bottom, DSLandscape.townHeight + DSSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { DSLandscape() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("home.todayHeader")
    }

    private var weekText: String? {
        week.map { String(format: localizedString("home.weekOfTotal"), $0, SchedulePresentation.weekCount) }
    }

    private var accessibilityText: String {
        [HomeViewModel.campusDateDescription(on: date, locale: locale), weekText]
            .compactMap { $0 }
            .joined(separator: ", ")
    }
}

/// The next class of today, or the reason why there is none.
struct HomeTodayCourseCard: View {
    let showsSkeleton: Bool
    let loadFailed: Bool
    let weekUnknown: Bool
    let selection: HomeNextClassSelection
    let onOpenSchedule: () -> Void
    let onRetry: () -> Void

    @ScaledMetric(relativeTo: .title2) private var courseTitleSize: CGFloat = 25

    var body: some View {
        DSNotchedCard {
            if showsSkeleton {
                skeletonContent
            } else if weekUnknown {
                // Not a fault: no retry. All weeks are listed on the timetable.
                statusContent(
                    title: localizedString("home.weekUnknown.title"),
                    message: localizedString("home.weekUnknown.message"),
                    titleAccessibilityIdentifier: "home.todayCourses.weekUnknown"
                )
            } else if loadFailed {
                DSErrorStateView(message: localizedString("schedule.loadFailed"), retryAction: onRetry)
                    .accessibilityIdentifier("home.todayCourses.failed")
            } else {
                switch selection {
                case .next(let course, let startTimeText, let remaining, _):
                    let eyebrow = startTimeText.map {
                        String(format: localizedString("home.nextClassWithTime"), $0)
                    } ?? localizedString("home.nextClassTitle")
                    courseContent(eyebrow: eyebrow, primaryCourse: course, remaining: remaining)
                case .fallbackFirst(let course, let remaining):
                    courseContent(
                        eyebrow: localizedString("home.firstClassTitle"),
                        primaryCourse: course,
                        remaining: remaining
                    )
                case .allEnded:
                    statusContent(
                        title: localizedString("home.coursesEndedTitle"),
                        titleAccessibilityIdentifier: "home.todayCourses.ended"
                    )
                case .noCourses:
                    statusContent(
                        title: localizedString("schedule.noCourses"),
                        titleAccessibilityIdentifier: "home.todayCourses.empty"
                    )
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.todayCourses")
    }

    private var skeletonContent: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(DSColor.divider)
                .frame(width: 96, height: 14)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(DSColor.divider)
                .frame(width: 200, height: 26)
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(DSColor.divider)
                .frame(width: 164, height: 14)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(localizedString("schedule.loading"))
        .accessibilityIdentifier("home.todayCourses.loading")
    }

    @ViewBuilder
    private func courseContent(eyebrow: String, primaryCourse: CourseItem, remaining: [CourseItem]) -> some View {
        Button(action: onOpenSchedule) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                    Text(eyebrow)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(DSColor.title)
                    Spacer(minLength: 0)
                    scheduleLink
                }

                // A long course name takes the whole line and the room moves below it.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                        courseName(primaryCourse).lineLimit(1)
                        Spacer(minLength: 0)
                        roomPlate(for: primaryCourse)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        courseName(primaryCourse)
                        roomPlate(for: primaryCourse)
                    }
                }
                .padding(.top, 4)

                Text(courseMetadataLine(for: primaryCourse))
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(DSColor.subtitle)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(DSPressableButtonStyle())
        .accessibilityIdentifier("home.todayCourses.schedule")

        if !remaining.isEmpty {
            DSHairlineDivider(thickness: 1, color: DSColor.divider)
                .padding(.top, 12)
                .padding(.bottom, 10)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(remaining.enumerated()), id: \.element.id) { index, course in
                    Button(action: onOpenSchedule) {
                        remainingCourseRow(course, showsLabel: index == 0)
                    }
                    .buttonStyle(DSPressableButtonStyle())
                    .accessibilityIdentifier("home.todayCourses.course.\(course.id)")
                }
            }
        }
    }

    private var scheduleLink: some View {
        Text(localizedString("home.scheduleAction"))
            .font(.subheadline)
            .foregroundStyle(DSColor.primaryInk)
    }

    private func courseName(_ course: CourseItem) -> some View {
        Text(course.courseName)
            .font(DSTypography.serif(courseTitleSize))
            .foregroundStyle(DSColor.title)
    }

    @ViewBuilder
    private func roomPlate(for course: CourseItem) -> some View {
        if let plate = SchedulePresentation.roomPlate(
            location: course.location,
            roomFallback: localizedString("schedule.room.fallback")
        ) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(plate.label)
                    .font(.subheadline)
                    .foregroundStyle(DSColor.subtitle)
                Text(plate.code)
                    .font(DSTypography.keyNumberSerif(courseTitleSize))
                    .foregroundStyle(DSColor.kapok)
            }
            .lineLimit(1)
        }
    }

    private func remainingCourseRow(_ course: CourseItem, showsLabel: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
            if showsLabel {
                Text(localizedString("home.remainingCourses"))
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)
                    .fixedSize(horizontal: true, vertical: false)
            }

            Text(remainingCourseTitle(for: course))
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(DSColor.title)
                .lineLimit(1)

            Spacer(minLength: 6)

            let location = course.location.trimmingCharacters(in: .whitespacesAndNewlines)
            if !location.isEmpty {
                Text(location)
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func statusContent(
        title: String,
        message: String? = nil,
        titleAccessibilityIdentifier: String
    ) -> some View {
        Button(action: onOpenSchedule) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DSColor.title)
                        .accessibilityIdentifier(titleAccessibilityIdentifier)
                    Spacer(minLength: 0)
                    scheduleLink
                }

                if let message {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(DSPressableButtonStyle())
        .accessibilityIdentifier("home.todayCourses.schedule")
    }

    private func courseMetadataLine(for course: CourseItem) -> String {
        let sectionRange = SchedulePresentation.sectionLabel(
            startSection: course.startSection,
            endSection: course.endSection
        )
        let sectionText = String(format: localizedString("home.firstClass.section"), sectionRange)
        return [
            sectionText,
            course.teacherName.trimmingCharacters(in: .whitespacesAndNewlines)
        ]
        .filter { !$0.isEmpty }
        .joined(separator: " · ")
    }

    private func remainingCourseTitle(for course: CourseItem) -> String {
        let sectionRange = SchedulePresentation.sectionLabel(
            startSection: course.startSection,
            endSection: course.endSection
        )
        let sectionText = String(format: localizedString("home.remainingCourses.section"), sectionRange)
        return "\(sectionText) \(course.courseName)"
    }
}

struct HomeChecklistSection: View {
    let isLoading: Bool
    let items: [HomeChecklistItem]
    let onSelect: (HomeChecklistRoute) -> Void

    var body: some View {
        let countDetail = (!isLoading && !items.isEmpty)
            ? HomeChecklist.countText(for: items.count)
            : nil

        VStack(alignment: .leading, spacing: 6) {
            DSSectionTitle(
                title: localizedString("home.todoTitle"),
                detail: countDetail
            )

            if isLoading {
                skeletonRows
            } else {
                DSHairlineList(items, showsBottomDivider: true) { item in
                    checklistRow(item)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.checklist")
    }

    private var skeletonRows: some View {
        VStack(spacing: 0) {
            ForEach(0..<2, id: \.self) { _ in
                DSHairlineRow(verticalPadding: 12) {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(DSColor.divider)
                            .frame(width: 8, height: 8)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(DSColor.divider)
                            .frame(height: 16)
                    }
                }
                DSHairlineDivider(thickness: 1, color: DSColor.divider)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(localizedString("home.todoLoading"))
        .accessibilityIdentifier("home.checklist.loading")
    }

    private func checklistRow(_ item: HomeChecklistItem) -> some View {
        Button {
            onSelect(item.route)
        } label: {
            DSHairlineRow(verticalPadding: 11) {
                HStack(alignment: .center, spacing: 12) {
                    Circle()
                        .fill(dotColor(for: item.dotStatus))
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title())
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(DSColor.title)

                        Text(item.meta())
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(DSColor.subtitle)
                    }

                    Spacer(minLength: DSSpacing.xs)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DSColor.subtitle)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(DSPressableButtonStyle())
        .accessibilityIdentifier("home.todo.\(item.id)")
    }

    private func dotColor(for status: HomeChecklistDotStatus) -> Color {
        switch status {
        case .kapok: return DSColor.kapok
        case .amber: return DSColor.warning
        case .jade: return DSColor.primary
        }
    }
}

/// Every campus feature, once: a search field over groups of plain line icons and names.
struct HomeDirectory: View {
    let sections: [HomeEntrySection]
    @Binding var searchText: String
    let onSelect: (AppDestination) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @ScaledMetric(relativeTo: .title2) private var titleSize: CGFloat = 25

    private var columnCount: Int {
        dynamicTypeSize.isAccessibilitySize ? 1 : (horizontalSizeClass == .regular ? 4 : 2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            Text(localizedString("home.allFunctions"))
                .font(DSTypography.serif(titleSize))
                .foregroundStyle(DSColor.title)
                .accessibilityAddTraits(.isHeader)

            DSSearchField(
                placeholder: localizedString("home.allFunctions.searchPlaceholder"),
                text: $searchText,
                accessibilityIdentifier: "home.search"
            )

            if sections.isEmpty {
                DSEmptyStateView(
                    title: String(format: localizedString("home.allFunctions.emptyTitle"), searchText),
                    message: localizedString("home.allFunctions.emptyMessage")
                )
            } else {
                ForEach(sections) { section in
                    VStack(alignment: .leading, spacing: 2) {
                        DSSectionTitle(title: section.section.title)
                            .accessibilityIdentifier("home.section.\(section.section.rawValue)")

                        ForEach(rows(of: section.entries), id: \.first?.id) { row in
                            HStack(spacing: DSSpacing.sm) {
                                ForEach(row) { entry in
                                    entryButton(entry)
                                }
                                ForEach(row.count..<max(columnCount, row.count), id: \.self) { _ in
                                    Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                                }
                            }
                        }
                    }
                    .padding(.top, 4)
                }
            }
        }
    }

    private func rows(of entries: [HomeEntryConfig]) -> [[HomeEntryConfig]] {
        stride(from: 0, to: entries.count, by: columnCount).map { start in
            Array(entries[start..<min(start + columnCount, entries.count)])
        }
    }

    private func entryButton(_ entry: HomeEntryConfig) -> some View {
        Button {
            onSelect(entry.destination)
        } label: {
            HStack(spacing: DSSpacing.sm) {
                Image(systemName: entry.icon)
                    .font(.title3)
                    .foregroundStyle(DSColor.primary)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                Text(entry.title)
                    .font(.callout)
                    .foregroundStyle(DSColor.title)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(DSPressableButtonStyle())
        .accessibilityIdentifier("home.entry.\(entry.destination.featureID)")
    }
}
