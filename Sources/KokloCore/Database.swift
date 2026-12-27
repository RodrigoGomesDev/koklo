import Foundation
import SQLite3

public struct DatabaseError: Error, CustomStringConvertible {
    public let description: String
}

/// A thin wrapper over the SQLite that ships with the system. One thread at a time.
public final class Database {
    public enum Value {
        case int(Int64)
        case double(Double)
        case text(String)
        case blob(Data)
        case null

        public static func date(_ date: Date) -> Value { .double(date.timeIntervalSince1970) }
        public static func optional(_ text: String?) -> Value { text.map(Value.text) ?? .null }
        public static func optional(_ data: Data?) -> Value { data.map(Value.blob) ?? .null }
        public static func optional(_ number: Int64?) -> Value { number.map(Value.int) ?? .null }
    }

    public struct Row {
        fileprivate let statement: OpaquePointer

        public func int(_ column: Int32) -> Int64 { sqlite3_column_int64(statement, column) }
        public func double(_ column: Int32) -> Double { sqlite3_column_double(statement, column) }
        public func date(_ column: Int32) -> Date { Date(timeIntervalSince1970: double(column)) }
        public func isNull(_ column: Int32) -> Bool { sqlite3_column_type(statement, column) == SQLITE_NULL }

        public func string(_ column: Int32) -> String {
            sqlite3_column_text(statement, column).map { String(cString: $0) } ?? ""
        }

        public func optionalString(_ column: Int32) -> String? { isNull(column) ? nil : string(column) }

        public func data(_ column: Int32) -> Data? {
            guard !isNull(column), let bytes = sqlite3_column_blob(statement, column) else { return nil }
            return Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, column)))
        }
    }

    private var handle: OpaquePointer?

    /// Opens or creates the file. `:memory:` gives a database that lives only as long as the object.
    public init(path: String) throws {
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(path, &handle, flags, nil) == SQLITE_OK else { throw lastError }
        sqlite3_busy_timeout(handle, 2000)
        // Deleted rows are overwritten, so "Apagar" leaves nothing to dig up in the file.
        try execute("PRAGMA secure_delete = ON")
    }

    deinit { sqlite3_close_v2(handle) }

    private var lastError: DatabaseError {
        DatabaseError(description: handle.map { String(cString: sqlite3_errmsg($0)) } ?? "no database")
    }

    public var lastInsertID: Int64 { sqlite3_last_insert_rowid(handle) }
    public var changes: Int { Int(sqlite3_changes(handle)) }

    /// Runs one or more statements without values.
    public func execute(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw lastError }
    }

    public func run(_ sql: String, _ values: [Value] = []) throws {
        _ = try query(sql, values) { _ in () }
    }

    public func query<T>(_ sql: String, _ values: [Value] = [], row: (Row) -> T) throws -> [T] {
        var prepared: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &prepared, nil) == SQLITE_OK, let statement = prepared else {
            throw lastError
        }
        defer { sqlite3_finalize(statement) }
        // Tells SQLite to copy the bytes before the call returns.
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (offset, value) in values.enumerated() {
            let index = Int32(offset + 1)
            let status =
                switch value {
                case .int(let number): sqlite3_bind_int64(statement, index, number)
                case .double(let number): sqlite3_bind_double(statement, index, number)
                case .text(let text): sqlite3_bind_text(statement, index, text, -1, transient)
                case .blob(let data):
                    data.withUnsafeBytes { bytes in
                        sqlite3_bind_blob(statement, index, bytes.baseAddress, Int32(bytes.count), transient)
                    }
                case .null: sqlite3_bind_null(statement, index)
                }
            guard status == SQLITE_OK else { throw lastError }
        }
        var rows: [T] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: rows.append(row(Row(statement: statement)))
            case SQLITE_DONE: return rows
            default: throw lastError
            }
        }
    }

    /// All or nothing.
    public func transaction(_ body: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE")
        do {
            try body()
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }
}
