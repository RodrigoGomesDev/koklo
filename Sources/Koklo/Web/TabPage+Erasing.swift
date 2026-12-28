import KokloCore
import WebKit

/// Rubbing pieces out of a site: click one and it is gone, on this visit and the next ones.
extension TabPage {
    var site: String? {
        web.url.flatMap { ["http", "https"].contains($0.scheme ?? "") ? Site.name($0) : nil }
    }

    /// Hides what was rubbed out of this site. Says how many pieces of the page that is.
    @discardableResult
    func applyErased() async -> Int {
        guard let model, let site else { return 0 }
        let count = try? await web.callAsyncJavaScript(
            Scripts.erase, arguments: ["selectors": model.app.store.erased(on: site)], contentWorld: Scripts.world)
        return count as? Int ?? 0
    }

    /// Takes one click at a time until told to stop or the page is left.
    func startErasing() {
        guard let model, let site, !erasing else { return }
        guard !model.isPrivate else { return model.say("A janela privada não guarda o que você apaga") }
        erasing = true
        model.window?.makeFirstResponder(web)
        Task {
            while erasing, self.site == site {
                let picked = try? await web.callAsyncJavaScript(Scripts.pick, contentWorld: Scripts.world)
                guard erasing, let selector = picked as? String else { break }
                var all = model.app.store.erased(on: site)
                if !all.contains(selector) { all.append(selector) }
                try? model.app.store.setErased(all, on: site)
                await applyErased()
            }
            erasing = false
        }
    }

    func stopErasing() {
        erasing = false
        Task { _ = try? await web.callAsyncJavaScript(Scripts.unpick, contentWorld: Scripts.world) }
    }

    func restoreErased() {
        guard let model, let site else { return }
        try? model.app.store.setErased([], on: site)
        Task { await applyErased() }
    }
}
