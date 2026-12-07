import SwiftUI

struct HomeTodayCourseCard: View {
    let showsSkeleton: Bool
    let loadFailed: Bool
    let selection: HomeNextClassSelection
    let onOpenSchedule: () -> Void
    let onRetry: () -> Void

    @ScaledMetric(relativeTo: .title2) private var courseTitleSize: CGFloat = 24
    @ScaledMetric(relativeTo: .title3) private var emptyCourseTitleSize: CGFloat = 19

    var body: some View {
        DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 14) {
            if showsSkeleton {
                skeletonContent
            } else if loadFailed {
                DSErrorStateView(message: localizedString("schedule.loadFailed"), retryAction: onRetry)
                    .frame(maxWidth: .infinity, minHeight: 160)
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
                        eyebrow: localizedString("home.nextClassTitle"),
                        title: localizedString("home.coursesEndedTitle"),
                        titleAccessibilityIdentifier: "home.todayCourses.ended"
                    )
                case .noCourses:
                    statusContent(
                        eyebrow: localizedString("home.firstClassTitle"),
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
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(eyebrow)
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(DSColor.primary)

                    Text(primaryCourse.courseName)
                        .font(DSTypography.serif(courseTitleSize, weight: .semibold))
                        .foregroundStyle(DSColor.title)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(courseMetadataLine(for: primaryCourse))
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(DSColor.subtitle)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: DSSpacing.xs)

                if let plate = SchedulePresentation.roomPlate(
                    location: primaryCourse.location,
                    roomFallback: localizedString("schedule.room.fallback")
                ) {
                    DSRoomSeal(code: plate.code)
                        .padding(.top, 4)
                }
            }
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
        eyebrow: String,
        title: String,
        titleAccessibilityIdentifier: String
    ) -> some View {
        Button(action: onOpenSchedule) {
            HStack(alignment: .center, spacing: DSSpacing.sm) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(eyebrow)
                        .font(.footnote)
                        .foregroundStyle(DSColor.primary)

                    Text(title)
                        .font(DSTypography.serif(emptyCourseTitleSize, weight: .semibold))
                        .foregroundStyle(DSColor.title)
                        .accessibilityIdentifier(titleAccessibilityIdentifier)
                }

                Spacer(minLength: DSSpacing.xs)

                HStack(spacing: 3) {
                    Text(localizedString("home.scheduleAction"))
                        .font(.footnote)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(DSColor.primary)
            }
            .padding(.vertical, 4)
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
            course.location.trimmingCharacters(in: .whitespacesAndNewlines),
            course.teacherName.trimmingCharacters(in: .whitespacesAndNewlines),
            sectionText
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

                        Text("\(item.tag()) · \(item.meta())")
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

struct HomeServiceTile: View {
    let entry: HomeEntryConfig

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: entry.icon)
                .font(.title3.weight(.regular))
                .foregroundStyle(DSColor.primary)
                .frame(height: 24)
                .accessibilityHidden(true)

            Text(entry.title)
                .font(.footnote)
                .foregroundStyle(DSColor.title)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .background(
            DSColor.surface,
            in: RoundedRectangle(cornerRadius: DSRadius.tile, style: .continuous)
        )
        .contentShape(Rectangle())
    }
}

struct HomeServiceRow: View {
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

struct HomeAllFunctionsView<Destination: View>: View {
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
