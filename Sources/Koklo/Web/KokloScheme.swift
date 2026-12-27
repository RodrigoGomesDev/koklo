import AppKit
import KokloCore
import WebKit

/// Serves Koklo's own pages: the searchbr results and the app's font. Nothing here touches the network.
@MainActor
final class KokloScheme: NSObject, WKURLSchemeHandler {
    #if DEBUG
        /// Result pages served, so the self test can tell that a site got none.
        static var served = 0
    #endif

    private weak var app: Browser?
    private var stopped: Set<ObjectIdentifier> = []

    init(app: Browser) {
        self.app = app
    }

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        stopped.remove(ObjectIdentifier(task))
        guard let url = task.request.url, let app else { return fail(task) }
        if url.host() == "fonts" {
            let name = url.lastPathComponent
            guard name.hasSuffix(".ttf"),
                let file = Bundle.main.url(forResource: String(name.dropLast(4)), withExtension: "ttf", subdirectory: "Fonts"),
                let data = try? Data(contentsOf: file)
            else { return fail(task) }
            return send(data, type: "font/ttf", to: task)
        }
        // A result page only as the page itself, never inside a site.
        guard let search = SearchEngine.search(in: url), search.engine == .searchbr,
            task.request.mainDocumentURL?.scheme == "koklo"
        else { return fail(task) }
        let engine = app.searchbr
        let key = ObjectIdentifier(task)
        Task {
            var outcome: Searchbr.Outcome?
            var problem: String?
            if let engine {
                do {
                    outcome = try await Task.detached { try engine.search(search.query) }.value
                } catch {
                    problem = "O índice do searchbr neste Mac está quebrado."
                }
            } else {
                problem = "O índice do searchbr não está neste Mac."
            }
            guard !stopped.contains(key) else { return }
            #if DEBUG
                Self.served += 1
            #endif
            let html = page(for: search.query, outcome: outcome, problem: problem, app: app)
            send(Data(html.utf8), type: "text/html; charset=utf-8", to: task)
        }
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {
        stopped.insert(ObjectIdentifier(task))
    }

    private func page(for query: String, outcome: Searchbr.Outcome?, problem: String?, app: Browser) -> String {
        let store = app.store
        let now = Date()
        func read(_ page: RememberedPage) -> ResultsPage.Read {
            let day = PathText.day(page.lastRead, now: now, calendar: .current)
            return ResultsPage.Read(
                url: page.url, title: page.title, note: "\(day), \(PathText.minutes(page.seconds))")
        }
        return ResultsPage.html(
            query: query, outcome: outcome, already: store.recall(query, limit: 3).map { read($0.page) },
            read: { store.rememberedPage($0).map(read) }, external: app.engine, colors: Self.colors, problem: problem)
    }

    private static var colors: ResultsPage.Colors {
        let names = ["pagina", "texto", "apoio", "superficie", "selecao", "circuloSite"]
        return ResultsPage.Colors(
            values: Dictionary(uniqueKeysWithValues: names.map { ($0, Paint.shared.hex(Role(rawValue: $0)!)) }))
    }

    private func send(_ data: Data, type: String, to task: any WKURLSchemeTask) {
        guard let url = task.request.url,
            let response = HTTPURLResponse(
                url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": type, "Content-Length": String(data.count), "Cache-Control": "no-store"])
        else { return fail(task) }
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }

    private func fail(_ task: any WKURLSchemeTask) {
        task.didFailWithError(URLError(.fileDoesNotExist))
    }
}

/// One setup for every tab of a window.
@MainActor enum WebSetup {
    /// The token that tells sites this is the system's browser engine, as Safari's does.
    static var agent: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "Version/\(version.majorVersion).\(version.minorVersion) Safari/605.1.15"
    }

    static func configuration(app: Browser, store: WKWebsiteDataStore) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = store
        SiteKeys.guardKeys(of: store, in: app.folders.data)
        configuration.applicationNameForUserAgent = agent
        configuration.preferences.isElementFullscreenEnabled = true
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.mediaTypesRequiringUserActionForPlayback = .audio
        configuration.setURLSchemeHandler(KokloScheme(app: app), forURLScheme: "koklo")
        let content = configuration.userContentController
        content.addUserScript(
            WKUserScript(
                source: Scripts.typed, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: Scripts.world))
        content.add(TypedHandler(), contentWorld: Scripts.world, name: "typed")
        return configuration
    }
}

/// Hears from a page that something was typed in it.
private final class TypedHandler: NSObject, WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        (message.webView?.navigationDelegate as? TabPage)?.typed = true
    }
}
