import Foundation

/// Where a search goes: the searchbr that runs on this Mac, or one of the engines on the web.
public enum SearchEngine: String, CaseIterable, Sendable {
    case searchbr
    case duckduckgo
    case google
    case bing
    case brave

    public static let external: [SearchEngine] = [.duckduckgo, .google, .bing, .brave]

    public var name: String {
        switch self {
        case .searchbr: "searchbr"
        case .duckduckgo: "DuckDuckGo"
        case .google: "Google"
        case .bing: "Bing"
        case .brave: "Brave"
        }
    }

    private var address: String {
        switch self {
        case .searchbr: "koklo://search?q="
        case .duckduckgo: "https://duckduckgo.com/?q="
        case .google: "https://www.google.com/search?q="
        case .bing: "https://www.bing.com/search?q="
        case .brave: "https://search.brave.com/search?q="
        }
    }

    public func url(for query: String) -> URL {
        // Only unreserved characters stay as they are, so "+" and "&" reach the engine as typed.
        var allowed = CharacterSet()
        allowed.insert(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        let encoded = query.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        // Both parts are ASCII, so this always parses.
        return URL(string: address + encoded)!
    }

    /// The engine and the words, when the address is one of these result pages.
    public static func search(in url: URL) -> (engine: SearchEngine, query: String)? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let scheme = parts.scheme?.lowercased(), let host = parts.host?.lowercased()
        else { return nil }
        for engine in allCases {
            let own = URLComponents(string: engine.address + "x")!
            guard own.scheme == scheme, own.host == host, (own.path.isEmpty ? "/" : own.path) == (parts.path.isEmpty ? "/" : parts.path)
            else { continue }
            // Google and the others write spaces in the address as "+".
            let raw = parts.percentEncodedQueryItems?.first { $0.name == "q" }?.value ?? ""
            let query = raw.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? raw
            guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            return (engine, query)
        }
        return nil
    }
}

/// Decides whether what was typed is an address or something to search for.
public enum Omnibox {
    public enum Meaning: Equatable, Sendable {
        case address(URL)
        case search(String)
    }

    public static func read(_ typed: String) -> Meaning? {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        let lower = text.lowercased()
        if ["http://", "https://", "file://", "koklo://", "about:", "data:"].contains(where: lower.hasPrefix) {
            if let url = URL(string: text) { return .address(url) }
            return .search(text)
        }
        if text.contains(where: \.isWhitespace) { return .search(text) }

        // The part before the first "/", "?" or "#" decides.
        let authority = text.prefix { !"/?#".contains($0) }
        if authority.contains("@") { return .search(text) }
        let pieces = authority.split(separator: ":", omittingEmptySubsequences: false)
        guard pieces.count <= 2, pieces.count == 1 || UInt16(pieces[1]) != nil else { return .search(text) }
        let host = String(pieces[0]).lowercased()

        if host == "localhost" || isIPv4(host) {
            return URL(string: "http://" + text).map(Meaning.address) ?? .search(text)
        }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        let looksLikeSite =
            labels.count >= 2 && labels.allSatisfy { !$0.isEmpty }
            && (labels.last!.count >= 2 && labels.last!.allSatisfy(\.isLetter) || labels.last!.hasPrefix("xn--"))
        guard looksLikeSite, let url = URL(string: "https://" + text) else { return .search(text) }
        return .address(url)
    }

    private static func isIPv4(_ host: String) -> Bool {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { UInt8($0) != nil }
    }
}

/// The knock that opens the hidden search: several clicks on the logo, one soon after the other.
public struct SecretKnock: Sendable {
    public static let knocks = 5
    private var count = 0
    private var last = Date.distantPast

    public init() {}

    /// True on the knock that completes the sequence, which then starts over.
    public mutating func knock(at time: Date = Date()) -> Bool {
        count = time.timeIntervalSince(last) < 1 ? count + 1 : 1
        last = time
        guard count == Self.knocks else { return false }
        count = 0
        return true
    }
}

public enum Site {
    /// The host without "www.", which is how the Mac names a site everywhere in the app.
    public static func name(_ url: URL) -> String {
        var host = url.host(percentEncoded: true)?.lowercased() ?? ""
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }

    /// The letter that stands for a site until its icon arrives.
    public static func letter(_ url: URL) -> String {
        if url.scheme?.lowercased() == "koklo" { return "s" }
        let labels = name(url).split(separator: ".")
        // "pt.wikipedia.org" is Wikipedia and "portal.inmet.gov.br" is Inmet, not "pt" or "portal".
        let generic: Set<Substring> = ["com", "org", "net", "gov", "edu", "br", "pt", "en", "portal", "app", "m"]
        let main = labels.first { !generic.contains($0) } ?? labels.first
        return main?.first.map { String($0) } ?? "?"
    }
}
