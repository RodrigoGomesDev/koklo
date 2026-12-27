import Foundation
import Testing

@testable import KokloCore

private struct Expected: Decodable {
    struct Result: Decodable {
        var url: String
        var title: String
        var snippet: String
        var score: Double
        var linkingSites: Int
    }
    var query: String
    var terms: [String]
    var matched: Int
    var results: [Result]
}

private func compare(index: URL, expected file: URL) throws {
    let engine = try Searchbr(folder: index)
    let cases = try JSONDecoder().decode([Expected].self, from: Data(contentsOf: file))
    #expect(!cases.isEmpty)
    for wanted in cases {
        let outcome = try engine.search(wanted.query)
        #expect(outcome.terms == wanted.terms, "terms of \(wanted.query)")
        #expect(outcome.matched == wanted.matched, "matches of \(wanted.query)")
        #expect(outcome.results.map(\.url.absoluteString) == wanted.results.map { URL(string: $0.url)!.absoluteString },
            "results of \(wanted.query)")
        for (got, want) in zip(outcome.results, wanted.results) {
            #expect(abs(got.score - want.score) < 0.001, "score of \(want.url) for \(wanted.query)")
            #expect(got.title == want.title)
            #expect(got.snippet == want.snippet)
            #expect(got.linkingSites == want.linkingSites)
        }
    }
}

/// The answers in the fixtures were written by searchbr's own TypeScript engine over the same small index.
@Test func answersLikeTheOriginalEngine() throws {
    let fixtures = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
    try compare(index: fixtures.appending(path: "idx"), expected: fixtures.appending(path: "expected.json"))
}

/// The same comparison over the full index, when one is at hand:
/// `SEARCHBR_INDEX=<folder> SEARCHBR_EXPECTED=<json> swift test`.
@Test(.enabled(if: ProcessInfo.processInfo.environment["SEARCHBR_INDEX"] != nil))
func answersLikeTheOriginalEngineOnTheFullIndex() throws {
    let environment = ProcessInfo.processInfo.environment
    try compare(
        index: URL(fileURLWithPath: try #require(environment["SEARCHBR_INDEX"])),
        expected: URL(fileURLWithPath: try #require(environment["SEARCHBR_EXPECTED"])))
}

@Test func wordsAreCutAsTheIndexCutsThem() {
    #expect(Searchbr.tokenize("Ação, guarda-chuva nº 1.204 ﬁm") == ["acao", "guarda", "chuva", "no", "1", "204", "fim"])
    #expect(Searchbr.queryTerms("o parque da serra da serra") == ["parque", "serra"])
    #expect(Searchbr.queryTerms("de para") == ["de", "para"])
}

@Test func aFileThatIsNotAnIndexIsRefused() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    #expect(throws: (any Error).self) { try Searchbr(folder: folder) }
}
