import Foundation

nonisolated struct ImportedCourse: Codable, Equatable, Sendable {
    let name, teacher, position: String
    let day: Int
    let weeks: [Int]
    let startSection, endSection: Int?
    let isCustomTime: Bool
    let customStartTime, customEndTime: String?
    let credit: Float?
}

nonisolated struct ImportSlot: Codable, Equatable, Sendable {
    let number: Int
    let startTime, endTime: String
}

nonisolated struct CourseConfig: Codable, Equatable, Sendable {
    let semesterStartDate: String?
    let dateSpecified: Bool
    let semesterTotalWeeks, defaultClassDuration, defaultBreakDuration, firstDayOfWeek: Int
}

nonisolated struct PublicSchedule: Codable, Equatable, Sendable {
    let name, startDate, endDate: String
    let defaultClassDuration, defaultBreakDuration: Int
    let timeSlots: [ImportSlot]
}

nonisolated struct ComboSchedule: Codable, Equatable, Sendable {
    let name: String?
    let publicSchedules: [PublicSchedule]
}

nonisolated struct ImportSession: Codable, Equatable, Sendable {
    var courses: [ImportedCourse] = []
    var timeSlots: [ImportSlot] = []
    var config: CourseConfig?
    var comboSchedule: ComboSchedule?
    var completed = false
}

nonisolated enum ImportParser {
    private static func time(_ from: String, _ to: String) throws {
        let clock = #"([01][0-9]|2[0-3]):[0-5][0-9]"#
        try requireImport(importMatches(from, clock) && importMatches(to, clock) && from < to, .invalidTime)
    }

    private static func date(_ text: String) throws -> String {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard importMatches(text, "[0-9]{4}-[0-9]{2}-[0-9]{2}"), parts.count == 3,
              (1...12).contains(parts[1]) else { throw ImportFailure.invalidConfig }
        let year = parts[0]
        let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
        let days = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        try requireImport((1...days[parts[1] - 1]).contains(parts[2]), .invalidConfig)
        return text
    }

    static func courses(_ data: ImportJSON) throws -> [ImportedCourse] {
        try data.array(2048).map { item in
            let fields = try item.fields()
            let name = try (fields["name"] ?? .null).text()
            let day = try (fields["day"] ?? .null).integer()
            let weeks = try (fields["weeks"] ?? .null).array(128).map { try $0.integer() }
            try requireImport(!name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                (1...7).contains(day) && !weeks.isEmpty && weeks.allSatisfy { $0 > 0 }, .invalidCourse)
            guard case let .bool(custom) = fields["isCustomTime"] ?? .bool(false)
            else { throw ImportFailure.invalidCourse }
            var start, end: Int?
            var from, to: String?
            if custom {
                let first = try (fields["customStartTime"] ?? .null).text()
                let last = try (fields["customEndTime"] ?? .null).text()
                try time(first, last)
                from = first
                to = last
            } else {
                let first = try (fields["startSection"] ?? .null).integer()
                let last = try (fields["endSection"] ?? .null).integer()
                try requireImport(first > 0 && last >= first, .invalidCourse)
                start = first
                end = last
            }
            let credit: Float?
            switch fields["credit"] ?? .null {
            case .null: credit = nil
            case .number(let raw):
                guard let value = Float(raw), value.isFinite else { throw ImportFailure.invalidCourse }
                credit = value
            default: throw ImportFailure.invalidCourse
            }
            return try ImportedCourse(name: name, teacher: (fields["teacher"] ?? .null).text(),
                position: (fields["position"] ?? .null).text(), day: day, weeks: weeks,
                startSection: start, endSection: end, isCustomTime: custom,
                customStartTime: from, customEndTime: to, credit: credit)
        }
    }

    static func slots(_ data: ImportJSON, base: [ImportSlot] = []) throws -> [ImportSlot] {
        var overrides: [Int: ImportSlot] = [:]
        for item in try data.array(64) {
            let fields = try item.fields()
            let n = try (fields["number"] ?? .null).integer()
            try requireImport(n > 0 && overrides[n] == nil, .invalidSlots)
            let start = try (fields["startTime"] ?? .null).text()
            let end = try (fields["endTime"] ?? .null).text()
            try time(start, end)
            overrides[n] = ImportSlot(number: n, startTime: start, endTime: end)
        }
        let merged = base.isEmpty ? overrides.values.sorted { $0.number < $1.number }
            : base.map { overrides[$0.number] ?? $0 }
        try requireImport(!merged.isEmpty, .invalidSlots)
        for (index, slot) in merged.enumerated() {
            try requireImport(slot.number == index + 1, .invalidSlots)
            if index > 0 { try requireImport(merged[index - 1].endTime <= slot.startTime, .invalidSlots) }
        }
        return merged
    }

    private static func durations(_ fields: [String: ImportJSON]) throws -> (Int, Int) {
        let duration = try fields["defaultClassDuration"]?.integer() ?? 45
        let pause = try fields["defaultBreakDuration"]?.integer() ?? 10
        try requireImport(duration > 0 && pause >= 0, .invalidConfig)
        return (duration, pause)
    }

    static func config(_ data: ImportJSON, previous: CourseConfig? = nil) throws -> CourseConfig {
        let fields = try data.fields()
        var start = previous?.semesterStartDate
        if let value = fields["semesterStartDate"] { start = try value.optionalText().map(date) }
        let weeks = try fields["semesterTotalWeeks"]?.integer() ?? 20
        let day = try fields["firstDayOfWeek"]?.integer() ?? 1
        try requireImport(weeks > 0 && (1...7).contains(day), .invalidConfig)
        let (duration, pause) = try durations(fields)
        return CourseConfig(semesterStartDate: start,
            dateSpecified: fields["semesterStartDate"] != nil || previous?.dateSpecified == true,
            semesterTotalWeeks: weeks, defaultClassDuration: duration, defaultBreakDuration: pause, firstDayOfWeek: day)
    }

    static func combo(_ data: ImportJSON, base: [ImportSlot]) throws -> ComboSchedule {
        try requireImport(!base.isEmpty, .missingBase)
        let fields = try data.fields()
        let templates = try (fields["publicSchedules"] ?? .null).array(32).map { item -> PublicSchedule in
            let entry = try item.fields()
            let name = try (entry["name"] ?? .null).text()
            let start = try date((entry["startDate"] ?? .null).text())
            let end = try date((entry["endDate"] ?? .null).text())
            try requireImport(!name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && start <= end, .invalidCombo)
            let (duration, pause) = try durations(entry)
            return try PublicSchedule(name: name, startDate: start, endDate: end,
                defaultClassDuration: duration, defaultBreakDuration: pause,
                timeSlots: slots(entry["timeSlots"] ?? .null, base: base))
        }
        try requireImport(!templates.isEmpty, .invalidCombo)
        let name = try fields["name"]?.optionalText()
        return ComboSchedule(name: name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true ? nil : name,
                             publicSchedules: templates)
    }
}
