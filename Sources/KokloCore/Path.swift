import Foundation

/// One step of the way to the page in a tab: a search, or a page opened from the step before.
public struct PathStep: Identifiable, Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        case search(engine: String)
        case page(site: String)
    }

    public let id: UUID
    public var source: Source
    public var title: String
    public var letter: String
    public var visitedAt: Date
    public var readingSeconds: TimeInterval

    public init(
        id: UUID = UUID(), source: Source, title: String, letter: String = "",
        visitedAt: Date, readingSeconds: TimeInterval = 0
    ) {
        self.id = id
        self.source = source
        self.title = title
        self.letter = letter
        self.visitedAt = visitedAt
        self.readingSeconds = readingSeconds
    }
}

/// An earlier way of the same day, shown as one line.
public struct Trail: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var letter: String
    public var pages: Int
    public var startedAt: Date

    public init(id: UUID = UUID(), title: String, letter: String, pages: Int, startedAt: Date) {
        self.id = id
        self.title = title
        self.letter = letter
        self.pages = pages
        self.startedAt = startedAt
    }
}

public enum PathText {
    public static func clock(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    public static func pages(_ count: Int) -> String {
        count == 1 ? "1 página" : "\(count) páginas"
    }

    /// The line under a step: where you are, when you searched, or how long you read.
    public static func detail(_ step: PathStep, isCurrent: Bool, calendar: Calendar) -> String {
        if isCurrent { return "você está aqui" }
        switch step.source {
        case .search(let engine):
            return "busca no \(engine), \(clock(step.visitedAt, calendar: calendar))"
        case .page(let site):
            guard step.readingSeconds > 0 else { return site }
            return "\(site), \(max(1, Int((step.readingSeconds / 60).rounded()))) min"
        }
    }

    public static func detail(_ trail: Trail, calendar: Calendar) -> String {
        "\(pages(trail.pages)), \(clock(trail.startedAt, calendar: calendar))"
    }
}
