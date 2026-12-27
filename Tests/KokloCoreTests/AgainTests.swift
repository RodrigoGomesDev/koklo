import Foundation
import Testing

@testable import KokloCore

struct AgainTests {
    private func store() throws -> Store {
        try Store(path: ":memory:")
    }

    @Test func saysWhichLinksWereRead() throws {
        let store = try store()
        let url = URL(string: "https://exemplo.org/trilha")!
        try store.remember(url: url, title: "Trilha", paragraphs: ["Um texto."], seconds: 20, scroll: 1, search: nil)
        let links = ["https://exemplo.org/trilha#topo", "https://exemplo.org/outra", "https://exemplo.org/"]
        #expect(store.read(among: links) == ["https://exemplo.org/trilha#topo"])
    }

    @Test func remembersWhatASearchLedTo() throws {
        let store = try store()
        let past = Date(timeIntervalSinceNow: -86_400)
        let search = try store.addVisit(
            tab: UUID(), url: SearchEngine.google.url(for: "trilhas na serra"), title: "", parent: nil, now: past)
        let page = URL(string: "https://exemplo.org/trilha")!
        _ = try store.addVisit(tab: UUID(), url: page, title: "Trilha", parent: search, now: past)
        #expect(store.pastSearch("serra na trilha")?.opened.map(\.url) == [page])
        #expect(store.pastSearch("receita de sopa") == nil)
        #expect(store.pastSearch("trilhas na serra", now: past.addingTimeInterval(60)) == nil)
    }
}
