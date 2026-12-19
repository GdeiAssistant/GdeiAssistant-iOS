import Foundation

nonisolated enum HiddenReason: Error, Sendable {
    case testTool, emptyURL, malformedURL, credentials, ipLiteral, scheme, httpOutsideEdu
}

nonisolated struct ImportOrigin: Sendable {
    let scheme, host: String
    let port: Int

    var canonical: String { host.hasSuffix(".") ? String(host.dropLast()) : host }
    var academic: Bool { canonical.hasSuffix(".edu.cn") }
    var domain: String { academic ? canonical.split(separator: ".").suffix(3).joined(separator: ".") : canonical }
    var origin: String {
        let suffix = port == (scheme == "https" ? 443 : 80) ? "" : ":\(port)"
        return "\(scheme)://\(host)\(suffix)"
    }

    static func validHost(_ host: String) -> Bool {
        host.utf8.count <= 253 && host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy {
            importMatches(String($0), "[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?")
        }
    }

    init(_ raw: String) throws {
        if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw HiddenReason.emptyURL }
        guard let colon = raw.firstIndex(of: ":"), importMatches(String(raw[..<colon]), "[A-Za-z][A-Za-z0-9+.-]*"),
              raw.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)
                .union(CharacterSet(charactersIn: "\\{}<>\"|^`"))) == nil,
              raw.range(of: "%(?![a-fA-F0-9]{2})", options: .regularExpression) == nil
        else { throw HiddenReason.malformedURL }
        scheme = raw[..<colon].lowercased()
        guard scheme == "https" || scheme == "http" else { throw HiddenReason.scheme }
        let rest = raw[colon...]
        guard rest.hasPrefix("://") else { throw HiddenReason.malformedURL }
        let authority = rest.dropFirst(3).prefix { !"/?#".contains($0) }
        if authority.contains("@") { throw HiddenReason.credentials }
        guard !authority.isEmpty, !authority.contains("%"), !authority.hasSuffix(":"),
              let url = URL(string: raw), let name = url.host?.lowercased(), !name.isEmpty
        else { throw HiddenReason.malformedURL }
        if name.contains(":") { throw HiddenReason.ipLiteral }
        if let separator = authority.lastIndex(of: ":") {
            let digits = String(authority[authority.index(after: separator)...])
            guard importMatches(digits, "[0-9]+"), let number = Int(digits),
                  (1...65535).contains(number), number == url.port else { throw HiddenReason.malformedURL }
            port = number
        } else {
            port = scheme == "https" ? 443 : 80
        }
        host = name
        if importMatches(canonical, #"(?:[0-9]+|0x[0-9a-f]*)(?:\.(?:[0-9]+|0x[0-9a-f]*))*"#) {
            throw HiddenReason.ipLiteral
        }
        guard Self.validHost(canonical), canonical != "edu.cn" else { throw HiddenReason.malformedURL }
        if scheme == "http" && !academic { throw HiddenReason.httpOutsideEdu }
    }
}

nonisolated struct ScheduleAdapter: Hashable, Sendable {
    let id, name, category: String
    var importURL: String
    var allowedHosts: [String]
    let script, maintainer, description: String
    var isUnencrypted: Bool { importURL.lowercased().hasPrefix("http://") }

    func allowedOrigin(_ url: String) -> String? {
        guard let source = try? ImportOrigin(importURL), let page = try? ImportOrigin(url),
              source.scheme == page.scheme, source.port == page.port else { return nil }
        let domain = source.domain
        func inSchool(_ host: String) -> Bool {
            host == domain || (source.academic && host.hasSuffix("." + domain))
        }
        guard allowedHosts.contains(domain),
              allowedHosts.allSatisfy({ ImportOrigin.validHost($0) && inSchool($0) }),
              inSchool(page.canonical) else { return nil }
        return page.origin
    }
}

nonisolated struct ImportSchool: Equatable, Sendable {
    let id, name, initial: String
    var adapters: [ScheduleAdapter] = []
    var hidden: [String: HiddenReason] = [:]

    func matches(_ query: String) -> Bool {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return term.isEmpty || name.lowercased().contains(term) || initial.lowercased() == term ||
            adapters.contains { $0.name.lowercased().contains(term) }
    }
}
