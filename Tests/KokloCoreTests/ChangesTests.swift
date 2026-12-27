import Testing

@testable import KokloCore

private let old = [
    "O parque protege um trecho de Mata Atlântica na Serra do Mar.",
    "A trilha entra nos campos de altitude e o mato baixo deixa ver a serra.",
    "O abrigo do Açu fica cheio cedo nos fins de semana de inverno.",
    "Leve água para o começo do segundo dia de caminhada pela serra.",
]
private let added = "A travessia passou a exigir agendamento pelo site do parque."

@Test func onlyWhatWasNotThereIsNew() {
    #expect(Changes.new(since: old, now: old + [added]) == [added])
    #expect(Changes.new(since: old, now: old).isEmpty)
}

@Test func countersAndShortLinesDoNotCount() {
    let counted = "Esta página foi vista por 10 pessoas nesta semana de inverno."
    let again = "Esta página foi vista por 982 pessoas nesta semana de inverno."
    #expect(Changes.new(since: old + [counted], now: old + [again, "há 3 horas"]).isEmpty)
}

@Test func aPageThatIsMostlyNewSaysNothing() {
    let other = (1...6).map { "Uma notícia diferente de todas as outras, sobre o assunto \(["um", "dois", "três", "quatro", "cinco", "seis"][$0 - 1])." }
    #expect(Changes.new(since: old, now: other).isEmpty)
    #expect(Changes.new(since: [], now: old).isEmpty)
}
