import AppKit
import KokloCore
import Observation
import SwiftUI
import WebKit

enum Panel: String {
    case path, memory, ask, favorites, downloads, settings

    /// The memory needs room for the sentences it finds.
    var width: CGFloat { self == .memory ? Medida.painelMemoria : Medida.painel }

    var label: String {
        switch self {
        case .path: "Rastro"
        case .memory: "Memória"
        case .ask: "Perguntar"
        case .favorites: "Favoritos"
        case .downloads: "Baixados"
        case .settings: "Ajustes"
        }
    }
}

/// The command bar, or the suggestions under the new tab field.
struct CommandState: Equatable {
    var text = ""
    var sections: [CommandSection] = []
    var selection: String?
}

/// One window: its tabs, what is open beside the page and what is being typed.
@MainActor @Observable
final class BrowserModel {
    @ObservationIgnored let app: Browser
    let isPrivate: Bool
    private(set) var strip: TabStrip
    var panel: Panel? = .path
    /// nil while the command bar is closed.
    var command: CommandState?
    /// What is typed in the new tab field, and what it suggests.
    var field = CommandState()
    var memoryQuery = ""
    /// The memory card showing "Por que aqui?".
    var explained: Int64?
    var questions: [Question] = []
    var draftQuestion = ""
    /// Counts pages arriving in the active tab, for the arrival movement.
    private(set) var arrivals = 0
    /// Bumped to put the cursor in the memory search.
    var memoryFocus = 0
    /// Counts web views made and let go, so the tab strip notices.
    private var loaded = 0
    /// Tabs that gave their memory back. What they had waits in `waiting`.
    private(set) var asleep: [UUID: Nap] = [:]
    /// Said for a moment over the page.
    private(set) var notice: String?

    struct Nap {
        /// The step of the way it was on.
        var visit: Int64?
    }

    @ObservationIgnored weak var window: NSWindow?
    @ObservationIgnored var closing = false
    @ObservationIgnored private var pages: [UUID: TabPage] = [:]
    /// What tabs not shown yet had, from the last time the app ran.
    @ObservationIgnored private var waiting: [UUID: Data] = [:]
    @ObservationIgnored private var closed: [Store.SavedTab] = []
    @ObservationIgnored private lazy var configuration = WebSetup.configuration(
        app: app, store: isPrivate || throwaway ? .nonPersistent() : .default())

    /// Pictures and self tests leave no cookies or cache behind.
    private var throwaway: Bool {
        #if DEBUG
            Snapshot.requested
        #else
            false
        #endif
    }

    struct Question: Identifiable, Equatable {
        let id = UUID()
        var text: String
        /// nil while the answer is being written.
        var answer: Asking.Answer?
    }

    init(app: Browser, isPrivate: Bool, tabs saved: [Store.SavedTab] = []) {
        self.app = app
        self.isPrivate = isPrivate
        var tabs: [BrowserTab] = []
        var active: UUID?
        var states: [UUID: Data] = [:]
        for kept in saved {
            let tab = BrowserTab(title: kept.title, url: kept.url, letter: kept.letter)
            tabs.append(tab)
            if kept.active { active = tab.id }
            states[tab.id] = kept.state
        }
        strip = TabStrip(tabs, active: active)
        waiting = states
        if isPrivate { panel = nil }
    }

    var isFront: Bool { window?.isKeyWindow == true }

    // MARK: - Pages

    /// The web view of the tab on screen; nil while it shows the new tab page.
    var activePage: TabPage? {
        _ = loaded
        let tab = strip.active
        return tab.isNew ? nil : pages[tab.id]
    }

    /// Web views are made when their tab is first shown. Called after every change of the active tab, never
    /// while the window is being drawn.
    func showActive() {
        let tab = strip.active
        guard !tab.isNew, pages[tab.id] == nil, let url = tab.url else { return }
        let page = makePage(tab.id, opener: asleep.removeValue(forKey: tab.id)?.visit)
        page.restore(state: waiting.removeValue(forKey: tab.id), address: url)
    }

    private func makePage(_ id: UUID, configuration: WKWebViewConfiguration? = nil, opener: Int64? = nil) -> TabPage {
        let page = TabPage(id: id, model: self, configuration: configuration ?? self.configuration, opener: opener)
        pages[id] = page
        loaded += 1
        return page
    }

    func tabChanged(_ page: TabPage) {
        guard pages[page.id] === page, let url = page.failure?.address ?? page.url else { return }
        strip.update(page.id) { tab in
            // Keep the old title while the next page has none of its own yet.
            let title = page.failure?.title ?? page.title
            let own = page.failure != nil || page.web.title?.isEmpty == false || SearchEngine.search(in: url) != nil
            let moved = tab.url.map(Site.name) != Site.name(url)
            if tab.title == "Nova aba" || (own ? !page.isLoading : moved) { tab.title = title }
            tab.url = url
            tab.letter = Site.letter(url)
        }
        app.scheduleSave()
    }

    func arrived(_ page: TabPage) {
        if page.id == strip.activeID { arrivals += 1 }
    }

    // MARK: - Tabs

    func select(_ id: UUID) {
        activePage?.seen = Date()
        command = nil
        field = CommandState()
        strip.select(id)
        showActive()
        app.scheduleSave()
    }

    func newTab() {
        command = nil
        field = CommandState()
        animate(.easeOut(duration: Movimento.abaNova)) { strip.open() }
        app.scheduleSave()
    }

    /// False when it was the only tab, so the window should close.
    @discardableResult
    func close(_ id: UUID) -> Bool {
        guard let tab = strip[id] else { return true }
        if tab.url != nil {
            closed.append(savedTab(tab, active: true))
            if closed.count > 25 { closed.removeFirst() }
        }
        var kept = true
        animate(.easeOut(duration: Movimento.abaNova)) { kept = strip.close(id) }
        pages.removeValue(forKey: id)?.shutDown()
        waiting[id] = nil
        asleep[id] = nil
        showActive()
        app.scheduleSave()
        if !kept { window?.performClose(nil) }
        return kept
    }

    var canReopen: Bool { !closed.isEmpty }

    func reopen() {
        guard let kept = closed.popLast() else { return }
        let tab = BrowserTab(title: kept.title, url: kept.url, letter: kept.letter)
        animate(.easeOut(duration: Movimento.abaNova)) { strip.open(tab) }
        waiting[tab.id] = kept.state
        showActive()
        app.scheduleSave()
    }

    /// A tab opened by a page, next to it.
    func open(_ url: URL, from opener: TabPage, activate: Bool) {
        let tab = BrowserTab(title: Site.name(url), url: url, letter: Site.letter(url))
        animate(.easeOut(duration: Movimento.abaNova)) { strip.open(tab, from: opener.id, activate: activate) }
        let page = makePage(tab.id, opener: opener.visit)
        page.load(url, arrival: .link)
    }

    /// The web view WebKit asks for when a page opens a window.
    func openChild(of opener: TabPage, configuration: WKWebViewConfiguration, byScript: Bool) -> WKWebView {
        let tab = BrowserTab(title: "Carregando", url: URL(string: "about:blank"))
        animate(.easeOut(duration: Movimento.abaNova)) { strip.open(tab, from: opener.id, activate: true) }
        let page = makePage(tab.id, configuration: configuration, opener: opener.visit)
        page.arrival = .link
        if byScript { page.openedBy = opener.id }
        return page.web
    }

    func step(_ delta: Int) {
        var next = strip
        next.step(delta)
        select(next.activeID)
    }

    func select(number: Int) {
        var next = strip
        next.select(number: number)
        select(next.activeID)
    }

    /// Dragging one tab over another swaps their places.
    func move(_ id: UUID, to target: UUID) {
        animate(.easeOut(duration: Movimento.abaNova)) { strip.move(id, to: target) }
        app.scheduleSave()
    }

    // MARK: - On the page

    /// nil while the find field is closed.
    var findText: String?
    var findMissed = false
    var findFocus = 0

    func openFind() {
        guard activePage != nil else { return }
        command = nil
        findText = findText ?? ""
        findMissed = false
        findFocus += 1
    }

    func closeFind() {
        findText = nil
        findMissed = false
        if let web = activePage?.web { window?.makeFirstResponder(web) }
    }

    func find(backwards: Bool) {
        guard let web = activePage?.web, let text = findText, !text.isEmpty else { return openFind() }
        let configuration = WKFindConfiguration()
        configuration.backwards = backwards
        configuration.wraps = true
        Task {
            let result = try? await web.find(text, configuration: configuration)
            findMissed = result?.matchFound != true
        }
    }

    /// One step larger (1), smaller (-1) or back to the page's own size (0).
    func zoom(_ step: Int) {
        guard let web = activePage?.web else { return }
        let sizes: [CGFloat] = [0.5, 0.67, 0.75, 0.85, 1, 1.15, 1.25, 1.5, 1.75, 2, 2.5, 3]
        let now = sizes.enumerated().min { abs($0.element - web.pageZoom) < abs($1.element - web.pageZoom) }?.offset ?? 4
        web.pageZoom = step == 0 ? 1 : sizes[max(0, min(sizes.count - 1, now + step))]
    }

    func printPage() {
        guard let web = activePage?.web, let window else { return }
        let operation = web.printOperation(with: .shared)
        // Without a size WebKit prints nothing.
        operation.view?.frame = web.bounds
        operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
    }

    // MARK: - Going places

    /// Opens in the tab on screen. `arrival` says whether the page continues the way or starts another.
    func go(_ url: URL, arrival: TabPage.Arrival = .typed) {
        command = nil
        field = CommandState()
        let id = strip.activeID
        strip.update(id) { tab in
            tab.url = url
            tab.letter = Site.letter(url)
            tab.title = SearchEngine.search(in: url)?.query ?? Site.name(url)
        }
        let page = pages[id] ?? makePage(id)
        waiting[id] = nil
        asleep[id] = nil
        page.load(url, arrival: arrival)
        window?.makeFirstResponder(page.web)
    }

    func openInNewTab(_ url: URL) {
        newTab()
        go(url)
    }

    func search(_ engine: SearchEngine, _ query: String) {
        go(engine.url(for: query))
    }

    /// From the tab on screen: an address is opened, anything else is searched on this Mac.
    func go(typed: String) {
        switch Omnibox.read(typed) {
        case .address(let url): go(url)
        case .search(let query): search(app.primaryEngine, query)
        case nil: break
        }
    }

    func back() { activePage?.back() }
    func forward() { activePage?.forward() }
    func reload() { activePage?.reload() }
    func stop() { activePage?.stop() }

    /// A step of the Path: back to it if it is in this tab's history, else load it again.
    func revisit(_ url: URL) {
        guard let page = activePage else { return go(url) }
        if let item = page.web.backForwardList.backList.last(where: { $0.url == url }) {
            page.arrival = .history
            page.web.go(to: item)
        } else if page.url != url {
            go(url, arrival: .history)
        }
    }

    func openHit(_ hit: MemoryHit) {
        let page = activePage
        if let page, Store.pageKey(page.url ?? hit.page.url) == Store.pageKey(hit.page.url), page.url != nil,
            !page.isLoading
        {
            page.reveal = hit
            page.finished()
            return
        }
        go(hit.page.url)
        activePage?.reveal = hit
    }

    // MARK: - Panels and marks

    func toggle(_ wanted: Panel) {
        command = nil
        panel = panel == wanted ? nil : wanted
        if panel == .memory { memoryFocus += 1 }
    }

    /// Opens the memory with the cursor in its search.
    func searchMemory() {
        command = nil
        panel = .memory
        memoryFocus += 1
    }

    /// The web view of a tab, only if it already has one.
    func loadedPage(_ id: UUID) -> TabPage? {
        _ = loaded
        return pages[id]
    }

    var currentURL: URL? {
        strip.active.url.flatMap { ["http", "https"].contains($0.scheme ?? "") ? $0 : nil }
    }

    var isFavorite: Bool {
        _ = app.changes
        return currentURL.map(app.store.isFavorite) ?? false
    }

    func toggleFavorite() {
        guard let url = currentURL else { return }
        _ = try? app.store.toggleFavorite(url, title: strip.active.title)
        app.changed()
    }

    // MARK: - Sleeping tabs

    /// Gives a tab's memory back to the Mac. Only its look changes, and choosing it brings the page back.
    @discardableResult
    func sleep(_ id: UUID) -> Bool {
        guard id != strip.activeID, let page = pages[id] else { return false }
        waiting[id] = page.state
        asleep[id] = Nap(visit: page.visit)
        pages[id] = nil
        // A page opened from another can live in the same process, which then has to stay.
        let process = page.processID
        let shared = app.windows.contains { $0.pages.values.contains { $0.processID == process } }
        page.shutDown(endingProcess: process != nil && !shared)
        loaded += 1
        return true
    }

    /// Puts to sleep every tab left alone for `idle` seconds that loses nothing by it.
    func sleepIdle(after idle: TimeInterval) async {
        activePage?.seen = Date()
        // A download goes on through the page that started it.
        guard app.downloads.running.isEmpty else { return }
        for (id, page) in pages where Date().timeIntervalSince(page.seen) >= idle {
            guard id != strip.activeID, !isTied(page), await page.whyAwake() == nil else { continue }
            // The answer took a moment: the tab may have been chosen or closed meanwhile.
            if pages[id] === page, Date().timeIntervalSince(page.seen) >= idle { sleep(id) }
        }
    }

    /// A window a script opened talks to the one that opened it: both stay while both are open.
    private func isTied(_ page: TabPage) -> Bool {
        if let opener = page.openedBy, strip[opener] != nil { return true }
        return pages.values.contains { $0.openedBy == page.id }
    }

    // MARK: - Islands and later

    /// Neighbouring tabs that grew from the same search. A private window keeps no way, so it has none.
    var islands: [Island] {
        guard !isPrivate, strip.tabs.count > 1 else { return [] }
        _ = app.changes
        _ = loaded
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let since = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let tabs = strip.tabs.map { tab in
            let shown = pages[tab.id]?.visit ?? asleep[tab.id]?.visit
            return (id: tab.id, visit: shown ?? tab.url.flatMap { app.store.latestVisit(of: $0, since: since) })
        }
        return Islands.find(tabs: tabs, in: app.store.visits(from: since, to: Date().addingTimeInterval(60)))
    }

    func closeIsland(_ island: Island) {
        if island.tabs.count >= strip.tabs.count { newTab() }
        island.tabs.forEach { close($0) }
    }

    /// Puts the pages of these tabs aside to read later. The tabs stay where they are.
    func keepForLater(_ ids: [UUID]) {
        let tabs = ids.compactMap { strip[$0] }.filter { ["http", "https"].contains($0.url?.scheme ?? "") }
        guard !tabs.isEmpty else { return }
        Task {
            for tab in tabs {
                guard let url = tab.url else { continue }
                var minutes: Int?
                if let web = pages[tab.id]?.web {
                    let text = try? await web.callAsyncJavaScript(Scripts.text, contentWorld: Scripts.world) as? [String]
                    let words = text?.reduce(0) { $0 + $1.split(whereSeparator: \.isWhitespace).count } ?? 0
                    if words > 0 { minutes = Later.minutes(words: words) }
                }
                try? app.store.keepForLater(url, title: tab.title, minutes: minutes)
            }
            app.changed()
            say(tabs.count == 1 ? "Guardada para depois" : "\(tabs.count) páginas guardadas para depois")
        }
    }

    func say(_ text: String) {
        notice = text
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            if notice == text { notice = nil }
        }
    }

    // MARK: - Command bar

    func openCommand(_ text: String? = nil) {
        if strip.active.isNew {
            field.text = text ?? field.text
            suggest(field.text, into: &field)
            return
        }
        var state = CommandState()
        state.text = text ?? activePage?.url.map { SearchEngine.search(in: $0)?.query ?? $0.absoluteString } ?? ""
        if text != nil { suggest(state.text, into: &state) }
        command = state
    }

    func type(_ text: String, inBar: Bool) {
        if inBar {
            guard var state = command else { return }
            state.text = text
            suggest(text, into: &state)
            command = state
        } else {
            field.text = text
            suggest(text, into: &field)
        }
    }

    private func suggest(_ text: String, into state: inout CommandState) {
        let tabs = strip.tabs.compactMap { tab -> CommandList.OpenTab? in
            guard tab.id != strip.activeID, let url = tab.url else { return nil }
            return CommandList.OpenTab(id: tab.id, url: url, title: tab.title)
        }
        let now = Date()
        let read =
            isPrivate
            ? []
            : app.store.recall(text, limit: 6).map { hit in
                CommandList.Page(
                    url: hit.page.url, title: hit.page.title,
                    when: PathText.day(hit.page.lastRead, now: now, calendar: .current))
            }
        state.sections = CommandList.sections(
            for: text, tabs: tabs, read: read, external: app.engine,
            site: isPrivate ? nil : app.store.site(startingWith: text), own: app.searchesOwn)
        state.selection = CommandList.first(state.sections)
    }

    func moveSelection(_ step: Int, inBar: Bool) {
        var state = inBar ? command ?? CommandState() : field
        let rows = state.sections.flatMap(\.rows)
        guard !rows.isEmpty else { return }
        let current = rows.firstIndex { $0.id == state.selection } ?? 0
        state.selection = rows[(current + step + rows.count) % rows.count].id
        if inBar { command = state } else { field = state }
    }

    /// Return on the selected row. With Command it opens in another tab.
    func choose(_ row: CommandRow? = nil, inBar: Bool, newTab wantsTab: Bool = false) {
        let state = inBar ? command ?? CommandState() : field
        guard let row = row ?? state.sections.flatMap(\.rows).first(where: { $0.id == state.selection }) else {
            if !state.text.isEmpty { go(typed: state.text) }
            return
        }
        command = nil
        field = CommandState()
        switch row.action {
        case .open(let url): wantsTab ? openInNewTab(url) : go(url)
        case .switchTo(let id): select(id)
        case .search(let engine, let query):
            wantsTab ? openInNewTab(engine.url(for: query)) : search(engine, query)
        case .ask(let question):
            panel = .ask
            ask(question)
        }
    }

    /// With the hidden search on, Command-1 searches on this Mac and Command-2 outside.
    func searchNow(external: Bool, inBar: Bool) {
        let text = (inBar ? command?.text : field.text) ?? ""
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        search(external || !app.searchesOwn ? app.engine : .searchbr, text.trimmingCharacters(in: .whitespaces))
    }

    // MARK: - Asking

    func ask(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !questions.contains(where: { $0.answer == nil }) else { return }
        draftQuestion = ""
        let question = Question(text: text)
        questions.append(question)
        let passages = app.store.passages(for: text, current: currentURL)
        Task {
            let answer = await Assistant.answer(text, passages: passages)
            if let index = questions.firstIndex(where: { $0.id == question.id }) { questions[index].answer = answer }
        }
    }

    // MARK: - Keeping

    private func savedTab(_ tab: BrowserTab, active: Bool) -> Store.SavedTab {
        Store.SavedTab(
            url: tab.url, title: tab.title, letter: tab.letter, state: pages[tab.id]?.state ?? waiting[tab.id],
            active: active)
    }

    func savedTabs() -> [Store.SavedTab] {
        strip.tabs.map { savedTab($0, active: $0.id == strip.activeID) }
    }

    func flush() {
        pages.values.forEach { $0.flush() }
    }

    func shutDown() {
        pages.values.forEach { $0.shutDown() }
        pages = [:]
    }

    /// With "Reduce motion" on, things change without moving.
    private func animate(_ animation: Animation, _ change: () -> Void) {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            change()
        } else {
            withAnimation(animation, change)
        }
    }
}
