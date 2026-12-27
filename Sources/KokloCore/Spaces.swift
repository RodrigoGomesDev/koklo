import Foundation

/// A place of its own for one part of life: its tabs and what is kept in it.
public struct Space: Identifiable, Equatable, Sendable {
    public let id: Int64
    public var name: String
    /// An SF Symbol.
    public var symbol: String

    public init(id: Int64, name: String, symbol: String) {
        self.id = id
        self.name = name
        self.symbol = symbol
    }

    /// The symbols a space can wear.
    public static let symbols = [
        "house", "briefcase", "book", "graduationcap", "hammer", "paintbrush", "gamecontroller", "music.note",
        "leaf", "airplane", "cart", "heart",
    ]
}

/// Something kept in the sidebar: a page, or a folder of pages. Without a space it is one of the tiles at the top,
/// which every space shows.
public struct Pin: Identifiable, Equatable, Sendable {
    public let id: Int64
    public var space: Int64?
    public var folder: Int64?
    /// nil for a folder.
    public var url: URL?
    public var title: String
    /// Whether a folder shows what is inside.
    public var open: Bool

    public var isFolder: Bool { url == nil }
}

/// A tab put away after it was left alone, or by hand.
public struct Archived: Identifiable, Equatable, Sendable {
    public let id: Int64
    public var space: Int64
    public var url: URL
    public var title: String
    public var at: Date
}

public enum Archiving {
    /// The tabs of today's list left alone for longer than `after`. Pinned ones and the ones on screen stay.
    public static func expired(_ strip: TabStrip, after: TimeInterval, now: Date) -> [BrowserTab.ID] {
        strip.tabs.filter {
            $0.pin == nil && !$0.isNew && !strip.visible.contains($0.id) && now.timeIntervalSince($0.seen) > after
        }.map(\.id)
    }
}

extension Store {
    // MARK: - Spaces

    public func spaces() -> [Space] {
        (try? db.query("SELECT id, name, symbol FROM spaces ORDER BY position, id") {
            Space(id: $0.int(0), name: $0.string(1), symbol: $0.string(2))
        }) ?? []
    }

    @discardableResult
    public func addSpace(name: String, symbol: String) throws -> Space {
        try db.run(
            "INSERT INTO spaces(name, symbol, position) SELECT ?, ?, coalesce(max(position), -1) + 1 FROM spaces",
            [.text(name), .text(symbol)])
        return Space(id: db.lastInsertID, name: name, symbol: symbol)
    }

    public func updateSpace(_ space: Space) throws {
        try db.run(
            "UPDATE spaces SET name = ?, symbol = ? WHERE id = ?",
            [.text(space.name), .text(space.symbol), .int(space.id)])
    }

    /// Removes a space and what was pinned or put away in it. The last one stays.
    public func removeSpace(_ id: Int64) throws {
        guard spaces().count > 1 else { return }
        try db.transaction {
            for table in ["pins", "archive"] {
                try db.run("DELETE FROM \(table) WHERE space = ?", [.int(id)])
            }
            try db.run("DELETE FROM spaces WHERE id = ?", [.int(id)])
        }
    }

    // MARK: - Pins

    private static let pinColumns = "SELECT id, space, folder, url, title, open FROM pins"

    private static func pin(_ row: Database.Row) -> Pin {
        Pin(
            id: row.int(0), space: row.isNull(1) ? nil : row.int(1), folder: row.isNull(2) ? nil : row.int(2),
            url: row.optionalString(3).flatMap(URL.init(string:)), title: row.string(4), open: row.int(5) != 0)
    }

    /// What a space keeps, in order, folders and what is in them together. With nil, the tiles.
    public func pins(in space: Int64?) -> [Pin] {
        (try? db.query(
            Self.pinColumns + " WHERE space IS ? ORDER BY position, id", [.optional(space)], row: Self.pin)) ?? []
    }

    public func keptPin(_ id: Int64) -> Pin? {
        (try? db.query(Self.pinColumns + " WHERE id = ?", [.int(id)], row: Self.pin))?.first
    }

    /// Adds a page, or a folder when there is no address, before another pin or at the end.
    @discardableResult
    public func addPin(
        _ url: URL?, title: String, space: Int64?, folder: Int64? = nil, before: Int64? = nil
    ) throws -> Pin {
        try db.run(
            "INSERT INTO pins(space, folder, url, title, position) VALUES(?, ?, ?, ?, 0)",
            [.optional(space), .optional(folder), .optional(url?.absoluteString), .text(title)])
        let id = db.lastInsertID
        try movePin(id, space: space, folder: folder, before: before)
        return Pin(id: id, space: space, folder: folder, url: url, title: title, open: true)
    }

    /// Puts a pin somewhere else: another space, the tiles, a folder or just another place in the list.
    public func movePin(_ id: Int64, space: Int64?, folder: Int64?, before: Int64?) throws {
        guard let pin = keptPin(id) else { return }
        // Folders hold pages only, and tiles are never folders.
        let folder = pin.isFolder || space == nil ? nil : folder
        if pin.isFolder && space == nil { return }
        try db.transaction {
            try db.run(
                "UPDATE pins SET space = ?, folder = ? WHERE id = ?",
                [.optional(space), .optional(folder), .int(id)])
            if pin.isFolder {
                try db.run("UPDATE pins SET space = ? WHERE folder = ?", [.optional(space), .int(id)])
            }
            var order = try db.query(
                "SELECT id FROM pins WHERE space IS ? AND folder IS ? AND id != ? ORDER BY position, id",
                [.optional(space), .optional(folder), .int(id)]
            ) { $0.int(0) }
            let index = before.flatMap { order.firstIndex(of: $0) } ?? order.count
            order.insert(id, at: index)
            for (position, pin) in order.enumerated() {
                try db.run("UPDATE pins SET position = ? WHERE id = ?", [.int(Int64(position)), .int(pin)])
            }
        }
    }

    public func renamePin(_ id: Int64, _ title: String) throws {
        try db.run("UPDATE pins SET title = ? WHERE id = ?", [.text(title), .int(id)])
    }

    public func setFolder(_ id: Int64, open: Bool) throws {
        try db.run("UPDATE pins SET open = ? WHERE id = ?", [.int(open ? 1 : 0), .int(id)])
    }

    /// Removing a folder keeps what was in it.
    public func removePin(_ id: Int64) throws {
        try db.transaction {
            try db.run("UPDATE pins SET folder = NULL WHERE folder = ?", [.int(id)])
            try db.run("DELETE FROM pins WHERE id = ?", [.int(id)])
        }
    }

    // MARK: - Put away

    /// The same address is kept once, the newest time it was put away.
    public func archive(_ url: URL, title: String, space: Int64, now: Date = Date()) throws {
        try db.transaction {
            try db.run("DELETE FROM archive WHERE url = ?", [.text(url.absoluteString)])
            try db.run(
                "INSERT INTO archive(space, url, title, at) VALUES(?, ?, ?, ?)",
                [.int(space), .text(url.absoluteString), .text(title), .date(now)])
            try db.run("DELETE FROM archive WHERE id NOT IN (SELECT id FROM archive ORDER BY at DESC LIMIT 200)")
        }
    }

    public func archived(limit: Int = 100) -> [Archived] {
        let rows =
            (try? db.query(
                "SELECT id, space, url, title, at FROM archive ORDER BY at DESC, id DESC LIMIT ?",
                [.int(Int64(limit))]
            ) { row -> Archived? in
                URL(string: row.string(2)).map {
                    Archived(id: row.int(0), space: row.int(1), url: $0, title: row.string(3), at: row.date(4))
                }
            }) ?? []
        return rows.compactMap { $0 }
    }

    public func removeArchived(_ id: Int64) throws {
        try db.run("DELETE FROM archive WHERE id = ?", [.int(id)])
    }

    public func clearArchive() throws {
        try db.run("DELETE FROM archive")
    }

    /// Hours a tab of today's list may be left alone before it is put away; 0 is never.
    public var archiveHours: Int {
        get { setting("archive-hours").flatMap(Int.init) ?? 12 }
        set { try? set("archive-hours", String(newValue)) }
    }
}
