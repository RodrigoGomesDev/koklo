import Foundation
import Testing

@testable import KokloCore

private let start = Date(timeIntervalSince1970: 1_800_000_000)

private func visit(_ id: Int64, _ address: String, parent: Int64?) -> Visit {
    Visit(
        id: id, tab: UUID(), url: URL(string: address)!, title: "", parent: parent,
        at: start.addingTimeInterval(Double(id) * 60))
}

private let banana = "https://www.google.com/search?q=como+guardar+banana"

/// A search; from it a page that led to another, and, going back, a second page. Then a way of its own.
private let day = [
    visit(1, banana, parent: nil),
    visit(2, "https://tudogostoso.com.br/banana", parent: 1),
    visit(3, "https://tudogostoso.com.br/vitamina", parent: 2),
    visit(4, "https://www.bbc.com/frutas", parent: 1),
    visit(5, "https://www.bbc.com/frutas", parent: 1),
    visit(6, "https://g1.globo.com/", parent: nil),
]

@Test func theWayStaysStraightAndWhatWasLeftHangsOffIt() {
    let rows = PathBuilder.tree(around: 4, in: day)
    #expect(rows.map(\.id) == [1, 2, 3, 4])
    #expect(rows.map(\.depth) == [0, 1, 1, 0])
    #expect(rows.map(\.branches) == [false, true, false, false])
    #expect(rows.map(\.continues) == [true, true, false, false])
    #expect(rows.map(\.passing) == [[], [0], [0], []])
}

@Test func openingThePageAgainIsNotASecondBranch() {
    let rows = PathBuilder.tree(around: 5, in: day)
    #expect(rows.map(\.id) == [1, 2, 3, 5])
    #expect(rows.last?.step.url.host() == "www.bbc.com")
}

@Test func noPageNoTree() {
    #expect(PathBuilder.tree(around: nil, in: day).isEmpty)
}

@Test func theStopsOfADayAreItsSearchesAndSites() {
    let stops = PathBuilder.stops(in: day)
    #expect(stops.map(\.label) == ["como guardar banana", "TudoGostoso", "BBC", "g1"])
    #expect(stops.map(\.isSearch) == [true, false, false, false])
    #expect(PathBuilder.stops(in: day, limit: 2).map(\.label) == ["BBC", "g1"])
}

@Test func neighbouringTabsOfOneSearchMakeAnIsland() {
    let ids = (0..<5).map { _ in UUID() }
    let islands = Islands.find(
        tabs: [(ids[0], 1), (ids[1], 3), (ids[2], 4), (ids[3], 6), (ids[4], nil)], in: day)
    #expect(islands.count == 1)
    #expect(islands[0].tabs == Array(ids[0...2]))
    #expect(islands[0].query == "como guardar banana")
}

@Test func oneTabAloneOrAWayWithoutASearchIsNoIsland() {
    #expect(Islands.find(tabs: [(UUID(), 2), (UUID(), 6)], in: day).isEmpty)
    #expect(Islands.find(tabs: [(UUID(), 6), (UUID(), 6)], in: day).isEmpty)
}

@Test(arguments: [
    ("como guardar banana", "guardar banana"), ("passagem para Curitiba", "passagem Curitiba"), ("o que é", "o que é"),
])
func anIslandIsNamedByTheWordsThatCarryTheSearch(query: String, name: String) {
    #expect(Islands.name(query) == name)
}

private func emptyStore() throws -> Store {
    let folder = FileManager.default.temporaryDirectory.appending(path: "koklo-shelf-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return try Store(path: folder.appending(path: "koklo.sqlite").path)
}

@Test func whatIsSetAsideWaitsInOrderAndSurvivesErasingTheMemory() throws {
    let store = try emptyStore()
    let a = URL(string: "https://example.org/a")!
    let b = URL(string: "https://example.org/b")!
    try store.keepForLater(a, title: "A", minutes: 6, now: start)
    try store.keepForLater(b, title: "B", minutes: nil, now: start.addingTimeInterval(1))
    // Saved again without being measured: the old measure stays.
    try store.keepForLater(a, title: "A, de novo", minutes: nil, now: start.addingTimeInterval(2))
    #expect(store.later().map(\.title) == ["A, de novo", "B"])
    #expect(store.later().first?.minutes == 6)
    try store.forgetEverything()
    #expect(store.later().count == 2)
    try store.removeLater(a)
    #expect(store.later().map(\.url) == [b])
}

@Test func sitesAddedByHandComeBeforeTheMostOpened() throws {
    let store = try emptyStore()
    let tab = UUID()
    for address in ["https://github.com/a", "https://github.com/b", "https://g1.globo.com/c"] {
        try store.addVisit(tab: tab, url: URL(string: address)!, title: "", parent: nil, now: start)
    }
    try store.pin(URL(string: "https://youtube.com/")!)
    let sites = store.homeSites(now: start.addingTimeInterval(10))
    #expect(sites.map(\.name) == ["YouTube", "GitHub", "g1"])
    #expect(sites.map(\.pinned) == [true, false, false])
    // With the sidebar on screen the tiles are already there.
    #expect(store.homeSites(kept: false, now: start.addingTimeInterval(10)).map(\.name) == ["GitHub", "g1"])
}

@Test(arguments: [(0, 1), (200, 1), (201, 2), (1500, 8)])
func readingTimeIsRoundedUp(words: Int, minutes: Int) {
    #expect(Later.minutes(words: words) == minutes)
}
