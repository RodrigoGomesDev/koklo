import AppKit
import KokloCore
import Observation

/// Site icons, asked from the site itself and kept by host.
@MainActor @Observable
final class SiteIcons {
    private var images: [String: NSImage] = [:]
    /// Off while pictures are taken, so nothing is asked from the network.
    @ObservationIgnored var enabled = true
    @ObservationIgnored private var asked: Set<String> = []
    @ObservationIgnored private let folder: URL

    init(folder: URL) {
        self.folder = folder
    }

    private func file(_ host: String) -> URL {
        folder.appending(path: host.filter { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" } + ".icon")
    }

    func image(for url: URL?) -> NSImage? {
        guard let url, url.scheme == "https" || url.scheme == "http" else { return nil }
        let host = Site.name(url)
        if let image = images[host] { return image }
        if asked.insert("disk " + host).inserted, let image = NSImage(contentsOf: file(host)) {
            Task { self.images[host] = image }
        }
        return nil
    }

    /// `link` is what the page declares; without one, the address every site has by custom.
    func fetch(for page: URL, link: URL?, keep: Bool) {
        guard enabled, page.scheme == "https" || page.scheme == "http" else { return }
        let host = Site.name(page)
        guard !host.isEmpty, images[host] == nil, asked.insert(host).inserted else { return }
        guard let address = link ?? URL(string: "/favicon.ico", relativeTo: page)?.absoluteURL,
            address.scheme == "https" || address.scheme == "http"
        else { return }
        Task {
            // No cookies and no cache of its own: it is only a picture.
            let session = URLSession(configuration: .ephemeral)
            defer { session.finishTasksAndInvalidate() }
            guard let (data, response) = try? await session.data(from: address),
                (response as? HTTPURLResponse)?.statusCode == 200, data.count < 1_000_000,
                let image = NSImage(data: data), image.isValid
            else { return }
            images[host] = image
            if keep {
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try? data.write(to: file(host))
            }
        }
    }

    func forget(site: String? = nil) {
        if let site {
            images = images.filter { $0.key != site && !$0.key.hasSuffix("." + site) }
            asked = []
            try? FileManager.default.removeItem(at: file(site))
        } else {
            images = [:]
            asked = []
            try? FileManager.default.removeItem(at: folder)
        }
    }
}
