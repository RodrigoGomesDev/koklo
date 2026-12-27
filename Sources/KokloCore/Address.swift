import Foundation

/// How an address reads in the bar: the site first, then the rest of the address in a softer color.
public struct Address: Equatable, Sendable {
    public let host: String
    public let rest: String
    public let isSecure: Bool

    public init(_ url: URL) {
        isSecure = url.scheme?.lowercased() == "https"

        // The host stays encoded, so a look-alike name in another alphabet shows as it really is.
        var host = url.host(percentEncoded: true) ?? ""
        if host.hasPrefix("www.") { host.removeFirst(4) }
        if let port = url.port { host += ":\(port)" }
        self.host = host

        var readable = url.path(percentEncoded: false)
        var encoded = url.path(percentEncoded: true)
        if let query = url.query(percentEncoded: true) {
            encoded += "?" + query
            readable += "?" + (url.query(percentEncoded: false) ?? query)
        }
        if let fragment = url.fragment(percentEncoded: true) {
            encoded += "#" + fragment
            readable += "#" + (url.fragment(percentEncoded: false) ?? fragment)
        }
        // Invisible characters could reorder the text on screen: then show the address encoded.
        let hidden = readable.unicodeScalars.contains {
            $0.properties.generalCategory == .format || $0.properties.generalCategory == .control
        }
        let rest = hidden ? encoded : readable
        self.rest = rest == "/" ? "" : rest
    }
}
