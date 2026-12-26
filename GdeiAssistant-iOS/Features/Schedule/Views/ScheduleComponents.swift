import SwiftUI

/// Previous and next week around the current one, under the page title.
struct ScheduleWeekStepper<Caption: View>: View {
    let canGoBack: Bool
    let canGoForward: Bool
    let onPrevious: () -> Void
    let onNext: () -> Void
    @ViewBuilder let caption: Caption

    var body: some View {
        HStack(spacing: 0) {
            step("chevron.left", label: "schedule.previousWeek", isEnabled: canGoBack, action: onPrevious)
                .padding(.leading, -12)
            caption
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(DSColor.title)
                .lineLimit(1)
            step("chevron.right", label: "schedule.nextWeek", isEnabled: canGoForward, action: onNext)
        }
    }

    private func step(
        _ systemImage: String,
        label: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isEnabled ? DSColor.primaryInk : DSColor.tertiaryText.opacity(0.5))
                .frame(width: 36, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(DSPressableButtonStyle())
        .disabled(!isEnabled)
        .accessibilityLabel(localizedString(label))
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
                    .foregroundStyle(selected ? DSColor.onPrimary.opacity(0.85) : DSColor.subtitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                if let number = dayDateNumber(day.dayOfWeek) {
                    Text("\(number)")
                        .font(DSTypography.keyNumberSerif(dayNumberSize))
                        .foregroundStyle(selected ? DSColor.onPrimary : DSColor.title)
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
                    ? DSColor.primary
                    : (showsBackgroundImage ? DSColor.surface.opacity(0.36) : Color.clear),
                in: DSRadius.controlShape
            )
        }
        .buttonStyle(DSPressableButtonStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("schedule.day.\(day.dayOfWeek)")
    }

    private func dotColor(selected: Bool, hasCourses: Bool) -> Color {
        guard hasCourses else { return .clear }
        return selected ? DSColor.onPrimary : DSColor.primary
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

/// Deterministic palette index from the course name.
func scheduleCoursePaletteIndex(for courseName: String) -> Int {
    courseName.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
}

/// Timetable row: section and start time beside a course block in the colour of its course.
struct ScheduleCourseRow: View {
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
                    .font(DSTypography.keyNumberSerif(sectionFontSize))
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
                .clipShape(DSRadius.controlShape)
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
