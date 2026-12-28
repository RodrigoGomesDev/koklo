import Foundation

/// Where the reading time went, from what the path already counts: the seconds a page was on screen.
public struct Spent: Equatable, Sendable {
    public struct Site: Equatable, Sendable, Identifiable {
        public var site: String
        public var url: URL
        public var seconds: TimeInterval
        public var id: String { site }
    }

    public struct Day: Equatable, Sendable, Identifiable {
        public var date: Date
        public var seconds: TimeInterval
        public var id: Date { date }
    }

    /// The most time first.
    public var sites: [Site]
    /// The oldest first, today last.
    public var days: [Day]

    public var total: TimeInterval { sites.reduce(0) { $0 + $1.seconds } }

    /// "3 s", "12 min" or "1 h 20 min".
    public static func text(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        if total < 60 { return "\(total) s" }
        let minutes = total / 60
        if minutes < 60 { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }
}

extension Store {
    /// The last `days` days, today among them.
    public func spent(days: Int, now: Date = Date(), calendar: Calendar = .current) -> Spent {
        let today = calendar.startOfDay(for: now)
        var each: [Spent.Day] = []
        var sites: [String: Spent.Site] = [:]
        for back in stride(from: days - 1, through: 0, by: -1) {
            guard let start = calendar.date(byAdding: .day, value: -back, to: today) else { continue }
            var seconds = 0.0
            for visit in visits(onDayOf: start, calendar: calendar) where visit.seconds > 0 {
                guard ["http", "https"].contains(visit.url.scheme ?? "") else { continue }
                let name = KokloCore.Site.name(visit.url)
                sites[name, default: Spent.Site(site: name, url: visit.url, seconds: 0)].seconds += visit.seconds
                seconds += visit.seconds
            }
            each.append(Spent.Day(date: start, seconds: seconds))
        }
        return Spent(sites: sites.values.sorted { ($0.seconds, $1.site) > ($1.seconds, $0.site) }, days: each)
    }

    /// The pieces of a site that were rubbed out, as selectors.
    public func erased(on site: String) -> [String] {
        guard let text = setting("erased:\(site)") else { return [] }
        return (try? JSONDecoder().decode([String].self, from: Data(text.utf8))) ?? []
    }

    public func setErased(_ selectors: [String], on site: String) throws {
        let data = try JSONEncoder().encode(selectors)
        try set("erased:\(site)", String(decoding: data, as: UTF8.self))
    }
}
