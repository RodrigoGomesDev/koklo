import Foundation

/// One step of the way to the page in a tab: a search, or a page opened from the step before.
public struct PathStep: Identifiable, Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        case search(engine: String)
        case page(site: String)
    }

    public let id: Int64
    public var source: Source
    public var title: String
    public var letter: String
    public var url: URL
    public var visitedAt: Date
    public var readingSeconds: TimeInterval

    public init(
        id: Int64, source: Source, title: String, letter: String, url: URL, visitedAt: Date,
        readingSeconds: TimeInterval = 0
    ) {
        self.id = id
        self.source = source
        self.title = title
        self.letter = letter
        self.url = url
        self.visitedAt = visitedAt
        self.readingSeconds = readingSeconds
    }
}

/// An earlier way of the same day, shown as one line.
public struct Trail: Identifiable, Equatable, Sendable {
    public let id: Int64
    public var title: String
    public var letter: String
    /// The last page reached on this way, where it is picked up again.
    public var url: URL
    public var pages: Int
    public var startedAt: Date
    /// The words searched, when the way started with a search.
    public var search: String?
    /// How the way is called: by what was searched, else by where it got.
    public var name: String { search ?? title }

    public init(
        id: Int64, title: String, letter: String, url: URL, pages: Int, startedAt: Date, search: String? = nil
    ) {
        self.search = search
        self.id = id
        self.title = title
        self.letter = letter
        self.url = url
        self.pages = pages
        self.startedAt = startedAt
    }
}

/// A page shown in a tab, and the page it was opened from.
public struct Visit: Identifiable, Equatable, Sendable {
    public let id: Int64
    public var tab: UUID
    public var url: URL
    public var title: String
    /// nil when the address was typed or the tab is new, so a way of its own starts here.
    public var parent: Int64?
    public var at: Date
    public var seconds: TimeInterval

    public init(
        id: Int64, tab: UUID, url: URL, title: String, parent: Int64?, at: Date, seconds: TimeInterval = 0
    ) {
        self.id = id
        self.tab = tab
        self.url = url
        self.title = title
        self.parent = parent
        self.at = at
        self.seconds = seconds
    }

    public var displayTitle: String {
        if let search = SearchEngine.search(in: url) { return search.query }
        return title.isEmpty ? Site.name(url) : title
    }
}

/// Turns the visits of a day into the ways that were walked.
public enum PathBuilder {
    /// From where the way started to `current`. A day begins clean: it stops at the first page of the day.
    public static func steps(to current: Int64?, in visits: [Visit]) -> [PathStep] {
        chain(to: current, in: visits).map { visit in
            let search = SearchEngine.search(in: visit.url)
            return PathStep(
                id: visit.id,
                source: search.map { .search(engine: $0.engine.name) } ?? .page(site: Site.name(visit.url)),
                title: visit.displayTitle, letter: Site.letter(visit.url), url: visit.url, visitedAt: visit.at,
                readingSeconds: visit.seconds)
        }
    }

    /// The other ways of the same visits, newest first. The one that holds `current` is left out.
    public static func trails(excluding current: Int64?, in visits: [Visit]) -> [Trail] {
        let byID = Dictionary(uniqueKeysWithValues: visits.map { ($0.id, $0) })
        func root(of visit: Visit) -> Int64 {
            var node = visit
            var seen: Set<Int64> = [node.id]
            while let parent = node.parent, let above = byID[parent], seen.insert(parent).inserted { node = above }
            return node.id
        }
        let mine = current.flatMap { byID[$0] }.map(root)
        return Dictionary(grouping: visits, by: root)
            .filter { $0.key != mine }
            .compactMap { key, members -> Trail? in
                let ordered = members.sorted { ($0.at, $0.id) < ($1.at, $1.id) }
                guard let first = ordered.first, let last = ordered.last else { return nil }
                // A search counts as the way's start, not as a page, unless it is all there is.
                let pages = ordered.filter { SearchEngine.search(in: $0.url) == nil }
                return Trail(
                    id: key, title: last.displayTitle, letter: Site.letter(last.url), url: last.url,
                    pages: max(1, pages.count), startedAt: first.at,
                    search: byID[key].flatMap { SearchEngine.search(in: $0.url)?.query })
            }
            .sorted { ($0.startedAt, $0.id) > ($1.startedAt, $1.id) }
    }

    private static func chain(to current: Int64?, in visits: [Visit]) -> [Visit] {
        let byID = Dictionary(uniqueKeysWithValues: visits.map { ($0.id, $0) })
        var result: [Visit] = []
        var seen: Set<Int64> = []
        var next = current
        while let id = next, let visit = byID[id], seen.insert(id).inserted {
            result.append(visit)
            next = visit.parent
        }
        return result.reversed()
    }
}

extension Store {
    @discardableResult
    public func addVisit(tab: UUID, url: URL, title: String, parent: Int64?, now: Date = Date()) throws -> Int64 {
        let search = SearchEngine.search(in: url)
        try db.run(
            "INSERT INTO visits(tab, url, title, engine, query, parent, at) VALUES(?, ?, ?, ?, ?, ?, ?)",
            [
                .text(tab.uuidString), .text(url.absoluteString), .text(title), .optional(search?.engine.rawValue),
                .optional(search?.query), .optional(parent), .date(now),
            ])
        return db.lastInsertID
    }

    /// The last time an address was shown, to pick its way up again after "back" or a restart.
    public func latestVisit(of url: URL, since start: Date) -> Int64? {
        (try? db.query(
            "SELECT id FROM visits WHERE url = ? AND at >= ? ORDER BY at DESC, id DESC LIMIT 1",
            [.text(url.absoluteString), .date(start)]
        ) { $0.int(0) })?.first
    }

    public func setVisitTitle(_ id: Int64, _ title: String) throws {
        try db.run("UPDATE visits SET title = ? WHERE id = ?", [.text(title), .int(id)])
    }

    /// A page that sends you on before you see it is one step, not two.
    public func replaceVisit(_ id: Int64, url: URL) throws {
        try db.run("UPDATE visits SET url = ?, title = '' WHERE id = ?", [.text(url.absoluteString), .int(id)])
    }

    public func addVisitSeconds(_ id: Int64, _ seconds: TimeInterval) throws {
        try db.run("UPDATE visits SET seconds = seconds + ? WHERE id = ?", [.double(seconds), .int(id)])
    }

    public func visits(from start: Date, to end: Date) -> [Visit] {
        let rows =
            (try? db.query(
                "SELECT id, tab, url, title, parent, at, seconds FROM visits WHERE at >= ? AND at < ? ORDER BY at, id",
                [.date(start), .date(end)]
            ) { row -> Visit? in
                guard let tab = UUID(uuidString: row.string(1)), let url = URL(string: row.string(2)) else { return nil }
                return Visit(
                    id: row.int(0), tab: tab, url: url, title: row.string(3),
                    parent: row.isNull(4) ? nil : row.int(4), at: row.date(5), seconds: row.double(6))
            }) ?? []
        return rows.compactMap { $0 }
    }

    public func visits(onDayOf date: Date, calendar: Calendar) -> [Visit] {
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return visits(from: start, to: end)
    }

    /// The home of the most opened site whose name starts with what was typed, to finish the address.
    public func site(startingWith typed: String, now: Date = Date()) -> URL? {
        let start = typed.lowercased()
        guard start.count >= 2, !start.contains(where: { $0.isWhitespace || $0 == "/" }) else { return nil }
        return topSites(limit: 200, now: now).first { Site.name($0.url).hasPrefix(start) }?.url
    }

    /// The sites opened most in the last month, for the new tab page.
    public func topSites(limit: Int = 6, now: Date = Date()) -> [(name: String, url: URL)] {
        let recent = visits(from: now.addingTimeInterval(-30 * 24 * 3600), to: now.addingTimeInterval(60))
        var count: [String: Int] = [:]
        var home: [String: URL] = [:]
        for visit in recent {
            guard let scheme = visit.url.scheme, scheme == "https" || scheme == "http",
                let host = visit.url.host(percentEncoded: true)
            else { continue }
            let site = Site.name(visit.url)
            count[site, default: 0] += 1
            var parts = URLComponents()
            parts.scheme = scheme
            parts.host = host
            parts.port = visit.url.port
            parts.path = "/"
            home[site] = parts.url
        }
        return count.sorted { ($1.value, $0.key) < ($0.value, $1.key) }
            .prefix(limit)
            .compactMap { site, _ in home[site].map { (name: PathText.siteName(site), url: $0) } }
    }
}

public enum PathText {
    public static func clock(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    public static func pages(_ count: Int) -> String {
        count == 1 ? "1 página" : "\(count) páginas"
    }

    public static func minutes(_ seconds: TimeInterval) -> String {
        guard seconds >= 60 else { return "menos de 1 min" }
        return "\(Int((seconds / 60).rounded())) min"
    }

    /// "hoje", "ontem" or "12 de novembro", with the year when it is not this one.
    public static func day(_ date: Date, now: Date, calendar: Calendar) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "hoje" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
            calendar.isDate(date, inSameDayAs: yesterday)
        {
            return "ontem"
        }
        let months = [
            "janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro",
            "novembro", "dezembro",
        ]
        let parts = calendar.dateComponents([.day, .month, .year], from: date)
        let text = "\(parts.day ?? 1) de \(months[max(0, (parts.month ?? 1) - 1)])"
        return parts.year == calendar.component(.year, from: now) ? text : "\(text) de \(parts.year ?? 0)"
    }

    /// "panelinha.com.br" is shown as "Panelinha"; a bare government address stays as it is.
    public static func siteName(_ site: String) -> String {
        let labels = site.split(separator: ".")
        let generic: Set<Substring> = ["com", "org", "net", "gov", "edu", "br", "pt", "en", "portal", "app", "m"]
        guard let main = labels.first(where: { !generic.contains($0) }) else { return site }
        // Names that a capital first letter alone gets wrong.
        let written = [
            "github": "GitHub", "gitlab": "GitLab", "linkedin": "LinkedIn", "youtube": "YouTube",
            "whatsapp": "WhatsApp", "stackoverflow": "Stack Overflow", "duckduckgo": "DuckDuckGo", "bbc": "BBC",
            "g1": "g1", "nasa": "NASA", "tudogostoso": "TudoGostoso",
        ]
        return written[String(main)] ?? main.prefix(1).uppercased() + main.dropFirst()
    }

    /// The line under a step: where you are, when you searched, or how long you read.
    public static func detail(_ step: PathStep, isCurrent: Bool, calendar: Calendar) -> String {
        if isCurrent { return "você está aqui" }
        switch step.source {
        case .search(let engine):
            return "busca no \(engine), \(clock(step.visitedAt, calendar: calendar))"
        case .page(let site):
            guard step.readingSeconds >= 30 else { return site }
            return "\(site), \(max(1, Int((step.readingSeconds / 60).rounded()))) min"
        }
    }

    public static func detail(_ trail: Trail, calendar: Calendar) -> String {
        (trail.search == nil ? "" : "busca, ") + "\(pages(trail.pages)), \(clock(trail.startedAt, calendar: calendar))"
    }
}
