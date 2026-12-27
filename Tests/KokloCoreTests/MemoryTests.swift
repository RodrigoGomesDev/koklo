import Foundation
import Testing

@testable import KokloCore

private let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

private func date(_ day: Int, _ hour: Int = 12) -> Date {
    utc.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour))!
}

private func url(_ text: String) -> URL { URL(string: text)! }

private let oeco = url("https://oeco.org.br/nuvens")
private let wiki = url("https://pt.wikipedia.org/wiki/Itatiaia")

private func store() throws -> Store {
    let store = try Store(path: ":memory:")
    try store.remember(
        url: oeco, title: "Um caminho entre as nuvens",
        paragraphs: [
            "O primeiro dia é só subida.",
            "A trilha entra nos campos de altitude e o mato baixo deixa ver a serra inteira.",
        ], seconds: 660, scroll: 1, search: "trekking no rio", now: date(2))
    try store.remember(
        url: wiki, title: "Parque Nacional do Itatiaia",
        paragraphs: ["Na parte alta ficam os campos. A altitude passa de dois mil metros."], seconds: 40,
        scroll: 0.3, search: nil, now: date(3))
    return store
}

@Test func theWholePhraseComesFirstAndSaysWhere() throws {
    let store = try store()
    let hits = store.recall("campos de altitude")
    #expect(hits.map(\.page.url) == [oeco, wiki])
    #expect(hits[0].wholePhrase)
    #expect(hits[0].paragraph == 2)
    #expect(!hits[1].wholePhrase)
}

@Test func accentsCaseAndPluralsDoNotMatter() throws {
    let store = try store()
    #expect(store.recall("ORGAOS").isEmpty)
    #expect(store.recall("metro").map(\.page.url) == [wiki])
    #expect(store.recall("subidas").map(\.page.url) == [oeco])
    #expect(store.recall("itatiaia").first?.paragraph == 0)
}

@Test func nothingTypedOrOnlyPunctuationFindsNothing() throws {
    let store = try store()
    #expect(store.recall("").isEmpty)
    #expect(store.recall("\" * ( ) OR").isEmpty)
    #expect(store.recall("NEAR(\"").isEmpty)
}

@Test func theReasonsTellWhatHappened() throws {
    let store = try store()
    try store.remember(
        url: oeco, title: "Um caminho entre as nuvens",
        paragraphs: ["A trilha entra nos campos de altitude."], seconds: 60, scroll: 0.2, search: nil, now: date(4))
    let hit = try #require(store.recall("campos de altitude").first)
    let reasons = store.reasons(for: hit, now: date(5))
    #expect(
        reasons == [
            Reason(label: "Tem a frase inteira", detail: "1º parágrafo"),
            Reason(label: "Você leu até o fim", detail: "12 minutos"),
            Reason(label: "Você voltou nela", detail: "2 vezes na semana"),
            Reason(label: "Veio de uma busca", detail: "“trekking no rio”"),
        ])
}

@Test func addressesThatDifferOnlyByTheAnchorAreOnePage() throws {
    let store = try store()
    try store.remember(
        url: url("https://oeco.org.br/nuvens#parte-2"), title: "Um caminho", paragraphs: ["Outra coisa agora."],
        seconds: 1, scroll: 0, search: nil, now: date(3))
    #expect(store.rememberedCount() == 2)
    #expect(store.recall("subida").isEmpty)
}

@Test func nothingIsKeptWithTheMemoryOffOrFromAnExcludedSiteOrAFile() throws {
    let store = try Store(path: ":memory:")
    try store.exclude("banco.example.org")
    try store.remember(
        url: url("https://conta.banco.example.org/extrato"), title: "Extrato", paragraphs: ["saldo"], seconds: 20,
        scroll: 1, search: nil)
    try store.remember(
        url: url("file:///Users/x/nota.html"), title: "Nota", paragraphs: ["saldo"], seconds: 20, scroll: 1,
        search: nil)
    store.remembers = false
    try store.remember(url: wiki, title: "Parque", paragraphs: ["saldo"], seconds: 20, scroll: 1, search: nil)
    #expect(store.rememberedCount() == 0)
    #expect(store.recall("saldo").isEmpty)
}

@Test func excludingASiteAlsoForgetsIt() throws {
    let store = try store()
    try store.exclude("wikipedia.org")
    #expect(store.recall("campos").map(\.page.url) == [oeco])
    #expect(store.isExcluded(wiki))
    try store.include("wikipedia.org")
    #expect(!store.isExcluded(wiki))
}

@Test func forgettingAPageLeavesNoTrace() throws {
    let store = try store()
    let tab = UUID()
    try store.addVisit(tab: tab, url: url("https://oeco.org.br/nuvens#a"), title: "x", parent: nil, now: date(2))
    try store.addVisit(tab: tab, url: url("https://oeco.org.br/nuvens_2"), title: "y", parent: nil, now: date(2))
    try store.forget(page: oeco)
    #expect(store.recall("subida").isEmpty)
    #expect(store.visits(from: date(1), to: date(9)).map(\.title) == ["y"])
}

@Test func forgettingADayKeepsWhatWasAlsoReadOnAnother() throws {
    let store = try store()
    try store.remember(
        url: oeco, title: "Um caminho", paragraphs: ["campos"], seconds: 1, scroll: 0, search: nil, now: date(3, 18))
    try store.forget(dayOf: date(3), calendar: utc)
    #expect(store.recentPages().map(\.url) == [oeco])
}

@Test func forgettingASiteAndEverything() throws {
    let store = try store()
    try store.forget(site: "oeco.org.br")
    #expect(store.recentPages().map(\.url) == [wiki])
    try store.forgetEverything()
    #expect(store.rememberedCount() == 0)
    #expect(store.recall("campos").isEmpty)
}

/// The words of a forgotten page must not stay readable inside the file.
@Test func forgottenTextIsGoneFromTheFile() throws {
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).sqlite")
    defer { try? FileManager.default.removeItem(at: file) }
    let store = try Store(path: file.path)
    try store.remember(
        url: wiki, title: "Segredo", paragraphs: ["xilofonequartzado aparece aqui"], seconds: 20, scroll: 1,
        search: nil)
    #expect(try Data(contentsOf: file).range(of: Data("xilofonequartzado".utf8)) != nil)
    try store.forget(page: wiki)
    #expect(try Data(contentsOf: file).range(of: Data("xilofonequartzado".utf8)) == nil)
}

@Test func marksTheWordsAndCutsAtWordEdges() {
    let text = "A trilha entra nos campos de altitude e o mato baixo deixa ver a serra inteira."
    let marked = Highlight.snippet(text, words: ["campo", "de", "altitude"]).filter(\.marked).map(\.text)
    #expect(marked == ["campos de altitude"])
    let loose = Highlight.snippet("O abrigo de pedra deixa ver os campos.", words: ["de", "campos"])
    #expect(loose.filter(\.marked).map(\.text) == ["campos"])
    let long = String(repeating: "palavra solta ", count: 20) + "neblina " + String(repeating: "e mais texto ", count: 20)
    let pieces = Highlight.snippet(long, words: ["neblina"])
    #expect(pieces.first?.text == "…" && pieces.last?.text == "…")
    #expect(pieces.filter(\.marked).map(\.text) == ["neblina"])
    #expect(pieces.map(\.text).joined().count < 180)
}

@Test func thePageThatMatteredMoreComesBeforeTheShorterMatch() throws {
    let store = try Store(path: ":memory:")
    let short = URL(string: "https://example.org/curta")!
    let read = URL(string: "https://example.org/lida")!
    let now = Date()
    try store.remember(
        url: short, title: "Curta", paragraphs: ["campos de altitude"], seconds: 20, scroll: 0.2, search: nil,
        now: now.addingTimeInterval(-90 * 86_400))
    try store.remember(
        url: read, title: "Lida", paragraphs: ["A trilha entra nos campos de altitude e segue por muito tempo."],
        seconds: 600, scroll: 1, search: nil, now: now)
    #expect(store.recall("campos de altitude", now: now).map(\.page.url) == [read, short])
}
