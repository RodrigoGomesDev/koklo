import KokloCore
import SwiftUI

/// The guide draws no settings screen, so this one is made of its pieces.
struct SettingsPanelView: View {
    let model: BrowserModel

    var body: some View {
        let _ = model.app.changes
        let store = model.app.store
        let site = model.currentURL.map(Site.name)
        let excluded = store.excludedSites()

        PanelFrame(model: model, panel: .settings, subtitle: "Busca, memória e navegador padrão") {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    heading("Buscador")
                    ForEach(SearchEngine.external, id: \.self) { engine in
                        ChoiceRow(title: engine.name, chosen: model.app.engine == engine) { model.app.use(engine) }
                    }
                    // Shown only to whoever already found it.
                    if model.app.searchesOwn {
                        SwitchRow(title: "Busca própria (searchbr)", on: true) { model.app.useOwnSearch(false) }
                        note("Cobre só uma parte da web. O \(model.app.engine.name) fica no ⌘2.")
                    }

                    heading("Memória")
                    SwitchRow(title: "Lembrar o que eu leio", on: model.app.remembers) {
                        model.app.remember(!model.app.remembers)
                    }
                    note("\(PathText.pages(store.rememberedCount())) neste Mac, e nada sai daqui.")

                    heading("Abas")
                    SwitchRow(title: "Abas paradas dormem", on: model.app.tabsSleep) {
                        model.app.letTabsSleep(!model.app.tabsSleep)
                    }
                    note("Depois de 10 minutos sem uso devolvem a memória ao Mac, e voltam quando você clica.")
                    SwitchRow(title: "Manter e-mail e conversas ligados", on: model.app.messagesStayOn) {
                        model.app.keepMessagesOn(!model.app.messagesStayOn)
                    }
                    note("Gmail, WhatsApp e parecidos, quando fixados, mostram quanto falta ler.")

                    heading("Arquivar abas paradas")
                    ForEach([(12, "Depois de 12 horas"), (24, "Depois de um dia"), (168, "Depois de uma semana"), (0, "Nunca")], id: \.0) { hours, title in
                        ChoiceRow(title: title, chosen: store.archiveHours == hours) {
                            store.archiveHours = hours
                            model.app.changed()
                        }
                    }
                    note("Vale para as abas de hoje. O que você fixa fica onde está.")

                    heading("Apagar")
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
                        heading("Sites que não lembro")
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
                            .padding(.horizontal, Medida.linha.recuo)
                        }
                    }

                    heading("Navegador padrão")
                    CapsuleButton(title: "Usar como navegador padrão", wide: true) { DefaultBrowser.ask() }
                        .padding(.horizontal, Medida.linha.recuo)
                        .padding(.bottom, Tela.ajustes.secaoTopo)
                }
                .padding(.horizontal, Tela.painel.listaLado)
            }
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(Fonts.font(Tela.ajustes.secao, 600))
            .foregroundStyle(Cor.apoio)
            .padding(.horizontal, Medida.linha.recuo)
            .padding(.top, Tela.ajustes.secaoTopo)
            .padding(.bottom, Tela.ajustes.secaoBase)
            .accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Tipo.detalhe.font)
            .foregroundStyle(Cor.apoio)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Medida.linha.recuo)
            .padding(.top, 4)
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
        .accessibilityLabel("Apagar: \(title)")
    }
}

private struct ChoiceRow: View {
    let title: String
    let chosen: Bool
    let action: () -> Void

    var body: some View {
        RowButton(height: Tela.ajustes.linha, action: action) {
            HStack(spacing: Tela.painel.linhaVao) {
                Image(systemName: chosen ? "largecircle.fill.circle" : "circle").accessibilityHidden(true)
                Text(title).font(Fonts.font(Tela.ajustes.texto, chosen ? 600 : 400))
            }
        }
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

private struct SwitchRow: View {
    let title: String
    let on: Bool
    var enabled = true
    let action: () -> Void

    var body: some View {
        RowButton(height: Tela.ajustes.linha, action: action) {
            HStack {
                Text(title).font(Fonts.font(Tela.ajustes.texto, 400)).lineLimit(1)
                Spacer()
                Capsule()
                    .fill(on ? Cor.ativo : Cor.apertado)
                    .frame(width: 34, height: 20)
                    .overlay(alignment: on ? .trailing : .leading) {
                        Circle().fill(on ? Cor.sobreAtivo : Cor.cartao).padding(2)
                    }
                    .accessibilityHidden(true)
            }
        }
        .disabled(!enabled)
        .opacity(enabled ? 1 : opacidadeDesligado)
        .accessibilityValue(on ? "ligado" : "desligado")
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
