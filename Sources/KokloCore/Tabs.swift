import Foundation

public struct BrowserTab: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    /// nil while the tab shows the new tab page.
    public var url: URL?
    /// Stands in for the site icon.
    public var letter: String
    /// The tab this one was opened from.
    public var opener: UUID?

    public init(id: UUID = UUID(), title: String, url: URL?, letter: String = "") {
        self.id = id
        self.title = title
        self.url = url
        self.letter = letter
    }

    public var isNew: Bool { url == nil }

    public static func blank() -> BrowserTab { BrowserTab(title: "Nova aba", url: nil) }
}

/// The tabs of one window, in order, with one of them active. Never empty.
public struct TabStrip: Equatable, Sendable {
    public private(set) var tabs: [BrowserTab]
    public private(set) var activeID: BrowserTab.ID

    public init(_ tabs: [BrowserTab], active: BrowserTab.ID? = nil) {
        let tabs = tabs.isEmpty ? [.blank()] : tabs
        self.tabs = tabs
        self.activeID = tabs.first { $0.id == active }?.id ?? tabs[0].id
    }

    public var active: BrowserTab { tabs.first { $0.id == activeID } ?? tabs[0] }

    public mutating func select(_ id: BrowserTab.ID) {
        if tabs.contains(where: { $0.id == id }) { activeID = id }
    }

    /// The next tab (1) or the one before (-1), going around at the ends.
    public mutating func step(_ delta: Int) {
        guard let index = tabs.firstIndex(where: { $0.id == activeID }) else { return }
        activeID = tabs[((index + delta) % tabs.count + tabs.count) % tabs.count].id
    }

    /// Command-1 to Command-8 pick that tab; Command-9 picks the last one.
    public mutating func select(number: Int) {
        let index = number == 9 ? tabs.count - 1 : number - 1
        if tabs.indices.contains(index) { activeID = tabs[index].id }
    }

    /// Puts a tab where another one is, for dragging tabs around.
    public mutating func move(_ id: BrowserTab.ID, to target: BrowserTab.ID) {
        guard id != target, let from = tabs.firstIndex(where: { $0.id == id }),
            let to = tabs.firstIndex(where: { $0.id == target })
        else { return }
        tabs.insert(tabs.remove(at: from), at: to)
    }

    /// Adds a tab at the end and activates it, as other browsers do on Command-T.
    public mutating func open(_ tab: BrowserTab = .blank()) {
        tabs.append(tab)
        activeID = tab.id
    }

    /// A tab opened from a page goes right after it, after the others that page already opened.
    public mutating func open(_ tab: BrowserTab, from parent: BrowserTab.ID, activate: Bool) {
        var index = tabs.firstIndex { $0.id == parent }.map { $0 + 1 } ?? tabs.count
        while index < tabs.count, tabs[index].opener == parent { index += 1 }
        var tab = tab
        tab.opener = parent
        tabs.insert(tab, at: index)
        if activate { activeID = tab.id }
    }

    /// Changes what a tab shows.
    public mutating func update(_ id: BrowserTab.ID, _ change: (inout BrowserTab) -> Void) {
        if let index = tabs.firstIndex(where: { $0.id == id }) { change(&tabs[index]) }
    }

    public subscript(_ id: BrowserTab.ID) -> BrowserTab? { tabs.first { $0.id == id } }

    /// Closes a tab. Closing the active one activates its right neighbour, or the left one at the end.
    /// Returns false when it was the only tab: the strip keeps a blank one and the window should close.
    @discardableResult
    public mutating func close(_ id: BrowserTab.ID) -> Bool {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return true }
        tabs.remove(at: index)
        if tabs.isEmpty {
            tabs = [.blank()]
            activeID = tabs[0].id
            return false
        }
        if activeID == id { activeID = tabs[min(index, tabs.count - 1)].id }
        return true
    }
}

public enum TabLayout {
    /// Every tab gets the same width: the widest while there is room, then narrower, never below the narrowest.
    public static func width(count: Int, available: Double, gap: Double, widest: Double, narrowest: Double) -> Double {
        guard count > 0 else { return widest }
        let share = ((available - gap * Double(count - 1)) / Double(count)).rounded(.down)
        return min(widest, max(narrowest, share))
    }

    /// True when the tabs no longer fit even at their narrowest, so the strip has to scroll.
    public static func overflows(count: Int, available: Double, gap: Double, narrowest: Double) -> Bool {
        narrowest * Double(count) + gap * Double(max(0, count - 1)) > available
    }
}
