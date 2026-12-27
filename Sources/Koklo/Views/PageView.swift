import SwiftUI
import WebKit

/// The page area: the tab's own web view, with the top left corner rounded while a panel is open.
struct PageView: NSViewRepresentable {
    let page: TabPage
    let rounded: Bool
    /// Changes when a new page arrives in the tab on screen.
    let arrivals: Int

    final class Container: NSView {
        private weak var web: WKWebView?
        var arrivals = 0

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            layer?.masksToBounds = true
            layer?.maskedCorners = [.layerMinXMaxYCorner]  // top left
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("not used") }

        override func layout() {
            super.layout()
            web?.frame = bounds
        }

        func show(_ view: WKWebView) {
            guard view !== web || view.superview !== self else { return }
            // Keep the keyboard on the page when the tab changes, but never take it from a field.
            var hadKeys = false
            if let web, web.superview === self {
                hadKeys = (window?.firstResponder as? NSView)?.isDescendant(of: web) == true
                web.removeFromSuperview()
            }
            web = view
            view.frame = bounds
            addSubview(view)
            if hadKeys { window?.makeFirstResponder(view) }
        }

        /// The page fades in while it comes up a few points.
        func rise() {
            guard let layer = web?.layer else { return }
            let move = CABasicAnimation(keyPath: "transform.translation.y")
            move.fromValue = -Movimento.chegarPagina.sobePx
            move.toValue = 0
            move.duration = Movimento.chegarPagina.duracao
            let curve = Movimento.chegarPagina.curva
            move.timingFunction = CAMediaTimingFunction(
                controlPoints: Float(curve.0), Float(curve.1), Float(curve.2), Float(curve.3))
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0
            fade.toValue = 1
            fade.duration = Movimento.chegarPagina.aparecerMs
            layer.add(move, forKey: "chegar")
            layer.add(fade, forKey: "aparecer")
        }
    }

    func makeNSView(context: Context) -> Container {
        let view = Container()
        view.arrivals = arrivals
        view.layer?.backgroundColor = NSColor(Cor.pagina).cgColor
        return view
    }

    func updateNSView(_ view: Container, context: Context) {
        view.layer?.cornerRadius = rounded ? Medida.cantoPaginaComPainel : 0
        view.show(page.web)
        if view.arrivals != arrivals {
            view.arrivals = arrivals
            if !context.environment.accessibilityReduceMotion { view.rise() }
        }
    }
}
