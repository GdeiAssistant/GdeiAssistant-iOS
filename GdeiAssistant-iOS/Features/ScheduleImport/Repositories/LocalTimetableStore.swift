import Combine
import Foundation

nonisolated struct LocalTimetable: Codable, Equatable, Sendable {
    let schoolID: String
    var schoolName, adapterID: String
    let catalogCommit: String
    var importedAtMillis: Int64
    let isUnencrypted: Bool
    var session: ImportSession
}

actor LocalTimetableStore {
    private nonisolated struct Envelope: Codable {
        let version: Int
        let table: LocalTimetable
        let checksum: String
    }

    private let file: URL
    private let limit = 6 * 1024 * 1024

    init(directory: URL = URL.applicationSupportDirectory.appendingPathComponent("LocalSchedule")) {
        file = directory.appendingPathComponent("timetable.json")
    }

    private func encode(_ table: LocalTimetable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let digest = ImportFiles.digest(try encoder.encode(table))
        return try encoder.encode(Envelope(version: 1, table: table, checksum: digest))
    }

    private func decode(_ bytes: Data) throws -> LocalTimetable {
        guard bytes.count <= limit, let text = String(data: bytes, encoding: .utf8)
        else { throw ImportFailure.invalidArgument }
        let body = try ImportJSON.parse(text, limit: limit, nodes: 100_000).fields()
        let envelope = try JSONDecoder().decode(Envelope.self, from: bytes)
        let table = envelope.table
        try requireImport(envelope.version == 1 && table.session.completed && table.importedAtMillis >= 0)
        try requireImport(importMatches(table.catalogCommit, "[0-9a-f]{40}"))
        for value in [table.schoolID, table.schoolName, table.adapterID] {
            try requireImport(value.utf16.count <= 4096 && !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        let fields = try (body["table"] ?? .null).fields()
        let session = try (fields["session"] ?? .null).fields()
        let parsed = try ImportParser.courses(session["courses"] ?? .null)
        try requireImport(parsed == table.session.courses)
        let slots = table.session.timeSlots
        if !slots.isEmpty {
            try requireImport(try ImportParser.slots(session["timeSlots"] ?? .null) == slots)
        }
        if let config = table.session.config {
            var values = try (session["config"] ?? .null).fields()
            if config.dateSpecified && config.semesterStartDate == nil { values["semesterStartDate"] = .null }
            try requireImport(try ImportParser.config(.object(values)) == config)
        }
        if let combo = table.session.comboSchedule {
            try requireImport(try ImportParser.combo(session["comboSchedule"] ?? .null, base: slots) == combo)
        }
        try requireImport(try encode(table) == bytes)
        return table
    }

    func read() -> LocalTimetable? {
        try? decode(ImportFiles.read(file, limit: limit))
    }

    func replace(_ table: LocalTimetable) throws {
        do {
            let bytes = try encode(table)
            try requireImport(try decode(bytes) == table)
            try ImportFiles.prepare(file.deletingLastPathComponent())
            try bytes.write(to: file, options: [.atomic, .completeFileProtection])
        } catch is EncodingError {
            throw ImportFailure.invalidArgument
        }
    }

    func delete() throws {
        if let type = try ImportFiles.type(file) {
            try requireImport(type == .typeRegular)
            try FileManager.default.removeItem(at: file)
        }
    }
}

@MainActor
final class LocalModeRepository: ObservableObject {
    @Published private(set) var timetable: LocalTimetable?
    @Published var hasAccount: Bool
    @Published private var enabled = true
    private let store: LocalTimetableStore
    private var revision = 0

    var isLocalMode: Bool { enabled && !hasAccount && timetable != nil }

    init(store: LocalTimetableStore = LocalTimetableStore(), hasAccount: Bool) {
        self.store = store
        self.hasAccount = hasAccount
    }

    nonisolated deinit {}

    func restore() async {
        let version = revision
        let value = await store.read()
        if revision == version { timetable = value }
    }

    func enter() { enabled = true }
    func leave() { enabled = false }

    func save(_ table: LocalTimetable) async throws {
        try await store.replace(table)
        revision += 1
        timetable = table
        enter()
    }

    func delete() async throws {
        try await store.delete()
        revision += 1
        timetable = nil
    }
}
