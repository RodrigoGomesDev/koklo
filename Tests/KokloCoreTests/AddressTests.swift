import Foundation
import Testing

@testable import KokloCore

private func address(_ text: String) throws -> Address {
    Address(try #require(URL(string: text)))
}

@Test func showsTheSiteWithoutWwwAndTheReadablePath() throws {
    let wiki = try address("https://pt.wikipedia.org/wiki/Parque_Nacional_da_Serra_dos_%C3%93rg%C3%A3os")
    #expect(wiki.host == "pt.wikipedia.org")
    #expect(wiki.rest == "/wiki/Parque_Nacional_da_Serra_dos_Órgãos")
    #expect(wiki.isSecure)

    let gov = try address("https://www.gov.br/")
    #expect(gov.host == "gov.br")
    #expect(gov.rest == "")
}

@Test func keepsThePortAndTheQueryAndMarksPlainHttp() throws {
    let local = try address("http://localhost:8080/a?b=1#c")
    #expect(local.host == "localhost:8080")
    #expect(local.rest == "/a?b=1#c")
    #expect(!local.isSecure)
}

@Test func keepsInvisibleCharactersEncoded() throws {
    // U+202E flips the direction of the text that follows.
    let trick = try address("https://example.org/%E2%80%AEfdp.exe")
    #expect(trick.rest == "/%E2%80%AEfdp.exe")
}
