import CryptoKit
import Foundation

nonisolated enum WarehouseFailure: Error { case verification, noNetwork }

nonisolated enum ImportFiles {
    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func type(_ url: URL) throws -> FileAttributeType? {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            return attributes[.type] as? FileAttributeType
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
    }

    static func prepare(_ directory: URL) throws {
        var folder = directory
        if try type(folder) == nil {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try requireImport(try type(folder) == .typeDirectory)
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try folder.setResourceValues(flags)
    }

    static func read(_ url: URL, limit: Int) throws -> Data {
        try requireImport(try type(url) == .typeRegular)
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let data = try file.read(upToCount: limit + 1) ?? Data()
        try requireImport(data.count <= limit, .tooLarge)
        return data
    }
}

nonisolated struct WarehousePin: Sendable {
    static let index = "index/root_index.yaml"
    static let component = "[A-Za-z0-9][A-Za-z0-9_.-]*"
    static let repository = "ShiGuangSchedule/shiguang_warehouse"
    nonisolated struct Record: Sendable {
        let digest: String
        let size: Int
        func matches(_ data: Data) -> Bool { data.count == size && ImportFiles.digest(data) == digest }
    }

    let commit: String
    let files: [String: Record]
    let mirrors: [String]

    static func bundled() throws -> WarehousePin {
        guard let url = Bundle.main.url(forResource: "pin", withExtension: "json")
        else { throw WarehouseFailure.verification }
        return try WarehousePin(String(contentsOf: url, encoding: .utf8))
    }

    init(_ json: String) throws {
        let pin = try ImportJSON.parse(json).fields()
        guard pin.count == 4, try pin["repository"]?.text() == Self.repository,
              try pin["license"]?.text() == "MIT", let revision = try pin["commit"]?.text(),
              importMatches(revision, "[0-9a-f]{40}"),
              let cdn = Bundle.main.object(forInfoDictionaryKey: "ScheduleImportCDN") as? String,
              let raw = Bundle.main.object(forInfoDictionaryKey: "ScheduleImportRaw") as? String,
              cdn.hasPrefix("https://"), raw.hasPrefix("https://") else { throw WarehouseFailure.verification }
        commit = revision
        mirrors = ["\(cdn)/\(Self.repository)@\(revision)/", "\(raw)/\(Self.repository)/\(revision)/"]
        let pathPattern = "resources/\(Self.component)/(?:adapters\\.yaml|\(Self.component)\\.js)"
        var records: [String: Record] = [:]
        for (path, value) in try (pin["files"] ?? .null).fields() {
            let record = try value.fields()
            guard path == Self.index || importMatches(path, pathPattern), record.count == 2,
                  let digest = try record["sha256"]?.text(), importMatches(digest, "[0-9a-f]{64}"),
                  let size = try record["size"]?.integer(), (0...4_194_304).contains(size)
            else { throw WarehouseFailure.verification }
            records[path] = Record(digest: digest, size: size)
        }
        try requireImport(records[Self.index] != nil)
        files = records
    }
}

nonisolated protocol WarehouseHTTP: Sendable {
    func get(_ url: URL, size: Int) async throws -> Data
}

nonisolated struct WarehouseBody {
    let size: Int
    private(set) var data = Data()

    init(size: Int) { self.size = size }

    mutating func append(_ byte: UInt8) throws {
        guard data.count < size else { throw WarehouseFailure.verification }
        data.append(byte)
    }

    func finish() throws -> Data {
        guard data.count == size else { throw WarehouseFailure.verification }
        return data
    }
}

nonisolated final class PublicWarehouseHTTP: NSObject, URLSessionTaskDelegate, WarehouseHTTP {
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 25
        return URLSession(configuration: config)
    }()

    deinit { session.invalidateAndCancel() }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    func get(_ url: URL, size: Int) async throws -> Data {
        guard url.scheme == "https", url.user == nil, url.password == nil else { throw WarehouseFailure.verification }
        var request = URLRequest(url: url)
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        let (bytes, response) = try await session.bytes(for: request, delegate: self)
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.url == url
        else { throw WarehouseFailure.noNetwork }
        let length = response.expectedContentLength
        guard length == -1 || length == Int64(size) else { throw WarehouseFailure.verification }
        var body = WarehouseBody(size: size)
        for try await byte in bytes { try body.append(byte) }
        return try body.finish()
    }
}

actor WarehouseSource {
    nonisolated let pin: WarehousePin
    private let directory: URL
    private let http: WarehouseHTTP

    init(pin: WarehousePin, directory: URL = URL.applicationSupportDirectory.appendingPathComponent("ScheduleWarehouse"),
         http: WarehouseHTTP = PublicWarehouseHTTP()) {
        self.pin = pin
        self.directory = directory
        self.http = http
    }

    func open(_ path: String) async throws -> Data {
        guard let record = pin.files[path] else { throw WarehouseFailure.verification }
        try Task.checkCancellation()
        let target = try cacheURL(path)
        if let type = try ImportFiles.type(target) {
            try requireImport(type == .typeRegular)
            if let data = try? ImportFiles.read(target, limit: record.size), record.matches(data) { return data }
            try FileManager.default.removeItem(at: target)
        }
        let data = try await download(path, record)
        try Task.checkCancellation()
        // Recheck the path after suspension, including every directory component.
        let destination = try cacheURL(path)
        if let type = try ImportFiles.type(destination) { try requireImport(type == .typeRegular) }
        try data.write(to: destination, options: .atomic)
        return data
    }

    private func cacheURL(_ path: String) throws -> URL {
        try ImportFiles.prepare(directory)
        var folder = directory.appendingPathComponent(pin.commit)
        try ImportFiles.prepare(folder)
        for component in path.split(separator: "/").dropLast() {
            folder.appendPathComponent(String(component))
            try ImportFiles.prepare(folder)
        }
        guard let filename = path.split(separator: "/").last else { throw WarehouseFailure.verification }
        return folder.appendingPathComponent(String(filename))
    }

    private func download(_ path: String, _ record: WarehousePin.Record) async throws -> Data {
        var failure = WarehouseFailure.noNetwork
        for base in pin.mirrors {
            try Task.checkCancellation()
            guard let url = URL(string: base + path) else { throw WarehouseFailure.verification }
            do {
                let data = try await http.get(url, size: record.size)
                guard record.matches(data) else { throw WarehouseFailure.verification }
                return data
            } catch WarehouseFailure.verification {
                failure = .verification
            } catch {
                try Task.checkCancellation()
            }
        }
        throw failure
    }
}
