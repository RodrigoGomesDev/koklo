import KokloCore
import SwiftUI

struct MemoryPanelView: View {
    let model: BrowserModel

    var body: some View {
        let _ = model.app.changes
        let query = model.memoryQuery.trimmingCharacters(in: .whitespaces)
        let hits = query.isEmpty ? [] : model.app.store.recall(query)
        let recent = query.isEmpty ? model.app.store.recentPages(limit: 30) : []

        PanelFrame(model: model, panel: .memory, subtitle: "Tudo que você já leu, só neste Mac") {
            HStack(spacing: Tela.comando.campoVao) {
                Image(systemName: "magnifyingglass").font(.system(size: Tela.barra.ponto)).accessibilityHidden(true)
                ZStack(alignment: .leading) {
                    if model.memoryQuery.isEmpty {
                        Text("Buscar no que já li")
                            .font(Fonts.font(Tela.memoria.campoTexto, 400))
                            .foregroundStyle(Cor.apoio)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    CommandField(
                        text: model.memoryQuery, size: Tela.memoria.campoTexto, label: "Buscar no que já li",
                        focus: model.memoryFocus,
                        change: { model.memoryQuery = $0 },
                        submit: { _ in if let first = hits.first { model.openHit(first) } },
                        cancel: { model.memoryQuery = "" })
                }
                if !query.isEmpty {
                    Text(PathText.pages(hits.count)).font(Tipo.detalhe.font).foregroundStyle(Cor.apoio)
                }
            }
            .padding(.horizontal, Tela.memoria.campoRecuo)
            .frame(height: Tela.memoria.campoAltura)
            .background(Cor.campo, in: Capsule())
            .padding(.horizontal, Tela.memoria.campoLado)
            .padding(.bottom, Tela.memoria.campoBase)

            if !model.app.remembers {
                EmptyNote(title: "A memória está desligada", text: "Ligue em Ajustes para guardar o que você ler.")
                    .padding(.top, 40)
            } else if !query.isEmpty, hits.isEmpty {
                EmptyNote(title: "Nada com essa frase", text: "Tente menos palavras, ou uma que você lembre bem.")
                    .padding(.top, 40)
            } else if query.isEmpty, recent.isEmpty {
                EmptyNote(
                    title: "Nada guardado ainda", text: "O que você ler por mais de alguns segundos aparece aqui."
                )
                .padding(.top, 40)
            } else {
                ScrollView {
                    LazyVStack(spacing: Tela.memoria.cartaoVao) {
                        ForEach(hits) { hit in
                            MemoryCard(model: model, hit: hit, open: hit.id == (model.explained ?? hits.first?.id))
                        }
                        ForEach(recent) { page in
                            RecentRow(model: model, page: page)
                        }
                    }
                    .padding(.horizontal, Tela.memoria.listaLado)
                    .padding(.bottom, Tela.memoria.listaLado)
                }
            }
        }
        .onChange(of: query) { model.explained = nil }
    }
}

/// The menu a right click opens on anything that was remembered.
private struct ForgetMenu: View {
    let model: BrowserModel
    let page: RememberedPage

    var body: some View {
        Button("Abrir em Nova Aba") { model.openInNewTab(page.url) }
        Divider()
        Button("Apagar Esta Página") {
            try? model.app.store.forget(page: page.url)
            model.app.changed()
        }
        Button("Apagar Tudo de \(page.site)") {
            try? model.app.store.forget(site: page.site)
            model.app.icons.forget(site: page.site)
            model.app.changed()
        }
        Button("Não Lembrar de \(page.site)") {
            try? model.app.store.exclude(page.site)
            model.app.changed()
        }
    }
}

private struct MemoryCard: View {
    let model: BrowserModel
    let hit: MemoryHit
    /// The card showing its reasons is the white one.
    let open: Bool
    @Local private var hover = false

    var body: some View {
        let day = PathText.day(hit.page.lastRead, now: Date(), calendar: .current)
        VStack(alignment: .leading, spacing: 0) {
            Button(action: { model.openHit(hit) }) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(hit.page.title.isEmpty ? hit.page.site : hit.page.title)
                        .font(Fonts.font(Tela.memoria.titulo, 600))
                        .multilineTextAlignment(.leading)
                    Text("\(hit.page.site), \(day)")
                        .font(Fonts.font(Tela.memoria.meta, 400))
                        .foregroundStyle(Cor.apoio)
                        .padding(.top, 2)
                        .padding(.bottom, 8)
                    Text(snippet)
                        .font(Fonts.font(Tela.memoria.trecho, 400))
                        .lineSpacing(Tela.memoria.entrelinha)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if open {
                Text("Por que aqui?")
                    .font(Fonts.font(Tela.memoria.porqueTitulo, 650))
                    .padding(.top, Tela.memoria.porqueTopo)
                    .padding(.bottom, Tela.memoria.porqueBase)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: Tela.memoria.porqueVao) {
                    ForEach(model.app.store.reasons(for: hit), id: \.label) { reason in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(reason.label)
                            Spacer(minLength: 0)
                            Text(reason.detail).foregroundStyle(Cor.apoio).multilineTextAlignment(.trailing)
                        }
                        .font(Fonts.font(Tela.memoria.porqueTexto, 400))
                    }
                }
            } else {
                QuietButton(title: "Por que aqui?") {
                    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                        model.explained = hit.id
                    } else {
                        withAnimation(.easeOut(duration: Movimento.porQueAqui)) { model.explained = hit.id }
                    }
                }
                .padding(.top, 8)
            }
        }
        .padding(Medida.cartao.recuo)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: Medida.cartao.canto, style: .circular)
                .fill(open ? Cor.cartao : hover ? Cor.aoPassar : .clear)
                .shadow(
                    color: .black.opacity(open ? Tela.memoria.sombraOpacidade : 0), radius: Tela.memoria.sombraRaio,
                    y: Tela.memoria.sombraY)
        }
        .hovering { hover = $0 }
        .contextMenu { ForgetMenu(model: model, page: hit.page) }
    }

    private var snippet: AttributedString {
        var text = AttributedString()
        for segment in Highlight.snippet(hit.text, words: hit.words) {
            var piece = AttributedString(segment.text)
            if segment.marked {
                piece.backgroundColor = Cor.marcaTexto
                piece.foregroundColor = Cor.texto
            }
            text += piece
        }
        return text
    }
}

private struct RecentRow: View {
    let model: BrowserModel
    let page: RememberedPage

    var body: some View {
        RowButton(action: { model.go(page.url) }) {
            PathLine(
                icons: model.app.icons, url: page.url, letter: Site.letter(page.url), search: false,
                title: page.title.isEmpty ? page.site : page.title,
                detail: "\(page.site), \(PathText.day(page.lastRead, now: Date(), calendar: .current))",
                current: false)
        }
        .contextMenu { ForgetMenu(model: model, page: page) }
    }
}
