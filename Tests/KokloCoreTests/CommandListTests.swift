import Foundation
import Testing

@testable import KokloCore

private let tabID = UUID()
private let tabs = [
    CommandList.OpenTab(id: tabID, url: URL(string: "https://pt.wikipedia.org/wiki/Serra")!, title: "Serra dos Órgãos")
]
private let read = [
    CommandList.Page(url: URL(string: "https://mochileiros.com/t")!, title: "Travessia da Serra", when: "hoje"),
    CommandList.Page(url: URL(string: "https://pt.wikipedia.org/wiki/Serra")!, title: "Serra dos Órgãos", when: "hoje"),
]

@Test func wordsGiveTheOpenTabWhatWasReadAndTheSearches() {
    let sections = CommandList.sections(for: "serra", tabs: tabs, read: read, external: .duckduckgo)
    #expect(sections.map(\.title) == ["", "Já li", "Buscar", "Fazer"])
    #expect(sections[0].rows[0].action == .switchTo(tabID))
    #expect(sections[1].rows.map(\.title) == ["Travessia da Serra"])
    #expect(sections[2].rows.map(\.id) == ["external", "searchbr"])
    #expect(sections[2].rows.map(\.trailing) == ["⌘2", "⌘1"])
    #expect(CommandList.first(sections) == "tab \(tabID)")
}

@Test func withoutAMatchingTabReturnSearchesTheWebEngine() {
    let sections = CommandList.sections(for: "bolo de fubá", tabs: tabs, read: read, external: .google)
    #expect(CommandList.first(sections) == "external")
    let local = CommandList.sections(for: "bolo de fubá", tabs: [], read: [], external: .google, localFirst: true)
    #expect(CommandList.first(local) == "searchbr")
}

@Test func aVisitedSiteFinishesTheAddress() {
    let site = URL(string: "https://github.com/")!
    let sections = CommandList.sections(for: "git", tabs: [], read: [], external: .google, site: site)
    #expect(CommandList.first(sections) == "go")
    #expect(sections[0].rows[0].action == .open(site))
}

@Test func anAddressComesFirst() {
    let sections = CommandList.sections(for: "gov.br", tabs: [], read: [], external: .google)
    #expect(CommandList.first(sections) == "go")
    #expect(sections.map(\.title) == ["", "Buscar"])
}

@Test func nothingTypedShowsNothing() {
    #expect(CommandList.sections(for: "  ", tabs: tabs, read: read, external: .bing).isEmpty)
}
