import Foundation

public struct BrowserTab: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    /// nil while the tab shows the new tab page.
    public var url: URL?
    /// Stands in for the site icon.
    public var letter: String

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

    /// Adds a tab at the end and activates it, as other browsers do on Command-T.
    public mutating func open(_ tab: BrowserTab = .blank()) {
        tabs.append(tab)
        activeID = tab.id
    }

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
