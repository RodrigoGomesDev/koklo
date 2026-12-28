import AppKit
import SwiftUI

/// One window: no system title bar, our sidebar, and the real window buttons at its top.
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
        // A private window is always dark, so it never passes for a normal one.
        if model.isPrivate { appearance = NSAppearance(named: .darkAqua) }
        let host = Host(rootView: RootView(model: model))
        host.sizingOptions = []
        contentView = host
        delegate = self
        dress()
    }

    /// The window's own ground: the theme's, or nothing when the desktop is to show through.
    func dress() {
        let glass = Paint.shared.look.glass
        isOpaque = !glass
        backgroundColor = glass ? .clear : NSColor(Cor.faixa)
        placeTrafficLights()
    }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        keepsAnySize ? frameRect : super.constrainFrameRect(frameRect, to: screen)
    }

    /// Centers the close, minimize and zoom buttons on the top of the sidebar, and puts them away with it.
    func placeTrafficLights() {
        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap(
            standardWindowButton)
        guard buttons.count == 3 else { return }
        let fullScreen = styleMask.contains(.fullScreen)
        buttons.forEach { $0.isHidden = !model.sidebarShows && !fullScreen }
        guard !fullScreen, let container = buttons[0].superview?.superview else { return }
        let strip = Medida.faixaAbas
        var bar = container.frame
        bar.size.height = strip
        bar.origin.y = frame.height - strip
        container.frame = bar
        buttons[0].superview?.frame = container.bounds
        // At the top of the sidebar, whichever side it is on.
        let paint = Paint.shared
        let edge = paint.look.side == .right ? frame.width - paint.sidebar : 0
        for (index, button) in buttons.enumerated() {
            button.setFrameOrigin(
                NSPoint(
                    x: edge + Tela.semaforo.x + CGFloat(index) * Tela.semaforo.passo,
                    y: ((strip - button.frame.height) / 2).rounded()))
        }
    }

    /// How far two fingers have gone sideways over the sidebar, and whether that already changed the space.
    private var swipe: CGFloat = 0
    private var swiped = false

    /// Two things the views cannot hear for themselves: a swipe over the sidebar, which changes the space, and a
    /// click on a page, which in a split makes that side the active one.
    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .scrollWheel where event.hasPreciseScrollingDeltas && model.sidebarShows:
            if event.phase == .began {
                swipe = 0
                swiped = false
            }
            let paint = Paint.shared
            let x = event.locationInWindow.x
            if paint.look.side == .left ? x < paint.sidebar : x > frame.width - paint.sidebar, !swiped,
                abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) * 1.5
            {
                swipe += event.scrollingDeltaX
                if abs(swipe) > Tela.lado.arrasto {
                    swiped = true
                    model.stepSpace(swipe < 0 ? 1 : -1)
                }
            }
        case .leftMouseDown:
            var view = contentView?.hitTest(event.locationInWindow)
            while let found = view {
                if let page = found as? PageView.Container {
                    page.pressed?()
                    break
                }
                view = found.superview
            }
        case .keyDown where event.keyCode == 53 && model.activePage?.erasing == true && !model.hidden:
            model.activePage?.stopErasing()
            return
        case .keyDown where event.keyCode == 53 && model.peek != nil && !model.hidden:
            model.closePeek()
            return
        // Command and Return keep the peek as a tab.
        case .keyDown where event.keyCode == 36 && model.peek != nil && event.modifierFlags.contains(.command):
            model.keepPeek()
            return
        // Esc leaves the settings, unless something is being typed in them.
        case .keyDown where event.keyCode == 53 && model.central != nil && !(firstResponder is NSTextView):
            model.closeCentral()
            return
        default: break
        }
        super.sendEvent(event)
    }

    func windowDidResize(_ notification: Notification) { placeTrafficLights() }
    func windowDidBecomeKey(_ notification: Notification) {
        model.app.follow(model)
        placeTrafficLights()
    }
    func windowDidResignKey(_ notification: Notification) { placeTrafficLights() }
    func windowDidExitFullScreen(_ notification: Notification) { placeTrafficLights() }

    func windowWillClose(_ notification: Notification) { closed?(self) }
}
