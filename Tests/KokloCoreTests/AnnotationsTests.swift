import Foundation
import Testing

@testable import KokloCore

struct AnnotationsTests {
    private let url = URL(string: "https://exemplo.org/trilha#topo")!

    @Test func keepsMarksAndOneNoteAPage() throws {
        let store = try Store(path: ":memory:")
        try store.mark("um trecho", on: url, title: "Trilha")
        try store.mark("um trecho", on: url, title: "Trilha")
        try store.leaveNote("voltar aqui", on: url, title: "Trilha")
        try store.leaveNote("levar água", on: url, title: "Trilha")
        #expect(store.annotations(on: url).map(\.quote) == ["um trecho", ""])
        #expect(store.annotations(on: url).last?.note == "levar água")
        try store.leaveNote("  ", on: url, title: "Trilha")
        #expect(store.annotations().count == 1)
    }

    @Test func erasingTheMemoryLeavesThem() throws {
        let store = try Store(path: ":memory:")
        try store.mark("um trecho", on: url, title: "Trilha")
        try store.forgetEverything()
        #expect(store.annotations().count == 1)
    }

    @Test func linksToThePassage() {
        #expect(
            Quoting.link(url, at: "pão, queijo & café-com-leite")
                == "https://exemplo.org/trilha#:~:text=p%C3%A3o%2C%20queijo%20%26%20caf%C3%A9%2Dcom%2Dleite")
        let long = (1...20).map { "p\($0)" }.joined(separator: " ")
        #expect(Quoting.link(url, at: long).hasSuffix("#:~:text=p1%20p2%20p3%20p4%20p5,p16%20p17%20p18%20p19%20p20"))
    }
}
