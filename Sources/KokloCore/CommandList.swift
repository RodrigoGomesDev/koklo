import Foundation

/// The rows of the command bar: one field for address, search, memory and commands.
public struct CommandRow: Identifiable, Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        case open(URL)
        case switchTo(UUID)
        case search(SearchEngine, String)
        case ask(String)
    }

    public enum Icon: Equatable, Sendable {
        case letter(String)
        case symbol(String)
    }

    public var id: String
    public var icon: Icon
    public var title: String
    /// Shown after the title, in the softer color.
    public var note: String
    /// At the right edge.
    public var trailing: String
    public var action: Action
}

public struct CommandSection: Identifiable, Equatable, Sendable {
    /// Empty for the first rows, which need no heading.
    public var title: String
    public var rows: [CommandRow]
    public var id: String { title }
}

public enum CommandList {
    public struct Page: Sendable {
        public var url: URL
        public var title: String
        public var when: String

        public init(url: URL, title: String, when: String) {
            self.url = url
            self.title = title
            self.when = when
        }
    }

    public struct OpenTab: Sendable {
        public var id: UUID
        public var url: URL
        public var title: String

        public init(id: UUID, url: URL, title: String) {
            self.id = id
            self.url = url
            self.title = title
        }
    }

    /// `site` is a visited site whose name starts with what was typed. With `own`, the hidden search is on:
    /// searchbr comes first and the web engine stays on Command-2.
    public static func sections(
        for typed: String, tabs: [OpenTab], read: [Page], external: SearchEngine, site: URL? = nil,
        own: Bool = false, before: [Page] = []
    ) -> [CommandSection] {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let meaning = Omnibox.read(text) else { return [] }
        let folded = Searchbr.fold(text)
        var sections: [CommandSection] = []

        if case .address(let url) = meaning {
            let row = CommandRow(
                id: "go", icon: .symbol("globe"), title: text, note: "", trailing: "Abrir", action: .open(url))
            sections.append(CommandSection(title: "", rows: [row]))
        } else if let site {
            let row = CommandRow(
                id: "go", icon: .letter(Site.letter(site)), title: Site.name(site), note: "", trailing: "Abrir",
                action: .open(site))
            sections.append(CommandSection(title: "", rows: [row]))
        }

        let open = tabs.filter {
            Searchbr.fold($0.title).contains(folded) || Searchbr.fold($0.url.absoluteString).contains(folded)
        }.prefix(3).map {
            CommandRow(
                id: "tab \($0.id)", icon: .letter(Site.letter($0.url)), title: $0.title, note: "aba aberta",
                trailing: "Ir para a aba", action: .switchTo($0.id))
        }
        if !open.isEmpty { sections.append(CommandSection(title: "", rows: Array(open))) }

        // What the same search led to the other time.
        let again = before.map {
            CommandRow(
                id: "again \($0.url)", icon: .letter(Site.letter($0.url)), title: $0.title, note: Site.name($0.url),
                trailing: $0.when, action: .open($0.url))
        }
        if !again.isEmpty { sections.append(CommandSection(title: "Da última vez que busquei isso", rows: again)) }

        let shown = Set(tabs.map { Store.pageKey($0.url) } + before.map { Store.pageKey($0.url) })
        let pages = read.filter { !shown.contains(Store.pageKey($0.url)) }.prefix(4).map {
            CommandRow(
                id: "read \($0.url)", icon: .letter(Site.letter($0.url)), title: $0.title, note: Site.name($0.url),
                trailing: $0.when, action: .open($0.url))
        }
        if !pages.isEmpty { sections.append(CommandSection(title: "Já li", rows: Array(pages))) }

        var searches = [
            CommandRow(
                id: "external", icon: .symbol("magnifyingglass"), title: text, note: "no \(external.name)",
                trailing: own ? "⌘2" : "", action: .search(external, text))
        ]
        if own {
            searches.insert(
                CommandRow(
                    id: "searchbr", icon: .symbol("magnifyingglass"), title: text, note: "no searchbr",
                    trailing: "⌘1", action: .search(.searchbr, text)), at: 0)
        }
        sections.append(CommandSection(title: "Buscar", rows: searches))

        if case .search = meaning {
            sections.append(
                CommandSection(
                    title: "Fazer",
                    rows: [
                        CommandRow(
                            id: "ask", icon: .symbol("bubble.left"), title: "Perguntar sobre o que li: \(text)",
                            note: "", trailing: "", action: .ask(text))
                    ]))
        }
        return sections
    }

    /// What Return does before the arrows are used: go to the address or the site being typed, else switch to
    /// the matching tab, else search.
    public static func first(_ sections: [CommandSection]) -> String? {
        let rows = sections.flatMap(\.rows)
        let tab = rows.first { if case .switchTo = $0.action { true } else { false } }
        let search = sections.first { $0.title == "Buscar" }?.rows.first
        return (rows.first { $0.id == "go" } ?? tab ?? search ?? rows.first)?.id
    }
}
