import AppKit
import KokloCore
import SwiftUI

// The guide draws no settings screen, so these are made of its pieces.

struct TabsPage: View {
    let model: BrowserModel

    var body: some View {
        let _ = model.app.changes
        let store = model.app.store

        VStack(alignment: .leading, spacing: 0) {
            SwitchRow(title: "Abas paradas dormem", on: model.app.tabsSleep) {
                model.app.letTabsSleep(!model.app.tabsSleep)
            }
            Note("Depois de 10 minutos sem uso devolvem a memória ao Mac, e voltam quando você clica.")
            SwitchRow(title: "Manter e-mail e conversas ligados", on: model.app.messagesStayOn) {
                model.app.keepMessagesOn(!model.app.messagesStayOn)
            }
            .padding(.top, 12)
            Note("Gmail, WhatsApp e parecidos, quando fixados, mostram quanto falta ler.")

            SectionTitle("Arquivar abas paradas")
            ForEach(
                [(12, "Depois de 12 horas"), (24, "Depois de um dia"), (168, "Depois de uma semana"), (0, "Nunca")],
                id: \.0
            ) { hours, title in
                ChoiceRow(title: title, chosen: store.archiveHours == hours) {
                    store.archiveHours = hours
                    model.app.changed()
                }
            }
            Note("Vale para as abas de hoje. O que você fixa fica onde está.")
        }
    }
}

struct SearchPage: View {
    let model: BrowserModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Buscador", first: true)
            ForEach(SearchEngine.external, id: \.self) { engine in
                ChoiceRow(title: engine.name, chosen: model.app.engine == engine) { model.app.use(engine) }
            }
            // Shown only to whoever already found it.
            if model.app.searchesOwn {
                SwitchRow(title: "Busca própria (searchbr)", on: true) { model.app.useOwnSearch(false) }
                    .padding(.top, 12)
                Note("Cobre só uma parte da web. O \(model.app.engine.name) fica no ⌘2.")
            }
        }
    }
}

struct MemoryPage: View {
    let model: BrowserModel

    var body: some View {
        let _ = model.app.changes
        let store = model.app.store
        let site = model.currentURL.map(Site.name)
        let excluded = store.excludedSites()

        VStack(alignment: .leading, spacing: 0) {
            SwitchRow(title: "Lembrar o que eu leio", on: model.app.remembers) {
                model.app.remember(!model.app.remembers)
            }
            Note("\(PathText.pages(store.rememberedCount())) neste Mac, e nada sai daqui.")
            SwitchRow(title: "Marcar links que já li", on: store.marksRead) {
                store.marksRead.toggle()
                model.markLinks()
                model.app.changed()
            }
            .padding(.top, 12)
            Note("Um ponto azul ao lado deles. O site não consegue saber quais têm ponto.")

            SectionTitle("Apagar")
            if let url = model.currentURL, let site {
                action("Esta página") {
                    try? store.forget(page: url)
                }
                action("Tudo de \(site)", confirm: "Apagar tudo que você leu e visitou em \(site)?") {
                    try? store.forget(site: site)
                    model.app.icons.forget(site: site)
                }
                if !store.isExcluded(url) {
                    action("Não lembrar de \(site)", confirm: "Apagar \(site) e não lembrar mais dele?") {
                        try? store.exclude(site)
                        model.app.icons.forget(site: site)
                    }
                }
            }
            action("O dia de hoje", confirm: "Apagar o que você leu e o rastro de hoje?") {
                try? store.forget(dayOf: Date(), calendar: .current)
            }
            action("O dia de ontem", confirm: "Apagar o que você leu e o rastro de ontem?") {
                if let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date()) {
                    try? store.forget(dayOf: yesterday, calendar: .current)
                }
            }
            action("Tudo", confirm: "Apagar toda a memória e todo o rastro?") {
                try? store.forgetEverything()
                model.app.icons.forget()
            }

            if !excluded.isEmpty {
                SectionTitle("Sites que não lembro")
                ForEach(excluded, id: \.self) { name in
                    HStack {
                        Text(name).font(Fonts.font(Tela.ajustes.texto, 400)).lineLimit(1)
                        Spacer()
                        RoundButton(
                            symbol: "xmark", label: "Voltar a lembrar de \(name)", side: Tela.abas.fechar,
                            pointSize: Tela.abas.fecharPonto
                        ) {
                            try? store.include(name)
                            model.app.changed()
                        }
                    }
                    .frame(height: Tela.ajustes.linha)
                }
            }
        }
    }

    /// A row that deletes something; the larger deletions ask first.
    private func action(_ title: String, confirm: String? = nil, run: @escaping () -> Void) -> some View {
        RowButton(height: Tela.ajustes.linha, action: {
            if let confirm, !Confirm.ask(confirm, button: "Apagar", over: model.window) { return }
            run()
            model.app.changed()
        }) {
            Text(title).font(Fonts.font(Tela.ajustes.texto, 400)).lineLimit(1)
        }
        .flush()
        .accessibilityLabel("Apagar: \(title)")
    }
}

/// Read off the menus, so the list is never out of date.
struct ShortcutsPage: View {
    private struct Line: Identifiable {
        let id: Int
        let title: String
        let keys: String
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            let groups = Self.groups()
            ForEach(groups, id: \.title) { group in
                SectionTitle(group.title, first: group.title == groups.first?.title)
                ForEach(group.lines) { line in
                    HStack {
                        Text(line.title).font(Fonts.font(Tela.ajustes.texto, 400))
                        Spacer()
                        Text(line.keys)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .padding(.horizontal, 9)
                            .frame(height: 24)
                            .background(Cor.selecao, in: RoundedRectangle(cornerRadius: 7))
                    }
                    .frame(height: 34)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private static func groups() -> [(title: String, lines: [Line])] {
        var count = 0
        func line(_ title: String, _ keys: String) -> Line {
            count += 1
            return Line(id: count, title: title, keys: keys)
        }
        var groups: [(title: String, lines: [Line])] = []
        for holder in NSApp.mainMenu?.items ?? [] {
            guard let menu = holder.submenu, menu.title != "Editar" else { continue }
            // The numbered ones are said once, below.
            let lines = menu.items.filter { !$0.keyEquivalent.isEmpty && $0.tag == 0 }
                .filter { !["Aba 1", "Espaço 1", "Última Aba"].contains($0.title) }
                .map { line($0.title, keys($0)) }
            if !lines.isEmpty { groups.append((menu.title, lines)) }
        }
        groups.append(("Por número", [line("Ir para uma aba", "⌘1 a ⌘9"), line("Ir para um espaço", "⌃1 a ⌃9")]))
        return groups
    }

    private static func keys(_ item: NSMenuItem) -> String {
        let modifiers = item.keyEquivalentModifierMask
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        switch item.keyEquivalent {
        case "\t": return text + "Tab"
        case String(UnicodeScalar(NSLeftArrowFunctionKey).map(Character.init) ?? " "): return text + "←"
        case String(UnicodeScalar(NSRightArrowFunctionKey).map(Character.init) ?? " "): return text + "→"
        default: return text + item.keyEquivalent.uppercased()
        }
    }
}

struct GeneralPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Navegador padrão", first: true)
            CapsuleButton(title: "Usar como navegador padrão", height: 36) { DefaultBrowser.ask() }
        }
    }
}

@MainActor enum Confirm {
    static func ask(_ question: String, button: String, over window: NSWindow?) -> Bool {
        let alert = NSAlert()
        alert.messageText = question
        alert.informativeText = "Não dá para desfazer."
        alert.addButton(withTitle: button)
        alert.addButton(withTitle: "Cancelar")
        alert.buttons.first?.hasDestructiveAction = true
        return alert.runModal() == .alertFirstButtonReturn
    }
}

@MainActor enum DefaultBrowser {
    /// The Mac asks the person to confirm the change.
    static func ask() {
        NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpenURLsWithScheme: "http") { _ in }
    }
}
