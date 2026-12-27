import KokloCore
import SwiftUI

/// A page that did not open: what happened, what to do and what was read a while ago.
struct OfflineView: View {
    let model: BrowserModel
    let failure: TabPage.Failure

    var body: some View {
        let _ = model.app.changes
        let recent = model.isPrivate ? [] : model.app.store.recentPages(limit: 3)
        GeometryReader { area in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Snail(side: Tela.semInternet.caracol)
                        .opacity(Tela.semInternet.caracolOpacidade)
                    Text(failure.title)
                        .font(Fonts.font(Tela.semInternet.titulo, Tela.semInternet.tituloPeso))
                        .tracking(-Tela.semInternet.titulo / 100)
                        .padding(.top, Tela.semInternet.tituloTopo)
                        .padding(.bottom, Tela.semInternet.tituloBase)
                        .accessibilityAddTraits(.isHeader)
                    Text(failure.message)
                        .font(Fonts.font(Tela.semInternet.texto, 400))
                        .foregroundStyle(Cor.apoio)
                        .padding(.bottom, Tela.semInternet.textoBase)
                    HStack(spacing: Tela.semInternet.botaoVao) {
                        CapsuleButton(title: "Tentar de novo", filled: true) { model.reload() }
                        CapsuleButton(title: "Buscar no que já li") { model.searchMemory() }
                    }
                    if !recent.isEmpty { list(recent) }
                }
                .frame(width: max(0, min(Tela.semInternet.largura, area.size.width - 2 * Tela.novaAbaTela.margem)),
                       alignment: .leading)
                .padding(.top, Tela.semInternet.topo)
                .padding(.bottom, Tela.novaAbaTela.margem)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Cor.superficie)
    }

    private func list(_ pages: [RememberedPage]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Lidas há pouco")
                .font(Fonts.font(Tela.semInternet.listaTitulo, 600))
                .foregroundStyle(Cor.apoio)
                .padding(.bottom, Tela.painel.secaoBase)
                .accessibilityAddTraits(.isHeader)
            ForEach(pages) { page in
                Button {
                    model.go(page.url)
                } label: {
                    HStack(spacing: Tela.semInternet.linhaVao) {
                        SiteCircle(
                            icons: model.app.icons, url: page.url, letter: Site.letter(page.url),
                            side: Tela.semInternet.circulo, size: Tela.semInternet.listaTitulo)
                        Text(page.title.isEmpty ? page.site : page.title)
                            .font(Fonts.font(Tela.semInternet.linhaTexto, 400))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(when(page))
                            .font(Tipo.detalhe.font)
                            .foregroundStyle(Cor.apoio)
                    }
                    .frame(height: Tela.semInternet.linha)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, Tela.semInternet.listaTopo)
    }

    /// How long it was read, for today's pages; the day for the others.
    private func when(_ page: RememberedPage) -> String {
        Calendar.current.isDateInToday(page.lastRead)
            ? PathText.minutes(page.seconds) : PathText.day(page.lastRead, now: Date(), calendar: .current)
    }
}
