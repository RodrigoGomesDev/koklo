import Foundation
import Testing

@testable import KokloCore

@Test(arguments: [
    ("inmet.gov.br", "https://inmet.gov.br"), ("gov.br/mei", "https://gov.br/mei"),
    ("http://exemplo.org", "http://exemplo.org"), ("localhost:8080/a", "http://localhost:8080/a"),
    ("127.0.0.1:5000", "http://127.0.0.1:5000"), ("example.org:444", "https://example.org:444"),
    ("about:blank", "about:blank"),
])
func addressesAreOpened(typed: String, address: String) {
    #expect(Omnibox.read(typed) == .address(URL(string: address)!))
}

@Test(arguments: [
    "serra dos órgãos", "travessia", "3.14", "o que é.isso aqui", "nome@exemplo.org", "foo:bar", "versão 2.0",
    "fim.", "a.b",
])
func theRestIsSearched(typed: String) {
    #expect(Omnibox.read(typed) == .search(typed))
}

@Test func nothingTypedMeansNothing() {
    #expect(Omnibox.read("  \n ") == nil)
}

@Test(arguments: SearchEngine.allCases)
func aSearchAddressGivesBackItsWords(engine: SearchEngine) throws {
    let query = "c++ & pão de queijo?"
    let found = try #require(SearchEngine.search(in: engine.url(for: query)))
    #expect(found.engine == engine)
    #expect(found.query == query)
}

@Test func spacesWrittenAsPlusByTheEngineAreSpaces() {
    let found = SearchEngine.search(in: URL(string: "https://www.google.com/search?q=serra+dos+%C3%B3rg%C3%A3os&hl=pt")!)
    #expect(found?.query == "serra dos órgãos")
    #expect(SearchEngine.search(in: URL(string: "https://www.google.com/maps?q=serra")!) == nil)
}
