import AppKit
import KokloCore
import Observation
import WebKit

/// What a tab is playing.
struct Sound: Equatable {
    var playing: Bool
    var muted: Bool
    /// What the page says it is, when it says.
    var title = ""
    var artist = ""
    var controllable = true
}

/// What changed in a page since it was last read, and which of it was shown.
struct News: Equatable {
    var texts: [String]
    var since: Date
    /// The last one gone to, none at first.
    var at: Int?
}

/// How far down a page was read the other time.
struct Resume: Equatable {
    var seen: Double
    var since: Date
}

/// One tab's web view and what it is doing.
@MainActor @Observable
final class TabPage: NSObject {
    struct Failure: Equatable {
        var title: String
        var message: String
        var address: URL?
    }

    /// How the next page was asked for, which decides whether it continues the way or starts another.
    enum Arrival {
        case typed, link, history, reload, restore, other
    }

    #if DEBUG
        /// Pictures use these pages instead of the network.
        static var simulated: [URL: String] = [:]
        /// Self tests count reading even when the screen is off.
        static var assumeVisible = false
    #endif

    let id: UUID
    @ObservationIgnored let web: WKWebView
    @ObservationIgnored weak var model: BrowserModel?

    private(set) var url: URL?
    private(set) var isLoading = false
    private(set) var progress = 0.0
    private(set) var canGoBack = false
    private(set) var canGoForward = false
    var failure: Failure?
    var news: News?
    var resume: Resume?
    /// The note left on this page, and whether it is being written.
    var note: Annotation?
    var writing = false
    var erasing = false
    var noteDismissed = false
    /// The passages marked in this page, and one to go to once it is in.
    @ObservationIgnored var marked: [String] = []
    @ObservationIgnored var seek: String?
    /// The title the page gives itself, for views that follow it.
    private(set) var heading = ""
    /// What was kept of the page on screen before this visit, to compare with.
    @ObservationIgnored private var before: (texts: [String], since: Date, seen: Double)?
    /// The record of the page on screen, in the Path.
    private(set) var visit: Int64?

    @ObservationIgnored var arrival = Arrival.other
    /// The address the app itself is loading.
    @ObservationIgnored var asked: URL?
    @ObservationIgnored private var watches: [NSKeyValueObservation] = []
    @ObservationIgnored private(set) var visitStarted = Date.distantPast
    /// The address of the current step of the path.
    @ObservationIgnored private var recorded: URL?
    /// A paragraph to scroll to once the page is in, when it was opened from the memory.
    @ObservationIgnored var reveal: MemoryHit?

    // What would be lost if the tab slept.
    /// When it was last on screen.
    @ObservationIgnored var seen = Date()
    @ObservationIgnored var typed = false
    /// The page on screen answered a sent form; `sending` is about the one still coming.
    @ObservationIgnored private(set) var posted = false
    @ObservationIgnored var sending = false
    /// The tab whose script opened this one.
    @ObservationIgnored var openedBy: UUID?
    var keptAwake = false
    /// Opened for its count and not seen yet: it is no step of the path.
    @ObservationIgnored var behind = false

    // Reading of the page on screen.
    @ObservationIgnored private var secondsHere: TimeInterval = 0
    @ObservationIgnored private var unwrittenVisit: TimeInterval = 0
    @ObservationIgnored private var unwrittenMemory: TimeInterval = 0
    @ObservationIgnored private var scrolled = 0.0
    /// The address whose text was kept.
    @ObservationIgnored private var kept: URL?

    init(id: UUID, model: BrowserModel, configuration: WKWebViewConfiguration, opener: Int64? = nil) {
        self.id = id
        self.model = model
        let view = PageWebView(frame: .zero, configuration: configuration)
        web = view
        visit = opener
        super.init()
        view.tabPage = self
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.allowsMagnification = true
        restyle()
        watches = [
            watch(\.url), watch(\.title), watch(\.isLoading), watch(\.estimatedProgress), watch(\.canGoBack),
            watch(\.canGoForward),
        ]
    }

    /// The color behind the page, which the theme gives.
    func restyle() { web.underPageBackgroundColor = NSColor(Cor.pagina) }

    private func watch<Value>(_ property: KeyPath<WKWebView, Value>) -> NSKeyValueObservation {
        web.observe(property) { [weak self] _, _ in
            // WebKit changes these on the main thread.
            MainActor.assumeIsolated { self?.sync() }
        }
    }

    private func sync() {
        if isLoading != web.isLoading { isLoading = web.isLoading }
        progress = web.estimatedProgress
        if heading != web.title ?? "" { heading = web.title ?? "" }
        canGoBack = web.canGoBack
        canGoForward = web.canGoForward
        // In-page changes are recorded in `moved`; here the address bar just follows.
        if let new = web.url, new != url, !web.isLoading, url != nil { url = new }
        if let visit, let title = web.title, !title.isEmpty, web.url == url, model?.isPrivate == false {
            try? model?.app.store.setVisitTitle(visit, title)
        }
        model?.tabChanged(self)
    }

    var title: String {
        if let url, let search = SearchEngine.search(in: url), search.engine == .searchbr { return search.query }
        if let title = web.title, !title.isEmpty { return title }
        return url.map(Site.name) ?? "Nova aba"
    }

    // MARK: - Moving

    func load(_ address: URL, arrival: Arrival = .typed) {
        failure = nil
        self.arrival = arrival
        url = address
        #if DEBUG
            if let html = Self.simulated[address] {
                web.loadSimulatedRequest(URLRequest(url: address), responseHTML: html)
                model?.tabChanged(self)
                return
            }
        #endif
        if address.isFileURL {
            web.loadFileURL(address, allowingReadAccessTo: address)
        } else {
            asked = address
            web.load(URLRequest(url: address))
        }
        model?.tabChanged(self)
    }

    /// Brings back the back and forward list and the page a tab had.
    func restore(state: Data?, address: URL?) {
        if let state {
            arrival = .restore
            url = address
            web.interactionState = state
        } else if let address {
            load(address, arrival: .restore)
        }
    }

    var state: Data? { web.interactionState as? Data }

    func back() {
        guard web.canGoBack else { return }
        failure = nil
        arrival = .history
        web.goBack()
    }

    func forward() {
        guard web.canGoForward else { return }
        failure = nil
        arrival = .history
        web.goForward()
    }

    func reload() {
        if let address = failure?.address {
            load(address, arrival: .reload)
        } else {
            arrival = .reload
            web.reload()
        }
    }

    func stop() { web.stopLoading() }

    // MARK: - Sleeping

    /// Whether the page can be heard now. WebKit does not make this public: what it offers only says that
    /// something plays, muted or not, and pages with a silent looping video would never sleep. nil if a later
    /// macOS drops it.
    var audible: Bool? {
        let key = "_isPlayingAudio"
        guard web.responds(to: NSSelectorFromString(key)) else { return nil }
        return web.value(forKey: key) as? Bool
    }

    // MARK: - Sound

    /// What it is playing, or what was paused from the sidebar.
    func sound() async -> Sound? {
        let answer = try? await web.callAsyncJavaScript(Scripts.sound, contentWorld: Scripts.world)
        if let parts = answer as? [Any], parts.count == 4, let playing = parts[0] as? Bool,
            let muted = parts[1] as? Bool
        {
            return Sound(
                playing: playing, muted: muted, title: parts[2] as? String ?? "", artist: parts[3] as? String ?? "")
        }
        // Heard, but from a frame inside the page, out of reach of the controls.
        return audible == true ? Sound(playing: true, muted: false, controllable: false) : nil
    }

    func setPlaying(_ on: Bool) async {
        _ = try? await web.callAsyncJavaScript(Scripts.play, arguments: ["on": on], contentWorld: Scripts.world)
    }

    func setMuted(_ on: Bool) async {
        _ = try? await web.callAsyncJavaScript(Scripts.mute, arguments: ["on": on], contentWorld: Scripts.world)
    }

    /// Something is going on in it that should not be cut short.
    var busy: Bool { keptAwake || typed || audible == true }

    /// The web process holding this page, while macOS still says which.
    var processID: Int? { Footprint.process("_webProcessIdentifier", of: web) }

    /// Why the page can't give its memory back, or nil when it can and loses nothing that matters. One with
    /// something typed, that answered a sent form, or that is playing, filming or listening stays awake.
    func whyAwake() async -> String? {
        if keptAwake { return "mantida acordada" }
        if typed { return "tem algo digitado" }
        if posted { return "veio de um formulário" }
        guard failure == nil, let address = web.url, ["http", "https"].contains(address.scheme ?? "") else {
            return "não é uma página da web"
        }
        if web.isLoading { return "carregando" }
        if web.cameraCaptureState != .none || web.microphoneCaptureState != .none { return "câmera ou microfone" }
        if web.fullscreenState != .notInFullscreen { return "tela cheia" }
        if let audible {
            if audible { return "tocando" }
        } else if await web.requestMediaPlaybackState() == .playing {
            return "tocando"
        }
        let watching = try? await web.callAsyncJavaScript(Scripts.watching, contentWorld: Scripts.world)
        guard let watching = watching as? Bool else { return "a página não respondeu" }
        if watching { return "vídeo ou som pela metade" }
        return web.url == address ? nil : "mudou de endereço"
    }

    // MARK: - The Path

    /// How a page changed its own address, in WebKit's numbering.
    enum SameDocument: Int {
        case anchor, push, replace, pop
    }

    /// The page changed its address without loading anything: a single page app, or a jump within the page.
    func moved(_ how: SameDocument) {
        guard let address = web.url else { return }
        url = address
        if how != .anchor { typed = false }
        // An anchor leads to another part of the same page.
        if Store.pageKey(address) != recorded.map(Store.pageKey) {
            flush()
            resetReading()
            loadAnnotations()
            Task { await paintMarks() }
            if how == .replace, let visit, let model, !model.isPrivate {
                // Rewriting the address goes nowhere: it is still the same step.
                recorded = address
                try? model.app.store.replaceVisit(visit, url: address)
                model.app.changed()
            } else {
                record(address, as: how == .pop ? .history : .link)
            }
        }
        if let visit, let title = web.title, !title.isEmpty, model?.isPrivate == false {
            try? model?.app.store.setVisitTitle(visit, title)
        }
        model?.tabChanged(self)
    }

    private func record(_ address: URL, as arrival: Arrival) {
        recorded = address
        guard let model, !model.isPrivate, !behind, ["http", "https", "koklo"].contains(address.scheme ?? "") else {
            visit = nil
            return
        }
        let store = model.app.store
        let now = Date()
        var parent: Int64?
        switch arrival {
        case .reload:
            if visit != nil { return }
        case .history, .restore:
            if let old = store.latestVisit(of: address, since: Calendar.current.startOfDay(for: now)) {
                visit = old
                model.app.changed()
                return
            }
        case .typed:
            break
        case .link:
            parent = visit
        case .other:
            // A page that sends you on as soon as it opens is one step.
            if let visit, now.timeIntervalSince(visitStarted) < 1.5 {
                try? store.replaceVisit(visit, url: address)
                model.app.changed()
                return
            }
            parent = visit
        }
        visit = try? store.addVisit(tab: id, url: address, title: "", parent: parent, now: now)
        visitStarted = now
        model.app.changed()
    }

    // MARK: - Reading

    private func resetReading() {
        secondsHere = 0
        unwrittenVisit = 0
        unwrittenMemory = 0
        scrolled = 0
        kept = nil
        news = nil
        resume = nil
        before = nil
        note = nil
        writing = false
        erasing = false
        noteDismissed = false
        marked = []
    }

    private var onScreen: Bool {
        #if DEBUG
            if Self.assumeVisible { return true }
        #endif
        return web.window?.occlusionState.contains(.visible) == true
    }

    /// One second with the page on screen.
    func tick(secondsToRead: TimeInterval) {
        guard let model, !model.isPrivate, let address = web.url, ["http", "https"].contains(address.scheme ?? ""),
            failure == nil, !web.isLoading, onScreen
        else { return }
        secondsHere += 1
        // Pages grow and move as they are used.
        if Int(secondsHere) % 5 == 0 {
            Task {
                await markRead()
                if !marked.isEmpty { await paintMarks() }
            }
        }
        unwrittenVisit += 1
        unwrittenMemory += 1
        if unwrittenVisit >= 5 { writeVisitTime() }
        Task {
            let result = try? await web.callAsyncJavaScript(Scripts.scroll, contentWorld: Scripts.world)
            guard let numbers = result as? [Double], numbers.count == 2, web.url == address else { return }
            scrolled = max(scrolled, numbers[0])
            let read = secondsHere >= secondsToRead || (numbers[1] == 1 && scrolled > 0.5)
            // Read once, and once more a minute in, for pages that fill themselves slowly.
            if read, kept != address || secondsHere == max(60, secondsToRead * 4) {
                await keep(address)
            } else if kept == address, unwrittenMemory >= 5 {
                writeMemoryTime()
            }
        }
    }

    /// Writes the page's text to the memory.
    private func keep(_ address: URL) async {
        guard let model, !model.isPrivate, model.app.remembers else { return }
        let store = model.app.store
        guard !store.isExcluded(address) else { return }
        kept = address
        let result = try? await web.callAsyncJavaScript(Scripts.text, contentWorld: Scripts.world)
        guard let paragraphs = result as? [String], !paragraphs.isEmpty, web.url == address else { return }
        let way = PathBuilder.steps(to: visit, in: store.visits(onDayOf: Date(), calendar: .current))
        let search = way.first.flatMap { SearchEngine.search(in: $0.url)?.query }
        let seconds = store.rememberedPage(address) == nil ? secondsHere : unwrittenMemory
        unwrittenMemory = 0
        try? store.remember(
            url: address, title: title, paragraphs: paragraphs, seconds: seconds, scroll: scrolled, search: search)
        model.app.changed()
    }

    private func writeVisitTime() {
        if let visit, unwrittenVisit > 0 { try? model?.app.store.addVisitSeconds(visit, unwrittenVisit) }
        unwrittenVisit = 0
    }

    private func writeMemoryTime() {
        if let kept, unwrittenMemory > 0 {
            try? model?.app.store.addReading(url: kept, seconds: unwrittenMemory, scroll: scrolled)
        }
        unwrittenMemory = 0
    }

    /// Writes what is still only in hand. Called on leaving a page, closing its tab and quitting.
    func flush() {
        guard model?.isPrivate == false else { return }
        writeVisitTime()
        writeMemoryTime()
    }

    // MARK: - What the delegates report

    func committed() {
        guard let address = web.url else { return }
        flush()
        resetReading()
        url = address
        failure = nil
        typed = false
        posted = sending
        sending = false
        recall(address)
        loadAnnotations()
        Task { await applyErased() }
        record(address, as: arrival)
        arrival = .other
        model?.arrived(self)
        model?.tabChanged(self)
    }

    /// Holds what was read here before, unless that was a moment ago. It has to happen on arrival: reading the
    /// page again writes over it.
    private func recall(_ address: URL) {
        guard let model, !model.isPrivate, !behind, let page = model.app.store.rememberedPage(address),
            Date().timeIntervalSince(page.lastRead) > 3600
        else { return }
        before = (model.app.store.paragraphs(of: address), page.lastRead, page.scroll)
    }

    private func compare(_ address: URL) async {
        guard let held = before else { return }
        // Pages that fill themselves need a moment.
        try? await Task.sleep(for: .seconds(1.5))
        let result = try? await web.callAsyncJavaScript(Scripts.text, contentWorld: Scripts.world)
        guard let paragraphs = result as? [String], web.url == address, before?.since == held.since else { return }
        let fresh = Changes.new(since: held.texts, now: paragraphs)
        news = fresh.isEmpty ? nil : News(texts: fresh, since: held.since)
        // Offered only for a page left in the middle, and not over an address that already points at a part.
        guard held.seen > 0.15, held.seen < 0.9, address.fragment == nil else { return }
        if await scrollBack(to: held.seen, go: false), web.url == address {
            resume = Resume(seen: held.seen, since: held.since)
        }
    }

    private func scrollBack(to seen: Double, go: Bool) async -> Bool {
        let answer = try? await web.callAsyncJavaScript(
            Scripts.resume, arguments: ["seen": seen, "go": go], contentWorld: Scripts.world)
        return answer as? Bool == true
    }

    /// Goes back to where the reading stopped.
    func continueReading() {
        guard let resume else { return }
        self.resume = nil
        Task { _ = await scrollBack(to: resume.seen, go: true) }
    }

    /// Dots the links that lead to something already read, and says how many there are.
    @discardableResult
    func markRead() async -> Int {
        guard let model, !model.isPrivate, ["http", "https", "koklo"].contains(web.url?.scheme ?? ""), !web.isLoading
        else { return 0 }
        var read: [String] = []
        if model.app.store.marksRead {
            let links = try? await web.callAsyncJavaScript(Scripts.links, contentWorld: Scripts.world)
            guard let links = links as? [String] else { return 0 }
            read = model.app.store.read(among: links)
        }
        let count = try? await web.callAsyncJavaScript(
            Scripts.mark, arguments: ["read": read], contentWorld: Scripts.world)
        return count as? Int ?? 0
    }

    /// Goes to the next new paragraph.
    func showNews() {
        guard var news else { return }
        let next = ((news.at ?? -1) + 1) % news.texts.count
        news.at = next
        self.news = news
        Task {
            _ = try? await web.callAsyncJavaScript(
                Scripts.show, arguments: ["sentence": news.texts[next], "words": [String]()],
                contentWorld: Scripts.world)
        }
    }

    /// A page that was only peeked at becomes a tab: from here it is a step of the way.
    func join(from parent: Int64?) {
        behind = false
        visit = parent
        guard let address = web.url else { return }
        record(address, as: .link)
        if let visit, let title = web.title, !title.isEmpty, model?.isPrivate == false {
            try? model?.app.store.setVisitTitle(visit, title)
        }
    }

    func finished() {
        guard let address = web.url else { return }
        Task { await compare(address) }
        Task { await markRead() }
        Task { await applyErased() }
        let wanted = seek
        seek = nil
        if !marked.isEmpty {
            Task {
                try? await Task.sleep(for: .seconds(0.6))
                await paintMarks()
                if let wanted {
                    _ = try? await web.callAsyncJavaScript(
                        Scripts.show, arguments: ["sentence": wanted, "words": [String]()], contentWorld: Scripts.world)
                }
            }
        }
        if let visit, let title = web.title, !title.isEmpty, model?.isPrivate == false {
            try? model?.app.store.setVisitTitle(visit, title)
            model?.app.changed()
        }
        if let hit = reveal, Store.pageKey(address) == Store.pageKey(hit.page.url) {
            reveal = nil
            if hit.paragraph > 0 {
                Task {
                    _ = try? await web.callAsyncJavaScript(
                        Scripts.show, arguments: ["sentence": hit.text, "words": hit.words],
                        contentWorld: Scripts.world)
                }
            }
        }
        if address.scheme == "http" || address.scheme == "https" {
            Task {
                let link = try? await web.callAsyncJavaScript(Scripts.icon, contentWorld: Scripts.world) as? String
                model?.app.icons.fetch(
                    for: address, link: link.flatMap(URL.init(string:)), keep: model?.isPrivate == false)
            }
        }
        model?.tabChanged(self)
    }

    func failed(_ error: any Error) {
        let error = error as NSError
        // Stopped by the person, or turned into a download.
        if error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled { return }
        if error.domain == "WebKitErrorDomain" && (error.code == 102 || error.code == 204) { return }
        let address = error.userInfo[NSURLErrorFailingURLErrorKey] as? URL ?? url
        let title =
            switch (error.domain, error.code) {
            case (NSURLErrorDomain, NSURLErrorNotConnectedToInternet), (NSURLErrorDomain, NSURLErrorDataNotAllowed):
                "Sem internet agora"
            case (NSURLErrorDomain, NSURLErrorCannotFindHost), (NSURLErrorDomain, NSURLErrorDNSLookupFailed):
                "Não achei esse endereço"
            case (NSURLErrorDomain, NSURLErrorTimedOut): "O site demorou demais"
            case (NSURLErrorDomain, NSURLErrorCannotConnectToHost): "O site não respondeu"
            case (NSURLErrorDomain, -1206 ... -1200): "A conexão não é segura"
            default: "Esta página não abriu"
            }
        let message =
            title == "Sem internet agora"
            ? "Esta página não abriu. O que você já leu continua aqui."
            : "Confira o endereço ou tente de novo. O que você já leu continua aqui."
        url = address
        failure = Failure(title: title, message: message, address: address)
        model?.tabChanged(self)
    }

    /// The tab is going away. WebKit keeps the process of a page let go in case it is wanted again; a tab that
    /// sleeps wants its memory back now, so it ends the process when no other tab is in it.
    func shutDown(endingProcess: Bool = false) {
        flush()
        watches = []
        web.stopLoading()
        web.navigationDelegate = nil
        web.uiDelegate = nil
        let end = NSSelectorFromString("_killWebContentProcessAndResetState")
        if endingProcess, web.responds(to: end) {
            web.perform(end)
        } else {
            // Stops sound and video at once.
            web.loadHTMLString("", baseURL: nil)
        }
        web.removeFromSuperview()
    }
}
