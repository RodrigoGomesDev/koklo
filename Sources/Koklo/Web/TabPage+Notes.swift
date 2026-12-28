import AppKit
import KokloCore
import WebKit

/// Marking passages, leaving a note and taking a passage with its source.
extension TabPage {
    private var page: URL? {
        web.url.flatMap { ["http", "https"].contains($0.scheme ?? "") ? $0 : nil }
    }

    /// What was kept of this page, read again after every change.
    func loadAnnotations() {
        guard let page, let model, !model.isPrivate else { return }
        let kept = model.app.store.annotations(on: page)
        note = kept.first { $0.isNote }
        marked = kept.filter { !$0.isNote }.map(\.quote)
    }

    /// Paints what is marked. Says how many passages were found.
    @discardableResult
    func paintMarks() async -> Int {
        let count = try? await web.callAsyncJavaScript(
            Scripts.paint, arguments: ["quotes": marked], contentWorld: Scripts.world)
        return count as? Int ?? 0
    }

    private func selection() async -> String {
        let text = try? await web.callAsyncJavaScript(
            "return String(getSelection())", contentWorld: Scripts.world) as? String
        return String((text ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(2000))
    }

    /// Marks what is selected; on something already marked, takes the mark away.
    func mark() async {
        guard let model, let address = page else { return }
        guard !model.isPrivate else { return model.say("A janela privada não guarda grifos") }
        let quote = await selection()
        guard quote.count > 1, web.url == address else { return model.say("Selecione um trecho para grifar") }
        let store = model.app.store
        // Spaces differ between what is selected and what was kept when a mark crosses parts of the page.
        func bare(_ text: String) -> String { text.filter { !$0.isWhitespace } }
        let held = store.annotations(on: address).filter { !$0.isNote && bare($0.quote).contains(bare(quote)) }
        if held.isEmpty {
            try? store.mark(quote, on: address, title: title)
        } else {
            held.forEach { try? store.removeAnnotation($0.id) }
        }
        _ = try? await web.callAsyncJavaScript("getSelection().removeAllRanges()", contentWorld: Scripts.world)
        loadAnnotations()
        await paintMarks()
        model.app.changed()
    }

    func keepNote(_ text: String) {
        writing = false
        guard let model, let address = page, !model.isPrivate else { return }
        try? model.app.store.leaveNote(text, on: address, title: title)
        loadAnnotations()
        model.app.changed()
    }

    func writeNote() {
        guard let model, page != nil else { return }
        guard !model.isPrivate else { return model.say("A janela privada não guarda bilhetes") }
        writing = true
    }

    func copyWithSource() async {
        guard let model, let address = page else { return }
        let quote = await selection()
        let text = quote.isEmpty ? "\(title)\n\(address.absoluteString)" : Quoting.text(quote, title: title, url: address)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        model.say(quote.isEmpty ? "Copiado o título e o endereço" : "Copiado com a fonte")
    }
}

/// The page's own view, with two things of ours in the menu of a selection.
final class PageWebView: WKWebView {
    weak var tabPage: TabPage?

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        guard menu.items.contains(where: { $0.identifier?.rawValue == "WKMenuItemIdentifierCopy" }) else { return }
        menu.addItem(.separator())
        for (title, action) in [("Grifar", #selector(grifar)), ("Copiar com a Fonte", #selector(copyWithSource))] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
    }

    @objc private func grifar() { Task { await tabPage?.mark() } }
    @objc private func copyWithSource() { Task { await tabPage?.copyWithSource() } }
}
