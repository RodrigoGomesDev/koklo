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
    #expect(sections[2].rows.map(\.id) == ["external"])
    #expect(CommandList.first(sections) == "tab \(tabID)")
}

@Test func withoutAMatchingTabReturnSearchesTheWebEngine() {
    let sections = CommandList.sections(for: "bolo de fubá", tabs: tabs, read: read, external: .google)
    #expect(CommandList.first(sections) == "external")
    let own = CommandList.sections(for: "bolo de fubá", tabs: [], read: [], external: .google, own: true)
    #expect(CommandList.first(own) == "searchbr")
    #expect(own[0].rows.map(\.trailing) == ["⌘1", "⌘2"])
}

@Test func fiveQuickClicksOpenTheHiddenSearch() {
    var knock = SecretKnock()
    let start = Date(timeIntervalSince1970: 1000)
    let quick = (0..<5).map { knock.knock(at: start.addingTimeInterval(Double($0) * 0.2)) }
    #expect(quick == [false, false, false, false, true])
    let slow = (0..<6).map { knock.knock(at: start.addingTimeInterval(60 + Double($0) * 2)) }
    #expect(!slow.contains(true))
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
