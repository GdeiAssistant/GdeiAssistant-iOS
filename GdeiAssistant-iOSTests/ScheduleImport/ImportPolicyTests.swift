import Foundation
import WebKit
import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class ImportPolicyTests: XCTestCase {
    private let academic = ScheduleAdapter(id: "ACADEMIC", name: "Student Portal", category: "COURSE",
        importURL: "https://authserver.example.edu.cn/login", allowedHosts: ["example.edu.cn", "courses.example.edu.cn"],
        script: "academic.js", maintainer: "", description: "")

    func testMessageRequiresMainFrameExactDocumentAndFreshTag() throws {
        let origin = try XCTUnwrap(academic.allowedOrigin(academic.importURL))
        let document = ImportDocument(origin: origin)
        let wire = "0\nnotifyTaskCompletion\n[]"
        let message = [document.tag, wire]
        XCTAssertEqual(document.message(message, mainFrame: true, source: origin, adapter: academic), wire)
        XCTAssertNil(document.message(message, mainFrame: false, source: origin, adapter: academic))
        XCTAssertNil(document.message(message, mainFrame: true, source: "https://example.edu.cn", adapter: academic))
        XCTAssertNil(document.message([wire], mainFrame: true, source: origin, adapter: academic))
        let next = ImportDocument(origin: origin)
        XCTAssertNil(next.message(message, mainFrame: true, source: origin, adapter: academic))
    }

    func testWebKitCompilesHTTPRulesWithoutLoadingAPage() async throws {
        var plain = academic
        plain.importURL = "http://example.edu.cn:8080"
        let json = try ImportWebView.contentRules(for: plain)
        let success: Bool = await withCheckedContinuation { continuation in
            WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: "schedule-import-test", encodedContentRuleList: json
            ) { list, error in
                continuation.resume(returning: list != nil && error == nil)
            }
        }
        XCTAssertTrue(success)
    }

    func testSchoolRootSiblingDepthAndTerminalDot() {
        for (url, origin) in [
            (academic.importURL, "https://authserver.example.edu.cn"),
            ("https://example.edu.cn/", "https://example.edu.cn"),
            ("HTTPS://COURSES.Example.EDU.CN:443/home", "https://courses.example.edu.cn"),
            ("https://new.example.edu.cn", "https://new.example.edu.cn"),
            ("https://a.b.example.edu.cn./?q=x", "https://a.b.example.edu.cn.")
        ] {
            XCTAssertEqual(academic.allowedOrigin(url), origin, url)
        }
        var root = academic
        root.importURL = "https://example.edu.cn./"
        XCTAssertNotNil(root.allowedOrigin(academic.importURL))
        let school = ImportSchool(id: "A", name: "Example Academy", initial: "Q", adapters: [academic])
        for query in [" ", " academy ", "q", "portal"] { XCTAssertTrue(school.matches(query)) }
        XCTAssertFalse(school.matches("missing"))
    }

    func testRefusesSuffixTricksAndInvalidPolicies() {
        for url in ["https://evil-example.edu.cn", "https://example.edu.cn.evil.invalid",
                    "https://example.edu.cn.other.edu.cn", "https://edu.cn", "https://other.edu.cn",
                    "https://bad..example.edu.cn", "https://example.edu.cn..", "https://.example.edu.cn",
                    "https://example.edu.cn@other.invalid", "https://other.invalid@example.edu.cn",
                    "https://@example.edu.cn", "https://example.edu.cn\\@other.invalid", "https:///example.edu.cn",
                    "http://example.edu.cn", "file:///schedule", "about:blank", "javascript:void(0)"] {
            XCTAssertNil(academic.allowedOrigin(url), url)
        }
        var adapter = academic
        let policies: [[String]] = [[], ["edu.cn"], ["authserver.example.edu.cn"], academic.allowedHosts + ["other.edu.cn"],
                      academic.allowedHosts + ["edu.cn"], academic.allowedHosts + ["*.example.edu.cn"]]
        for hosts in policies {
            adapter.allowedHosts = hosts
            XCTAssertNil(adapter.allowedOrigin(adapter.importURL))
            XCTAssertNil(adapter.allowedOrigin("https://other.edu.cn"))
        }
        adapter.importURL = "https://edu.cn"
        adapter.allowedHosts = ["edu.cn"]
        XCTAssertNil(adapter.allowedOrigin(adapter.importURL))
    }

    func testHTTPBoundaryAndEffectivePorts() throws {
        var plain = academic
        plain.importURL = "http://authserver.example.edu.cn"
        XCTAssertEqual(plain.allowedOrigin(plain.importURL), plain.importURL)
        XCTAssertEqual(plain.allowedOrigin("HTTP://EXAMPLE.edu.cn:80"), "http://example.edu.cn")
        XCTAssertEqual(plain.allowedOrigin("http://classes.example.edu.cn./home"), "http://classes.example.edu.cn.")
        XCTAssertEqual(plain.allowedOrigin("http://x.y.example.edu.cn"), "http://x.y.example.edu.cn")
        for url in ["http://other.edu.cn", "http://fake-example.edu.cn", "http://example.edu.cn.evil.invalid",
                    "http://example.edu.cn:8080", "https://example.edu.cn:80", academic.importURL] {
            XCTAssertNil(plain.allowedOrigin(url))
        }
        for url in ["http://authserver.example.edu.cn:443", "http://courses.example.edu.cn:443", plain.importURL] {
            XCTAssertNil(academic.allowedOrigin(url))
        }
        for port in ["", "0", "65536", "+443", "abc"] {
            XCTAssertNil(academic.allowedOrigin("https://example.edu.cn:\(port)"))
        }
        for (scheme, port) in [("http", 8080), ("https", 8443)] {
            var custom = academic
            custom.importURL = "\(scheme)://example.edu.cn:\(port)"
            let destination = "\(scheme)://a.example.edu.cn:\(port)"
            XCTAssertEqual(custom.allowedOrigin(destination + "/home"), destination)
            XCTAssertNil(custom.allowedOrigin(plain.importURL))
            XCTAssertNil(custom.allowedOrigin(academic.importURL))
            XCTAssertNil(academic.allowedOrigin(destination))
            let json = try ImportWebView.contentRules(for: custom)
            let rules = try JSONDecoder().decode([[String: [String: String]]].self, from: Data(json.utf8))
            XCTAssertEqual(rules.first?["action"]?["type"], "block")
            XCTAssertEqual(rules.count, scheme == "http" ? 3 : 1)
            if scheme == "http" {
                let filter = try XCTUnwrap(rules.last?["trigger"]?["url-filter"])
                XCTAssertNotNil((destination + "/").range(of: filter, options: .regularExpression))
                XCTAssertNil("http://a.example.edu.cn:8081/".range(of: filter, options: .regularExpression))
                XCTAssertNil("http://bad-example.edu.cn:8080/".range(of: filter, options: .regularExpression))
            }
        }
    }

    func testNonAcademicExactMatchAndIDN() {
        var exact = academic
        exact.importURL = "https://portal.example.invalid/"
        exact.allowedHosts = ["portal.example.invalid"]
        XCTAssertEqual(exact.allowedOrigin("https://PORTAL.example.invalid:443"), "https://portal.example.invalid")
        for url in ["https://example.invalid", "https://other.example.invalid", "https://a.portal.example.invalid"] {
            XCTAssertNil(exact.allowedOrigin(url))
        }
        exact.allowedHosts.append("other.example.invalid")
        XCTAssertNil(exact.allowedOrigin(exact.importURL))
        exact.importURL = "http://portal.example.invalid"
        XCTAssertNil(exact.allowedOrigin(exact.importURL))
        var idn = academic
        idn.importURL = "https://login.例子.edu.cn"
        idn.allowedHosts = ["xn--fsqu00a.edu.cn"]
        let origin = "https://courses.xn--fsqu00a.edu.cn"
        XCTAssertEqual(idn.allowedOrigin("https://courses.例子.edu.cn"), origin)
        XCTAssertEqual(idn.allowedOrigin(origin), origin)
        XCTAssertNil(academic.allowedOrigin("https://ex\u{0430}mple.edu.cn"))
        XCTAssertNil(academic.allowedOrigin("https://xn--exmple-4nf.edu.cn"))
    }

    func testEligibilityReasons() {
        let address = [192, 0, 2, 1].map { String($0) }.joined(separator: ".")
        let cases: [(HiddenReason, [String])] = [
            (.emptyURL, ["", "  "]),
            (.scheme, ["ftp://example.edu.cn", "javascript:void(0)", "file:///home"]),
            (.credentials, ["https://@example.edu.cn", "http://user@example.edu.cn/"]),
            (.ipLiteral, ["https://\(address)", "http://[::1]", "https://0x7f000001", "https://127.1"]),
            (.malformedURL, ["url", "https:///path", "https://example.edu.cn:", "https://example.edu.cn:0",
                "https://bad..example.edu.cn", "https://edu.cn", "http://example.edu.cn:65536",
                "https://example.edu.cn/%xz", "https://example.edu.cn/{value}", "https://example.edu.cn/ ",
                "https://example.edu.cn\\@example.invalid", "https://%65xample.edu.cn"]),
            (.httpOutsideEdu, ["http://example.invalid", "http://example.edu.cn.evil.invalid"])
        ]
        for (reason, urls) in cases {
            for url in urls {
                XCTAssertThrowsError(try ImportOrigin(url), url) { XCTAssertEqual($0 as? HiddenReason, reason, url) }
            }
        }
        for url in ["HTTPS://example.invalid", "http://example.edu.cn:8080/", "https://例子.edu.cn"] {
            XCTAssertNoThrow(try ImportOrigin(url))
        }
    }
}
