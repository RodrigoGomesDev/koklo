import Foundation

/// What was already done once: pages read and searches made.
public struct PastSearch: Equatable, Sendable {
    public struct Opened: Equatable, Sendable {
        public var url: URL
        public var title: String
    }

    public var at: Date
    /// What was opened from its results, the longest read first.
    public var opened: [Opened]
}

extension Store {
    public var marksRead: Bool {
        get { setting("marksRead") != "off" }
        set { try? set("marksRead", newValue ? "on" : "off") }
    }

    /// Which of these addresses lead to a page that was read. Home pages change too much to count.
    public func read(among addresses: [String]) -> [String] {
        var keys: [String: [String]] = [:]
        for address in addresses {
            guard let url = URL(string: address), url.path.count > 1 || url.query != nil else { continue }
            keys[Self.pageKey(url), default: []].append(address)
        }
        let all = Array(keys.keys)
        return stride(from: 0, to: all.count, by: 400).flatMap { start in
            let part = all[start..<min(all.count, start + 400)]
            let marks = Array(repeating: "?", count: part.count).joined(separator: ",")
            let found =
                (try? db.query("SELECT url FROM pages WHERE url IN (\(marks))", part.map { .text($0) }) {
                    $0.string(0)
                }) ?? []
            return found.flatMap { keys[$0] ?? [] }
        }
    }

    /// The last time the same words were searched and something was opened from the results. The last ten
    /// minutes don't count: that is still the same search.
    public func pastSearch(_ typed: String, now: Date = Date()) -> PastSearch? {
        let wanted = Set(Self.stems(typed))
        guard !wanted.isEmpty else { return nil }
        let rows =
            (try? db.query(
                "SELECT id, query, at FROM visits WHERE query IS NOT NULL AND at >= ? AND at < ? ORDER BY at DESC LIMIT 1000",
                [.date(now.addingTimeInterval(-180 * 86_400)), .date(now.addingTimeInterval(-600))]
            ) { (id: $0.int(0), query: $0.string(1), at: $0.date(2)) }) ?? []
        for row in rows where Set(Self.stems(row.query)) == wanted {
            let found =
                (try? db.query(
                    "SELECT url, title FROM visits WHERE parent = ? AND engine IS NULL ORDER BY seconds DESC, at",
                    [.int(row.id)]
                ) { (url: $0.string(0), title: $0.string(1)) }) ?? []
            var seen: Set<String> = []
            let opened = found.compactMap { page -> PastSearch.Opened? in
                guard let url = URL(string: page.url), seen.insert(Self.pageKey(url)).inserted else { return nil }
                return PastSearch.Opened(url: url, title: page.title.isEmpty ? Site.name(url) : page.title)
            }
            if !opened.isEmpty { return PastSearch(at: row.at, opened: Array(opened.prefix(3))) }
        }
        return nil
    }
}
