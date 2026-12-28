import Foundation

/// Everything the browser keeps, in one SQLite file on this Mac.
public final class Store {
    public let db: Database

    public init(path: String) throws {
        db = try Database(path: path)
        try migrate()
    }

    private func migrate() throws {
        let version = try db.query("PRAGMA user_version") { $0.int(0) }.first ?? 0
        if version < 1 { try createTables() }
        if version < 2 {
            try db.transaction {
                try db.execute(
                    """
                    CREATE TABLE later(url TEXT PRIMARY KEY, title TEXT NOT NULL, minutes INTEGER, at REAL NOT NULL);
                    CREATE TABLE pinned(url TEXT PRIMARY KEY, at REAL NOT NULL);
                    PRAGMA user_version = 2;
                    """)
            }
        }
        if version < 3 {
            try db.transaction {
                try db.execute(
                    """
                    CREATE TABLE spaces(id INTEGER PRIMARY KEY, name TEXT NOT NULL, symbol TEXT NOT NULL,
                        position INTEGER NOT NULL);
                    CREATE TABLE pins(id INTEGER PRIMARY KEY, space INTEGER, folder INTEGER, url TEXT,
                        title TEXT NOT NULL, position INTEGER NOT NULL, open INTEGER NOT NULL DEFAULT 1);
                    INSERT INTO pins(url, title, position)
                        SELECT url, '', row_number() OVER (ORDER BY at, url) FROM pinned;
                    DROP TABLE pinned;
                    CREATE TABLE archive(id INTEGER PRIMARY KEY, space INTEGER NOT NULL, url TEXT NOT NULL,
                        title TEXT NOT NULL, at REAL NOT NULL);
                    ALTER TABLE tabs ADD COLUMN space INTEGER NOT NULL DEFAULT 1;
                    ALTER TABLE tabs ADD COLUMN pin INTEGER;
                    ALTER TABLE tabs ADD COLUMN name TEXT;
                    ALTER TABLE tabs ADD COLUMN seen REAL;
                    ALTER TABLE tabs ADD COLUMN beside INTEGER NOT NULL DEFAULT 0;
                    PRAGMA user_version = 3;
                    """)
            }
        }
        if version < 4 {
            try db.transaction {
                try db.execute(
                    """
                    CREATE TABLE annotations(id INTEGER PRIMARY KEY, url TEXT NOT NULL, title TEXT NOT NULL,
                        quote TEXT NOT NULL, note TEXT NOT NULL, at REAL NOT NULL);
                    CREATE INDEX annotations_url ON annotations(url);
                    PRAGMA user_version = 4;
                    """)
            }
        }
        try addFirstSpace()
    }

    /// There is always somewhere for the tabs to be.
    private func addFirstSpace() throws {
        try db.run(
            "INSERT INTO spaces(id, name, symbol, position) SELECT 1, 'Pessoal', 'house', 0 "
                + "WHERE NOT EXISTS (SELECT 1 FROM spaces)")
    }

    private func createTables() throws {
        try db.transaction {
            try db.execute(
                """
                CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL);
                CREATE TABLE tabs(
                    win INTEGER NOT NULL, position INTEGER NOT NULL, url TEXT, title TEXT NOT NULL,
                    letter TEXT NOT NULL, state BLOB, active INTEGER NOT NULL);
                CREATE TABLE visits(
                    id INTEGER PRIMARY KEY, tab TEXT NOT NULL, url TEXT NOT NULL, title TEXT NOT NULL,
                    engine TEXT, query TEXT, parent INTEGER, at REAL NOT NULL, seconds REAL NOT NULL DEFAULT 0);
                CREATE INDEX visits_at ON visits(at);
                CREATE TABLE pages(
                    id INTEGER PRIMARY KEY, url TEXT NOT NULL UNIQUE, title TEXT NOT NULL, site TEXT NOT NULL,
                    first_read REAL NOT NULL, last_read REAL NOT NULL, seconds REAL NOT NULL DEFAULT 0,
                    scroll REAL NOT NULL DEFAULT 0, search TEXT);
                CREATE TABLE reads(page INTEGER NOT NULL, at REAL NOT NULL);
                CREATE INDEX reads_page ON reads(page);
                CREATE VIRTUAL TABLE paragraphs USING fts5(text, tokenize = 'unicode61 remove_diacritics 2');
                INSERT INTO paragraphs(paragraphs, rank) VALUES('secure-delete', 1);
                CREATE TABLE excluded(site TEXT PRIMARY KEY);
                CREATE TABLE favorites(url TEXT PRIMARY KEY, title TEXT NOT NULL, at REAL NOT NULL);
                CREATE TABLE downloads(
                    id INTEGER PRIMARY KEY, name TEXT NOT NULL, path TEXT NOT NULL, url TEXT NOT NULL,
                    bytes INTEGER NOT NULL DEFAULT 0, at REAL NOT NULL, done INTEGER NOT NULL DEFAULT 0);
                PRAGMA user_version = 1;
                """)
        }
    }

    // MARK: - Settings

    public func setting(_ key: String) -> String? {
        (try? db.query("SELECT value FROM settings WHERE key = ?", [.text(key)]) { $0.string(0) })?.first
    }

    public func set(_ key: String, _ value: String) throws {
        try db.run(
            "INSERT INTO settings(key, value) VALUES(?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
            [.text(key), .text(value)])
    }

    /// The web engine that answers a search. Google unless another one is chosen.
    public var externalEngine: SearchEngine {
        get { setting("engine").flatMap(SearchEngine.init(rawValue:)) ?? .google }
        set { try? set("engine", newValue.rawValue) }
    }

    /// The hidden choice to search with our own searchbr. Off until it is found.
    public var ownSearch: Bool {
        get { setting("own-search") == "yes" }
        set { try? set("own-search", newValue ? "yes" : "no") }
    }

    /// Whether what is read gets remembered. On unless turned off.
    public var remembers: Bool {
        get { setting("remember") != "no" }
        set { try? set("remember", newValue ? "yes" : "no") }
    }

    /// Whether tabs left alone give their memory back to the Mac.
    public var tabsSleep: Bool {
        get { setting("sleep") != "no" }
        set { try? set("sleep", newValue ? "yes" : "no") }
    }

    // MARK: - Open tabs

    public struct SavedTab: Equatable, Sendable {
        public var url: URL?
        public var title: String
        public var letter: String
        /// The web view's own record of back and forward.
        public var state: Data?
        public var active: Bool
        public var space: Int64
        /// The pin this tab is showing, when it was opened from the sidebar.
        public var pin: Int64?
        /// The name given to the tab by hand.
        public var name: String?
        public var seen: Date?
        /// One of the two tabs shown side by side.
        public var beside: Bool

        public init(
            url: URL?, title: String, letter: String, state: Data?, active: Bool, space: Int64 = 1,
            pin: Int64? = nil, name: String? = nil, seen: Date? = nil, beside: Bool = false
        ) {
            self.url = url
            self.title = title
            self.letter = letter
            self.state = state
            self.active = active
            self.space = space
            self.pin = pin
            self.name = name
            self.seen = seen
            self.beside = beside
        }
    }

    public func saveSession(_ windows: [[SavedTab]]) throws {
        try db.transaction {
            try db.run("DELETE FROM tabs")
            for (window, tabs) in windows.enumerated() {
                for (position, tab) in tabs.enumerated() {
                    try db.run(
                        """
                        INSERT INTO tabs(win, position, url, title, letter, state, active, space, pin, name, seen, beside)
                        VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                        """,
                        [
                            .int(Int64(window)), .int(Int64(position)), .optional(tab.url?.absoluteString),
                            .text(tab.title), .text(tab.letter), .optional(tab.state), .int(tab.active ? 1 : 0),
                            .int(tab.space), .optional(tab.pin), .optional(tab.name),
                            tab.seen.map(Database.Value.date) ?? .null, .int(tab.beside ? 1 : 0),
                        ])
                }
            }
        }
    }

    public func loadSession() -> [[SavedTab]] {
        let rows =
            (try? db.query(
                "SELECT win, url, title, letter, state, active, space, pin, name, seen, beside FROM tabs "
                    + "ORDER BY win, position"
            ) { row in
                (
                    window: row.int(0),
                    tab: SavedTab(
                        url: row.optionalString(1).flatMap(URL.init(string:)), title: row.string(2),
                        letter: row.string(3), state: row.data(4), active: row.int(5) != 0, space: row.int(6),
                        pin: row.isNull(7) ? nil : row.int(7), name: row.optionalString(8),
                        seen: row.isNull(9) ? nil : row.date(9), beside: row.int(10) != 0))
            }) ?? []
        return Dictionary(grouping: rows, by: \.window).sorted { $0.key < $1.key }.map { $0.value.map(\.tab) }
    }

    // MARK: - Favorites

    public struct Favorite: Identifiable, Equatable, Sendable {
        public var url: URL
        public var title: String
        public var id: URL { url }
    }

    public func isFavorite(_ url: URL) -> Bool {
        !((try? db.query("SELECT 1 FROM favorites WHERE url = ?", [.text(url.absoluteString)]) { _ in true }) ?? [])
            .isEmpty
    }

    /// Returns true when the page ends up marked.
    @discardableResult
    public func toggleFavorite(_ url: URL, title: String, now: Date = Date()) throws -> Bool {
        if isFavorite(url) {
            try db.run("DELETE FROM favorites WHERE url = ?", [.text(url.absoluteString)])
            return false
        }
        try db.run(
            "INSERT INTO favorites(url, title, at) VALUES(?, ?, ?)",
            [.text(url.absoluteString), .text(title), .date(now)])
        return true
    }

    public func favorites() -> [Favorite] {
        let rows =
            (try? db.query("SELECT url, title FROM favorites ORDER BY at DESC") { row in
                (row.string(0), row.string(1))
            }) ?? []
        return rows.compactMap { url, title in URL(string: url).map { Favorite(url: $0, title: title) } }
    }

    // MARK: - Downloads

    public struct Download: Identifiable, Equatable, Sendable {
        public var id: Int64
        public var name: String
        public var path: String
        public var bytes: Int64
        public var at: Date
        public var done: Bool
    }

    public func addDownload(name: String, path: String, url: URL, now: Date = Date()) throws -> Int64 {
        try db.run(
            "INSERT INTO downloads(name, path, url, at) VALUES(?, ?, ?, ?)",
            [.text(name), .text(path), .text(url.absoluteString), .date(now)])
        return db.lastInsertID
    }

    public func finishDownload(_ id: Int64, bytes: Int64) throws {
        try db.run("UPDATE downloads SET bytes = ?, done = 1 WHERE id = ?", [.int(bytes), .int(id)])
    }

    public func removeDownload(_ id: Int64) throws {
        try db.run("DELETE FROM downloads WHERE id = ?", [.int(id)])
    }

    public func downloads(limit: Int = 50) -> [Download] {
        (try? db.query(
            "SELECT id, name, path, bytes, at, done FROM downloads ORDER BY at DESC, id DESC LIMIT ?",
            [.int(Int64(limit))]
        ) { row in
            Download(
                id: row.int(0), name: row.string(1), path: row.string(2), bytes: row.int(3), at: row.date(4),
                done: row.int(5) != 0)
        }) ?? []
    }

    // MARK: - Sites left out of the memory

    public func excludedSites() -> [String] {
        (try? db.query("SELECT site FROM excluded ORDER BY site") { $0.string(0) }) ?? []
    }

    public func isExcluded(_ url: URL) -> Bool {
        let site = Site.name(url)
        return excludedSites().contains { site == $0 || site.hasSuffix("." + $0) }
    }

    /// Stops remembering a site and forgets what was already kept from it.
    public func exclude(_ site: String) throws {
        try db.run("INSERT OR IGNORE INTO excluded(site) VALUES(?)", [.text(site)])
        try forget(site: site)
    }

    public func include(_ site: String) throws {
        try db.run("DELETE FROM excluded WHERE site = ?", [.text(site)])
    }
}
