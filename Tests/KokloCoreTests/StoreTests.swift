import Foundation
import Testing

@testable import KokloCore

@Test func theOpenTabsComeBackAsTheyWere() throws {
    let store = try Store(path: ":memory:")
    let first = Store.SavedTab(
        url: URL(string: "https://example.org/")!, title: "Exemplo", letter: "e", state: Data([1, 2, 3]),
        active: true)
    let blank = Store.SavedTab(url: nil, title: "Nova aba", letter: "", state: nil, active: false)
    try store.saveSession([[first, blank], [blank]])
    #expect(store.loadSession() == [[first, blank], [blank]])
    try store.saveSession([])
    #expect(store.loadSession().isEmpty)
}

@Test func theFileOpensAgainWithEverythingInIt() throws {
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).sqlite")
    defer { try? FileManager.default.removeItem(at: file) }
    do {
        let store = try Store(path: file.path)
        store.externalEngine = .brave
        #expect(try store.toggleFavorite(URL(string: "https://example.org/")!, title: "Exemplo"))
        let id = try store.addDownload(name: "a.pdf", path: "/tmp/a.pdf", url: URL(string: "https://example.org/a.pdf")!)
        try store.finishDownload(id, bytes: 2048)
    }
    let store = try Store(path: file.path)
    #expect(store.externalEngine == .brave)
    #expect(store.favorites().map(\.title) == ["Exemplo"])
    #expect(store.downloads().first?.done == true)
    #expect(try !store.toggleFavorite(URL(string: "https://example.org/")!, title: "Exemplo"))
}

@Test func theMostOpenedSitesLeadTheNewTabPage() throws {
    let store = try Store(path: ":memory:")
    let tab = UUID()
    for address in [
        "https://www.panelinha.com.br/a", "https://panelinha.com.br/b", "https://github.com/x", "koklo://search?q=a",
    ] {
        try store.addVisit(tab: tab, url: URL(string: address)!, title: "", parent: nil)
    }
    #expect(store.topSites().map(\.name) == ["Panelinha", "Github"])
}

@Test(arguments: [
    ("relatorio.pdf", "relatorio.pdf"), ("../../etc/passwd", "passwd"), (".zshrc", "zshrc"), ("", "arquivo"),
    ("a\u{202E}fdp.exe", "afdp.exe"),
])
func downloadNamesStayInTheFolder(suggested: String, name: String) {
    #expect(FileNames.free(suggested) { _ in false } == name)
}

@Test func aTakenNameGetsANumber() {
    let taken: Set = ["a.pdf", "a 2.pdf"]
    #expect(FileNames.free("a.pdf", taken: taken.contains) == "a 3.pdf")
    #expect(FileNames.size(4_100_000) == "4,1 MB")
    #expect(FileNames.size(820_000) == "820 KB")
}

@Test func aTabOpenedFromAPageSitsNextToIt() {
    let a = BrowserTab(title: "a", url: nil)
    let b = BrowserTab(title: "b", url: nil)
    var strip = TabStrip([a, b], active: a.id)
    strip.open(BrowserTab(title: "c", url: nil), from: a.id, activate: false)
    strip.open(BrowserTab(title: "d", url: nil), from: a.id, activate: true)
    #expect(strip.tabs.map(\.title) == ["a", "c", "d", "b"])
    #expect(strip.active.title == "d")
}

@Test func theResultPageEscapesWhatTheIndexSays() {
    let result = Searchbr.Result(
        url: URL(string: "https://example.org/x")!, title: "<script>alert(1)</script>", snippet: "a \"b\" & c",
        score: 1, linkingSites: 0, why: [])
    let html = ResultsPage.html(
        query: "</title><img>", outcome: Searchbr.Outcome(terms: ["x"], matched: 1, results: [result]), already: [],
        read: { _ in nil }, external: .duckduckgo, colors: ResultsPage.Colors(values: [:]))
    #expect(!html.contains("<script"))
    #expect(!html.contains("<img"))
    #expect(html.contains("&lt;script&gt;"))
    #expect(html.contains("a &quot;b&quot; &amp; c"))
}

@Test func visitedSitesAreFoundByTheStartOfTheirName() throws {
    let store = try Store(path: ":memory:")
    _ = try store.addVisit(tab: UUID(), url: URL(string: "https://www.github.com/a/b")!, title: "", parent: nil)
    #expect(store.site(startingWith: "git")?.absoluteString == "https://www.github.com/")
    #expect(store.site(startingWith: "g") == nil)
    #expect(store.site(startingWith: "git hub") == nil)
    #expect(store.site(startingWith: "hub") == nil)
}

@Test func theWebEngineIsGoogleUnlessChosen() throws {
    let store = try Store(path: ":memory:")
    #expect(store.externalEngine == .google)
    #expect(!store.searchesLocallyFirst)
    store.searchesLocallyFirst = true
    #expect(store.searchesLocallyFirst)
}

@Test func tabsAreSteppedPickedAndMoved() {
    let tabs = ["a", "b", "c"].map { BrowserTab(title: $0, url: nil) }
    var strip = TabStrip(tabs)
    strip.step(-1)
    #expect(strip.active.title == "c")
    strip.step(1)
    #expect(strip.active.title == "a")
    strip.select(number: 9)
    #expect(strip.active.title == "c")
    strip.select(number: 2)
    #expect(strip.active.title == "b")
    strip.select(number: 8)
    #expect(strip.active.title == "b")
    strip.move(tabs[2].id, to: tabs[0].id)
    #expect(strip.tabs.map(\.title) == ["c", "a", "b"])
}
