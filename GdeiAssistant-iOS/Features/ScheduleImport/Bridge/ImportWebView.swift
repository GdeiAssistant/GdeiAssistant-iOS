import Foundation
import WebKit

@MainActor
protocol ImportController: AnyObject, Sendable {
    func runAdapter() -> Bool
    func close()
}

@MainActor
protocol ImportEvents: ImportUI {
    func pageChanged(isUnencrypted: Bool)
    func failed(_ problem: ImportProblem)
}

struct ImportDocument {
    let origin: String
    let tag = UUID().uuidString

    func message(_ body: Any, mainFrame: Bool, source: String, adapter: ScheduleAdapter) -> String? {
        guard mainFrame, adapter.allowedOrigin(source) == origin,
              let parts = body as? [String], parts.count == 2, parts[0] == tag else { return nil }
        return parts[1]
    }
}

// Registered only during one explicit run. WebKit retains its handler.
@MainActor
private final class ImportChannel: NSObject, WKScriptMessageHandlerWithReply {
    weak var owner: ImportWebView?
    let document: ImportDocument
    let core: ImportBridge
    var ready = false
    private var pending: [UUID: (Any?, String?) -> Void] = [:]

    init(owner: ImportWebView, origin: String, events: ImportEvents) {
        self.owner = owner
        document = ImportDocument(origin: origin)
        core = ImportBridge(ui: events)
    }

    nonisolated deinit {}

    func revoke() {
        owner = nil
        let outstanding = pending
        pending.removeAll()
        for reply in outstanding.values { reply(nil, "CANCELLED") }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        let frame = message.frameInfo
        let source = frame.securityOrigin
        let port = source.port == 0 ? "" : ":\(source.port)"
        let actual = "\(source.protocol)://\(source.host)\(port)"
        guard let owner, ready, owner.current(self), message.webView === owner.webView,
              let wire = document.message(message.body, mainFrame: frame.isMainFrame,
                                          source: actual, adapter: owner.adapter) else {
            replyHandler(nil, "PAGE_REFUSED")
            return
        }
        let token = UUID()
        pending[token] = replyHandler
        core.receive(wire) { [weak self] result in
            guard let self, let reply = self.pending.removeValue(forKey: token) else { return }
            guard let owner = self.owner, owner.current(self) else {
                reply(nil, "CANCELLED")
                return
            }
            if let error = result.error {
                reply(nil, error.rawValue)
                if error != .completed { owner.events.failed(.validation) }
                return
            }
            switch result.value {
            case .null: reply(NSNull(), nil)
            case .boolean(let value): reply(value, nil)
            case .index(let value): reply(value, nil)
            case .text(let value): reply(value, nil)
            }
        }
    }
}

@MainActor
final class ImportWebView: NSObject, ImportController, WKNavigationDelegate {
    let webView: WKWebView
    fileprivate let adapter: ScheduleAdapter
    fileprivate let events: ImportEvents
    private let shim, script: String
    private var channel: ImportChannel?
    private var closed = false
    private var loaded = false
    private static let handler = "scheduleImport"

    init(adapter: ScheduleAdapter, script: String, events: ImportEvents) throws {
        guard adapter.allowedOrigin(adapter.importURL) != nil, let entry = URL(string: adapter.importURL),
              let resource = Bundle.main.url(forResource: "schedule-import-bridge", withExtension: "txt")
        else { throw ImportProblem.pageRefused }
        shim = try String(contentsOf: resource, encoding: .utf8)
        self.script = script
        self.adapter = adapter
        self.events = events
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        webView.navigationDelegate = self
        let rules = try Self.contentRules(for: adapter)
        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "ScheduleImport-" + ImportFiles.digest(Data(rules.utf8)),
            encodedContentRuleList: rules
        ) { [weak self] list, _ in
            guard let self, !self.closed else { return }
            guard let list else {
                events.failed(.verification)
                return
            }
            self.webView.configuration.userContentController.add(list)
            self.webView.load(URLRequest(url: entry))
        }
    }

    // Navigation callbacks do not cover subresources. Block HTTP by default, then exempt
    // only the canonical school and port of an HTTP adapter.
    static func contentRules(for adapter: ScheduleAdapter) throws -> String {
        let source = try ImportOrigin(adapter.importURL)
        var rules = [["trigger": ["url-filter": "^http://"], "action": ["type": "block"]]]
        if adapter.isUnencrypted {
            let domain = source.domain.replacingOccurrences(of: ".", with: "\\.")
            let port = source.port == 80 ? "" : ":\(source.port)"
            for prefix in ["", "[a-z0-9.-]+\\."] {
                let pattern = "^http://\(prefix)\(domain)\\.?\(port)/"
                rules.append(["trigger": ["url-filter": pattern], "action": ["type": "ignore-previous-rules"]])
            }
        }
        return String(decoding: try JSONSerialization.data(withJSONObject: rules, options: .sortedKeys), as: UTF8.self)
    }

    private func permits(_ url: URL?) -> Bool {
        guard !closed, let url else { return false }
        return url.scheme?.lowercased() == "https" ||
            (url.scheme?.lowercased() == "http" && adapter.allowedOrigin(url.absoluteString) != nil)
    }

    fileprivate func current(_ candidate: ImportChannel) -> Bool {
        !closed && channel === candidate &&
            adapter.allowedOrigin(webView.url?.absoluteString ?? "") == candidate.document.origin
    }

    func runAdapter() -> Bool {
        guard !closed, loaded, channel == nil, !webView.isLoading, let url = webView.url,
              let origin = adapter.allowedOrigin(url.absoluteString) else { return false }
        let next = ImportChannel(owner: self, origin: origin, events: events)
        let tag = next.document.tag
        channel = next
        webView.configuration.userContentController.addScriptMessageHandler(next, contentWorld: .page, name: Self.handler)
        // Both interpolated values consist solely of validated origin characters or UUID digits and hyphens.
        webView.evaluateJavaScript("\(shim)('\(origin)', '\(tag)')") { [weak self] result, _ in
            guard let self, self.channel === next else { return }
            guard self.current(next), result as? Bool == true else {
                self.disconnect()
                self.events.failed(.pageRefused)
                return
            }
            next.ready = true
            let code = """
            if (window === window.top && location.origin === '\(origin)' &&
                window.shiguangBridge && window.shiguangBridge.documentTag === '\(tag)') {
            \(self.script)
            true;
            } else { false; }
            """
            self.webView.evaluateJavaScript(code) { [weak self] result, _ in
                guard let self, self.channel === next else { return }
                if !self.current(next) || result as? Bool != true {
                    self.disconnect()
                    self.events.failed(.pageRefused)
                }
            }
        }
        return true
    }

    nonisolated deinit {}

    private func disconnect() {
        guard let old = channel else { return }
        channel = nil
        webView.configuration.userContentController.removeScriptMessageHandler(forName: Self.handler, contentWorld: .page)
        old.revoke()
    }

    func close() {
        closed = true
        disconnect()
        webView.navigationDelegate = nil
        webView.stopLoading()
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let allowed = navigationAction.targetFrame != nil && permits(navigationAction.request.url)
        if allowed && navigationAction.targetFrame?.isMainFrame == true && channel != nil {
            disconnect()
            events.pageChanged(isUnencrypted: navigationAction.request.url?.scheme == "http")
        }
        decisionHandler(allowed ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        decisionHandler(permits(navigationResponse.response.url) ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        loaded = false
        disconnect()
        if !closed { events.pageChanged(isUnencrypted: webView.url?.scheme == "http") }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loaded = permits(webView.url)
        if !closed { events.pageChanged(isUnencrypted: webView.url?.scheme == "http") }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if !closed && (error as? URLError)?.code != .cancelled { events.failed(.noNetwork) }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        self.webView(webView, didFail: navigation, withError: error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if !closed { events.failed(.noNetwork) }
    }
}
