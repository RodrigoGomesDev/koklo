import KokloCore
import SwiftUI
import WebKit

/// The page area: the tab's own web view, with rounded corners.
struct PageView: NSViewRepresentable {
    let page: TabPage
    /// Changes when a new page arrives in this tab.
    let arrivals: Int
    /// The side of a split that has the keyboard's attention.
    var marked = false
    /// Said when the mouse goes down on a side of a split.
    var pressed: (() -> Void)?
    /// The card's corners and the theme it is drawn in: a change of either paints it again.
    var corner: CGFloat = 0
    var theme = Theme.house

    final class Container: NSView {
        private weak var web: WKWebView?
        var shown: UUID?
        var arrivals = 0
        var marked = false {
            didSet { paint() }
        }
        var pressed: (() -> Void)?

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            layer?.masksToBounds = true
            paint()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("not used") }

        override func layout() {
            super.layout()
            web?.frame = bounds
        }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            paint()
        }

        /// Layers keep plain colors, so they are made again when the Mac changes between light and dark.
        private func paint() {
            effectiveAppearance.performAsCurrentDrawingAppearance {
                layer?.backgroundColor = NSColor(Cor.pagina).cgColor
                layer?.borderColor = NSColor(marked ? Cor.apoio : Cor.divisoria.opacity(0.7)).cgColor
            }
            layer?.borderWidth = marked ? 2 : 1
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

    func makeNSView(context: Context) -> Container { Container() }

    func updateNSView(_ view: Container, context: Context) {
        view.pressed = pressed
        view.layer?.cornerRadius = corner
        view.marked = marked
        view.show(page.web)
        if view.shown != page.id {
            view.shown = page.id
            view.arrivals = arrivals
        } else if view.arrivals != arrivals {
            view.arrivals = arrivals
            if !context.environment.accessibilityReduceMotion { view.rise() }
        }
    }
}
