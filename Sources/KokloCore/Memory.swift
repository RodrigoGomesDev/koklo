import Foundation

/// What was read, kept paragraph by paragraph so a sentence can be found again.
public struct RememberedPage: Identifiable, Equatable, Sendable {
    public let id: Int64
    public var url: URL
    public var title: String
    public var site: String
    public var firstRead: Date
    public var lastRead: Date
    public var seconds: TimeInterval
    /// How far down the page was seen, 0 to 1.
    public var scroll: Double
    /// The search the way to this page started with.
    public var search: String?
}

public struct MemoryHit: Identifiable, Equatable, Sendable {
    public var page: RememberedPage
    /// 0 when the words are in the title, else the paragraph's place in the page, from 1.
    public var paragraph: Int
    public var text: String
    /// The words appear together, as typed.
    public var wholePhrase: Bool
    public var words: [String]
    public var id: Int64 { page.id }

    public init(page: RememberedPage, paragraph: Int, text: String, wholePhrase: Bool, words: [String]) {
        self.page = page
        self.paragraph = paragraph
        self.text = text
        self.wholePhrase = wholePhrase
        self.words = words
    }
}

public struct Reason: Equatable, Sendable {
    public var label: String
    public var detail: String
}

extension Store {
    /// Paragraph rows of a page live at rowid `page * span + n`, so deleting a page is a range delete.
    private static let span: Int64 = 100_000
    private static let most = 600
    private static let longest = 4000

    /// Addresses that differ only by the part after "#" are the same page to the memory.
    public static func pageKey(_ url: URL) -> String {
        var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        parts?.fragment = nil
        return parts?.string ?? url.absoluteString
    }

    /// Keeps a page that was read. Does nothing for a site left out, with the memory off, or without any text.
    public func remember(
        url: URL, title: String, paragraphs: [String], seconds: TimeInterval, scroll: Double, search: String?,
        now: Date = Date()
    ) throws {
        guard remembers, !isExcluded(url), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
        let texts = paragraphs.lazy
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
        let kept = Array(texts.prefix(Self.most).map { String($0.prefix(Self.longest)) })
        guard !kept.isEmpty else { return }
        let key = Self.pageKey(url)
        try db.transaction {
            try db.run(
                """
                INSERT INTO pages(url, title, site, first_read, last_read, seconds, scroll, search)
                VALUES(?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(url) DO UPDATE SET title = excluded.title, last_read = excluded.last_read,
                    seconds = seconds + excluded.seconds, scroll = max(scroll, excluded.scroll),
                    search = coalesce(excluded.search, search)
                """,
                [
                    .text(key), .text(title), .text(Site.name(url)), .date(now), .date(now), .double(seconds),
                    .double(scroll), .optional(search),
                ])
            guard let id = pageID(key) else { return }
            // Another read only counts when it is not the same sitting.
            let last = try db.query("SELECT max(at) FROM reads WHERE page = ?", [.int(id)]) { row in
                row.isNull(0) ? nil : row.date(0)
            }.first ?? nil
            if last.map({ now.timeIntervalSince($0) > 30 * 60 }) ?? true {
                try db.run("INSERT INTO reads(page, at) VALUES(?, ?)", [.int(id), .date(now)])
            }
            try db.run(
                "DELETE FROM paragraphs WHERE rowid BETWEEN ? AND ?",
                [.int(id * Self.span), .int(id * Self.span + Self.span - 1)])
            for (n, text) in ([title] + kept).enumerated() where !text.isEmpty {
                try db.run(
                    "INSERT INTO paragraphs(rowid, text) VALUES(?, ?)", [.int(id * Self.span + Int64(n)), .text(text)])
            }
        }
    }

    /// More time or a longer scroll on a page that is already kept.
    public func addReading(url: URL, seconds: TimeInterval, scroll: Double, now: Date = Date()) throws {
        try db.run(
            "UPDATE pages SET seconds = seconds + ?, scroll = max(scroll, ?), last_read = ? WHERE url = ?",
            [.double(seconds), .double(scroll), .date(now), .text(Self.pageKey(url))])
    }

    private func pageID(_ key: String) -> Int64? {
        (try? db.query("SELECT id FROM pages WHERE url = ?", [.text(key)]) { $0.int(0) })?.first
    }

    private static let pageColumns =
        "id, url, title, site, first_read, last_read, seconds, scroll, search"

    private static func page(_ row: Database.Row) -> RememberedPage? {
        URL(string: row.string(1)).map { url in
            RememberedPage(
                id: row.int(0), url: url, title: row.string(2), site: row.string(3), firstRead: row.date(4),
                lastRead: row.date(5), seconds: row.double(6), scroll: row.double(7), search: row.optionalString(8))
        }
    }

    public func rememberedPage(_ url: URL) -> RememberedPage? {
        let rows = try? db.query(
            "SELECT \(Self.pageColumns) FROM pages WHERE url = ?", [.text(Self.pageKey(url))], row: Self.page)
        return rows?.first ?? nil
    }

    func rememberedPage(id: Int64) -> RememberedPage? {
        let rows = try? db.query("SELECT \(Self.pageColumns) FROM pages WHERE id = ?", [.int(id)], row: Self.page)
        return rows?.first ?? nil
    }

    /// The text kept of a page, without its title.
    public func paragraphs(of url: URL) -> [String] {
        guard let id = pageID(Self.pageKey(url)) else { return [] }
        return (try? db.query(
            "SELECT text FROM paragraphs WHERE rowid > ? AND rowid < ? ORDER BY rowid",
            [.int(id * Self.span), .int(id * Self.span + Self.span)]
        ) { $0.string(0) }) ?? []
    }

    public func recentPages(limit: Int = 20) -> [RememberedPage] {
        let rows = try? db.query(
            "SELECT \(Self.pageColumns) FROM pages ORDER BY last_read DESC LIMIT ?", [.int(Int64(limit))],
            row: Self.page)
        return (rows ?? []).compactMap { $0 }
    }

    public func rememberedCount() -> Int {
        Int((try? db.query("SELECT count(*) FROM pages") { $0.int(0) })?.first ?? 0)
    }

    /// The words of a question, without accents, and without the final "s" of longer words so plurals meet.
    public static func stems(_ query: String) -> [String] {
        Searchbr.tokenize(query).map { $0.count >= 5 && $0.hasSuffix("s") ? String($0.dropLast()) : $0 }
    }

    /// Pages that hold the words: the ones with the whole phrase first, then the best matches.
    public func recall(_ query: String, limit: Int = 30, now: Date = Date()) -> [MemoryHit] {
        let words = Searchbr.tokenize(query)
        guard !words.isEmpty else { return [] }
        let stems = Self.stems(query)
        // The words are letters and digits only, so they cannot break out of the quotes.
        let phrase = "\"\(words.joined(separator: " "))\" *"
        let all = stems.map { "\"\($0)\" *" }.joined(separator: " AND ")
        var hits: [Int64: (row: Int64, text: String, whole: Bool, order: Int)] = [:]
        var order = 0
        for (match, whole) in [(phrase, true), (all, false)] {
            let rows =
                (try? db.query(
                    "SELECT rowid, text FROM paragraphs WHERE paragraphs MATCH ? ORDER BY rank LIMIT 600",
                    [.text(match)]
                ) { row in (row.int(0), row.string(1)) }) ?? []
            for (rowid, text) in rows {
                let page = rowid / Self.span
                order += 1
                if let held = hits[page] {
                    // A paragraph says more than the title does.
                    if held.row % Self.span == 0, rowid % Self.span != 0, held.whole == whole {
                        hits[page] = (rowid, text, whole, held.order)
                    }
                } else {
                    hits[page] = (rowid, text, whole, order)
                }
            }
        }
        // Pages with the whole phrase come first. Then what mattered most: how long it was read, whether to the
        // end, how often it was opened again and how lately. The text match only breaks ties.
        let week = now.addingTimeInterval(-7 * 86_400)
        let ranked = hits.compactMap { id, hit -> (score: Double, order: Int, hit: MemoryHit)? in
            let rows = try? db.query(
                "SELECT \(Self.pageColumns) FROM pages WHERE id = ?", [.int(id)], row: Self.page)
            guard let page = rows?.first ?? nil else { return nil }
            let opened =
                (try? db.query("SELECT count(*) FROM reads WHERE page = ? AND at >= ?", [.int(id), .date(week)]) {
                    $0.int(0)
                })?.first ?? 0
            var score = hit.whole ? 100.0 : 0
            score += min(page.seconds, 900) / 300 + (page.scroll >= 0.9 ? 1 : 0)
            score += Double(min(opened, 4)) / 2 + 2 * exp(-max(0, now.timeIntervalSince(page.lastRead)) / (30 * 86_400))
            let found = MemoryHit(
                page: page, paragraph: Int(hit.row % Self.span), text: hit.text,
                wholePhrase: hit.whole && words.count > 1, words: stems)
            return (score, hit.order, found)
        }
        return ranked.sorted { ($0.score, -$0.order) > ($1.score, -$1.order) }.prefix(limit).map(\.hit)
    }

    /// Why a page is where it is, in the words of what happened.
    public func reasons(for hit: MemoryHit, now: Date = Date()) -> [Reason] {
        let place = hit.paragraph == 0 ? "no título" : "\(hit.paragraph)º parágrafo"
        let match =
            hit.wholePhrase
            ? "Tem a frase inteira" : hit.words.count > 1 ? "Tem todas as palavras" : "Tem a palavra"
        var reasons = [Reason(label: match, detail: place)]
        let read = hit.page.scroll >= 0.95 ? "Você leu até o fim" : "Você leu"
        let minutes = Int((hit.page.seconds / 60).rounded())
        reasons.append(
            Reason(
                label: read,
                detail: minutes < 1 ? "menos de 1 minuto" : minutes == 1 ? "1 minuto" : "\(minutes) minutos"))
        let week = now.addingTimeInterval(-7 * 24 * 3600)
        let times =
            (try? db.query("SELECT count(*) FROM reads WHERE page = ? AND at >= ?", [.int(hit.page.id), .date(week)]) {
                $0.int(0)
            })?.first ?? 0
        if times > 1 { reasons.append(Reason(label: "Você voltou nela", detail: "\(times) vezes na semana")) }
        if let search = hit.page.search, !search.isEmpty {
            reasons.append(Reason(label: "Veio de uma busca", detail: "“\(search)”"))
        }
        return reasons
    }

    // MARK: - Forgetting

    private func forgetPages(_ ids: [Int64]) throws {
        for id in ids {
            try db.run(
                "DELETE FROM paragraphs WHERE rowid BETWEEN ? AND ?",
                [.int(id * Self.span), .int(id * Self.span + Self.span - 1)])
            try db.run("DELETE FROM reads WHERE page = ?", [.int(id)])
            try db.run("DELETE FROM pages WHERE id = ?", [.int(id)])
        }
    }

    public func forget(page url: URL) throws {
        try db.transaction {
            if let id = pageID(Self.pageKey(url)) { try forgetPages([id]) }
            // Not LIKE: "_" and "%" are ordinary characters in an address.
            let key = Self.pageKey(url)
            try db.run(
                "DELETE FROM visits WHERE url = ? OR substr(url, 1, length(?) + 1) = ? || '#'",
                [.text(key), .text(key), .text(key)])
            try db.run(
                "DELETE FROM archive WHERE url = ? OR substr(url, 1, length(?) + 1) = ? || '#'",
                [.text(key), .text(key), .text(key)])
        }
    }

    /// The site and everything under it.
    public func forget(site: String) throws {
        let ids = try db.query(
            "SELECT id FROM pages WHERE site = ? OR site LIKE '%.' || ?", [.text(site), .text(site)]
        ) { $0.int(0) }
        let visits = try db.query("SELECT id, url FROM visits") { ($0.int(0), $0.string(1)) }
        let put = try db.query("SELECT id, url FROM archive") { ($0.int(0), $0.string(1)) }
        try db.transaction {
            try forgetPages(ids)
            for (table, rows) in [("visits", visits), ("archive", put)] {
                for (id, url) in rows {
                    guard let url = URL(string: url) else { continue }
                    let name = Site.name(url)
                    if name == site || name.hasSuffix("." + site) {
                        try db.run("DELETE FROM \(table) WHERE id = ?", [.int(id)])
                    }
                }
            }
        }
    }

    /// One day: its visits, its reads, and the pages that were only read on it.
    public func forget(dayOf date: Date, calendar: Calendar) throws {
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return }
        try db.transaction {
            let touched = try db.query(
                "SELECT DISTINCT page FROM reads WHERE at >= ? AND at < ? UNION SELECT id FROM pages WHERE last_read >= ? AND last_read < ?",
                [.date(start), .date(end), .date(start), .date(end)]
            ) { $0.int(0) }
            try db.run("DELETE FROM reads WHERE at >= ? AND at < ?", [.date(start), .date(end)])
            let gone = try touched.filter { id in
                try db.query("SELECT 1 FROM reads WHERE page = ? LIMIT 1", [.int(id)]) { _ in true }.isEmpty
            }
            try forgetPages(gone)
            try db.run("DELETE FROM visits WHERE at >= ? AND at < ?", [.date(start), .date(end)])
            try db.run("DELETE FROM archive WHERE at >= ? AND at < ?", [.date(start), .date(end)])
        }
    }

    /// Everything that was read, every way walked and every tab put away. What was kept by hand and the
    /// settings stay.
    public func forgetEverything() throws {
        try db.transaction {
            try db.run("DELETE FROM paragraphs")
            try db.run("DELETE FROM reads")
            try db.run("DELETE FROM pages")
            try db.run("DELETE FROM visits")
            try db.run("DELETE FROM archive")
        }
        try db.execute("VACUUM")
    }
}

/// A stretch of text, marked where it holds what was searched.
public struct Segment: Equatable, Sendable {
    public var text: String
    public var marked: Bool
}

public enum Highlight {
    /// A short piece of `text` around the first match, cut at word edges, with the matching words marked.
    public static func snippet(_ text: String, words: [String], length: Int = 160) -> [Segment] {
        let marks = ranges(in: text, words: words)
        let count = text.count
        var start = text.startIndex
        if let first = marks.first {
            let before = text.distance(from: text.startIndex, to: first.lowerBound)
            if before > 60 {
                start = text.index(first.lowerBound, offsetBy: -50)
                start = text[start..<first.lowerBound].firstIndex(of: " ").map(text.index(after:)) ?? start
            }
        }
        var end = text.index(start, offsetBy: length, limitedBy: text.endIndex) ?? text.endIndex
        if end < text.endIndex, let space = text[start..<end].lastIndex(of: " "), space > start { end = space }

        var segments: [Segment] = []
        var cursor = start
        for mark in marks where mark.lowerBound >= start && mark.upperBound <= end {
            if cursor < mark.lowerBound {
                segments.append(Segment(text: String(text[cursor..<mark.lowerBound]), marked: false))
            }
            segments.append(Segment(text: String(text[mark]), marked: true))
            cursor = mark.upperBound
        }
        if cursor < end { segments.append(Segment(text: String(text[cursor..<end]), marked: false)) }
        if start > text.startIndex { segments.insert(Segment(text: "…", marked: false), at: 0) }
        if end < text.endIndex, count > length { segments.append(Segment(text: "…", marked: false)) }
        return segments
    }

    /// The matching words; neighbours that also match are joined into one mark.
    public static func ranges(in text: String, words: [String]) -> [Range<String.Index>] {
        var marks: [(range: Range<String.Index>, carries: Bool)] = []
        var index = text.startIndex
        while index < text.endIndex {
            guard text[index].isLetter || text[index].isNumber else {
                index = text.index(after: index)
                continue
            }
            var end = index
            while end < text.endIndex, text[end].isLetter || text[end].isNumber { end = text.index(after: end) }
            let folded = Searchbr.fold(String(text[index..<end]))
            // Words of one or two letters ("de", "da") must match whole, or they would mark "deixa".
            if words.contains(where: { $0.count > 2 ? folded.hasPrefix($0) : folded == $0 }) {
                let carries = folded.count > 2
                // Join with the previous match when only spaces or hyphens sit between them.
                if let last = marks.last, text[last.range.upperBound..<index].allSatisfy({ $0 == " " || $0 == "-" }) {
                    marks[marks.count - 1] = (last.range.lowerBound..<end, last.carries || carries)
                } else {
                    marks.append((index..<end, carries))
                }
            }
            index = end
        }
        // A lone "de" far from the rest says nothing, unless short words are all that was searched.
        let onlyShort = !words.contains { $0.count > 2 }
        return marks.filter { $0.carries || onlyShort }.map(\.range)
    }
}
