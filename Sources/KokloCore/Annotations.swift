import Foundation

/// A passage marked in a page, or a note left on it. Kept by hand, like favorites: erasing the memory leaves it.
public struct Annotation: Identifiable, Equatable, Sendable {
    public let id: Int64
    public var url: URL
    public var title: String
    /// The marked passage; empty for a note on the whole page.
    public var quote: String
    public var note: String
    public var at: Date

    public var isNote: Bool { quote.isEmpty }
}

extension Store {
    private static let annotationColumns = "id, url, title, quote, note, at"

    private func annotations(_ rest: String, _ values: [Database.Value]) -> [Annotation] {
        let rows = try? db.query("SELECT \(Self.annotationColumns) FROM annotations \(rest)", values) { row in
            URL(string: row.string(1)).map {
                Annotation(
                    id: row.int(0), url: $0, title: row.string(2), quote: row.string(3), note: row.string(4),
                    at: row.date(5))
            }
        }
        return (rows ?? []).compactMap { $0 }
    }

    public func annotations() -> [Annotation] { annotations("ORDER BY at DESC, id DESC", []) }

    public func annotations(on url: URL) -> [Annotation] {
        annotations("WHERE url = ? ORDER BY id", [.text(Self.pageKey(url))])
    }

    public func mark(_ quote: String, on url: URL, title: String, now: Date = Date()) throws {
        guard !quote.isEmpty, !annotations(on: url).contains(where: { $0.quote == quote }) else { return }
        try db.run(
            "INSERT INTO annotations(url, title, quote, note, at) VALUES(?, ?, ?, '', ?)",
            [.text(Self.pageKey(url)), .text(title), .text(quote), .date(now)])
    }

    /// A page has one note. Writing nothing takes it away.
    public func leaveNote(_ text: String, on url: URL, title: String, now: Date = Date()) throws {
        try db.run("DELETE FROM annotations WHERE url = ? AND quote = ''", [.text(Self.pageKey(url))])
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        try db.run(
            "INSERT INTO annotations(url, title, quote, note, at) VALUES(?, ?, '', ?, ?)",
            [.text(Self.pageKey(url)), .text(title), .text(text), .date(now)])
    }

    public func removeAnnotation(_ id: Int64) throws {
        try db.run("DELETE FROM annotations WHERE id = ?", [.int(id)])
    }
}

public enum Quoting {
    /// An address that opens the page at the passage, in browsers that understand text fragments.
    public static func link(_ url: URL, at quote: String) -> String {
        let words = quote.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return url.absoluteString }
        // "-", "," and "&" mean something inside a text fragment.
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "._~")
        func encode(_ part: [String]) -> String {
            part.joined(separator: " ").addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        }
        let text =
            words.count <= 12 ? encode(words) : "\(encode(Array(words.prefix(5)))),\(encode(Array(words.suffix(5))))"
        return "\(Store.pageKey(url))#:~:text=\(text)"
    }

    /// The passage with where it came from, ready to paste.
    public static func text(_ quote: String, title: String, url: URL) -> String {
        "“\(quote)”\n\(title)\n\(link(url, at: quote))"
    }

    /// Everything annotated, one page after another, in Markdown.
    public static func markdown(_ all: [Annotation]) -> String {
        var order: [URL] = []
        var pages: [URL: [Annotation]] = [:]
        for item in all {
            if pages[item.url] == nil { order.append(item.url) }
            pages[item.url, default: []].append(item)
        }
        return order.map { url in
            let items = pages[url] ?? []
            let lines = items.sorted { $0.id < $1.id }.map { $0.isNote ? "Bilhete: \($0.note)" : "> \($0.quote)" }
            return "## [\(items.first?.title ?? "")](\(url.absoluteString))\n\n\(lines.joined(separator: "\n\n"))"
        }.joined(separator: "\n\n")
    }
}
