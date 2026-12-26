import SwiftUI
import UIKit

struct ScheduleGridView: View {
    let schedule: WeeklySchedule
    let backgroundImage: UIImage?
    let dayDateNumber: (Int) -> Int?
    let todayDayOfWeek: Int?
    let onSelectCourse: (CourseItem) -> Void

    @ScaledMetric(relativeTo: .caption2) private var cellHeight: CGFloat = 38

    private let timeColumnWidth: CGFloat = 26
    private let headerHeight: CGFloat = 46
    private let blockInset: CGFloat = 3
    private let sectionCount = 10
    private let gridCornerRadius: CGFloat = DSRadius.control

    var body: some View {
        GeometryReader { proxy in
            let dayCount = CGFloat(max(schedule.days.count, 1))
            let availableWidth = max(proxy.size.width - timeColumnWidth, 0)
            let dayColumnWidth = availableWidth / dayCount
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Color.clear
                        .frame(width: timeColumnWidth, height: headerHeight)

                    ForEach(schedule.days) { day in
                        VStack(spacing: 2) {
                            Text(day.dayTitle)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(isToday(day.dayOfWeek) ? DSColor.onPrimary.opacity(0.85) : DSColor.subtitle)
                            if let number = dayDateNumber(day.dayOfWeek) {
                                Text("\(number)")
                                    .font(DSTypography.keyNumberSerif(13))
                                    .foregroundStyle(isToday(day.dayOfWeek) ? DSColor.onPrimary : DSColor.title)
                            }
                        }
                        .frame(width: dayColumnWidth, height: headerHeight)
                        .background(
                            isToday(day.dayOfWeek) ? DSColor.primary : Color.clear,
                            in: DSRadius.controlShape
                        )
                        .accessibilityElement(children: .combine)
                    }
                }

                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        ForEach(1...sectionCount, id: \.self) { section in
                            Text("\(section)")
                                .font(.caption2.weight(.medium).monospacedDigit())
                                .foregroundStyle(DSColor.subtitle)
                                .frame(width: timeColumnWidth, height: cellHeight)
                                .overlay(alignment: .bottom) {
                                    DSHairlineDivider()
                                }
                        }
                    }

                    ZStack(alignment: .topLeading) {
                        if let backgroundImage {
                            Image(uiImage: backgroundImage)
                                .resizable()
                                .scaledToFill()
                                .frame(width: dayColumnWidth * CGFloat(schedule.days.count), height: totalHeight)
                                .clipped()
                                .overlay {
                                    DSColor.surface.opacity(0.2)
                                }
                                .opacity(0.52)
                        }

                        HStack(spacing: 0) {
                            ForEach(schedule.days) { day in
                                dayColumn(day, dayColumnWidth: dayColumnWidth)
                            }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: gridCornerRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: gridCornerRadius, style: .continuous)
                            .strokeBorder(DSColor.border, lineWidth: 1)
                    }
                }
            }
        }
        .frame(height: totalHeight + headerHeight)
    }

    private var totalHeight: CGFloat {
        CGFloat(sectionCount) * cellHeight
    }

    private func dayColumn(_ day: CourseDaySection, dayColumnWidth: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(1...sectionCount, id: \.self) { _ in
                    Rectangle()
                        .fill(backgroundFillColor(for: day.dayOfWeek))
                        .frame(width: dayColumnWidth, height: cellHeight)
                        .overlay(
                            Rectangle().stroke(DSColor.divider, lineWidth: 0.5)
                        )
                }
            }

            ForEach(day.courses) { course in
                ScheduleCourseBlock(
                    course: course,
                    width: max(dayColumnWidth - (blockInset * 2), 0),
                    cellHeight: cellHeight,
                    onTap: { onSelectCourse(course) }
                )
                .offset(
                    x: blockInset,
                    y: CGFloat(max(course.startSection - 1, 0)) * cellHeight + blockInset
                )
            }
        }
        .frame(width: dayColumnWidth, height: totalHeight)
    }

    private func backgroundFillColor(for dayOfWeek: Int) -> Color {
        if backgroundImage != nil {
            return isToday(dayOfWeek)
                ? DSColor.primarySoft.opacity(0.7)
                : DSColor.surface.opacity(0.36)
        }

        return isToday(dayOfWeek)
            ? DSColor.primarySoft.opacity(0.45)
            : DSColor.surface
    }

    private func isToday(_ dayOfWeek: Int) -> Bool {
        todayDayOfWeek == dayOfWeek
    }
}

private struct ScheduleCourseBlock: View {
    let course: CourseItem
    let width: CGFloat
    let cellHeight: CGFloat
    let onTap: () -> Void

    @ScaledMetric(relativeTo: .caption2) private var nameSize: CGFloat = 14
    @ScaledMetric(relativeTo: .caption2) private var englishNameSize: CGFloat = 13
    @ScaledMetric(relativeTo: .caption2) private var locationSize: CGFloat = 12

    private var palette: DSColor.CoursePalette {
        DSColor.coursePalette(for: scheduleCoursePaletteIndex(for: course.courseName))
    }

    private var isEnglish: Bool {
        AppLanguage.locale(for: UserPreferences.currentLocale)
            .identifier
            .lowercased()
            .hasPrefix("en")
    }

    private var isSingleSection: Bool {
        course.endSection <= course.startSection
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 2) {
                Text(course.courseName)
                    .font(.system(size: isEnglish ? englishNameSize : nameSize, weight: .semibold))
                    .foregroundStyle(palette.ink)
                    .lineLimit(isSingleSection ? 1 : 3)
                    .minimumScaleFactor(0.8)

                if !isSingleSection {
                    Text(course.location)
                        .font(.system(size: locationSize))
                        .foregroundStyle(palette.ink.opacity(0.85))
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, isSingleSection ? 3 : 6)
            .frame(width: width, height: height, alignment: .topLeading)
            .background(palette.background)
            .overlay(alignment: .leading) {
                palette.stripe.frame(width: 3)
            }
            .clipShape(DSRadius.controlShape)
        }
        .buttonStyle(DSPressableButtonStyle())
        .accessibilityLabel(course.location.isEmpty ? course.courseName : "\(course.courseName), \(course.location)")
    }

    private var height: CGFloat {
        CGFloat(max(course.endSection - course.startSection + 1, 1)) * cellHeight - 6
    }
}

struct ScheduleCourseDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let course: CourseItem
    var startTimeText: String? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: DSSpacing.md, spacing: 4) {
                        HStack(alignment: .top, spacing: DSSpacing.sm) {
                            Text(course.courseName)
                                .font(DSTypography.title2Serif)
                                .foregroundStyle(DSColor.title)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: DSSpacing.xs)

                            if let plate = SchedulePresentation.roomPlate(
                                location: course.location,
                                roomFallback: localizedString("schedule.room.fallback")
                            ) {
                                Text(plate.code)
                                    .font(DSTypography.title3Serif)
                                    .foregroundStyle(DSColor.kapok)
                            }
                        }

                        if let startTimeText {
                            Text(startTimeText)
                                .font(.footnote)
                                .monospacedDigit()
                                .foregroundStyle(DSColor.primary)
                        }
                    }

                    VStack(spacing: 0) {
                        detailRow(localizedString("schedule.course"), course.courseName)
                        detailRow(localizedString("schedule.teacher"), course.teacherName)
                        detailRow(localizedString("schedule.location"), course.location)
                        detailRow(
                            localizedString("schedule.section"),
                            String(format: localizedString("schedule.sectionRange"), course.startSection, course.endSection)
                        )
                        detailRow(localizedString("schedule.dayOfWeek"), weekdayText(course.dayOfWeek))
                        detailRow(
                            localizedString("schedule.weeks"),
                            course.weekIndices.isEmpty
                                ? localizedString("schedule.allWeeks")
                                : course.weekIndices.map(String.init).joined(separator: "\u{3001}")
                        )
                    }
                }
                .padding(.horizontal, DSSpacing.lg)
                .padding(.vertical, DSSpacing.md)
            }
            .background(DSColor.background.ignoresSafeArea())
            .navigationTitle(localizedString("schedule.courseDetail"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(localizedString("schedule.close")) {
                        dismiss()
                    }
                }
            }
        }
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            DSHairlineRow(verticalPadding: 12) {
                HStack(alignment: .top, spacing: DSSpacing.sm) {
                    Text(title)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .frame(width: 84, alignment: .leading)
                    Text(value)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.title)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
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
        default: return localizedString("schedule.weekday.unknown")
        }
    }
}

enum ScheduleBackgroundStore {
    private static let fileName = "schedule_background.jpg"
    private static let directoryName = "Schedule"

    static func loadImage() -> UIImage? {
        guard let url = fileURL(),
              FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let image = UIImage(data: data) else {
            return nil
        }
        return image
    }

    @discardableResult
    static func save(image: UIImage) -> UIImage? {
        guard let url = fileURL() else { return nil }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let preparedImage = image.preparedScheduleBackgroundImage()
            guard let data = preparedImage.jpegData(compressionQuality: 0.82) else {
                return nil
            }
            try data.write(to: url, options: .atomic)
            return UIImage(data: data)
        } catch {
            return nil
        }
    }

    static func clear() {
        guard let url = fileURL() else { return }
        try? FileManager.default.removeItem(at: url)
    }

    private static func fileURL() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent(directoryName, isDirectory: true)
            .appendingPathComponent(fileName)
    }
}

private extension UIImage {
    func normalizedImage() -> UIImage {
        guard imageOrientation != .up else { return self }
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }

    func preparedScheduleBackgroundImage(maxDimension: CGFloat = 1600) -> UIImage {
        let normalized = normalizedImage()
        let longestSide = max(normalized.size.width, normalized.size.height)
        guard longestSide > maxDimension else { return normalized }

        let scale = maxDimension / longestSide
        let scaledSize = CGSize(
            width: normalized.size.width * scale,
            height: normalized.size.height * scale
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = true

        return UIGraphicsImageRenderer(size: scaledSize, format: format).image { _ in
            normalized.draw(in: CGRect(origin: .zero, size: scaledSize))
        }
    }
}
