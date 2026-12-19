import Foundation

nonisolated enum ImportFailure: String, Error {
    case malformedJSON = "MALFORMED_JSON", tooLarge = "TOO_LARGE", invalidArgument = "INVALID_ARGUMENT"
    case invalidCourse = "INVALID_COURSE", invalidTime = "INVALID_TIME", invalidSlots = "INVALID_SLOTS"
    case invalidConfig = "INVALID_CONFIG", invalidCombo = "INVALID_COMBO", missingBase = "MISSING_BASE"
    case baseLocked = "BASE_LOCKED", unknownMethod = "UNKNOWN_METHOD", completed = "COMPLETED", busy = "BUSY"
}

nonisolated func requireImport(_ condition: Bool, _ reason: ImportFailure = .invalidArgument) throws {
    if !condition { throw reason }
}

nonisolated func importMatches(_ text: String, _ pattern: String) -> Bool {
    text.range(of: "\\A(?:\(pattern))\\z", options: .regularExpression) != nil
}

// Preserve numeric tokens and reject duplicate keys before any dictionary decoder can collapse them.
nonisolated enum ImportJSON: Sendable {
    static let limit = 524_288
    case object([String: ImportJSON]), list([ImportJSON]), string(String), number(String), bool(Bool), null

    static func parse(_ text: String, limit: Int = ImportJSON.limit, nodes: Int = 65_536) throws -> ImportJSON {
        try requireImport(text.utf16.count <= limit, .tooLarge)
        var reader = Reader(bytes: Array(text.utf8), remaining: nodes)
        let value = try reader.read(depth: 0)
        reader.space()
        try requireImport(reader.index == reader.bytes.count, .malformedJSON)
        return value
    }

    func fields() throws -> [String: ImportJSON] {
        guard case let .object(fields) = self else { throw ImportFailure.invalidArgument }
        return fields
    }

    func array(_ limit: Int) throws -> [ImportJSON] {
        guard case let .list(items) = self else { throw ImportFailure.invalidArgument }
        try requireImport(items.count <= limit, .tooLarge)
        return items
    }

    func text(_ limit: Int = 4096) throws -> String {
        guard case let .string(value) = self else { throw ImportFailure.invalidArgument }
        try requireImport(value.utf16.count <= limit, .tooLarge)
        return value
    }

    func optionalText() throws -> String? {
        if case .null = self { return nil }
        return try text()
    }

    func integer() throws -> Int {
        guard case let .number(raw) = self, let value = Int32(raw) else { throw ImportFailure.invalidArgument }
        return Int(value)
    }

    private nonisolated struct Reader {
        let bytes: [UInt8]
        var remaining: Int
        var index = 0
        var current: UInt8 { index < bytes.count ? bytes[index] : 0 }

        mutating func take(_ byte: UInt8) -> Bool {
            guard current == byte else { return false }
            index += 1
            return true
        }

        mutating func space() {
            while current == 32 || current == 9 || current == 10 || current == 13 { index += 1 }
        }

        mutating func quoted() throws -> String {
            let start = index
            try requireImport(take(34), .malformedJSON)
            while index < bytes.count {
                if take(34) {
                    guard let value = try? JSONDecoder().decode(String.self, from: Data(bytes[start..<index]))
                    else { throw ImportFailure.malformedJSON }
                    return value
                }
                try requireImport(current >= 32, .malformedJSON)
                _ = take(92)
                index += 1
            }
            throw ImportFailure.malformedJSON
        }

        mutating func digits() throws {
            let start = index
            while (48...57).contains(current) { index += 1 }
            try requireImport(index > start, .malformedJSON)
        }

        mutating func read(depth: Int) throws -> ImportJSON {
            remaining -= 1
            try requireImport(remaining >= 0, .tooLarge)
            space()
            if current == 123 || current == 91 { try requireImport(depth < 16, .malformedJSON) }
            if take(123) {
                var fields: [String: ImportJSON] = [:]
                space()
                if take(125) { return .object(fields) }
                repeat {
                    space()
                    let key = try quoted()
                    space()
                    try requireImport(fields[key] == nil && take(58), .malformedJSON)
                    fields[key] = try read(depth: depth + 1)
                    space()
                } while take(44)
                try requireImport(take(125), .malformedJSON)
                return .object(fields)
            }
            if take(91) {
                var items: [ImportJSON] = []
                space()
                if take(93) { return .list(items) }
                repeat {
                    items.append(try read(depth: depth + 1))
                    space()
                } while take(44)
                try requireImport(take(93), .malformedJSON)
                return .list(items)
            }
            if current == 34 { return .string(try quoted()) }
            if bytes[index...].starts(with: "true".utf8) {
                index += 4
                return .bool(true)
            }
            if bytes[index...].starts(with: "false".utf8) {
                index += 5
                return .bool(false)
            }
            if bytes[index...].starts(with: "null".utf8) {
                index += 4
                return .null
            }
            let start = index
            _ = take(45)
            if !take(48) { try digits() }
            if take(46) { try digits() }
            if take(69) || take(101) {
                if !take(43) { _ = take(45) }
                try digits()
            }
            return .number(String(decoding: bytes[start..<index], as: UTF8.self))
        }
    }
}
