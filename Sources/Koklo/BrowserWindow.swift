import AppKit
import SwiftUI

/// One window: no system title bar, our tab strip on top, and the real window buttons centered on it.
final class BrowserWindow: NSWindow, NSWindowDelegate {
    let model: BrowserModel
    var closed: ((BrowserWindow) -> Void)?
    /// Captures need the exact guide size even on a smaller screen.
    var keepsAnySize = false

    private final class Host: NSHostingView<RootView> {
        // Without this, dragging a tab would drag the window.
        override var mouseDownCanMoveWindow: Bool { false }
    }

    init(model: BrowserModel) {
        self.model = model
        super.init(
            contentRect: NSRect(origin: .zero, size: Tela.janela.inicial),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        title = model.isPrivate ? "Koklo, janela privada" : "Koklo"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        tabbingMode = .disallowed
        contentMinSize = Medida.janelaMinima
        backgroundColor = NSColor(Cor.faixa)
        // A private window is always dark, so it never passes for a normal one.
        if model.isPrivate { appearance = NSAppearance(named: .darkAqua) }
        let host = Host(rootView: RootView(model: model))
        host.sizingOptions = []
        contentView = host
        delegate = self
    }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        keepsAnySize ? frameRect : super.constrainFrameRect(frameRect, to: screen)
    }

    /// Centers the close, minimize and zoom buttons on the tab strip.
    func placeTrafficLights() {
        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap(
            standardWindowButton)
        guard buttons.count == 3, !styleMask.contains(.fullScreen),
            let container = buttons[0].superview?.superview
        else { return }
        let strip = Medida.faixaAbas
        var bar = container.frame
        bar.size.height = strip
        bar.origin.y = frame.height - strip
        container.frame = bar
        buttons[0].superview?.frame = container.bounds
        for (index, button) in buttons.enumerated() {
            button.setFrameOrigin(
                NSPoint(
                    x: Tela.semaforo.x + CGFloat(index) * Tela.semaforo.passo,
                    y: ((strip - button.frame.height) / 2).rounded()))
        }
    }

    func windowDidResize(_ notification: Notification) { placeTrafficLights() }
    func windowDidBecomeKey(_ notification: Notification) { placeTrafficLights() }
    func windowDidResignKey(_ notification: Notification) { placeTrafficLights() }
    func windowDidExitFullScreen(_ notification: Notification) { placeTrafficLights() }

    func windowWillClose(_ notification: Notification) { closed?(self) }
}
