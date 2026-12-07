import Foundation

struct ScheduleQueryResultDTO: Decodable {
    let scheduleList: [ScheduleEntryDTO]
    let week: Int?
}

struct ScheduleEntryDTO: Decodable {
    let id: String?
    let scheduleLength: Int?
    let scheduleName: String?
    let scheduleType: String?
    let scheduleLesson: String?
    let scheduleTeacher: String?
    let scheduleLocation: String?
    let colorCode: String?
    let position: Int?
    let row: Int?
    let column: Int?
    let minScheduleWeek: Int?
    let maxScheduleWeek: Int?
    let scheduleWeek: String?
    let isCustom: Bool?
}

struct SectionTimesDTO: Decodable {
    let version: String
    let effectiveFrom: String
    let reference: Bool
    let timeZone: String
    let defaultCampus: String
    let campuses: [CampusSectionTimesDTO]
}

struct CampusSectionTimesDTO: Decodable {
    let id: String
    let name: String
    let periods: [SectionPeriodTimeDTO]
}

struct SectionPeriodTimeDTO: Decodable {
    let number: Int
    let start: String
    let end: String
}
