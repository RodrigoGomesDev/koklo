import Foundation

/// What a page says now that it did not say the last time it was read.
public enum Changes {
    /// Shorter lines are counters, dates and buttons.
    static let shortest = 40

    /// The new paragraphs, in the page's order. Nothing when there is too little to compare with, or when most
    /// of the page is new: a front page or a feed is always like that.
    public static func new(since old: [String], now: [String]) -> [String] {
        let before = Set(old.map(key))
        let worth = now.map(flat).filter { $0.count >= shortest }
        guard old.count >= 3, !worth.isEmpty else { return [] }
        var seen = before
        let fresh = worth.filter { seen.insert(key($0)).inserted }
        return fresh.count * 2 > worth.count ? [] : fresh
    }

    private static func flat(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Numbers are left out, so a count that moved does not make a paragraph new.
    private static func key(_ text: String) -> String {
        String(flat(text).prefix(4000).filter { !$0.isNumber })
    }
}
