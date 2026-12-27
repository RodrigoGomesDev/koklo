import Foundation

/// How much the app takes of the Mac's memory, and which idle tabs to put away to stay under a limit.
public enum Weight {
    /// The limits offered, in GB. Zero is none.
    public static let limits = [0, 1, 2, 4]
    public static let gigabyte = 1_073_741_824

    /// A tab that can sleep and loses nothing by it.
    public struct Idle: Sendable {
        public var id: UUID
        /// What sleeping it would give back.
        public var bytes: Int
        public var seen: Date

        public init(id: UUID, bytes: Int, seen: Date) {
            self.id = id
            self.bytes = bytes
            self.seen = seen
        }
    }

    /// The ones to put away, the longest left alone first, until the total fits.
    public static func toSleep(_ idle: [Idle], total: Int, limit: Int) -> [UUID] {
        guard limit > 0 else { return [] }
        var left = total
        var chosen: [UUID] = []
        for tab in idle.sorted(by: { $0.seen < $1.seen }) where tab.bytes > 0 {
            if left <= limit { break }
            left -= tab.bytes
            chosen.append(tab.id)
        }
        return chosen
    }

    /// "190 MB" or "1,2 GB".
    public static func text(_ bytes: Int) -> String {
        let megabytes = (Double(bytes) / 1_048_576).rounded()
        if megabytes < 1000 { return "\(Int(megabytes)) MB" }
        let tenths = Int((Double(bytes) / Double(gigabyte) * 10).rounded())
        return tenths % 10 == 0 ? "\(tenths / 10) GB" : "\(tenths / 10),\(tenths % 10) GB"
    }
}

extension Store {
    /// In GB, zero while there is no limit.
    public var weightLimit: Int {
        get { setting("weightLimit").flatMap(Int.init).flatMap { Weight.limits.contains($0) ? $0 : nil } ?? 0 }
        set { try? set("weightLimit", String(newValue)) }
    }
}
