#if DEBUG
import Foundation

extension MockSeedData {
    static let sectionTimes = SectionTimes(
        version: "2026.12.07",
        effectiveFrom: "2026-09-01",
        reference: true,
        timeZone: "Asia/Shanghai",
        defaultCampus: "haizhu",
        campuses: [
            CampusSectionTimes(
                id: "haizhu",
                name: "海珠校区",
                periods: [
                    SectionPeriodTime(number: 1, start: "08:30", end: "09:10"),
                    SectionPeriodTime(number: 2, start: "09:20", end: "10:00"),
                    SectionPeriodTime(number: 3, start: "10:20", end: "11:00"),
                    SectionPeriodTime(number: 4, start: "11:10", end: "11:50"),
                    SectionPeriodTime(number: 5, start: "14:30", end: "15:10"),
                    SectionPeriodTime(number: 6, start: "15:20", end: "16:00"),
                    SectionPeriodTime(number: 7, start: "16:10", end: "16:50"),
                    SectionPeriodTime(number: 8, start: "17:00", end: "17:40"),
                    SectionPeriodTime(number: 9, start: "19:00", end: "19:40"),
                    SectionPeriodTime(number: 10, start: "19:50", end: "20:30")
                ]
            ),
            CampusSectionTimes(
                id: "huadu",
                name: "花都校区",
                periods: [
                    SectionPeriodTime(number: 1, start: "08:30", end: "09:10"),
                    SectionPeriodTime(number: 2, start: "09:20", end: "10:00"),
                    SectionPeriodTime(number: 3, start: "10:20", end: "11:00"),
                    SectionPeriodTime(number: 4, start: "11:10", end: "11:50"),
                    SectionPeriodTime(number: 5, start: "14:00", end: "14:40"),
                    SectionPeriodTime(number: 6, start: "14:50", end: "15:30"),
                    SectionPeriodTime(number: 7, start: "15:40", end: "16:20"),
                    SectionPeriodTime(number: 8, start: "16:30", end: "17:10"),
                    SectionPeriodTime(number: 9, start: "19:00", end: "19:40"),
                    SectionPeriodTime(number: 10, start: "19:50", end: "20:30")
                ]
            )
        ]
    )
}
#endif
