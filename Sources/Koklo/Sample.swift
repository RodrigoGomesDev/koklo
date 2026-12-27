import Foundation
import KokloCore

/// Example data from the guide screens. Real browsing replaces it from stage 2 on.
enum Sample {
    static let serra = tab(
        "Serra dos Órgãos", "https://pt.wikipedia.org/wiki/Parque_Nacional_da_Serra_dos_%C3%93rg%C3%A3os", "W")
    static let travessia = tab("Petrópolis–Teresópolis", "https://mochileiros.com/travessia-petropolis-teresopolis", "m")
    static let previsao = tab("Previsão para Teresópolis", "https://portal.inmet.gov.br/", "i")
    static let polvilho = tab("Polvilho azedo ou doce", "https://panelinha.com.br/", "p")

    static func strip() -> TabStrip { TabStrip([serra, travessia, previsao, polvilho]) }

    private static func tab(_ title: String, _ url: String, _ letter: String) -> BrowserTab {
        BrowserTab(title: title, url: URL(string: url), letter: letter)
    }

    private static func today(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
    }

    private static let serraSteps = [
        PathStep(source: .search(engine: "searchbr"), title: "travessia petrópolis dias", visitedAt: today(21, 40)),
        PathStep(
            source: .page(site: "mochileiros.com"), title: "Travessia Petrópolis–Teresópolis", letter: "m",
            visitedAt: today(21, 42), readingSeconds: 360),
        PathStep(
            source: .page(site: "pt.wikipedia.org"), title: "Serra dos Órgãos", letter: "W", visitedAt: today(21, 48)),
    ]

    static func steps(for tab: BrowserTab) -> [PathStep] {
        guard let url = tab.url else { return [] }
        if tab.id == serra.id { return serraSteps }
        let site = Address(url).host
        return [PathStep(source: .page(site: site), title: tab.title, letter: tab.letter, visitedAt: today(18, 12))]
    }

    static let earlier = [
        Trail(title: "Polvilho azedo ou doce", letter: "p", pages: 4, startedAt: today(18, 12)),
        Trail(title: "Parcelar DAS atrasado do MEI", letter: "g", pages: 3, startedAt: today(11, 30)),
    ]

    static let sites: [(letter: String, name: String)] = [
        ("s", "searchbr"), ("G", "GitHub"), ("g", "gov.br"), ("P", "Panelinha"), ("e", "((o))eco"), ("i", "Inmet"),
    ]

    static let yesterday: [(title: String, pages: Int)] = [
        ("Geladeira que gasta menos", 6), ("Rabanada de forno", 3), ("Animar uma lista no Mac", 9),
    ]

    private static let article: String = {
        let url = Bundle.main.url(forResource: "serra", withExtension: "html", subdirectory: "Example")
        return url.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }()

    /// The guide's article for the first tab, and a short note for the others.
    static func page(for tab: BrowserTab) -> String {
        if tab.id == serra.id { return article }
        let note = "<article><h1>\(escape(tab.title))</h1><p>Página de exemplo.</p></article>"
        guard let start = article.range(of: "<main>"), let end = article.range(of: "</main>") else { return note }
        return article.replacingCharacters(in: start.upperBound..<end.lowerBound, with: note)
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}
