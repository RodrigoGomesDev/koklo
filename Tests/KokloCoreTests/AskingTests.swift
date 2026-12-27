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
