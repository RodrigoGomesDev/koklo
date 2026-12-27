import Foundation
import Testing

@testable import KokloCore

private let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

private func at(_ hour: Int, _ minute: Int, day: Int = 15) -> Date {
    utc.date(from: DateComponents(year: 2026, month: 1, day: day, hour: hour, minute: minute))!
}

private let tab = UUID()

private func visit(_ id: Int64, _ address: String, _ title: String, parent: Int64?, _ date: Date, seconds: Double = 0)
    -> Visit
{
    Visit(id: id, tab: tab, url: URL(string: address)!, title: title, parent: parent, at: date, seconds: seconds)
}

/// A search, a page from it and a page from that one; then two other ways.
private let day = [
    visit(1, "koklo://search?q=travessia%20petr%C3%B3polis", "travessia petrópolis", parent: nil, at(21, 40)),
    visit(2, "https://mochileiros.com/travessia", "Travessia", parent: 1, at(21, 42), seconds: 360),
    visit(3, "https://pt.wikipedia.org/wiki/Serra", "Serra dos Órgãos", parent: 2, at(21, 48)),
    visit(4, "https://panelinha.com.br/polvilho", "Polvilho azedo ou doce", parent: nil, at(18, 12)),
    visit(5, "https://panelinha.com.br/pao-de-queijo", "Pão de queijo", parent: 4, at(18, 20)),
    visit(6, "https://www.gov.br/mei", "MEI", parent: nil, at(11, 30)),
]

@Test func theWayToThePageRunsFromTheSearch() {
    let steps = PathBuilder.steps(to: 3, in: day)
    #expect(steps.map(\.id) == [1, 2, 3])
    #expect(PathText.detail(steps[0], isCurrent: false, calendar: utc) == "busca no searchbr, 21:40")
    #expect(steps[0].title == "travessia petrópolis")
    #expect(PathText.detail(steps[1], isCurrent: false, calendar: utc) == "mochileiros.com, 6 min")
    #expect(PathText.detail(steps[2], isCurrent: true, calendar: utc) == "você está aqui")
}

@Test func theOtherWaysAreListedNewestFirst() {
    let trails = PathBuilder.trails(excluding: 3, in: day)
    #expect(trails.map(\.title) == ["Pão de queijo", "MEI"])
    #expect(PathText.detail(trails[0], calendar: utc) == "2 páginas, 18:12")
    #expect(trails[1].url.absoluteString == "https://www.gov.br/mei")
}

@Test func aDayStartsCleanEvenWhenTheWayBeganYesterday() {
    let visits = [visit(2, "https://example.org/b", "B", parent: 1, at(0, 5, day: 16))]
    #expect(PathBuilder.steps(to: 2, in: visits).map(\.id) == [2])
}

@Test func aLoopInTheRecordDoesNotHang() {
    let visits = [
        visit(1, "https://example.org/a", "A", parent: 2, at(10, 0)),
        visit(2, "https://example.org/b", "B", parent: 1, at(10, 1)),
    ]
    #expect(PathBuilder.steps(to: 2, in: visits).count == 2)
    #expect(PathBuilder.trails(excluding: nil, in: visits).isEmpty == false)
}

@Test(arguments: [
    (20.0, "mochileiros.com"), (40.0, "mochileiros.com, 1 min"), (360.0, "mochileiros.com, 6 min"),
])
func aPageShowsTheTimeReadOnlyWhenThereWasSome(seconds: Double, text: String) {
    let step = PathStep(
        id: 1, source: .page(site: "mochileiros.com"), title: "Travessia", letter: "m",
        url: URL(string: "https://mochileiros.com")!, visitedAt: at(21, 42), readingSeconds: seconds)
    #expect(PathText.detail(step, isCurrent: false, calendar: utc) == text)
}

@Test func daysAreNamedAsPeopleSayThem() {
    let now = at(21, 0)
    #expect(PathText.day(at(8, 0), now: now, calendar: utc) == "hoje")
    #expect(PathText.day(at(8, 0, day: 14), now: now, calendar: utc) == "ontem")
    #expect(PathText.day(at(8, 0, day: 3), now: now, calendar: utc) == "3 de janeiro")
    #expect(PathText.pages(1) == "1 página")
}

@Test func sitesAreNamedByTheirOwnPart() {
    #expect(PathText.siteName("panelinha.com.br") == "Panelinha")
    #expect(PathText.siteName("pt.wikipedia.org") == "Wikipedia")
    #expect(PathText.siteName("github.com") == "GitHub")
    #expect(Site.letter(URL(string: "https://portal.inmet.gov.br/")!) == "i")
    #expect(Site.name(URL(string: "https://www.GOV.br/x")!) == "gov.br")
}
