import Foundation

/// The searchbr result page, drawn as the guide screen. It has no scripts, and every word that came from the
/// index is escaped, because it was written by strangers.
public enum ResultsPage {
    public struct Colors: Sendable {
        public var values: [String: (light: String, dark: String)]
        public init(values: [String: (light: String, dark: String)]) { self.values = values }
    }

    public struct Read: Sendable {
        public var url: URL
        public var title: String
        public var note: String

        public init(url: URL, title: String, note: String) {
            self.url = url
            self.title = title
            self.note = note
        }
    }

    public static func escape(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.utf8.count)
        for character in text {
            switch character {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "'": out += "&#39;"
            default: out.append(character)
            }
        }
        return out
    }

    private static func reasons(_ result: Searchbr.Result, words: [String], read: Read?) -> [(String, String)] {
        var reasons: [(String, String)] = []
        let inTitle = result.why.filter(\.inTitle)
        if !result.why.isEmpty, inTitle.count == words.count, words.count > 1 {
            reasons.append(("As \(words.count) palavras estão no título", "peso maior"))
        } else if !inTitle.isEmpty {
            reasons.append(("No título", inTitle.map(\.word).joined(separator: ", ")))
        }
        let inBody = result.why.filter { $0.inBody || $0.inHeadings }.filter { !$0.inTitle }
        if !inBody.isEmpty { reasons.append(("No texto da página", inBody.map(\.word).joined(separator: ", "))) }
        let inLinks = result.why.filter(\.inLinks)
        if !inLinks.isEmpty {
            reasons.append(("É assim que outros sites a chamam", inLinks.map(\.word).joined(separator: ", ")))
        }
        if result.linkingSites > 0 {
            reasons.append(
                (result.linkingSites == 1 ? "1 outro site aponta para ela" : "\(result.linkingSites) outros sites apontam para ela", ""))
        }
        if let read { reasons.append(("Você já leu esta página", read.note)) }
        return reasons
    }

    private static func letterCircle(_ url: URL) -> String {
        "<span class=\"circle\" aria-hidden=\"true\">\(escape(Site.letter(url)))</span>"
    }

    /// `already` are pages of the memory that match the words; `read` tells which results were read before.
    public static func html(
        query: String, outcome: Searchbr.Outcome?, already: [Read], read: (URL) -> Read?, external: SearchEngine,
        colors: Colors, problem: String? = nil
    ) -> String {
        let light = colors.values.sorted { $0.key < $1.key }.map { "--\($0.key):\($0.value.light);" }.joined()
        let dark = colors.values.sorted { $0.key < $1.key }.map { "--\($0.key):\($0.value.dark);" }.joined()
        var body = ""

        if let problem {
            body += "<p class=\"count\">\(escape(problem))</p>"
        } else if let outcome {
            body += "<p class=\"count\">Resultados da web pública brasileira</p>"
            if outcome.results.isEmpty {
                body += "<h2 class=\"none\">Nada com essas palavras</h2><p>Tente menos palavras, ou busque fora do searchbr.</p>"
            }
            for (index, result) in outcome.results.enumerated() {
                let rows = reasons(result, words: outcome.terms, read: read(result.url)).map { label, detail in
                    "<li><span>\(escape(label))</span><span>\(escape(detail))</span></li>"
                }.joined()
                let href = escape(result.url.absoluteString)
                body += """
                    <article>
                    <p class="site">\(escape(Site.name(result.url)))</p>
                    <h2><a href="\(href)">\(escape(result.title.isEmpty ? Site.name(result.url) : result.title))</a></h2>
                    <p class="snippet">\(escape(result.snippet))</p>
                    <details\(index == 0 ? " open" : "")><summary>Por que aqui?</summary><ul>\(rows)</ul></details>
                    </article>
                    """
            }
        }

        var side = ""
        if !already.isEmpty {
            let rows = already.map { page in
                "<a class=\"read\" href=\"\(escape(page.url.absoluteString))\">\(letterCircle(page.url))<span><b>\(escape(page.title))</b><small>\(escape(page.note))</small></span></a>"
            }.joined()
            side += "<section><h3>Você já leu</h3><p>Vem da sua memória, neste Mac</p>\(rows)</section>"
        }
        side += "<a class=\"outside\" href=\"\(escape(external.url(for: query).absoluteString))\">Buscar fora do searchbr<span>⌘2</span></a>"

        return """
            <!doctype html><html lang="pt-BR"><head><meta charset="utf-8">
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; font-src koklo:">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <title>\(escape(query))</title>
            <style>
            @font-face { font-family: 'Hanken Grotesk'; src: url('koklo://fonts/HankenGrotesk-latino.ttf'); font-weight: 100 900; }
            :root { \(light) color-scheme: light dark; }
            @media (prefers-color-scheme: dark) { :root { \(dark) } }
            * { box-sizing: border-box; }
            body { margin: 0; background: var(--pagina); color: var(--texto);
              font: 14px/1.35 'Hanken Grotesk', -apple-system, sans-serif; }
            main { display: grid; grid-template-columns: minmax(0, 700px) minmax(0, 330px); gap: 76px;
              padding: 44px 24px 60px; justify-content: center; }
            @media (max-width: 1000px) { main { grid-template-columns: minmax(0, 700px); gap: 40px; } }
            .results { display: grid; gap: 30px; align-content: start; }
            .count { margin: 0; font-size: 15px; color: var(--apoio); }
            article p { margin: 0; }
            .site { font-size: 14px; color: var(--apoio); margin-bottom: 3px !important; overflow-wrap: anywhere; }
            article h2 { margin: 0; font-size: 20px; line-height: 1.3; font-weight: 600; }
            article h2 a { color: var(--texto); text-decoration: none; }
            article h2 a:hover { text-decoration: underline; }
            .snippet { margin-top: 6px !important; font-size: 15.5px; line-height: 1.5; }
            summary { list-style: none; cursor: default; margin-top: 6px; padding: 4px 0; color: var(--apoio);
              font-weight: 600; }
            summary::-webkit-details-marker { display: none; }
            details[open] { margin-top: 14px; padding: 14px 20px 18px; border-radius: 18px; background: var(--superficie); }
            details[open] summary { margin: 0 0 6px; color: var(--texto); font-size: 15px; font-weight: 650; }
            ul { list-style: none; margin: 0; padding: 0; display: grid; gap: 8px; font-size: 14.5px; }
            li { display: flex; justify-content: space-between; gap: 20px; }
            li span + span { color: var(--apoio); text-align: right; }
            aside { display: grid; gap: 16px; align-content: start; }
            aside section { background: var(--superficie); border-radius: 24px; padding: 22px; }
            aside h3 { margin: 0 0 4px; font-size: 16px; font-weight: 650; }
            aside section p { margin: 0 0 14px; color: var(--apoio); }
            .read { display: flex; gap: 12px; align-items: center; min-height: 52px; color: inherit;
              text-decoration: none; }
            .read b { display: block; font-size: 14.5px; font-weight: 550; line-height: 1.3; }
            .read small { font-size: 14px; color: var(--apoio); }
            .circle { flex: none; width: 28px; height: 28px; border-radius: 50%; background: var(--circuloSite);
              display: grid; place-items: center; font-size: 15px; font-weight: 700; line-height: 1; }
            .outside { display: flex; align-items: center; justify-content: space-between; height: 52px;
              padding: 0 22px; border-radius: 26px; background: var(--selecao); color: inherit;
              text-decoration: none; font-size: 14.5px; font-weight: 600; }
            .outside span { font-weight: 450; color: var(--apoio); }
            .none { font-size: 20px; }
            </style></head><body><main><div class="results">\(body)</div><aside>\(side)</aside></main></body></html>
            """
    }
}
