import Foundation

nonisolated struct WarehouseYAML {
    private let lines: [String]
    private var next = 0

    init(_ text: String) {
        lines = String(text.drop(while: { $0 == "\u{FEFF}" }))
            .replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
    }

    private mutating func line() -> String? {
        while next < lines.count {
            let raw = lines[next]
            next += 1
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty && !trimmed.hasPrefix("#") { return raw }
        }
        return nil
    }

    mutating func rows(_ root: String) throws -> [[String: String]] {
        guard let header = line() else { throw ImportFailure.invalidArgument }
        if root == "adapters" && header.trimmingCharacters(in: .whitespaces) == "adapters: []" {
            try requireImport(line() == nil)
            return []
        }
        try requireImport(String(header.prefix { $0 != "#" }).trimmingCharacters(in: .whitespaces) == root + ":")
        var rows: [[String: String]] = []
        var indent: Int?
        while let raw = line() {
            let spaces = raw.prefix { $0 == " " }.count
            var field = raw.dropFirst(spaces)
            let start = field.hasPrefix("- ")
            if start {
                if indent == nil { indent = spaces }
                rows.append([:])
                field = field.dropFirst(2)
            }
            guard let width = indent, spaces == width + (start ? 0 : 2), let colon = field.firstIndex(of: ":")
            else { throw ImportFailure.invalidArgument }
            let key = String(field[..<colon])
            try requireImport(importMatches(key, #"[\p{L}\p{N}_]+"#) && rows.last?[key] == nil)
            let value = field[colon...].dropFirst().drop(while: { $0 == " " })
            rows[rows.count - 1][key] = try scalar(String(value), width)
        }
        try requireImport(!rows.isEmpty)
        return rows
    }

    private mutating func scalar(_ raw: String, _ indent: Int) throws -> String {
        if raw.hasPrefix("\"") {
            var escaped = false
            for index in raw.indices.dropFirst() {
                if escaped { escaped = false }
                else if raw[index] == "\\" { escaped = true }
                else if raw[index] == "\"" {
                    let tail = raw[raw.index(after: index)...].drop(while: { $0.isWhitespace })
                    try requireImport(tail.isEmpty || tail.first == "#")
                    return try ImportJSON.parse(String(raw[...index])).text(ImportJSON.limit)
                }
            }
            throw ImportFailure.invalidArgument
        }
        let token = raw.trimmingCharacters(in: .whitespaces)
        guard token == "|" else {
            try requireImport(importMatches(token, "[A-Za-z0-9_-]+"))
            return token
        }
        let start = next
        let prefix = String(repeating: " ", count: indent + 3)
        while next < lines.count && (lines[next].allSatisfy(\.isWhitespace) || lines[next].hasPrefix(prefix)) {
            next += 1
        }
        let block = lines[start..<next]
        let width = block.filter { !$0.allSatisfy(\.isWhitespace) }.map { $0.prefix { $0 == " " }.count }.min() ?? 0
        var content = block.map { String($0.dropFirst(width)) }.joined(separator: "\n")
        while content.last == "\n" { content.removeLast() }
        return content + "\n"
    }
}

nonisolated struct OpenedSchool: Sendable {
    let school: ImportSchool
    let scripts: [ScheduleAdapter: String]

    func script(for adapter: ScheduleAdapter) throws -> String {
        guard let script = scripts[adapter] else { throw WarehouseFailure.verification }
        return script
    }
}

nonisolated protocol ImportCatalog: Sendable {
    var commit: String { get }
    func schools() async throws -> [ImportSchool]
    func openSchool(_ id: String) async throws -> OpenedSchool
}

actor WarehouseCatalog: ImportCatalog {
    nonisolated let commit: String
    private let source: WarehouseSource
    private var index: [(school: ImportSchool, folder: String)]?

    init(source: WarehouseSource) {
        self.source = source
        commit = source.pin.commit
    }

    private func read(_ path: String) async throws -> String {
        let data = try await source.open(path)
        guard let text = String(data: data, encoding: .utf8) else { throw WarehouseFailure.verification }
        return text
    }

    func schools() async throws -> [ImportSchool] {
        if let index { return index.map { $0.school } }
        var yaml = WarehouseYAML(try await read(WarehousePin.index))
        var ids = Set<String>()
        var entries: [(ImportSchool, String)] = []
        for row in try yaml.rows("schools") {
            guard let id = row["id"], ids.insert(id).inserted, let name = row["name"],
                  let initial = row["initial"], let folder = row["resource_folder"],
                  importMatches(folder, WarehousePin.component) else { throw WarehouseFailure.verification }
            entries.append((ImportSchool(id: id, name: name, initial: initial), folder))
        }
        index = entries
        return entries.map { $0.0 }
    }

    func openSchool(_ id: String) async throws -> OpenedSchool {
        _ = try await schools()
        guard let entry = index?.first(where: { $0.school.id == id }) else { throw WarehouseFailure.verification }
        var school = entry.school
        let base = "resources/\(entry.folder)/"
        var yaml = WarehouseYAML(try await read(base + "adapters.yaml"))
        var ids = Set<String>()
        for row in try yaml.rows("adapters") {
            guard let key = row["adapter_id"], ids.insert(key).inserted else { throw WarehouseFailure.verification }
            if entry.folder == "GLOBAL_TOOLS" && ["GENERAL_TOOL_01", "GENERAL_TOOL_02"].contains(key) {
                school.hidden[key] = .testTool
                continue
            }
            let url = row["import_url"] ?? ""
            let origin: ImportOrigin
            do { origin = try ImportOrigin(url) }
            catch let reason as HiddenReason {
                school.hidden[key] = reason
                continue
            }
            guard let file = row["asset_js_path"], importMatches(file, WarehousePin.component + "\\.js"),
                  let name = row["adapter_name"], let category = row["category"],
                  let maintainer = row["maintainer"], let description = row["description"]
            else { throw WarehouseFailure.verification }
            school.adapters.append(ScheduleAdapter(id: key, name: name, category: category, importURL: url,
                allowedHosts: [origin.domain], script: base + file, maintainer: maintainer, description: description))
        }
        var scripts: [ScheduleAdapter: String] = [:]
        var files: [String: String] = [:]
        for adapter in school.adapters {
            if files[adapter.script] == nil { files[adapter.script] = try await read(adapter.script) }
            scripts[adapter] = files[adapter.script]
        }
        return OpenedSchool(school: school, scripts: scripts)
    }
}
