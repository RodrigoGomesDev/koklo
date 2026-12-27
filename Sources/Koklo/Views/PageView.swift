import SwiftUI
import WebKit

/// The page area: a system web view, with the top left corner rounded while a panel is open.
struct PageView: NSViewRepresentable {
    let html: String
    let rounded: Bool

    final class Container: NSView {
        let web = WKWebView()
        private var shown: String?

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            layer?.masksToBounds = true
            layer?.maskedCorners = [.layerMinXMaxYCorner]  // top left
            web.underPageBackgroundColor = NSColor(Cor.pagina)
            addSubview(web)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("not used") }

        override func layout() {
            super.layout()
            web.frame = bounds
        }

        func show(_ html: String) {
            guard html != shown else { return }
            shown = html
            web.loadHTMLString(html, baseURL: nil)
        }
    }

    func makeNSView(context: Context) -> Container { Container() }

    func updateNSView(_ view: Container, context: Context) {
        view.layer?.cornerRadius = rounded ? Medida.cantoPaginaComPainel : 0
        view.show(html)
    }
}
