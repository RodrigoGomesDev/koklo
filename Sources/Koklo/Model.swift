import AppKit
import KokloCore
import Observation
import SwiftUI
import WebKit

enum Panel: String, CaseIterable {
    case path, memory, ask, favorites, downloads, archive, weight, notes, spent

    /// The memory needs room for the sentences it finds.
    var width: CGFloat { self == .memory ? Medida.painelMemoria : Medida.painel }

    var label: String {
        switch self {
        case .path: "Rastro"
        case .memory: "Memória"
        case .ask: "Perguntar"
        case .favorites: "Favoritos"
        case .downloads: "Baixados"
        case .archive: "Arquivadas"
        case .weight: "Peso"
        case .notes: "Anotações"
        case .spent: "Tempo"
        }
    }

    var symbol: String {
        switch self {
        case .path: "text.alignleft"
        case .memory: "bookmark"
        case .ask: "bubble.left"
        case .favorites: "star"
        case .downloads: "arrow.down.to.line"
        case .archive: "archivebox"
        case .weight: "scalemass"
        case .notes: "highlighter"
        case .spent: "clock"
        }
    }
}

/// The pages of the settings, in one place over the page area.
enum Central: String, CaseIterable {
    case themes, shapes, newTab, tabs, search, memory, shortcuts, general

    var label: String {
        switch self {
        case .themes: "Temas"
        case .shapes: "Formas"
        case .newTab: "Nova aba"
        case .tabs: "Abas"
        case .search: "Busca"
        case .memory: "Memória"
        case .shortcuts: "Atalhos"
        case .general: "Geral"
        }
    }

    var symbol: String {
        switch self {
        case .themes: "paintpalette"
        case .shapes: "square.on.circle"
        case .newTab: "plus.square"
        case .tabs: "square.on.square"
        case .search: "magnifyingglass"
        case .memory: "bookmark"
        case .shortcuts: "keyboard"
        case .general: "gearshape"
        }
    }
}

/// The command bar, or the suggestions under the new tab field.
struct CommandState: Equatable {
    var text = ""
    var sections: [CommandSection] = []
    var selection: String?
    /// What is chosen opens in a tab of its own.
    var opensNew = false
    /// And that tab goes beside the one on screen.
    var beside = false
}

/// A tab sounding out of sight, as the sidebar shows it.
struct NowPlaying: Identifiable, Equatable {
    let id: UUID
    var sound: Sound
    var title: String
    var subtitle: String
    var url: URL?
    var letter: String
}

/// What is having its name typed in the sidebar.
enum Renaming: Equatable {
    case tab(UUID), pin(Int64), space(Int64)
}

/// One window: its spaces and their tabs, what is open beside the page and what is being typed.
@MainActor @Observable
final class BrowserModel {
    @ObservationIgnored let app: Browser
    let isPrivate: Bool
    /// The tabs of each space. Only the current one is on screen.
    private var strips: [Int64: TabStrip]
    private(set) var space: Int64
    /// Which way the last change of space went, for the sideways movement.
    private(set) var spaceStep = 1
    var panel: Panel?
    /// The settings page on screen, nil while they are away.
    var central: Central?
    /// Where they were left.
    @ObservationIgnored private var centralLast = Central.themes
    /// The panels, offered from the foot of the sidebar.
    var libraryOpen = false
    /// nil while the command bar is closed.
    var command: CommandState?
    /// What is typed in the new tab field, and what it suggests.
    var field = CommandState()
    /// Bumped to put the cursor in that field.
    private(set) var fieldFocus = 0
    var renaming: Renaming?
    var memoryQuery = ""
    /// The memory card showing "Por que aqui?".
    var explained: Int64?
    var questions: [Question] = []
    var draftQuestion = ""
    /// Counts the pages that arrived in each tab on screen, for the arrival movement.
    private(set) var arrivals: [UUID: Int] = [:]
    /// The sidebar was put away; the mouse at the left edge brings it back for a moment.
    private(set) var sidebarHidden = false
    var peeking = false
    /// Bumped to put the cursor in the memory search.
    var memoryFocus = 0
    /// Counts web views made and let go, so the sidebar notices.
    private var loaded = 0
    /// Tabs that gave their memory back. What they had waits in `waiting`.
    private(set) var asleep: [UUID: Nap] = [:]
    /// What each tab weighs, filled while someone is looking.
    private(set) var weighed: [Weighed] = []
    /// What the whole app weighs, every window of it.
    private(set) var weight = 0
    /// Said for a moment over the page.
    private(set) var notice: String?
    /// What each tab is playing, or had paused from the sidebar.
    private(set) var sounds: [UUID: Sound] = [:]
    /// A page looked at over this one, which is no tab yet.
    private(set) var peek: Peek?
    /// Everything is put away behind a plain face.
    private(set) var hidden = false
    /// Those tabs, the one that started last first.
    private var heard: [UUID] = []
    @ObservationIgnored private var listening = false

    struct Peek {
        var page: TabPage
        /// The step of the way it was asked from.
        var parent: Int64?
        var from: UUID
    }

    struct Weighed: Identifiable, Equatable {
        enum State: Equatable {
            case onScreen, idle, asleep
            /// Why it can't sleep now.
            case held(String)
        }

        var id: UUID
        var title: String
        var url: URL?
        var letter: String
        var bytes: Int
        var state: State
    }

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

    /// The saved tabs come with the space that was showing first.
    init(app: Browser, isPrivate: Bool, tabs saved: [Store.SavedTab] = []) {
        self.app = app
        self.isPrivate = isPrivate
        let known = isPrivate ? [] : app.store.spaces().map(\.id)
        let first = known.first ?? 0
        var tabs: [Int64: [BrowserTab]] = [:]
        var active: [Int64: UUID] = [:]
        var pairs: [Int64: [UUID]] = [:]
        var states: [UUID: Data] = [:]
        var showing: Int64?
        for kept in saved {
            let home = known.contains(kept.space) ? kept.space : first
            var tab = BrowserTab(title: kept.title, url: kept.url, letter: kept.letter, pin: kept.pin)
            tab.name = kept.name
            tab.seen = kept.seen ?? Date()
            tabs[home, default: []].append(tab)
            if kept.active { active[home] = tab.id }
            if kept.beside { pairs[home, default: []].append(tab.id) }
            states[tab.id] = kept.state
            showing = showing ?? home
        }
        let current = showing ?? first
        var strips: [Int64: TabStrip] = [:]
        for (home, list) in tabs { strips[home] = TabStrip(list, active: active[home], pair: pairs[home] ?? []) }
        if strips[current] == nil { strips[current] = TabStrip([]) }
        self.strips = strips
        space = current
        waiting = states
        sidebarHidden = app.store.setting("sidebar") == "hidden"
    }

    var sidebarShows: Bool { !sidebarHidden || peeking }

    func toggleSidebar() {
        animate(.snappy(duration: 0.26)) {
            sidebarHidden.toggle()
            peeking = false
        }
        try? app.store.set("sidebar", sidebarHidden ? "hidden" : "shown")
    }

    var isFront: Bool { window?.isKeyWindow == true }

    // MARK: - The strip on screen

    var strip: TabStrip { strips[space] ?? TabStrip([]) }

    private func edit(_ home: Int64? = nil, _ change: (inout TabStrip) -> Void) {
        let key = home ?? space
        var strip = strips[key] ?? TabStrip([])
        change(&strip)
        strips[key] = strip
    }

    private func home(of id: UUID) -> Int64? { strips.first { $0.value[id] != nil }?.key }

    /// A tab of any space.
    func tab(_ id: UUID) -> BrowserTab? { home(of: id).flatMap { strips[$0]?[id] } }

    private func update(_ id: UUID, _ change: (inout BrowserTab) -> Void) {
        if let home = home(of: id) { edit(home) { $0.update(id, change) } }
    }

    // MARK: - Pages

    /// The web view of the tab on screen; nil while it shows the new tab page.
    var activePage: TabPage? {
        _ = loaded
        let tab = strip.active
        return tab.isNew ? nil : pages[tab.id]
    }

    /// Web views are made when their tab is first shown. Called after every change of what is on screen, never
    /// while the window is being drawn.
    func showActive() {
        for id in strip.visible {
            pages[id]?.behind = false
            guard let tab = strip[id], !tab.isNew, pages[id] == nil, let url = tab.url else { continue }
            wake(id, url)
        }
    }

    /// A web view for a tab that has none, back where it was.
    @discardableResult
    private func wake(_ id: UUID, _ url: URL, behind: Bool = false) -> TabPage {
        let page = makePage(id, opener: asleep.removeValue(forKey: id)?.visit)
        page.behind = behind
        page.restore(state: waiting.removeValue(forKey: id), address: url)
        return page
    }

    private func makePage(_ id: UUID, configuration: WKWebViewConfiguration? = nil, opener: Int64? = nil) -> TabPage {
        let page = TabPage(id: id, model: self, configuration: configuration ?? self.configuration, opener: opener)
        pages[id] = page
        loaded += 1
        return page
    }

    private func drop(_ id: UUID) {
        pages.removeValue(forKey: id)?.shutDown()
        waiting[id] = nil
        asleep[id] = nil
        hear(nil, from: id)
    }

    func tabChanged(_ page: TabPage) {
        guard pages[page.id] === page, let url = page.failure?.address ?? page.url else { return }
        update(page.id) { tab in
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
        if strip.visible.contains(page.id) { arrivals[page.id, default: 0] += 1 }
    }

    // MARK: - Tabs

    /// What is on screen was just looked at.
    func touch() {
        let now = Date()
        for id in strip.visible {
            pages[id]?.seen = now
            update(id) { $0.seen = now }
        }
    }

    func select(_ id: UUID) {
        closePeek()
        guard let home = home(of: id) else { return }
        if home != space { show(space: home) }
        touch()
        command = nil
        central = nil
        field = CommandState()
        edit {
            $0.select(id)
            $0.dropBlanks()
        }
        touch()
        showActive()
        app.scheduleSave()
    }

    /// A blank tab, showing the new tab page.
    func newTab() {
        closePeek()
        command = nil
        central = nil
        field = CommandState()
        animate(.easeOut(duration: Movimento.abaNova)) {
            edit {
                if !$0.active.isNew { $0.open() }
            }
        }
        fieldFocus += 1
        app.scheduleSave()
    }

    /// Command-T: the bar comes up and what is chosen gets a tab of its own.
    func summon(beside: Bool = false) {
        closePeek()
        closeCentral()
        if strip.active.isNew {
            fieldFocus += 1
            return
        }
        command = CommandState(opensNew: true, beside: beside)
    }

    /// Closes a tab. A pinned one stays in the sidebar. Closing a lone blank tab closes the window.
    @discardableResult
    func close(_ id: UUID) -> Bool {
        guard let home = home(of: id), let strip = strips[home], let tab = strip[id] else { return true }
        if tab.isNew && strip.tabs.count == 1 {
            window?.performClose(nil)
            return false
        }
        if tab.url != nil && tab.pin == nil {
            closed.append(savedTab(tab, in: home))
            if closed.count > 25 { closed.removeFirst() }
        }
        let paired = strip.pair.contains(id)
        let wasActive = strip.activeID == id
        animate(.easeOut(duration: Movimento.abaNova)) {
            edit(home) { strip in
                strip.close(id)
                // Back to the one looked at last.
                if wasActive, !paired,
                    let last = strip.tabs.filter({ !$0.isNew }).max(by: { $0.seen < $1.seen })
                {
                    strip.select(last.id)
                }
            }
        }
        drop(id)
        showActive()
        app.scheduleSave()
        return true
    }

    var canReopen: Bool { !closed.isEmpty }

    func reopen() {
        guard let kept = closed.popLast() else { return }
        if kept.space != space, strips[kept.space] != nil { show(space: kept.space) }
        var tab = BrowserTab(title: kept.title, url: kept.url, letter: kept.letter)
        tab.name = kept.name
        waiting[tab.id] = kept.state
        animate(.easeOut(duration: Movimento.abaNova)) {
            edit {
                $0.add(tab, activate: true)
                $0.dropBlanks()
            }
        }
        showActive()
        app.scheduleSave()
    }

    /// A tab opened by a page, next to it.
    func open(_ url: URL, from opener: TabPage, activate: Bool) {
        let tab = BrowserTab(title: Site.name(url), url: url, letter: Site.letter(url))
        animate(.easeOut(duration: Movimento.abaNova)) {
            edit(home(of: opener.id)) { $0.open(tab, from: opener.id, activate: activate) }
        }
        let page = makePage(tab.id, opener: opener.visit)
        page.load(url, arrival: .link)
        app.scheduleSave()
    }

    /// The web view WebKit asks for when a page opens a window.
    func openChild(of opener: TabPage, configuration: WKWebViewConfiguration, byScript: Bool) -> WKWebView {
        let tab = BrowserTab(title: "Carregando", url: URL(string: "about:blank"))
        animate(.easeOut(duration: Movimento.abaNova)) {
            edit(home(of: opener.id)) { $0.open(tab, from: opener.id, activate: true) }
        }
        let page = makePage(tab.id, configuration: configuration, opener: opener.visit)
        page.arrival = .link
        if byScript { page.openedBy = opener.id }
        return page.web
    }

    // MARK: - The order of the sidebar

    var tiles: [Pin] {
        _ = app.changes
        return isPrivate ? [] : app.store.pins(in: nil)
    }

    var pins: [Pin] {
        _ = app.changes
        return isPrivate ? [] : app.store.pins(in: space)
    }

    /// The tabs of today's list: not the ones opened from a pin, nor the blank one.
    var today: [BrowserTab] { strip.tabs.filter { $0.pin == nil && !$0.isNew } }

    /// The tab of this space that shows a pin, when it is open.
    func tab(showing pin: Int64) -> BrowserTab? { strip.tabs.first { $0.pin == pin } }

    private enum Entry {
        case pin(Pin), tab(UUID)
    }

    /// From the top of the sidebar to the bottom.
    private var entries: [Entry] {
        (tiles + pins).filter { !$0.isFolder }.map(Entry.pin) + today.map { .tab($0.id) }
    }

    /// The next open tab (1) or the one before (-1).
    func step(_ delta: Int) {
        let open = entries.compactMap { entry -> UUID? in
            switch entry {
            case .pin(let pin): tab(showing: pin.id)?.id
            case .tab(let id): id
            }
        }
        guard !open.isEmpty else { return }
        let now = open.firstIndex(of: strip.activeID) ?? (delta > 0 ? -1 : 0)
        select(open[((now + delta) % open.count + open.count) % open.count])
    }

    /// Command-1 to Command-8 pick by place in the sidebar; Command-9 picks the last one.
    func select(number: Int) {
        let entries = entries
        let index = number == 9 ? entries.count - 1 : number - 1
        guard entries.indices.contains(index) else { return }
        switch entries[index] {
        case .pin(let pin): open(pin)
        case .tab(let id): select(id)
        }
    }

    /// Dragging a tab of today's list to another place in it, or a pinned one back into it.
    func move(_ id: UUID, before target: UUID?) {
        guard let tab = strip[id] else { return }
        if let pin = tab.pin { unpin(pin) }
        animate(.easeOut(duration: Movimento.abaNova)) { edit { $0.move(id, before: target) } }
        app.scheduleSave()
    }

    /// A tab goes to another space, which stays out of sight.
    func send(_ id: UUID, to other: Int64) {
        guard let from = home(of: id), from != other, let tab = strips[from]?[id],
            app.store.spaces().contains(where: { $0.id == other })
        else { return }
        if let pin = tab.pin {
            move(pin: pin, to: other)
            return
        }
        var moved = tab
        moved.opener = nil
        animate(.easeOut(duration: Movimento.abaNova)) { edit(from) { _ = $0.close(id) } }
        if strips[other] == nil { strips[other] = TabStrip([]) }
        edit(other) {
            $0.add(moved, activate: true)
            $0.dropBlanks()
        }
        showActive()
        app.scheduleSave()
    }

    // MARK: - Pinned

    func open(_ pin: Pin) {
        if pin.isFolder {
            try? app.store.setFolder(pin.id, open: !pin.open)
            animate(.easeOut(duration: Movimento.abaNova)) { app.changed() }
            return
        }
        guard let url = pin.url else { return }
        if let tab = tab(showing: pin.id) {
            select(tab.id)
            return
        }
        touch()
        command = nil
        central = nil
        // A tile is the same in every space: the tab it has comes along, instead of the page loading twice.
        let tab: BrowserTab
        if pin.space == nil,
            let (from, open) = strips.lazy.compactMap({ home, strip in
                strip.tabs.first { $0.pin == pin.id }.map { (home, $0) }
            }).first
        {
            edit(from) { _ = $0.close(open.id) }
            tab = open
        } else {
            let title = pin.title.isEmpty ? PathText.siteName(Site.name(url)) : pin.title
            tab = BrowserTab(title: title, url: url, letter: Site.letter(url), pin: pin.id)
        }
        edit {
            $0.add(tab, activate: true)
            $0.dropBlanks()
        }
        touch()
        showActive()
        app.scheduleSave()
    }

    /// Back to the address that was pinned.
    func goHome(_ pin: Pin) {
        open(pin)
        if let url = pin.url, strip.active.url != url { go(url) }
    }

    /// Keeps a tab in the sidebar: among a space's pins, in a folder, or with no space, among the tiles.
    func keep(_ id: UUID, in home: Int64?, folder: Int64? = nil, before: Int64? = nil) {
        guard !isPrivate, let tab = tab(id), let url = tab.url, ["http", "https"].contains(url.scheme ?? "") else {
            return
        }
        animate(.easeOut(duration: Movimento.abaNova)) {
            if let pin = tab.pin {
                try? app.store.movePin(pin, space: home, folder: folder, before: before)
            } else if let made = try? app.store.addPin(
                url, title: tab.label, space: home, folder: folder, before: before)
            {
                update(id) {
                    $0.pin = made.id
                    $0.name = nil
                }
            }
            app.changed()
        }
        app.scheduleSave()
    }

    func move(pin: Int64, to home: Int64?, folder: Int64? = nil, before: Int64? = nil) {
        guard pin != before else { return }
        animate(.easeOut(duration: Movimento.abaNova)) {
            try? app.store.movePin(pin, space: home, folder: folder, before: before)
            app.windows.forEach { $0.follow(pin, to: home) }
            app.changed()
        }
        app.scheduleSave()
    }

    /// The tabs showing a pin go where it went. Tiles are in every space, so theirs stay.
    private func follow(_ pin: Int64, to home: Int64?) {
        guard let home else { return }
        for (from, strip) in strips where from != home {
            for tab in strip.tabs where tab.pin == pin {
                edit(from) { _ = $0.close(tab.id) }
                if strips[home] == nil { strips[home] = TabStrip([]) }
                edit(home) {
                    $0.add(tab, activate: false)
                    $0.dropBlanks()
                }
            }
        }
        showActive()
    }

    /// Takes a pin out of the sidebar. Its tab, where open, goes back to today's list.
    func unpin(_ pin: Int64) {
        animate(.easeOut(duration: Movimento.abaNova)) {
            try? app.store.removePin(pin)
            app.windows.forEach { $0.release(pin) }
            app.changed()
        }
        app.scheduleSave()
    }

    private func release(_ pin: Int64) {
        for (home, strip) in strips {
            for tab in strip.tabs where tab.pin == pin { edit(home) { $0.update(tab.id) { $0.pin = nil } } }
        }
    }

    /// A pinned page dragged down among today's tabs.
    func unpin(_ pin: Int64, before target: UUID?) {
        guard let kept = app.store.keptPin(pin), let url = kept.url else { return }
        if let tab = tab(showing: pin) {
            move(tab.id, before: target)
        } else {
            var tab = BrowserTab(title: kept.title, url: url, letter: Site.letter(url))
            tab.seen = Date()
            edit {
                $0.add(tab, activate: false)
                $0.move(tab.id, before: target)
            }
            unpin(pin)
        }
    }

    func addFolder() {
        guard !isPrivate, let folder = try? app.store.addPin(nil, title: "Nova pasta", space: space) else { return }
        app.changed()
        renaming = .pin(folder.id)
    }

    func rename(_ what: Renaming, to typed: String) {
        let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        renaming = nil
        switch what {
        case .tab(let id):
            update(id) { $0.name = name.isEmpty ? nil : name }
            app.scheduleSave()
        case .pin(let id):
            guard !name.isEmpty else { return }
            try? app.store.renamePin(id, name)
        case .space(let id):
            guard !name.isEmpty, var space = app.store.spaces().first(where: { $0.id == id }) else { return }
            space.name = name
            try? app.store.updateSpace(space)
        }
        app.changed()
    }

    // MARK: - Spaces

    var spaces: [Space] {
        _ = app.changes
        return isPrivate ? [] : app.store.spaces()
    }

    func show(space id: Int64) {
        guard !isPrivate, id != space else { return }
        let order = app.store.spaces().map(\.id)
        guard let to = order.firstIndex(of: id) else { return }
        touch()
        command = nil
        field = CommandState()
        renaming = nil
        spaceStep = to > (order.firstIndex(of: space) ?? 0) ? 1 : -1
        if strips[id] == nil { strips[id] = TabStrip([]) }
        closePeek()
        app.follow(self, to: id)
        animate(.snappy(duration: 0.28)) { space = id }
        touch()
        showActive()
        app.scheduleSave()
    }

    func stepSpace(_ delta: Int) {
        let order = spaces.map(\.id)
        guard let now = order.firstIndex(of: space), order.indices.contains(now + delta) else { return }
        show(space: order[now + delta])
    }

    func addSpace() {
        guard !isPrivate else { return }
        let used = Set(spaces.map(\.symbol))
        let symbol = Space.symbols.first { !used.contains($0) } ?? Space.symbols[0]
        guard let made = try? app.store.addSpace(name: "Novo espaço", symbol: symbol) else { return }
        app.changed()
        show(space: made.id)
        renaming = .space(made.id)
    }

    func wear(_ symbol: String, space id: Int64) {
        guard var space = app.store.spaces().first(where: { $0.id == id }) else { return }
        space.symbol = symbol
        try? app.store.updateSpace(space)
        app.changed()
    }

    func removeSpace(_ id: Int64) {
        let others = app.store.spaces().filter { $0.id != id }
        guard let other = others.first else { return }
        app.windows.forEach { $0.leave(space: id, for: other.id) }
        try? app.store.removeSpace(id)
        app.changed()
        app.scheduleSave()
    }

    private func leave(space id: Int64, for other: Int64) {
        if space == id { show(space: other) }
        strips[id]?.tabs.forEach { drop($0.id) }
        strips[id] = nil
    }

    // MARK: - Side by side

    func openBeside(_ id: UUID) {
        guard home(of: id) == space else { return }
        animate(.snappy(duration: 0.28)) { edit { $0.split(with: id) } }
        touch()
        showActive()
        app.scheduleSave()
    }

    func endSplit() {
        animate(.snappy(duration: 0.28)) { edit { $0.unsplit() } }
        app.scheduleSave()
    }

    // MARK: - Put away

    private func putAway(_ id: UUID) {
        guard let home = home(of: id), let tab = strips[home]?[id], tab.pin == nil else { return }
        // A site that is not to be remembered is not put away either: it is just closed.
        if !isPrivate, let url = tab.url, ["http", "https"].contains(url.scheme ?? ""), !app.store.isExcluded(url) {
            try? app.store.archive(url, title: tab.label, space: home)
        }
        edit(home) { $0.close(id) }
        drop(id)
    }

    /// "Limpar": everything in today's list goes to the archive.
    func clearToday() {
        let ids = today.map(\.id)
        guard !ids.isEmpty else { return }
        animate(.snappy(duration: 0.28)) { ids.forEach(putAway) }
        showActive()
        app.changed()
        app.scheduleSave()
    }

    /// Puts away what was left alone too long, in every space. A tab that is busy waits.
    func archiveExpired(now: Date = Date()) {
        let hours = app.store.archiveHours
        guard !isPrivate, hours > 0 else { return }
        let old = strips.values.flatMap { Archiving.expired($0, after: TimeInterval(hours) * 3600, now: now) }
            .filter { pages[$0]?.busy != true && sounds[$0] == nil }
        guard !old.isEmpty else { return }
        animate(.snappy(duration: 0.28)) { old.forEach(putAway) }
        app.changed()
        app.scheduleSave()
    }

    func bringBack(_ item: Archived) {
        if app.store.spaces().contains(where: { $0.id == item.space }) { show(space: item.space) }
        openInNewTab(item.url)
        try? app.store.removeArchived(item.id)
        app.changed()
    }

    // MARK: - On the page

    /// nil while the find field is closed.
    var findText: String?
    var findMissed = false
    var findFocus = 0

    func openFind() {
        guard activePage != nil else { return }
        command = nil
        closeCentral()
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
        closePeek()
        command = nil
        central = nil
        field = CommandState()
        let id = strip.activeID
        update(id) { tab in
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

    /// Goes where the command bar was asked to: here, to a tab of its own, or beside this one.
    private func reach(_ url: URL, newTab wantsTab: Bool, beside: Bool) {
        if beside && !strip.active.isNew {
            let left = strip.activeID
            openInNewTab(url)
            let right = strip.activeID
            edit {
                $0.select(left)
                $0.split(with: right)
                $0.select(right)
            }
            showActive()
        } else if wantsTab && !strip.active.isNew {
            openInNewTab(url)
        } else {
            go(url)
        }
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

    /// Goes to the page of an annotation, and to the passage when it is one.
    func open(_ item: Annotation) {
        if let page = activePage, page.url.map(Store.pageKey) == Store.pageKey(item.url) {
            page.seek = item.isNote ? nil : item.quote
            page.noteDismissed = false
            page.finished()
            return
        }
        go(item.url)
        activePage?.seek = item.isNote ? nil : item.quote
    }

    func remove(_ item: Annotation) {
        try? app.store.removeAnnotation(item.id)
        for page in app.windows.flatMap({ $0.pages.values }) where page.url.map(Store.pageKey) == Store.pageKey(item.url) {
            page.loadAnnotations()
            Task { await page.paintMarks() }
        }
        app.changed()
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

    // MARK: - Peeking

    func peek(_ url: URL, from opener: TabPage) {
        // A link inside the peek takes the peek there.
        if let peek, opener === peek.page {
            peek.page.load(url, arrival: .link)
            return
        }
        closePeek()
        let page = TabPage(id: UUID(), model: self, configuration: configuration)
        // No step of the way and no memory until it is kept as a tab.
        page.behind = true
        page.load(url, arrival: .link)
        peek = Peek(page: page, parent: opener.visit, from: opener.id)
    }

    func closePeek() {
        guard let held = peek else { return }
        peek = nil
        held.page.shutDown()
    }

    /// The page stays as it is and gets a tab of its own, without loading again.
    func keepPeek() {
        guard let held = peek, let url = held.page.web.url ?? held.page.url else { return }
        peek = nil
        let title = held.page.title
        let tab = BrowserTab(id: held.page.id, title: title, url: url, letter: Site.letter(url))
        pages[tab.id] = held.page
        loaded += 1
        animate(.easeOut(duration: Movimento.abaNova)) {
            edit(home(of: held.from)) { $0.open(tab, from: held.from, activate: true) }
        }
        held.page.join(from: held.parent)
        app.changed()
        app.scheduleSave()
    }

    // MARK: - Shell

    /// Sound and video stop where they are, in every tab, and come back with the face.
    func hide(_ on: Bool) {
        guard on != hidden else { return }
        hidden = on
        for page in Array(pages.values) + [peek?.page].compactMap({ $0 }) {
            page.web.setAllMediaPlaybackSuspended(on) {}
        }
        if on { window?.makeFirstResponder(nil) } else { showActive() }
    }

    func toggle(_ wanted: Panel) {
        command = nil
        libraryOpen = false
        // Over the settings, asking for a panel shows it, even the one that was open under them.
        panel = panel == wanted && central == nil ? nil : wanted
        closeCentral()
        if panel == .memory { memoryFocus += 1 }
    }

    // MARK: - Settings

    func openCentral(_ page: Central? = nil) {
        closePeek()
        command = nil
        libraryOpen = false
        central = page ?? centralLast
        centralLast = central ?? .themes
        // The keys stop going to the page underneath.
        window?.makeFirstResponder(nil)
    }

    func closeCentral() {
        guard central != nil else { return }
        central = nil
        showActive()
    }

    func toggleCentral() {
        if central == nil { openCentral() } else { closeCentral() }
    }

    /// The dots on links already read come or go at once.
    func markLinks() {
        app.windows.flatMap { $0.pages.values }.forEach { page in Task { await page.markRead() } }
    }

    /// Windows and pages keep some colors of their own, given again here.
    func restyled() {
        (window as? BrowserWindow)?.dress()
        pages.values.forEach { $0.restyle() }
    }

    /// Opens the memory with the cursor in its search.
    func searchMemory() {
        command = nil
        closeCentral()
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
        guard !strip.visible.contains(id), let page = pages[id] else { return false }
        waiting[id] = page.state
        asleep[id] = Nap(visit: page.visit)
        pages[id] = nil
        hear(nil, from: id)
        // A page opened from another can live in the same process, which then has to stay.
        let process = page.processID
        let shared = app.windows.contains { $0.pages.values.contains { $0.processID == process } }
        page.shutDown(endingProcess: process != nil && !shared)
        loaded += 1
        return true
    }

    /// Puts to sleep every tab left alone for `idle` seconds that loses nothing by it.
    func sleepIdle(after idle: TimeInterval) async {
        touch()
        // A download goes on through the page that started it.
        guard app.downloads.running.isEmpty else { return }
        for (id, page) in pages where Date().timeIntervalSince(page.seen) >= idle {
            // Zero is the Mac out of memory: then nothing is kept on for its count.
            if idle > 0, staysOn(id) { continue }
            guard await whyHeld(id, page) == nil else { continue }
            // The answer took a moment: the tab may have been chosen or closed meanwhile.
            if pages[id] === page, Date().timeIntervalSince(page.seen) >= idle { sleep(id) }
        }
    }

    /// Why a tab has to stay awake, or nil.
    private func whyHeld(_ id: UUID, _ page: TabPage) async -> String? {
        if strip.visible.contains(id) { return "na tela" }
        if sounds[id] != nil { return "tocando" }
        if isTied(page) { return "ligada a outra aba" }
        return await page.whyAwake()
    }

    // MARK: - Weight

    /// The web processes of every page of the app, and how many tabs live in each.
    private var sharing: [Int: Int] {
        app.windows.flatMap { $0.pages.values.compactMap(\.processID) }.reduce(into: [:]) { $0[$1, default: 0] += 1 }
    }

    /// The app, the processes of its pages and the two WebKit keeps for all of them.
    func totalWeight() -> Int {
        var processes: Set<Int> = [Int(ProcessInfo.processInfo.processIdentifier)]
        for model in app.windows {
            for page in Array(model.pages.values) + [model.peek?.page].compactMap({ $0 }) {
                processes.formUnion([page.processID].compactMap { $0 })
                processes.formUnion(
                    [
                        Footprint.process("_gpuProcessIdentifier", of: page.web),
                        Footprint.process("_networkProcessIdentifier", of: page.web.configuration.websiteDataStore),
                    ].compactMap { $0 })
            }
        }
        return processes.reduce(0) { $0 + Footprint.of($1) }
    }

    /// Measures every tab of this window, the heaviest first.
    func weigh() async {
        let shared = sharing
        var list: [Weighed] = []
        for tab in strips.values.flatMap(\.tabs) where !tab.isNew {
            var bytes = 0
            var state = Weighed.State.asleep
            if let page = pages[tab.id] {
                if let process = page.processID { bytes = Footprint.of(process) / max(1, shared[process] ?? 1) }
                if strip.visible.contains(tab.id) {
                    state = .onScreen
                } else {
                    state = await whyHeld(tab.id, page).map(Weighed.State.held) ?? .idle
                }
            }
            list.append(
                Weighed(id: tab.id, title: tab.label, url: tab.url, letter: tab.letter, bytes: bytes, state: state))
        }
        let sorted = list.sorted { ($0.bytes, $1.title) > ($1.bytes, $0.title) }
        if weighed != sorted { weighed = sorted }
        weight = totalWeight()
    }

    /// Puts away a tab by hand, when it loses nothing by it.
    func rest(_ id: UUID) async {
        guard let page = pages[id] else { return }
        if let why = await whyHeld(id, page) {
            say("Fica acordada: \(why)")
        } else if pages[id] === page {
            sleep(id)
        }
        await weigh()
    }

    /// The tabs of this window that could go, with what each would give back.
    func restable(after idle: TimeInterval) async -> [Weight.Idle] {
        let shared = sharing
        var list: [Weight.Idle] = []
        for (id, page) in pages where Date().timeIntervalSince(page.seen) >= idle && !staysOn(id) {
            guard await whyHeld(id, page) == nil, let process = page.processID, shared[process] == 1 else { continue }
            list.append(Weight.Idle(id: id, bytes: Footprint.of(process), seen: page.seen))
        }
        return list
    }

    /// A window a script opened talks to the one that opened it: both stay while both are open.
    private func isTied(_ page: TabPage) -> Bool {
        if let opener = page.openedBy, tab(opener) != nil { return true }
        return pages.values.contains { $0.openedBy == page.id }
    }

    // MARK: - Sound

    /// Once a second: asks the tabs that can be heard, or could a moment ago, what they are playing.
    func listen() async {
        guard !listening else { return }
        listening = true
        defer { listening = false }
        for (id, page) in pages where page.audible == true || sounds[id] != nil {
            let sound = await page.sound()
            if pages[id] === page { hear(sound, from: id) }
        }
    }

    private func hear(_ sound: Sound?, from id: UUID) {
        guard sounds[id] != sound else { return }
        animate(.snappy(duration: 0.26)) {
            if sound == nil {
                heard.removeAll { $0 == id }
            } else if sounds[id] == nil {
                heard.insert(id, at: 0)
            }
            sounds[id] = sound
        }
    }

    /// The last two heard from that are not on screen.
    var nowPlaying: [NowPlaying] {
        let cards = heard.compactMap { id -> NowPlaying? in
            guard let sound = sounds[id], !strip.visible.contains(id), let tab = tab(id) else { return nil }
            let site = tab.url.map { PathText.siteName(Site.name($0)) } ?? ""
            return NowPlaying(
                id: id, sound: sound, title: sound.title.isEmpty ? tab.label : sound.title,
                subtitle: sound.artist.isEmpty ? site : sound.artist, url: tab.url, letter: tab.letter)
        }
        return Array(cards.prefix(2))
    }

    func togglePlay(_ id: UUID) async {
        guard let page = pages[id], let sound = sounds[id] else { return }
        await page.setPlaying(!sound.playing)
        let now = await page.sound()
        if pages[id] === page { hear(now, from: id) }
    }

    func toggleMute(_ id: UUID) async {
        guard let page = pages[id], let sound = sounds[id] else { return }
        await page.setMuted(!sound.muted)
        let now = await page.sound()
        if pages[id] === page { hear(now, from: id) }
    }

    // MARK: - Unread

    /// How much waits to be read behind a pin, in whichever window has it open.
    func unread(pin: Int64) -> Int? {
        for model in app.windows {
            for strip in model.strips.values {
                if let tab = strip.tabs.first(where: { $0.pin == pin }), let url = tab.url {
                    return Unread.count(title: tab.title, url: url)
                }
            }
        }
        return nil
    }

    /// Mail and messages that are kept stay open, or their count would stand still.
    private func staysOn(_ id: UUID) -> Bool {
        guard app.messagesStayOn, let tab = tab(id), tab.pin != nil, let url = tab.url else { return false }
        return Unread.isMessaging(url)
    }

    /// Opens, out of sight, the mail and messages kept at the top or pinned, so that what waits there is counted.
    func wakeMessages() {
        guard !isPrivate, app.messagesStayOn else { return }
        let kept = app.store.pins(in: nil) + app.store.spaces().flatMap { app.store.pins(in: $0.id) }
        for pin in kept where !pin.isFolder {
            guard let url = pin.url, Unread.isMessaging(url) else { continue }
            if let open = strips.values.lazy.compactMap({ strip in strip.tabs.first { $0.pin == pin.id } }).first {
                if pages[open.id] == nil, let address = open.url { wake(open.id, address, behind: true) }
            } else {
                let title = pin.title.isEmpty ? PathText.siteName(Site.name(url)) : pin.title
                let tab = BrowserTab(title: title, url: url, letter: Site.letter(url), pin: pin.id)
                edit(pin.space ?? space) { $0.add(tab, activate: false) }
                wake(tab.id, url, behind: true)
            }
        }
        app.scheduleSave()
    }

    // MARK: - Islands and later

    /// Neighbouring tabs that grew from the same search. A private window keeps no way, so it has none.
    var islands: [Island] {
        guard !isPrivate, today.count > 1 else { return [] }
        _ = app.changes
        _ = loaded
        let calendar = Calendar.current
        let midnight = calendar.startOfDay(for: Date())
        let since = calendar.date(byAdding: .day, value: -1, to: midnight) ?? midnight
        let tabs = today.map { tab in
            let shown = pages[tab.id]?.visit ?? asleep[tab.id]?.visit
            return (id: tab.id, visit: shown ?? tab.url.flatMap { app.store.latestVisit(of: $0, since: since) })
        }
        return Islands.find(tabs: tabs, in: app.store.visits(from: since, to: Date().addingTimeInterval(60)))
    }

    func closeIsland(_ island: Island) {
        island.tabs.forEach { close($0) }
    }

    /// Puts the pages of these tabs aside to read later. The tabs stay where they are.
    func keepForLater(_ ids: [UUID]) {
        let tabs = ids.compactMap { tab($0) }.filter { ["http", "https"].contains($0.url?.scheme ?? "") }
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
        closeCentral()
        if strip.active.isNew {
            field.text = text ?? field.text
            suggest(field.text, into: &field)
            fieldFocus += 1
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
        let tabs = strips.values.flatMap(\.tabs).compactMap { tab -> CommandList.OpenTab? in
            guard tab.id != strip.activeID, let url = tab.url else { return nil }
            return CommandList.OpenTab(id: tab.id, url: url, title: tab.label)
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
        let past = isPrivate ? nil : app.store.pastSearch(text, now: now)
        let before =
            past.map { past in
                past.opened.map {
                    CommandList.Page(
                        url: $0.url, title: $0.title, when: PathText.day(past.at, now: now, calendar: .current))
                }
            } ?? []
        state.sections = CommandList.sections(
            for: text, tabs: tabs, read: read, external: app.engine,
            site: isPrivate ? nil : app.store.site(startingWith: text), own: app.searchesOwn,
            before: before)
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
        let new = wantsTab || state.opensNew
        guard let row = row ?? state.sections.flatMap(\.rows).first(where: { $0.id == state.selection }) else {
            switch Omnibox.read(state.text) {
            case .address(let url): reach(url, newTab: new, beside: state.beside)
            case .search(let query): reach(app.primaryEngine.url(for: query), newTab: new, beside: state.beside)
            case nil: break
            }
            return
        }
        command = nil
        field = CommandState()
        switch row.action {
        case .open(let url): reach(url, newTab: new, beside: state.beside)
        // Only a tab of this space can go beside; one from another is just gone to.
        case .switchTo(let id): state.beside && home(of: id) == space ? openBeside(id) : select(id)
        case .search(let engine, let query): reach(engine.url(for: query), newTab: new, beside: state.beside)
        case .ask(let question):
            panel = .ask
            ask(question)
        }
    }

    /// With the hidden search on, Command-1 searches on this Mac and Command-2 outside.
    func searchNow(external: Bool, inBar: Bool) {
        let state = inBar ? command ?? CommandState() : field
        let text = state.text.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        let engine = external || !app.searchesOwn ? app.engine : .searchbr
        reach(engine.url(for: text), newTab: state.opensNew, beside: state.beside)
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

    private func savedTab(_ tab: BrowserTab, in home: Int64) -> Store.SavedTab {
        Store.SavedTab(
            url: tab.url, title: tab.title, letter: tab.letter, state: pages[tab.id]?.state ?? waiting[tab.id],
            active: tab.id == strips[home]?.activeID, space: home, pin: tab.pin, name: tab.name, seen: tab.seen,
            beside: strips[home]?.pair.contains(tab.id) == true)
    }

    /// The space on screen comes first, which is how the next launch knows it.
    func savedTabs() -> [Store.SavedTab] {
        let others = strips.keys.filter { $0 != space }.sorted()
        return ([space] + others).flatMap { home -> [Store.SavedTab] in
            let tabs = strips[home]?.tabs ?? []
            // A space with nothing but its blank tab has nothing to bring back.
            if home != space && tabs.count == 1 && tabs[0].isNew { return [] }
            return tabs.map { savedTab($0, in: home) }
        }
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
