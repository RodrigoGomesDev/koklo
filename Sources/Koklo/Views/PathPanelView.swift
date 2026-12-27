import KokloCore
import SwiftUI

/// The frame every panel shares: title, close button and one line saying what is in it.
struct PanelFrame<Content: View>: View {
    let model: BrowserModel
    let panel: Panel
    let subtitle: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(panel.label)
                    .font(Tipo.tituloPainel.font)
                    .tracking(Tela.painel.tituloEspacamento)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                RoundButton(
                    symbol: "xmark", label: "Fechar painel", side: Tela.painel.fechar,
                    pointSize: Tela.painel.fecharPonto
                ) { model.panel = nil }
            }
            .padding(.top, Tela.painel.tituloTopo)
            .padding(.leading, Tela.painel.tituloEsquerda)
            .padding(.trailing, Tela.painel.tituloDireita)

            Text(subtitle)
                .font(Fonts.font(Tela.painel.subtitulo, Tipo.detalhe.weight))
                .foregroundStyle(Cor.apoio)
                .padding(.horizontal, Tela.painel.subtituloLado)
                .padding(.bottom, Tela.painel.subtituloBase)

            content()
        }
        .frame(width: panel.width)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Cor.superficie)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(panel.label)
    }
}

struct PathPanelView: View {
    let model: BrowserModel
    @Environment(\.accessibilityReduceMotion) private var still
    @Namespace private var selection

    var body: some View {
        let _ = model.app.changes
        let visits = model.isPrivate ? [] : model.app.store.visits(onDayOf: Date(), calendar: .current)
        let current = model.strip.active.isNew ? nil : model.activePage?.visit
        let steps = PathBuilder.steps(to: current, in: visits)
        let earlier = PathBuilder.trails(excluding: current, in: visits)

        PanelFrame(model: model, panel: .path, subtitle: "Como você chegou nesta aba") {
            if steps.isEmpty && earlier.isEmpty {
                EmptyNote(
                    title: model.isPrivate ? "Janela privada" : "O dia está limpo",
                    text: model.isPrivate
                        ? "Aqui o caminho não é guardado." : "Busque ou abra uma página. O caminho aparece aqui."
                )
                .padding(.top, Tela.painel.vazioTopo - 120)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(steps) { step in
                            row(step, current: step.id == steps.last?.id)
                        }
                        if !earlier.isEmpty {
                            Text("Mais cedo, hoje")
                                .font(Fonts.font(Tela.painel.secao, Tela.painel.secaoPeso))
                                .foregroundStyle(Cor.apoio)
                                .padding(.top, steps.isEmpty ? 0 : Tela.painel.secaoTopo)
                                .padding(.horizontal, Tela.painel.secaoLado)
                                .padding(.bottom, Tela.painel.secaoBase)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(earlier) { trail in
                                RowButton(action: { open(trail) }) {
                                    PathLine(
                                        icons: model.app.icons, url: trail.url, letter: trail.letter, search: false,
                                        title: trail.title,
                                        detail: PathText.detail(trail, calendar: .current), current: false)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, Tela.painel.listaLado)
                }
            }
        }
        // The selection slides down a line when a link is opened.
        .animation(still ? nil : .timingCurve(0.3, 1.25, 0.4, 1, duration: Movimento.avancarCaminho.duracao).delay(
            Movimento.avancarCaminho.atraso), value: current)
    }

    private func row(_ step: PathStep, current: Bool) -> some View {
        let search = if case .search = step.source { true } else { false }
        return RowButton(action: { model.revisit(step.url) }) {
            PathLine(
                icons: model.app.icons, url: step.url, letter: step.letter, search: search, title: step.title,
                detail: PathText.detail(step, isCurrent: current, calendar: .current), current: current)
        }
        .background {
            if current {
                RoundedRectangle(cornerRadius: Medida.linha.canto, style: .circular)
                    .fill(Cor.selecao)
                    .matchedGeometryEffect(id: "atual", in: selection)
            }
        }
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    private func open(_ trail: Trail) {
        if model.strip.active.isNew { model.go(trail.url) } else { model.openInNewTab(trail.url) }
    }
}

struct PathLine: View {
    let icons: SiteIcons
    let url: URL
    let letter: String
    let search: Bool
    let title: String
    let detail: String
    let current: Bool

    var body: some View {
        HStack(spacing: Tela.painel.linhaVao) {
            if search {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: Tela.painel.circuloPonto, weight: .medium))
                    .frame(width: Tela.painel.circulo, height: Tela.painel.circulo)
                    .background(Cor.circuloSite, in: Circle())
                    .accessibilityHidden(true)
            } else {
                SiteCircle(
                    icons: icons, url: url, letter: letter, side: Tela.painel.circulo,
                    size: Tela.painel.circuloLetra, weight: Tela.painel.circuloLetraPeso)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(current ? Tipo.itemAtual.font : Tipo.item.font)
                Text(detail).font(Tipo.detalhe.font).foregroundStyle(Cor.apoio)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
