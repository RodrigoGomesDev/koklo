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
                .padding(.bottom, Tela.painel.subtituloBase - 4)

            Hairline()
                .padding(.horizontal, Tela.painel.listaLado)
                .padding(.bottom, 8)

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
        let rows = PathBuilder.tree(around: current, in: visits)
        let earlier = PathBuilder.trails(excluding: current, in: visits)

        PanelFrame(model: model, panel: .path, subtitle: "Como você chegou aqui") {
            if rows.isEmpty && earlier.isEmpty {
                EmptyNote(
                    title: model.isPrivate ? "Janela privada" : "O dia está limpo",
                    text: model.isPrivate
                        ? "Aqui o rastro não é guardado." : "Busque ou abra uma página. O rastro aparece aqui."
                )
                .padding(.top, Tela.painel.vazioTopo - 120)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(rows) { row in
                            line(row, first: row.id == rows.first?.id, current: row.id == current)
                        }
                        if !earlier.isEmpty {
                            Text("Mais cedo, hoje")
                                .font(Fonts.font(Tela.painel.secao, Tela.painel.secaoPeso))
                                .foregroundStyle(Cor.apoio)
                                .padding(.top, rows.isEmpty ? 0 : Tela.painel.secaoTopo)
                                .padding(.horizontal, Tela.painel.secaoLado)
                                .padding(.bottom, Tela.painel.secaoBase)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(earlier) { trail in
                                RowButton(action: { open(trail) }) {
                                    PathLine(
                                        icons: model.app.icons, url: trail.url, letter: trail.letter,
                                        search: trail.search != nil, title: trail.name,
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

    private func line(_ row: TreeRow, first: Bool, current: Bool) -> some View {
        let step = row.step
        return RowButton(height: Tela.rastro.linha, inset: Tela.painel.linhaVao / 2, action: { model.revisit(step.url) }) {
            HStack(spacing: Tela.painel.linhaVao) {
                TreeLines(row: row, first: first, current: current)
                VStack(alignment: .leading, spacing: 1) {
                    Text(step.title).font(current ? Tipo.itemAtual.font : Tipo.item.font)
                    Text(PathText.detail(step, isCurrent: current, calendar: .current))
                        .font(Tipo.detalhe.font)
                        .foregroundStyle(Cor.apoio)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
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

/// The part of the tree one row draws: the lines that pass, the turn into a side way and this step's mark.
/// A search is a filled dot, a page a hollow one, and the snail is where you are.
private struct TreeLines: View {
    let row: TreeRow
    let first: Bool
    let current: Bool

    /// Side ways further out than this share a column.
    private nonisolated static let deepest = 3
    private nonisolated static let middle = Tela.rastro.ponto / 2 + 2

    var body: some View {
        let depth = min(row.depth, Self.deepest)
        let search = if case .search = row.step.source { true } else { false }
        let height = Tela.rastro.linha
        // Level with the title.
        let mark = height / 2 - 8
        ZStack(alignment: .topLeading) {
            Canvas { context, size in
                func x(_ column: Int) -> CGFloat { CGFloat(column) * Tela.rastro.coluna + Self.middle }
                var lines = SwiftUI.Path()
                for column in Set(row.passing.map { min($0, Self.deepest) }) where column != depth {
                    lines.move(to: CGPoint(x: x(column), y: 0))
                    lines.addLine(to: CGPoint(x: x(column), y: size.height))
                }
                if row.branches && depth > 0 {
                    lines.move(to: CGPoint(x: x(depth - 1), y: 0))
                    lines.addLine(to: CGPoint(x: x(depth - 1), y: mark - 9))
                    lines.addQuadCurve(
                        to: CGPoint(x: x(depth - 1) + 9, y: mark), control: CGPoint(x: x(depth - 1), y: mark))
                    lines.addLine(to: CGPoint(x: x(depth), y: mark))
                } else if !first {
                    lines.move(to: CGPoint(x: x(depth), y: 0))
                    lines.addLine(to: CGPoint(x: x(depth), y: mark))
                }
                if row.continues {
                    lines.move(to: CGPoint(x: x(depth), y: mark))
                    lines.addLine(to: CGPoint(x: x(depth), y: size.height))
                }
                context.stroke(lines, with: .color(Cor.apertado), lineWidth: Tela.rastro.traco)
                guard !current else { return }
                let side = Tela.rastro.ponto
                let dot = SwiftUI.Path(
                    ellipseIn: CGRect(x: x(depth) - side / 2, y: mark - side / 2, width: side, height: side))
                context.fill(dot, with: .color(search ? Cor.foco : Cor.superficie))
                context.stroke(dot, with: .color(Cor.foco), lineWidth: Tela.rastro.traco)
            }
            if current {
                Snail(side: 18).offset(x: CGFloat(depth) * Tela.rastro.coluna + Self.middle - 9, y: mark - 9)
            }
        }
        .frame(width: CGFloat(depth) * Tela.rastro.coluna + 2 * Self.middle + 2, height: height)
        .accessibilityHidden(true)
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
