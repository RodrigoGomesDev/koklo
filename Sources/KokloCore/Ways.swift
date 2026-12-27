import Foundation

// Three readings of the same visits: the tree of the way, the stops of the day and the islands of tabs.

/// One line of the tree: a step, how far off the main way it is, and the lines that pass by it.
public struct TreeRow: Identifiable, Equatable, Sendable {
    public var step: PathStep
    public var depth: Int
    /// Columns left of this one whose line goes on past this row.
    public var passing: Set<Int>
    /// Starts a side way, off the column to its left.
    public var branches: Bool
    /// This column's line goes on below.
    public var continues: Bool
    public var id: Int64 { step.id }
}

/// A place on the day's trail: a search, or a site.
public struct Stop: Identifiable, Equatable, Sendable {
    public let id: Int64
    public var label: String
    public var url: URL
    public var at: Date
    public var isSearch: Bool
}

/// Neighbouring tabs that grew from the same search.
public struct Island: Identifiable, Equatable, Sendable {
    /// The visit of that search.
    public let root: Int64
    public var query: String
    public var startedAt: Date
    public var tabs: [UUID]
    public var id: Int64 { root }
}

extension PathBuilder {
    /// Everything that grew from where the way to `current` started. The way to `current` stays in one straight
    /// line, and what was left on the side hangs off it.
    public static func tree(around current: Int64?, in visits: [Visit]) -> [TreeRow] {
        let way = steps(to: current, in: visits).map(\.id)
        guard let start = way.first else { return [] }

        // The same page opened twice from the same place is one branch, not two.
        var same: [Int64: Int64] = [:]
        var first: [String: Int64] = [:]
        var children: [Int64: [Visit]] = [:]
        var byID: [Int64: Visit] = [:]
        // A page is always recorded after the one it came from, so parents are settled first.
        for visit in visits.sorted(by: { $0.id < $1.id }) {
            byID[visit.id] = visit
            guard let parent = visit.parent.map({ same[$0] ?? $0 }) else { continue }
            let key = "\(parent) \(Store.pageKey(visit.url))"
            if let earlier = first[key] {
                same[visit.id] = earlier
            } else {
                first[key] = visit.id
                children[parent, default: []].append(visit)
            }
        }
        let main = Set(way.map { same[$0] ?? $0 })
        let now = current.map { same[$0] ?? $0 }

        var rows: [TreeRow] = []
        var seen: Set<Int64> = []
        func walk(_ id: Int64, depth: Int, passing: Set<Int>, branches: Bool) {
            guard let visit = byID[id], seen.insert(id).inserted else { return }
            let below = (children[id] ?? []).sorted { ($0.at, $0.id) < ($1.at, $1.id) }
            // The line goes on with the way to where you are, or else with the newest page.
            let next = below.first { main.contains($0.id) } ?? below.last
            let step = steps(to: id, in: [visit])[0]
            rows.append(
                TreeRow(step: step, depth: depth, passing: passing, branches: branches, continues: next != nil))
            for side in below where side.id != next?.id {
                walk(side.id, depth: depth + 1, passing: passing.union([depth]), branches: true)
            }
            if let next { walk(next.id, depth: depth, passing: passing, branches: false) }
        }
        walk(same[start] ?? start, depth: 0, passing: [], branches: false)

        // Going back and opening a page again leaves the newer visit folded into the older one.
        if let now, let current, now != current {
            rows = rows.map { row in
                var row = row
                if row.step.id == now { row.step = steps(to: current, in: visits).last ?? row.step }
                return row
            }
        }
        return rows
    }

    /// The day at a glance: each search and each site, where it was last seen, the latest `limit` of them.
    public static func stops(in visits: [Visit], limit: Int = 6) -> [Stop] {
        var latest: [String: Stop] = [:]
        for visit in visits {
            let search = SearchEngine.search(in: visit.url)
            guard search != nil || ["http", "https"].contains(visit.url.scheme ?? "") else { continue }
            let key = search.map { "? " + $0.query.lowercased() } ?? Site.name(visit.url)
            let label = search?.query ?? PathText.siteName(Site.name(visit.url))
            latest[key] = Stop(id: visit.id, label: label, url: visit.url, at: visit.at, isSearch: search != nil)
        }
        return Array(latest.values.sorted { ($0.at, $0.id) < ($1.at, $1.id) }.suffix(limit))
    }
}

public enum Islands {
    /// Runs of two or more neighbouring tabs whose way started at the same search. `tabs` come in the order of
    /// the strip, each with the visit it shows.
    public static func find(tabs: [(id: UUID, visit: Int64?)], in visits: [Visit]) -> [Island] {
        let byID = Dictionary(uniqueKeysWithValues: visits.map { ($0.id, $0) })
        func start(of id: Int64?) -> Visit? {
            var node = id.flatMap { byID[$0] }
            var seen: Set<Int64> = []
            while let parent = node?.parent, let above = byID[parent], seen.insert(parent).inserted { node = above }
            return node
        }

        var islands: [Island] = []
        var run: Island?
        func close() {
            if let run, run.tabs.count > 1 { islands.append(run) }
            run = nil
        }
        for tab in tabs {
            guard let root = start(of: tab.visit), let search = SearchEngine.search(in: root.url) else {
                close()
                continue
            }
            if run?.root == root.id {
                run?.tabs.append(tab.id)
            } else {
                close()
                run = Island(root: root.id, query: search.query, startedAt: root.at, tabs: [tab.id])
            }
        }
        close()
        // A search whose tabs were pulled apart makes an island of its first group only: ids stay unique.
        var taken: Set<Int64> = []
        return islands.filter { taken.insert($0.root).inserted }
    }

    /// What fits on the island's edge: the words of the search that carry it.
    public static func name(_ query: String) -> String {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let telling = words.filter { !small.contains(Searchbr.fold($0)) }
        return (telling.isEmpty ? words : telling).joined(separator: " ")
    }

    private static let small: Set<String> = [
        "a", "o", "as", "os", "de", "da", "do", "em", "na", "no", "um", "uma", "e", "que", "para", "pra", "por", "com",
        "como", "qual", "quais", "onde", "quando", "quanto", "quem", "pode", "the", "of", "to", "in", "how", "what",
    ]
}
