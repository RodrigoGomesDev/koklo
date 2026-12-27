import Foundation

/// A page put aside to read later.
public struct Later: Identifiable, Equatable, Sendable {
    public var url: URL
    public var title: String
    /// How long it takes to read; nil when the page was not open to be measured.
    public var minutes: Int?
    public var at: Date
    public var id: String { url.absoluteString }

    public init(url: URL, title: String, minutes: Int?, at: Date) {
        self.url = url
        self.title = title
        self.minutes = minutes
        self.at = at
    }

    /// At 200 words a minute, and never less than one.
    public static func minutes(words: Int) -> Int { max(1, Int((Double(words) / 200).rounded(.up))) }
}

/// What the person set aside by hand. Like favorites, it is not memory: erasing the memory leaves it.
extension Store {
    public func keepForLater(_ url: URL, title: String, minutes: Int?, now: Date = Date()) throws {
        try db.run(
            """
            INSERT INTO later(url, title, minutes, at) VALUES(?, ?, ?, ?)
            ON CONFLICT(url) DO UPDATE SET title = excluded.title, minutes = coalesce(excluded.minutes, minutes)
            """,
            [.text(url.absoluteString), .text(title), .optional(minutes.map(Int64.init)), .date(now)])
    }

    /// Oldest first: what waited longest is read first.
    public func later() -> [Later] {
        let rows =
            (try? db.query("SELECT url, title, minutes, at FROM later ORDER BY at, url") { row -> Later? in
                guard let url = URL(string: row.string(0)) else { return nil }
                return Later(
                    url: url, title: row.string(1), minutes: row.isNull(2) ? nil : Int(row.int(2)), at: row.date(3))
            }) ?? []
        return rows.compactMap { $0 }
    }

    public func removeLater(_ url: URL) throws {
        try db.run("DELETE FROM later WHERE url = ?", [.text(url.absoluteString)])
    }

    public func pin(_ url: URL, now: Date = Date()) throws {
        try db.run("INSERT OR IGNORE INTO pinned(url, at) VALUES(?, ?)", [.text(url.absoluteString), .date(now)])
    }

    public func unpin(_ url: URL) throws {
        try db.run("DELETE FROM pinned WHERE url = ?", [.text(url.absoluteString)])
    }

    public func pinned() -> [URL] {
        (try? db.query("SELECT url FROM pinned ORDER BY at, url") { URL(string: $0.string(0)) })?.compactMap { $0 }
            ?? []
    }

    /// The sites of the new tab page: the ones added by hand, then the most opened, `limit` in all.
    public func homeSites(limit: Int = 6, now: Date = Date()) -> [(name: String, url: URL, pinned: Bool)] {
        let mine = pinned().map { (name: PathText.siteName(Site.name($0)), url: $0, pinned: true) }
        let taken = Set(mine.map { Site.name($0.url) })
        let often = topSites(limit: limit + mine.count, now: now)
            .filter { !taken.contains(Site.name($0.url)) }
            .prefix(max(0, limit - mine.count))
            .map { (name: $0.name, url: $0.url, pinned: false) }
        return mine + often
    }
}
