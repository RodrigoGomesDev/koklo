import Foundation
import Testing

@testable import KokloCore

private func address(_ path: String) -> URL { URL(string: "https://example.org/\(path)")! }

private func kept(_ store: Store, in space: Int64?) -> [String] { store.pins(in: space).map(\.title) }

@Test func thereIsAlwaysAFirstSpaceAndTheLastOneStays() throws {
    let store = try Store(path: ":memory:")
    #expect(store.spaces().map(\.name) == ["Pessoal"])
    let work = try store.addSpace(name: "Obra", symbol: "hammer")
    #expect(store.spaces().map(\.name) == ["Pessoal", "Obra"])
    try store.addPin(address("a"), title: "A", space: work.id)
    try store.archive(address("b"), title: "B", space: work.id)
    try store.addPin(address("c"), title: "C", space: nil)
    try store.removeSpace(work.id)
    #expect(store.spaces().map(\.name) == ["Pessoal"])
    #expect(store.pins(in: work.id).isEmpty)
    #expect(store.archived().isEmpty)
    // Tiles belong to no space, so they stay.
    #expect(kept(store, in: nil) == ["C"])
    try store.removeSpace(1)
    #expect(store.spaces().count == 1)
}

@Test func pinsKeepTheOrderTheyArePutIn() throws {
    let store = try Store(path: ":memory:")
    let a = try store.addPin(address("a"), title: "A", space: 1)
    try store.addPin(address("b"), title: "B", space: 1)
    let c = try store.addPin(address("c"), title: "C", space: 1, before: a.id)
    #expect(kept(store, in: 1) == ["C", "A", "B"])
    try store.movePin(c.id, space: 1, folder: nil, before: nil)
    #expect(kept(store, in: 1) == ["A", "B", "C"])
    try store.movePin(c.id, space: nil, folder: nil, before: nil)
    #expect(kept(store, in: 1) == ["A", "B"])
    #expect(kept(store, in: nil) == ["C"])
}

@Test func aFolderHoldsPagesAndNeverAnotherFolderNorGoesAmongTheTiles() throws {
    let store = try Store(path: ":memory:")
    let folder = try store.addPin(nil, title: "Receitas", space: 1)
    let other = try store.addPin(nil, title: "Outra", space: 1)
    let page = try store.addPin(address("bolo"), title: "Bolo", space: 1)
    try store.movePin(page.id, space: 1, folder: folder.id, before: nil)
    #expect(store.keptPin(page.id)?.folder == folder.id)
    try store.movePin(other.id, space: 1, folder: folder.id, before: nil)
    #expect(store.keptPin(other.id)?.folder == nil)
    try store.movePin(folder.id, space: nil, folder: nil, before: nil)
    #expect(store.keptPin(folder.id)?.space == 1)

    // To another space the folder takes what it holds.
    let work = try store.addSpace(name: "Obra", symbol: "hammer")
    try store.movePin(folder.id, space: work.id, folder: nil, before: nil)
    #expect(store.keptPin(page.id)?.space == work.id)

    try store.removePin(folder.id)
    #expect(store.keptPin(page.id)?.folder == nil)
    #expect(kept(store, in: work.id) == ["Bolo"])
}

@Test func aPagePutAwayTwiceIsKeptOnce() throws {
    let store = try Store(path: ":memory:")
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    try store.archive(address("a"), title: "A", space: 1, now: start)
    try store.archive(address("b"), title: "B", space: 1, now: start.addingTimeInterval(1))
    try store.archive(address("a"), title: "A de novo", space: 1, now: start.addingTimeInterval(2))
    #expect(store.archived().map(\.title) == ["A de novo", "B"])
    try store.removeArchived(store.archived()[0].id)
    #expect(store.archived().map(\.title) == ["B"])
    #expect(store.archiveHours == 12)
}

@Test func erasingTheMemoryErasesWhatWasPutAwayToo() throws {
    let store = try Store(path: ":memory:")
    let other = URL(string: "https://outro.net/b")!
    func fill() throws {
        try store.archive(address("a"), title: "A", space: 1)
        try store.archive(other, title: "B", space: 1)
    }
    try fill()
    try store.forget(page: address("a"))
    #expect(store.archived().map(\.url) == [other])
    try fill()
    try store.forget(site: "example.org")
    #expect(store.archived().map(\.url) == [other])
    try fill()
    try store.forget(dayOf: Date(), calendar: .current)
    #expect(store.archived().isEmpty)
    try fill()
    try store.forgetEverything()
    #expect(store.archived().isEmpty)
}

@Test func onlyWhatWasLeftAloneAndIsNotKeptOrOnScreenExpires() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func tab(_ title: String, hoursAgo: Double, pin: Int64? = nil, url: URL? = address("x")) -> BrowserTab {
        var tab = BrowserTab(title: title, url: url, pin: pin)
        tab.seen = now.addingTimeInterval(-hoursAgo * 3600)
        return tab
    }
    let tabs = [
        tab("velha", hoursAgo: 20), tab("nova", hoursAgo: 1), tab("fixada", hoursAgo: 20, pin: 1),
        tab("na tela", hoursAgo: 20), tab("ao lado", hoursAgo: 20), tab("vazia", hoursAgo: 20, url: nil),
    ]
    let strip = TabStrip(tabs, active: tabs[3].id, pair: [tabs[3].id, tabs[4].id])
    #expect(Archiving.expired(strip, after: 12 * 3600, now: now) == [tabs[0].id])
}

@Test func twoTabsSideBySideStayWhileOneOfThemIsChosen() {
    let tabs = ["a", "b", "c"].map { BrowserTab(title: $0, url: address($0)) }
    var strip = TabStrip(tabs, active: tabs[0].id)
    strip.split(with: tabs[1].id)
    #expect(strip.visible == [tabs[0].id, tabs[1].id])
    strip.select(tabs[1].id)
    // The sides do not change places.
    #expect(strip.visible == [tabs[0].id, tabs[1].id])
    strip.select(tabs[2].id)
    #expect(strip.visible == [tabs[2].id])
    strip.select(tabs[0].id)
    #expect(strip.visible == [tabs[0].id, tabs[1].id])
    strip.close(tabs[0].id)
    #expect(strip.pair.isEmpty)
    #expect(strip.visible == [tabs[1].id])
}

@Test func aBlankTabIsNeverOneSideOfASplitAndLeavesWhenAnotherIsChosen() {
    let page = BrowserTab(title: "a", url: address("a"))
    var strip = TabStrip([page])
    strip.open()
    strip.split(with: page.id)
    #expect(strip.pair.isEmpty)
    strip.select(page.id)
    strip.dropBlanks()
    #expect(strip.tabs.map(\.title) == ["a"])
}

@Test func theSessionKeepsSpacePinNameAndSide() throws {
    let store = try Store(path: ":memory:")
    let seen = Date(timeIntervalSince1970: 1_800_000_000)
    let tab = Store.SavedTab(
        url: address("a"), title: "A", letter: "e", state: nil, active: true, space: 2, pin: 7, name: "Meu",
        seen: seen, beside: true)
    try store.saveSession([[tab]])
    #expect(store.loadSession() == [[tab]])
}

@Test func whatWasPinnedBeforeSpacesBecomesTiles() throws {
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).sqlite")
    defer { try? FileManager.default.removeItem(at: file) }
    do {
        let old = try Database(path: file.path)
        try old.execute(
            """
            CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL);
            CREATE TABLE tabs(
                win INTEGER NOT NULL, position INTEGER NOT NULL, url TEXT, title TEXT NOT NULL,
                letter TEXT NOT NULL, state BLOB, active INTEGER NOT NULL);
            CREATE TABLE later(url TEXT PRIMARY KEY, title TEXT NOT NULL, minutes INTEGER, at REAL NOT NULL);
            CREATE TABLE pinned(url TEXT PRIMARY KEY, at REAL NOT NULL);
            INSERT INTO pinned VALUES('https://example.org/b', 2), ('https://example.org/a', 1);
            INSERT INTO tabs VALUES(0, 0, 'https://example.org/c', 'C', 'e', NULL, 1);
            PRAGMA user_version = 2;
            """)
    }
    let store = try Store(path: file.path)
    #expect(store.pinned() == [address("a"), address("b")])
    #expect(store.spaces().map(\.id) == [1])
    #expect(store.loadSession().first?.first?.space == 1)
    #expect(store.loadSession().first?.first?.seen == nil)
}
