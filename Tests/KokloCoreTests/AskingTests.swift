import Foundation
import Testing

@testable import KokloCore

private func store() throws -> Store {
    let store = try Store(path: ":memory:")
    try store.remember(
        url: URL(string: "https://example.org/travessia")!, title: "Travessia",
        paragraphs: ["A travessia leva três dias.", "O trecho mais difícil fica entre o Açu e a Pedra do Sino."],
        seconds: 60, scroll: 1, search: nil)
    try store.remember(
        url: URL(string: "https://example.org/bolo")!, title: "Bolo", paragraphs: ["O bolo de fubá assa rápido."],
        seconds: 60, scroll: 1, search: nil)
    return store
}

@Test func picksThePassagesThatSpeakOfTheQuestion() throws {
    let passages = try store().passages(for: "Quantos dias leva a travessia e qual o trecho mais difícil?")
    #expect(!passages.isEmpty)
    #expect(passages.allSatisfy { $0.page.title == "Travessia" })
    #expect(passages.map(\.number) == Array(1...passages.count))
}

@Test func theRoomGivenToPassagesIsRespected() throws {
    let passages = try store().passages(for: "travessia trecho bolo", budget: 60)
    #expect(passages.map(\.text.count).reduce(0, +) <= 60)
}

@Test func citationsBecomeSources() throws {
    let passages = try store().passages(for: "travessia trecho difícil")
    let answer = Asking.read("Leva três dias [1]. O difícil é o Açu [2, 1].", passages: passages)
    #expect(answer.found)
    #expect(answer.text == "Leva três dias. O difícil é o Açu.")
    #expect(answer.sources.count == 1)
}

@Test(arguments: ["NAO_ACHEI", "NAO_ACHEI [1]", "Não achei nada sobre isso [2].", "", "Leva três dias.", "Sim [9]."])
func aRefusalOrAnAnswerThatPointsNowhereIsNotShownAsOne(reply: String) throws {
    let answer = Asking.read(reply, passages: try store().passages(for: "travessia"))
    #expect(!answer.found)
    #expect(answer.sources.isEmpty)
    #expect(answer.text == Asking.notFound)
}

@Test func aQuestionInOtherWordsStillGetsThePageOnScreen() throws {
    let store = try Store(path: ":memory:")
    let page = URL(string: "https://example.org/trilha")!
    try store.remember(
        url: page, title: "Travessia", paragraphs: ["O trecho alto é o mais exigente.", "São três dias."],
        seconds: 30, scroll: 1, search: nil)
    let passages = store.passages(for: "qual é a parte mais difícil?", current: page)
    #expect(passages.map(\.paragraph) == [1, 2])
    #expect(store.passages(for: "qual é a parte mais difícil?", current: nil).isEmpty)
}

@Test func aPageWhoseTitleHasTheWordsGivesItsOpening() throws {
    let store = try Store(path: ":memory:")
    try store.remember(
        url: URL(string: "https://example.org/sino")!, title: "Pedra do Sino",
        paragraphs: ["Fica no alto da serra."], seconds: 30, scroll: 1, search: nil)
    #expect(store.passages(for: "pedra do sino").map(\.text) == ["Fica no alto da serra."])
}

@Test func headingsAndLabelsDoNotCrowdOutThePageOnScreen() throws {
    let store = try Store(path: ":memory:")
    let page = URL(string: "https://example.org/serra")!
    let labels = (1...40).map { "Etapa \($0)" }
    try store.remember(
        url: page, title: "Serra",
        paragraphs: labels + ["O trecho entre o Açu e o Sino é o mais exigente da travessia."], seconds: 30, scroll: 1,
        search: nil)
    let passages = store.passages(for: "qual é o pedaço puxado?", current: page)
    #expect(passages.contains { $0.paragraph == 41 })
}

@Test func aReplyThatOnlyPointsShowsWhatItPointsTo() throws {
    let passages = try store().passages(for: "travessia")
    let answer = Asking.read("[1]", passages: passages)
    #expect(answer.found)
    #expect(answer.text == passages[0].text)
}
