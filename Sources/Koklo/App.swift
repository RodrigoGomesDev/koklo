import AppKit
import SwiftUI

@main
@MainActor
enum Koklo {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = BrowserModel()
    private var window: BrowserWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Fonts.register()
        NSApp.mainMenu = MainMenu.make()
        showWindow()
        #if DEBUG
            if Snapshot.requested, let window {
                Snapshot.run(window: window, model: model)
                return
            }
        #endif
        NSApp.activate()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { showWindow() }
        return false
    }

    private func showWindow() {
        let window = self.window ?? BrowserWindow(model: model)
        self.window = window
        window.makeKeyAndOrderFront(nil)
        window.placeTrafficLights()
    }

    @objc func newTab(_ sender: Any?) {
        showWindow()
        model.newTab()
    }

    /// Command-W closes the tab; on the only tab it closes the window, as other browsers do.
    @objc func closeTab(_ sender: Any?) {
        guard let window, window.isKeyWindow else {
            NSApp.keyWindow?.performClose(sender)
            return
        }
        if !model.close(model.strip.activeID) { window.performClose(sender) }
    }

    @objc func togglePath(_ sender: Any?) { model.togglePath() }
}

/// The menus use the Mac's own font and the usual names and shortcuts.
enum MainMenu {
    @MainActor static func make() -> NSMenu {
        let bar = NSMenu()
        bar.addItem(
            menu(
                "Koklo",
                [
                    item("Sobre o Koklo", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
                    .separator(),
                    item("Ocultar o Koklo", #selector(NSApplication.hide(_:)), "h"),
                    item("Ocultar Outros", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
                    item("Mostrar Tudo", #selector(NSApplication.unhideAllApplications(_:))),
                    .separator(),
                    item("Encerrar o Koklo", #selector(NSApplication.terminate(_:)), "q"),
                ]))
        bar.addItem(
            menu(
                "Arquivo",
                [
                    item("Nova Aba", #selector(AppDelegate.newTab(_:)), "t"),
                    item("Fechar Aba", #selector(AppDelegate.closeTab(_:)), "w"),
                ]))
        bar.addItem(
            menu(
                "Editar",
                [
                    item("Desfazer", Selector(("undo:")), "z"),
                    item("Refazer", Selector(("redo:")), "z", [.command, .shift]),
                    .separator(),
                    item("Recortar", #selector(NSText.cut(_:)), "x"),
                    item("Copiar", #selector(NSText.copy(_:)), "c"),
                    item("Colar", #selector(NSText.paste(_:)), "v"),
                    item("Selecionar Tudo", #selector(NSText.selectAll(_:)), "a"),
                ]))
        bar.addItem(
            menu(
                "Visualizar",
                [
                    item("Caminho", #selector(AppDelegate.togglePath(_:)), "1", [.command, .option]),
                    item("Tela Cheia", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
                ]))
        let window = menu(
            "Janela",
            [
                item("Minimizar", #selector(NSWindow.performMiniaturize(_:)), "m"),
                item("Zoom", #selector(NSWindow.performZoom(_:))),
            ])
        bar.addItem(window)
        NSApp.windowsMenu = window.submenu
        return bar
    }

    @MainActor private static func menu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let submenu = NSMenu(title: title)
        items.forEach(submenu.addItem)
        let holder = NSMenuItem()
        holder.submenu = submenu
        return holder
    }

    @MainActor private static func item(
        _ title: String, _ action: Selector, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = [.command]
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        return item
    }
}
