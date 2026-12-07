import SwiftUI

/// Large knockout serif day numeral ("07") whose glyphs reveal Lingnan line art:
/// qilou all year and kapok from 1 Feb to 31 Mar inclusive.
struct DSKnockoutDate: View {
    let date: Date
    var calendar: Calendar = SchedulePresentation.campusCalendar
    var fontSize: CGFloat = 136

    private static let strokeRadius: CGFloat = 1.5
    private static let strokeOffsets: [CGSize] = {
        let radius = strokeRadius
        let diagonal = radius * 0.7071
        return [
            CGSize(width: radius, height: 0),
            CGSize(width: -radius, height: 0),
            CGSize(width: 0, height: radius),
            CGSize(width: 0, height: -radius),
            CGSize(width: diagonal, height: diagonal),
            CGSize(width: -diagonal, height: diagonal),
            CGSize(width: diagonal, height: -diagonal),
            CGSize(width: -diagonal, height: -diagonal)
        ]
    }()

    static func motif(
        for date: Date,
        calendar: Calendar = SchedulePresentation.campusCalendar
    ) -> DSMotif {
        DSSeason.knockoutDateMotif(for: date, calendar: calendar)
    }

    static func dayText(
        for date: Date,
        calendar: Calendar = SchedulePresentation.campusCalendar
    ) -> String {
        let day = calendar.component(.day, from: date)
        return String(format: "%02d", day)
    }

    var body: some View {
        let text = Self.dayText(for: date, calendar: calendar)
        let motif = Self.motif(for: date, calendar: calendar)

        ZStack {
            ForEach(Array(Self.strokeOffsets.enumerated()), id: \.offset) { _, offset in
                glyphText(text)
                    .foregroundStyle(DSColor.primary)
                    .offset(offset)
            }

            glyphText(text)
                .hidden()
                .overlay {
                    GeometryReader { proxy in
                        ZStack {
                            DSColor.knockoutFill
                            Image(motif.assetName)
                                .renderingMode(.template)
                                .resizable()
                                .scaledToFill()
                                .foregroundStyle(DSColor.primary)
                                .frame(width: proxy.size.width, height: proxy.size.height)
                        }
                        .clipped()
                    }
                }
                .mask {
                    glyphText(text)
                }
        }
        .padding(.vertical, -fontSize * 0.10)
        .padding(.horizontal, 2)
        .accessibilityHidden(true)
    }

    private func glyphText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: fontSize, weight: .black, design: .serif))
            .kerning(-fontSize * 0.045)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: true)
    }
}
