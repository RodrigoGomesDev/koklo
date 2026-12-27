import Foundation
import WebKit

/// The key WebKit uses to guard the keys that sites store in this browser.
///
/// Left to itself WebKit keeps it in the keychain, which ties it to the app's signature. Koklo is signed on
/// the machine that builds it, so every new build looks like a different app: macOS asks for the login
/// password and the page that wanted to store a key stands still until someone answers. The key lives in a
/// file of the app's own folder instead, readable only by its owner.
@MainActor final class SiteKeys: NSObject {
    /// The data stores hold their delegate weakly.
    private static var shared: SiteKeys?

    private let file: URL

    private init(folder: URL) {
        file = folder.appending(path: "site-keys")
    }

    /// Asks WebKit to get the key from here. Does nothing if this system's WebKit has no such hook.
    static func guardKeys(of store: WKWebsiteDataStore, in folder: URL) {
        let delegate = shared ?? SiteKeys(folder: folder)
        shared = delegate
        let hook = NSSelectorFromString("set_delegate:")
        if store.responds(to: hook) { store.perform(hook, with: delegate) }
    }

    /// Called by WebKit, under the name its data store delegate uses.
    @objc(webCryptoMasterKey:) func masterKey(_ completion: @escaping (Data) -> Void) {
        completion(key())
    }

    private func key() -> Data {
        if let held = try? Data(contentsOf: file), held.count == 16 { return held }
        var random = SystemRandomNumberGenerator()
        let fresh = Data((0..<16).map { _ in UInt8.random(in: .min ... .max, using: &random) })
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: file.path, contents: fresh, attributes: [.posixPermissions: 0o600])
        return fresh
    }
}
