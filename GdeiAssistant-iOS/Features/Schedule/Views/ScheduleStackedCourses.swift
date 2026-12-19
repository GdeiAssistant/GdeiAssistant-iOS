import SwiftUI

/// Courses that share a day and section with a block already drawn on the grid.
/// They are listed below the grid so none is hidden behind another block.
struct ScheduleStackedCourseList: View {
    let courses: [CourseItem]
    let onSelectCourse: (CourseItem) -> Void

    var body: some View {
        if !courses.isEmpty {
            VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                DSSectionTitle(title: localizedString("schedule.stackedTitle"))

                ForEach(courses) { course in
                    row(course)
                }
            }
        }
    }

    private func row(_ course: CourseItem) -> some View {
        let detail = [
            weekdayText(course.dayOfWeek),
            String(format: localizedString("schedule.sectionRange"), course.startSection, course.endSection),
            ScheduleWeeks.courseWeeksText(course),
            course.location.trimmingCharacters(in: .whitespacesAndNewlines)
        ]
        .filter { !$0.isEmpty }
        .joined(separator: " · ")

        return VStack(spacing: 0) {
            Button {
                onSelectCourse(course)
            } label: {
                DSHairlineRow(verticalPadding: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(course.courseName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(DSColor.title)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(detail)
                            .font(.footnote)
                            .monospacedDigit()
                            .foregroundStyle(DSColor.subtitle)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(DSPressableButtonStyle())
            .accessibilityElement(children: .combine)
            DSHairlineDivider()
        }
    }

    private func weekdayText(_ dayOfWeek: Int) -> String {
        switch dayOfWeek {
        case 1: return localizedString("schedule.weekday.mon")
        case 2: return localizedString("schedule.weekday.tue")
        case 3: return localizedString("schedule.weekday.wed")
        case 4: return localizedString("schedule.weekday.thu")
        case 5: return localizedString("schedule.weekday.fri")
        case 6: return localizedString("schedule.weekday.sat")
        case 7: return localizedString("schedule.weekday.sun")
        default: return ""
        }
    }
}
