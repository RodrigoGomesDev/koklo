import AppKit
import KokloCore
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
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private(set) var browser: Browser!
    private(set) var windows: [BrowserWindow] = []
    /// Links asked for before the app was ready.
    private var asked: [URL] = []
    private var clock: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Fonts.register()
        do {
            browser = try Browser(folders: .standard())
        } catch {
            let alert = NSAlert()
            alert.messageText = "O Koklo não conseguiu abrir seus dados"
            alert.informativeText = error.localizedDescription
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        NSApp.mainMenu = MainMenu.make()
        if browser.store.look.mode != .auto { browser.wearMode() }
        #if DEBUG
            if Snapshot.requested {
                Snapshot.run(self)
                return
            }
        #endif
        restoreWindows()
        open(asked)
        asked = []
        startClock()
        NSApp.activate()
    }

    func startClock() {
        clock = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.browser.tick() }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows {
            if let window = windows.first {
                window.makeKeyAndOrderFront(nil)
            } else {
                restoreWindows()
            }
        }
        return false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if browser == nil { asked += urls } else { open(urls) }
    }

    func applicationDidResignActive(_ notification: Notification) { browser?.flush() }

    func applicationWillTerminate(_ notification: Notification) { browser?.flush() }

    // MARK: - Windows

    /// The windows and tabs from the last time, or one window with a new tab.
    func restoreWindows() {
        let saved = browser.store.loadSession()
        if saved.isEmpty {
            makeWindow()
        } else {
            saved.forEach { makeWindow(tabs: $0) }
        }
        // What was left open and untouched since long ago goes away before it is seen.
        browser.windows.forEach { $0.archiveExpired() }
        browser.windows.first { !$0.isPrivate }?.wakeMessages()
    }

    @discardableResult
    func makeWindow(isPrivate: Bool = false, tabs: [Store.SavedTab] = []) -> BrowserWindow {
        let model = BrowserModel(app: browser, isPrivate: isPrivate, tabs: tabs)
        let window = BrowserWindow(model: model)
        model.window = window
        window.closed = { [weak self] in self?.closed($0) }
        if let last = windows.last {
            window.setFrameOrigin(NSPoint(x: last.frame.minX + 24, y: last.frame.minY - 24))
        } else {
            window.center()
            window.setFrameAutosaveName("principal")
        }
        windows.append(window)
        browser.register(model)
        browser.follow(model)
        window.makeKeyAndOrderFront(nil)
        window.placeTrafficLights()
        model.showActive()
        return window
    }

    private func closed(_ window: BrowserWindow) {
        let model = window.model
        // With the last window, what it had stays saved for the next launch.
        let others = windows.contains { $0 !== window && !$0.model.isPrivate }
        if others { model.closing = true }
        model.flush()
        browser.save()
        browser.unregister(model)
        windows.removeAll { $0 === window }
    }

    /// The window the menus act on.
    var frontWindow: BrowserWindow? {
        if let window = NSApp.keyWindow as? BrowserWindow ?? NSApp.mainWindow as? BrowserWindow { return window }
        #if DEBUG
            // The self test runs without being the active app, when no window is key.
            if Snapshot.requested { return windows.last }
        #endif
        return nil
    }

    var front: BrowserModel? { frontWindow?.model }

    private func open(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        let window =
            windows.last { !$0.model.isPrivate && $0.isMainWindow }
            ?? windows.last { !$0.model.isPrivate } ?? makeWindow()
        for url in urls {
            if window.model.strip.active.isNew { window.model.go(url) } else { window.model.openInNewTab(url) }
        }
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: - Menu actions

    @objc func newTab(_ sender: Any?) {
        if let model = front { model.summon() } else { makeWindow() }
    }

    @objc func newTabBeside(_ sender: Any?) { front?.summon(beside: true) }
    @objc func endSplit(_ sender: Any?) { front?.endSplit() }
    @objc func toggleSidebar(_ sender: Any?) { front?.toggleSidebar() }

    /// Every window at once: one left showing would give the others away.
    @objc func toggleShell(_ sender: Any?) {
        let on = !(front?.hidden ?? false)
        browser.windows.forEach { $0.hide(on) }
    }
    @objc func pinTab(_ sender: Any?) {
        if let model = front { model.keep(model.strip.activeID, in: model.space) }
    }
    @objc func clearToday(_ sender: Any?) { front?.clearToday() }
    @objc func nextSpace(_ sender: Any?) { front?.stepSpace(1) }
    @objc func previousSpace(_ sender: Any?) { front?.stepSpace(-1) }
    @objc func newSpace(_ sender: Any?) { front?.addSpace() }
    @objc func pickSpace(_ sender: NSMenuItem) {
        guard let spaces = front?.spaces, spaces.indices.contains(sender.tag) else { return }
        front?.show(space: spaces[sender.tag].id)
    }
    @objc func showArchive(_ sender: Any?) { front?.toggle(.archive) }
    @objc func showWeight(_ sender: Any?) { front?.toggle(.weight) }
    @objc func showNotes(_ sender: Any?) { front?.toggle(.notes) }
    @objc func showSpent(_ sender: Any?) { front?.toggle(.spent) }
    @objc func eraseFromPage(_ sender: Any?) {
        guard let page = front?.activePage else { return }
        if page.erasing { page.stopErasing() } else { page.startErasing() }
    }
    @objc func markSelection(_ sender: Any?) { if let page = front?.activePage { Task { await page.mark() } } }
    @objc func writeNote(_ sender: Any?) { front?.activePage?.writeNote() }
    @objc func copyWithSource(_ sender: Any?) {
        if let page = front?.activePage { Task { await page.copyWithSource() } }
    }

    @objc func newWindow(_ sender: Any?) { makeWindow() }
    @objc func newPrivateWindow(_ sender: Any?) { makeWindow(isPrivate: true) }

    /// Command-W closes the tab; on the only tab it closes the window, as other browsers do.
    @objc func closeTab(_ sender: Any?) {
        if let key = NSApp.keyWindow, !(key is BrowserWindow) {
            key.performClose(sender)
        } else if let model = front {
            // Over the page, the settings are what there is to close.
            if model.peek != nil {
                model.closePeek()
            } else if model.central != nil {
                model.closeCentral()
            } else {
                model.close(model.strip.activeID)
            }
        }
    }

    @objc func closeWindow(_ sender: Any?) { NSApp.keyWindow?.performClose(sender) }
    @objc func reopenTab(_ sender: Any?) { front?.reopen() }
    @objc func openLocation(_ sender: Any?) { front?.openCommand() }
    @objc func goBack(_ sender: Any?) { front?.back() }
    @objc func goForward(_ sender: Any?) { front?.forward() }
    @objc func reloadPage(_ sender: Any?) { front?.reload() }
    @objc func stopPage(_ sender: Any?) { front?.stop() }
    @objc func toggleFavorite(_ sender: Any?) { front?.toggleFavorite() }
    @objc func readLater(_ sender: Any?) {
        if let model = front { model.keepForLater([model.strip.activeID]) }
    }
    @objc func showPath(_ sender: Any?) { front?.toggle(.path) }
    @objc func showMemory(_ sender: Any?) { front?.toggle(.memory) }
    @objc func showAsk(_ sender: Any?) { front?.toggle(.ask) }
    @objc func showFavorites(_ sender: Any?) { front?.toggle(.favorites) }
    @objc func showDownloads(_ sender: Any?) { front?.toggle(.downloads) }
    @objc func showSettings(_ sender: Any?) { front?.toggleCentral() }
    @objc func showThemes(_ sender: Any?) { front?.openCentral(.themes) }
    @objc func searchMemory(_ sender: Any?) { front?.searchMemory() }
    @objc func nextTab(_ sender: Any?) { front?.step(1) }
    @objc func previousTab(_ sender: Any?) { front?.step(-1) }
    @objc func pickTab(_ sender: NSMenuItem) { front?.select(number: sender.tag) }
    @objc func findInPage(_ sender: Any?) { front?.openFind() }
    @objc func findNext(_ sender: Any?) { front?.find(backwards: false) }
    @objc func findPrevious(_ sender: Any?) { front?.find(backwards: true) }
    @objc func zoomIn(_ sender: Any?) { front?.zoom(1) }
    @objc func zoomOut(_ sender: Any?) { front?.zoom(-1) }
    @objc func actualSize(_ sender: Any?) { front?.zoom(0) }
    @objc func printPage(_ sender: Any?) { front?.printPage() }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        let model = front
        let page = model?.activePage
        switch item.action {
        case #selector(goBack): return page?.canGoBack == true
        case #selector(goForward): return page?.canGoForward == true
        case #selector(stopPage): return page?.isLoading == true
        case #selector(reloadPage), #selector(findInPage), #selector(findNext), #selector(findPrevious),
            #selector(zoomIn), #selector(zoomOut), #selector(actualSize), #selector(printPage):
            return page != nil
        case #selector(toggleFavorite), #selector(readLater): return model?.currentURL != nil
        case #selector(pinTab): return model?.currentURL != nil && model?.isPrivate == false
        case #selector(endSplit): return model?.strip.pair.isEmpty == false
        case #selector(newTabBeside): return model?.strip.active.isNew == false
        case #selector(newSpace), #selector(clearToday): return model?.isPrivate == false
        case #selector(nextSpace), #selector(previousSpace), #selector(pickSpace):
            return (model?.spaces.count ?? 0) > 1
        case #selector(reopenTab): return model?.canReopen == true
        case #selector(newTab), #selector(newWindow), #selector(newPrivateWindow), #selector(closeTab),
            #selector(closeWindow):
            return true
        default: return model != nil
        }
    }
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
                    item("Ajustes…", #selector(AppDelegate.showSettings(_:)), ","),
                    item("Temas…", #selector(AppDelegate.showThemes(_:)), ",", [.command, .shift]),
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
                    item("Nova Aba ao Lado", #selector(AppDelegate.newTabBeside(_:)), "t", [.command, .option]),
                    item("Nova Janela", #selector(AppDelegate.newWindow(_:)), "n"),
                    item("Nova Janela Privada", #selector(AppDelegate.newPrivateWindow(_:)), "n", [.command, .shift]),
                    item("Reabrir Última Aba", #selector(AppDelegate.reopenTab(_:)), "t", [.command, .shift]),
                    item("Ir para o Campo", #selector(AppDelegate.openLocation(_:)), "l"),
                    .separator(),
                    item("Fechar Aba", #selector(AppDelegate.closeTab(_:)), "w"),
                    item("Fechar Janela", #selector(AppDelegate.closeWindow(_:)), "w", [.command, .shift]),
                    .separator(),
                    item("Imprimir…", #selector(AppDelegate.printPage(_:)), "p"),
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
                    item("Grifar a Seleção", #selector(AppDelegate.markSelection(_:)), "h", [.command, .shift]),
                    item("Bilhete nesta Página", #selector(AppDelegate.writeNote(_:)), "b", [.command, .shift]),
                    item("Copiar com a Fonte", #selector(AppDelegate.copyWithSource(_:)), "c", [.command, .shift]),
                    item("Borracha", #selector(AppDelegate.eraseFromPage(_:)), "x", [.command, .shift]),
                    .separator(),
                    item("Buscar na Página…", #selector(AppDelegate.findInPage(_:)), "f"),
                    item("Buscar Próximo", #selector(AppDelegate.findNext(_:)), "g"),
                    item("Buscar Anterior", #selector(AppDelegate.findPrevious(_:)), "g", [.command, .shift]),
                ]))
        bar.addItem(
            menu(
                "Visualizar",
                [
                    item("Rastro", #selector(AppDelegate.showPath(_:)), "1", [.command, .option]),
                    item("Memória", #selector(AppDelegate.showMemory(_:)), "2", [.command, .option]),
                    item("Perguntar", #selector(AppDelegate.showAsk(_:)), "3", [.command, .option]),
                    item("Peso", #selector(AppDelegate.showWeight(_:)), "4", [.command, .option]),
                    item("Anotações", #selector(AppDelegate.showNotes(_:)), "5", [.command, .option]),
                    item("Tempo", #selector(AppDelegate.showSpent(_:)), "6", [.command, .option]),
                    item("Buscar no que Já Li", #selector(AppDelegate.searchMemory(_:)), "f", [.command, .option]),
                    item("Favoritos", #selector(AppDelegate.showFavorites(_:))),
                    item("Baixados", #selector(AppDelegate.showDownloads(_:)), "l", [.command, .option]),
                    item("Arquivadas", #selector(AppDelegate.showArchive(_:))),
                    .separator(),
                    item("Barra Lateral", #selector(AppDelegate.toggleSidebar(_:)), "s"),
                    item("Desfazer a Divisão", #selector(AppDelegate.endSplit(_:)), "w", [.command, .control]),
                    item("Recolher no Casco", #selector(AppDelegate.toggleShell(_:)), "e", [.command, .shift]),
                    .separator(),
                    item("Recarregar", #selector(AppDelegate.reloadPage(_:)), "r"),
                    item("Parar", #selector(AppDelegate.stopPage(_:)), "."),
                    .separator(),
                    item("Aumentar", #selector(AppDelegate.zoomIn(_:)), "+"),
                    item("Diminuir", #selector(AppDelegate.zoomOut(_:)), "-"),
                    item("Tamanho Real", #selector(AppDelegate.actualSize(_:)), "0"),
                    .separator(),
                    item("Tela Cheia", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
                ]))
        bar.addItem(
            menu(
                "Histórico",
                [
                    item("Voltar", #selector(AppDelegate.goBack(_:)), "["),
                    item("Avançar", #selector(AppDelegate.goForward(_:)), "]"),
                    .separator(),
                    item("Favoritar", #selector(AppDelegate.toggleFavorite(_:)), "d"),
                    item("Deixar para Depois", #selector(AppDelegate.readLater(_:)), "d", [.command, .shift]),
                ]))
        let arrow = { (key: Int) in String(UnicodeScalar(key).map(Character.init) ?? " ") }
        var spaceItems: [NSMenuItem] = [
            item("Novo Espaço", #selector(AppDelegate.newSpace(_:))),
            item("Próximo Espaço", #selector(AppDelegate.nextSpace(_:)), arrow(NSRightArrowFunctionKey), [.command, .option]),
            item("Espaço Anterior", #selector(AppDelegate.previousSpace(_:)), arrow(NSLeftArrowFunctionKey), [.command, .option]),
            .separator(),
            item("Fixar Aba", #selector(AppDelegate.pinTab(_:)), "p", [.command, .shift]),
            item("Limpar as Abas de Hoje", #selector(AppDelegate.clearToday(_:)), "k", [.command, .shift]),
            .separator(),
        ]
        for number in 1...9 {
            let pick = item("Espaço \(number)", #selector(AppDelegate.pickSpace(_:)), "\(number)", [.control])
            pick.tag = number - 1
            spaceItems.append(pick)
        }
        bar.addItem(menu("Espaços", spaceItems))
        var windowItems: [NSMenuItem] = [
            item("Minimizar", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zoom", #selector(NSWindow.performZoom(_:))),
            .separator(),
            item("Próxima Aba", #selector(AppDelegate.nextTab(_:)), "\t", [.control]),
            item("Aba Anterior", #selector(AppDelegate.previousTab(_:)), "\t", [.control, .shift]),
        ]
        for number in 1...9 {
            let pick = item(
                number == 9 ? "Última Aba" : "Aba \(number)", #selector(AppDelegate.pickTab(_:)), "\(number)")
            pick.tag = number
            windowItems.append(pick)
        }
        let window = menu("Janela", windowItems)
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
