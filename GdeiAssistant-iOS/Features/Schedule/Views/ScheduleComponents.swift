import SwiftUI

/// Reference sizes from the approved design, mapped to native points and scaled
/// with the matching Dynamic Type curves.
struct ScheduleDesign: DynamicProperty {
    @ScaledMetric(relativeTo: .largeTitle) private var size28: CGFloat = 28
    @ScaledMetric(relativeTo: .title) private var size24: CGFloat = 24
    @ScaledMetric(relativeTo: .title2) private var size22: CGFloat = 22
    @ScaledMetric(relativeTo: .title3) private var size20: CGFloat = 20
    @ScaledMetric(relativeTo: .headline) private var size18: CGFloat = 18
    @ScaledMetric(relativeTo: .body) private var size16: CGFloat = 16
    @ScaledMetric(relativeTo: .subheadline) private var size15: CGFloat = 15
    @ScaledMetric(relativeTo: .footnote) private var size14: CGFloat = 14
    @ScaledMetric(relativeTo: .caption) private var size13: CGFloat = 13
    @ScaledMetric(relativeTo: .caption2) private var size12: CGFloat = 12
    @ScaledMetric(relativeTo: .body) private var innerIconSide: CGFloat = 28

    var primary: Color { DSColor.primary }
    var primarySoft: Color { DSColor.primarySoft }
    var onPrimary: Color { DSColor.onPrimary }

    var homeTitle: Font { .system(size: size28, weight: .semibold) }
    var homeTitleCompact: Font { .system(size: size24, weight: .semibold) }
    var sectionTitle: Font { .system(size: size22, weight: .semibold) }
    var sectionNumber: Font { .system(size: size20, weight: .semibold) }
    var courseName: Font { .system(size: size18, weight: .semibold) }
    var roomCode: Font { .system(size: size18, weight: .semibold) }
    var bodyText: Font { .system(size: size16) }
    var secondary: Font { .system(size: size15) }
    var gridCourseName: Font { .system(size: size15, weight: .semibold) }
    var gridCourseNameEnglish: Font { .system(size: size14, weight: .semibold) }
    var gridLocation: Font { .system(size: size13) }
    var label: Font { .system(size: size13, weight: .semibold) }
    var firstOfDay: Font { .system(size: size13, weight: .semibold) }
    var footnote: Font { .system(size: size12) }
    var smallText: Font { .system(size: size13) }
    var smallLabel: Font { .system(size: size13, weight: .medium) }

    var text1: Color { DSColor.title }
    var text2: Color { DSColor.subtitle }
    var surface: Color { DSColor.surface }
    var background: Color { DSColor.background }
    var iconSide: CGFloat { innerIconSide }
    var pageSpacing: CGFloat { GeneratedDesignTokens.pageSpacing }
    var cardRadius: CGFloat { GeneratedDesignTokens.cardRadius }

    init() {}
}

/// 20-tick teaching-week ruler. Past weeks are the accent blended with the line
/// color, the current week is solid accent, future weeks are line color.
struct WeekRulerView: View {
    let weekIndex: Int
    private var design = ScheduleDesign()

    /// Room for the largest label; scaled with the same curve as `design.footnote`.
    @ScaledMetric(relativeTo: .caption2) private var labelHeight: CGFloat = 16

    init(weekIndex: Int) {
        self.weekIndex = weekIndex
    }

    private var clampedWeek: Int {
        min(max(weekIndex, 1), SchedulePresentation.weekCount)
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(1...SchedulePresentation.weekCount, id: \.self) { week in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(tickColor(week))
                        .frame(maxWidth: .infinity)
                        .frame(height: 10)
                        .padding(.horizontal, 2)
                }
            }

            GeometryReader { proxy in
                ZStack(alignment: .topLeading) {
                    ForEach(SchedulePresentation.weekLabelWeeks, id: \.self) { week in
                        Text("\(week)")
                            .font(design.footnote)
                            .monospacedDigit()
                            .foregroundStyle(DSColor.tertiaryText)
                            .lineLimit(1)
                            .fixedSize()
                            .position(
                                x: proxy.size.width
                                    * (CGFloat(week) - 0.5)
                                    / CGFloat(SchedulePresentation.weekCount),
                                y: proxy.size.height / 2
                            )
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .frame(height: labelHeight)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(
            format: localizedString("schedule.weekRuler.accessibility"),
            clampedWeek
        ))
    }

    private func tickColor(_ week: Int) -> Color {
        if week == clampedWeek {
            return design.primary
        }
        if week < clampedWeek {
            return DSColor.mix(design.primary, with: DSColor.divider, ratio: 0.45)
        }
        return DSColor.divider
    }
}

/// Small building label above the large room code, with an optional emphasis
/// for the first class of the day.
struct RoomPlateView: View {
    let plate: RoomPlate
    var emphasized: Bool = false
    private var design = ScheduleDesign()

    init(plate: RoomPlate, emphasized: Bool = false) {
        self.plate = plate
        self.emphasized = emphasized
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(plate.label)
                .font(design.smallLabel)
                .foregroundStyle(emphasized ? design.primary : DSColor.subtitle)
                .lineLimit(1)
            Text(plate.code)
                .font(design.roomCode)
                .foregroundStyle(DSColor.title)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 3)
        .background(
            emphasized ? DSColor.surface : Color.clear,
            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(emphasized ? design.primary : DSColor.subtitle, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}

/// Section number plus the localized unit ("节" / "sec."), with an optional
/// "first today" caption.
struct CourseSectionView: View {
    let course: CourseItem
    var showsUnit: Bool = true
    var showsFirstOfDay: Bool = false
    private var design = ScheduleDesign()

    init(course: CourseItem, showsUnit: Bool = true, showsFirstOfDay: Bool = false) {
        self.course = course
        self.showsUnit = showsUnit
        self.showsFirstOfDay = showsFirstOfDay
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(SchedulePresentation.sectionLabel(
                    startSection: course.startSection,
                    endSection: course.endSection
                ))
                .font(design.sectionNumber)
                .monospacedDigit()
                .foregroundStyle(DSColor.title)

                if showsUnit {
                    Text(localizedString("schedule.section.unit"))
                        .font(design.secondary)
                        .foregroundStyle(DSColor.subtitle)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            if showsFirstOfDay {
                Text(localizedString("schedule.firstOfDay"))
                    .font(design.firstOfDay)
                    .foregroundStyle(design.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
        }
    }
}

/// One row of the home "today" list. Compact layouts use `72 | 1fr` with the
/// room plate below the course name; wide layouts use `88 | 1fr | auto`.
struct TodayCourseRow: View {
    enum Layout: Equatable {
        case compact
        case wide
    }

    let course: CourseItem
    let isFirstOfDay: Bool
    let highlightFirstOfDay: Bool
    var layout: Layout = .compact
    var onTap: (() -> Void)? = nil

    private var design = ScheduleDesign()

    /// Section column baseline widths. They scale with Dynamic Type so the
    /// section number and the "first today" caption always keep a gap to the
    /// course column instead of running into it.
    @ScaledMetric(relativeTo: .body) private var compactSectionWidth: CGFloat = 72
    @ScaledMetric(relativeTo: .body) private var wideSectionWidth: CGFloat = 88

    init(
        course: CourseItem,
        isFirstOfDay: Bool,
        highlightFirstOfDay: Bool,
        layout: Layout = .compact,
        onTap: (() -> Void)? = nil
    ) {
        self.course = course
        self.isFirstOfDay = isFirstOfDay
        self.highlightFirstOfDay = highlightFirstOfDay
        self.layout = layout
        self.onTap = onTap
    }

    private var plate: RoomPlate? {
        SchedulePresentation.roomPlate(
            location: course.location,
            roomFallback: localizedString("schedule.room.fallback")
        )
    }

    private var highlighted: Bool {
        highlightFirstOfDay && isFirstOfDay
    }

    var body: some View {
        Group {
            if let onTap {
                Button(action: onTap) { row }
                    .buttonStyle(DSPressableButtonStyle())
            } else {
                row
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var row: some View {
        HStack(alignment: .top, spacing: DSSpacing.xs) {
            CourseSectionView(
                course: course,
                showsUnit: true,
                showsFirstOfDay: highlighted
            )
            .frame(
                width: layout == .compact ? compactSectionWidth : wideSectionWidth,
                alignment: .leading
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(course.courseName)
                    .font(design.courseName)
                    .foregroundStyle(DSColor.title)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Text(course.teacherName)
                    .font(design.secondary)
                    .foregroundStyle(DSColor.subtitle)
                    .lineLimit(1)

                if layout == .compact, let plate {
                    RoomPlateView(plate: plate, emphasized: highlighted)
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if layout == .wide, let plate {
                RoomPlateView(plate: plate, emphasized: highlighted)
                    .padding(.leading, 12)
            }
        }
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            highlighted ? design.primarySoft : Color.clear,
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .contentShape(Rectangle())
    }
}

/// Seven-day strip used by the timetable on phone widths. Dates and the today
/// highlight are only rendered when the server's current week is known.
struct ScheduleDayStrip: View {
    let days: [CourseDaySection]
    let selectedDay: Int
    let dayDateNumber: (Int) -> Int?
    let hasCourses: (Int) -> Bool
    let showsBackgroundImage: Bool
    let onSelect: (Int) -> Void

    private var design = ScheduleDesign()
    @ScaledMetric(relativeTo: .headline) private var dayNumberSize: CGFloat = 17

    init(
        days: [CourseDaySection],
        selectedDay: Int,
        dayDateNumber: @escaping (Int) -> Int?,
        hasCourses: @escaping (Int) -> Bool,
        showsBackgroundImage: Bool = false,
        onSelect: @escaping (Int) -> Void
    ) {
        self.days = days
        self.selectedDay = selectedDay
        self.dayDateNumber = dayDateNumber
        self.hasCourses = hasCourses
        self.showsBackgroundImage = showsBackgroundImage
        self.onSelect = onSelect
    }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(days) { day in
                dayButton(day)
            }
        }
    }

    private func dayButton(_ day: CourseDaySection) -> some View {
        let selected = day.dayOfWeek == selectedDay
        return Button {
            onSelect(day.dayOfWeek)
        } label: {
            VStack(spacing: 3) {
                Text(shortWeekday(day.dayOfWeek))
                    .font(.caption)
                    .foregroundStyle(selected ? design.onPrimary.opacity(0.85) : DSColor.subtitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                if let number = dayDateNumber(day.dayOfWeek) {
                    Text("\(number)")
                        .font(DSTypography.keyNumberSerif(dayNumberSize, weight: .semibold))
                        .foregroundStyle(selected ? design.onPrimary : DSColor.title)
                        .lineLimit(1)
                }

                Circle()
                    .fill(dotColor(selected: selected, hasCourses: hasCourses(day.dayOfWeek)))
                    .frame(width: 4, height: 4)
                    .padding(.top, 1)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.vertical, 6)
            .background(
                selected
                    ? design.primary
                    : (showsBackgroundImage ? DSColor.surface.opacity(0.36) : Color.clear),
                in: RoundedRectangle(cornerRadius: DSRadius.field, style: .continuous)
            )
        }
        .buttonStyle(DSPressableButtonStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("schedule.day.\(day.dayOfWeek)")
    }

    private func dotColor(selected: Bool, hasCourses: Bool) -> Color {
        guard hasCourses else { return .clear }
        return selected ? design.onPrimary : design.primary
    }

    private func shortWeekday(_ dayOfWeek: Int) -> String {
        // Follow the app's selected language, not the system/UI locale.
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = AppLanguage.locale(for: UserPreferences.currentLocale)
        let symbols = calendar.shortWeekdaySymbols
        guard !symbols.isEmpty else { return "\(dayOfWeek)" }
        return symbols[(dayOfWeek % 7 + 7) % 7]
    }
}

/// Deterministic Lingnan course palette index from the course name.
func scheduleCoursePaletteIndex(for courseName: String) -> Int {
    courseName.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
}

/// v4 timeline course row: trailing-aligned serif section & optional start time
/// beside a tinted course block with a 3pt left stripe and optional kapok ring.
struct ScheduleV4CourseRow: View {
    let course: CourseItem
    let startTimeText: String?
    let isFirstOfToday: Bool
    let isHighlighted: Bool
    let usesTranslucentFill: Bool
    /// Week range shown under the metadata, e.g. in the all-weeks timetable.
    var weeksText: String? = nil
    let onTap: () -> Void

    @ScaledMetric(relativeTo: .subheadline) private var sectionFontSize: CGFloat = 15
    @ScaledMetric(relativeTo: .body) private var timeColumnWidth: CGFloat = 46

    private var palette: DSColor.CoursePalette {
        DSColor.coursePalette(for: scheduleCoursePaletteIndex(for: course.courseName))
    }

    private var metadataLine: String {
        [
            course.location.trimmingCharacters(in: .whitespacesAndNewlines),
            course.teacherName.trimmingCharacters(in: .whitespacesAndNewlines)
        ]
        .filter { !$0.isEmpty }
        .joined(separator: " · ")
    }

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .top, spacing: DSSpacing.sm) {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(SchedulePresentation.sectionLabel(
                        startSection: course.startSection,
                        endSection: course.endSection
                    ))
                    .font(DSTypography.keyNumberSerif(sectionFontSize, weight: .semibold))
                    .foregroundStyle(DSColor.title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                    if let startTimeText, !startTimeText.isEmpty {
                        Text(startTimeText)
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(DSColor.subtitle)
                            .lineLimit(1)
                    }
                }
                .frame(width: timeColumnWidth, alignment: .trailing)
                .padding(.top, 6)

                VStack(alignment: .leading, spacing: 3) {
                    if isFirstOfToday {
                        Text(localizedString("schedule.firstOfDay"))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                    }

                    Text(course.courseName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    if !metadataLine.isEmpty {
                        Text(metadataLine)
                            .font(.caption)
                            .foregroundStyle(palette.ink.opacity(0.85))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let weeksText, !weeksText.isEmpty {
                        Text(weeksText)
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(palette.ink.opacity(0.85))
                            .lineLimit(2)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(usesTranslucentFill ? palette.background.opacity(0.82) : palette.background)
                .overlay(alignment: .leading) {
                    palette.stripe.frame(width: 3)
                }
                .clipShape(RoundedRectangle(cornerRadius: DSRadius.control, style: .continuous))
                .padding(isHighlighted ? 2 : 0)
                .overlay {
                    if isHighlighted {
                        RoundedRectangle(cornerRadius: DSRadius.control + 2, style: .continuous)
                            .strokeBorder(DSColor.kapok, lineWidth: 1.5)
                    }
                }
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(DSPressableButtonStyle())
        .accessibilityElement(children: .combine)
    }
}
