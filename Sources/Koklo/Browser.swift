import AppKit
import KokloCore
import Observation
import WebKit

/// Where the app keeps its files. Debug builds can point elsewhere, so tests never touch real memory.
struct Folders {
    let data: URL
    let downloads: URL
    /// The searchbr index, when there is one on this Mac.
    let index: URL?

    static func standard() -> Folders {
        let files = FileManager.default
        let support = files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "Koklo")
        var data = support
        var downloads = files.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        #if DEBUG
            let arguments = CommandLine.arguments
            // Pictures and self tests never see the person's own files.
            if !Set(["--snapshot", "--selftest", "--web", "--weigh"]).isDisjoint(with: arguments) {
                data = files.temporaryDirectory.appending(path: "koklo-test-\(UUID().uuidString)")
                downloads = data.appending(path: "Downloads")
            }
            if let flag = arguments.firstIndex(of: "--data"), flag + 1 < arguments.count {
                data = URL(fileURLWithPath: arguments[flag + 1], isDirectory: true)
                downloads = data.appending(path: "Downloads")
            }
        #endif
        // Its own copy first, then the one inside the searchbr app.
        let bundled = "searchbr.app/Contents/Resources/site/idx"
        let candidates = [
            support.appending(path: "searchbr"),
            files.homeDirectoryForCurrentUser.appending(path: "Applications/\(bundled)"),
            URL(fileURLWithPath: "/Applications/\(bundled)"),
        ]
        var index = candidates.first { files.fileExists(atPath: $0.appending(path: "manifest.json").path) }
        if let chosen = ProcessInfo.processInfo.environment["KOKLO_INDEX"] { index = URL(fileURLWithPath: chosen) }
        return Folders(data: data, downloads: downloads, index: index)
    }
}

/// What all windows share: the file with everything kept, the search index, downloads and site icons.
@MainActor @Observable
final class Browser {
    @ObservationIgnored let folders: Folders
    @ObservationIgnored let store: Store
    @ObservationIgnored let searchbr: Searchbr?
    let downloads: Downloads
    let icons: SiteIcons
    /// Bumped when what is kept changes, so panels read it again.
    private(set) var changes = 0
    private(set) var engine: SearchEngine
    private(set) var remembers: Bool
    private(set) var ownSearch: Bool
    private(set) var tabsSleep: Bool
    private(set) var messagesStayOn: Bool

    @ObservationIgnored private(set) var windows: [BrowserModel] = []
    @ObservationIgnored private var saving: Task<Void, Never>?
    /// How long a tab is left alone before it sleeps.
    @ObservationIgnored var idleBeforeSleep: TimeInterval = 10 * 60
    @ObservationIgnored private var pressure: DispatchSourceMemoryPressure?
    @ObservationIgnored private var ticks = 0
    /// Tests shorten the time it takes for a page to count as read.
    @ObservationIgnored var secondsToRead: TimeInterval = 15

    init(folders: Folders) throws {
        self.folders = folders
        try FileManager.default.createDirectory(
            at: folders.data, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        store = try Store(path: folders.data.appending(path: "koklo.sqlite").path)
        searchbr = folders.index.flatMap { try? Searchbr(folder: $0) }
        downloads = Downloads(store: store, folder: folders.downloads)
        icons = SiteIcons(folder: folders.data.appending(path: "icons"))
        engine = store.externalEngine
        remembers = store.remembers
        ownSearch = store.ownSearch
        tabsSleep = store.tabsSleep
        messagesStayOn = store.messagesStayOn
        Paint.shared.wear(store.look)
        watchMemory()
    }

    // MARK: - Looks

    /// Changes how the app looks and keeps it. Every window follows.
    func restyle(_ change: (inout Look) -> Void) {
        let before = Paint.shared.look
        var look = before
        change(&look)
        guard look != before else { return }
        Paint.shared.wear(look)
        store.look = look
        if look.mode != before.mode { wearMode() }
        windows.forEach { $0.restyled() }
    }

    /// Light or dark as the Mac says, or as chosen here.
    func wearMode() {
        NSApp.appearance =
            switch Paint.shared.look.mode {
            case .auto: nil
            case .light: NSAppearance(named: .aqua)
            case .dark: NSAppearance(named: .darkAqua)
            }
    }

    /// Each space may have a theme of its own: the app wears the one of the window in front. A change of space
    /// says which is coming, so its theme is on before its tabs are.
    func follow(_ model: BrowserModel, to space: Int64? = nil) {
        guard !model.isPrivate else { return }
        let before = Paint.shared.theme
        Paint.shared.follow(space: space ?? model.space)
        if Paint.shared.theme != before { windows.forEach { $0.restyled() } }
    }

    func letTabsSleep(_ on: Bool) {
        store.tabsSleep = on
        tabsSleep = on
    }

    func keepMessagesOn(_ on: Bool) {
        store.messagesStayOn = on
        messagesStayOn = on
        if on { windows.first { !$0.isPrivate }?.wakeMessages() }
    }

    func sleepIdle(after idle: TimeInterval? = nil) async {
        guard tabsSleep else { return }
        for model in windows { await model.sleepIdle(after: idle ?? idleBeforeSleep) }
    }

    /// When the Mac runs short of memory, the tabs do not wait their turn.
    private func watchMemory() {
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let source = self.pressure else { return }
                let idle: TimeInterval = source.data.contains(.critical) ? 0 : 60
                Task { await self.sleepIdle(after: idle) }
            }
        }
        source.resume()
        pressure = source
    }

    /// The hidden search is on and its index is here.
    var searchesOwn: Bool { ownSearch && searchbr != nil }
    /// Where Return searches.
    var primaryEngine: SearchEngine { searchesOwn ? .searchbr : engine }

    func changed() { changes += 1 }

    func use(_ engine: SearchEngine) {
        store.externalEngine = engine
        self.engine = engine
    }

    func useOwnSearch(_ on: Bool) {
        store.ownSearch = on
        ownSearch = on
    }

    func remember(_ on: Bool) {
        store.remembers = on
        remembers = on
    }

    var welcomed: Bool { store.setting("welcomed") == "yes" }
    func welcome() {
        try? store.set("welcomed", "yes")
        changed()
    }

    // MARK: - Windows and the tabs they had

    func register(_ model: BrowserModel) { windows.append(model) }

    func unregister(_ model: BrowserModel) {
        model.shutDown()
        windows.removeAll { $0 === model }
    }

    /// Saves soon after a change, so a sudden quit loses little.
    func scheduleSave() {
        saving?.cancel()
        saving = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { self?.save() }
        }
    }

    func save() {
        let kept = windows.filter { !$0.isPrivate && !$0.closing }.map { $0.savedTabs() }
        // With the last window closed, what it had stays saved for the next launch.
        if !kept.isEmpty { try? store.saveSession(kept) }
    }

    /// Called once a second.
    func tick() {
        // Sleeping tabs goes on while another app is in front: that is when the memory is wanted.
        ticks += 1
        for model in windows { Task { await model.listen() } }
        if ticks % 10 == 0 {
            Task {
                await sleepIdle()
                await keepUnderLimit()
            }
        }
        if ticks % 60 == 0 { windows.forEach { $0.archiveExpired() } }
        guard NSApp.isActive else { return }
        for model in windows where model.isFront {
            model.activePage?.tick(secondsToRead: secondsToRead)
        }
    }

    /// Past the weight the person allowed, the tabs left alone longest go into the shell.
    func keepUnderLimit(after idle: TimeInterval = 60, bytes: Int? = nil) async {
        let limit = bytes ?? store.weightLimit * Weight.gigabyte
        guard limit > 0, downloads.running.isEmpty, let first = windows.first, first.totalWeight() > limit else {
            return
        }
        var owner: [UUID: BrowserModel] = [:]
        var candidates: [Weight.Idle] = []
        for model in windows {
            model.touch()
            for tab in await model.restable(after: idle) {
                owner[tab.id] = model
                candidates.append(tab)
            }
        }
        for id in Weight.toSleep(candidates, total: first.totalWeight(), limit: limit) { owner[id]?.sleep(id) }
    }

    func flush() {
        for model in windows { model.flush() }
        save()
    }
}
