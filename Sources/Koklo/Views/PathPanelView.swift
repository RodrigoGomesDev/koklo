import KokloCore
import SwiftUI

struct PathPanelView: View {
    let model: BrowserModel

    var body: some View {
        let steps = model.steps
        let earlier = model.earlier

        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Caminho")
                    .font(Tipo.tituloPainel.font)
                    .tracking(Tela.painel.tituloEspacamento)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                RoundButton(
                    symbol: "xmark", label: "Fechar painel", side: Tela.painel.fechar,
                    pointSize: Tela.painel.fecharPonto
                ) { model.togglePath() }
            }
            .padding(.top, Tela.painel.tituloTopo)
            .padding(.leading, Tela.painel.tituloEsquerda)
            .padding(.trailing, Tela.painel.tituloDireita)

            Text("Como você chegou nesta aba")
                .font(Fonts.font(Tela.painel.subtitulo, Tipo.detalhe.weight))
                .foregroundStyle(Cor.apoio)
                .padding(.horizontal, Tela.painel.subtituloLado)
                .padding(.bottom, Tela.painel.subtituloBase)

            if !steps.isEmpty || !earlier.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(steps) { step in
                            let current = step.id == steps.last?.id
                            PathRow(
                                icon: icon(step), title: step.title,
                                detail: PathText.detail(step, isCurrent: current, calendar: .current),
                                current: current)
                        }
                        if !earlier.isEmpty {
                            Text("Mais cedo, hoje")
                                .font(Fonts.font(Tela.painel.secao, Tela.painel.secaoPeso))
                                .foregroundStyle(Cor.apoio)
                                .padding(.top, Tela.painel.secaoTopo)
                                .padding(.horizontal, Tela.painel.secaoLado)
                                .padding(.bottom, Tela.painel.secaoBase)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(earlier) { trail in
                                PathRow(
                                    icon: .letter(trail.letter), title: trail.title,
                                    detail: PathText.detail(trail, calendar: .current), current: false)
                            }
                        }
                    }
                    .padding(.horizontal, Tela.painel.listaLado)
                }
            }
        }
        .frame(width: Medida.painel)
        .frame(maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .topLeading) {
            if steps.isEmpty && earlier.isEmpty { EmptyDay() }
        }
        .background(Cor.superficie)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Caminho")
    }

    private func icon(_ step: PathStep) -> PathRow.Icon {
        if case .search = step.source { return .search }
        return .letter(step.letter)
    }
}

private struct PathRow: View {
    enum Icon {
        case search
        case letter(String)
    }

    let icon: Icon
    let title: String
    let detail: String
    let current: Bool
    @Local private var hover = false

    var body: some View {
        Button {
        } label: {
            HStack(spacing: Tela.painel.linhaVao) {
                switch icon {
                case .search:
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: Tela.painel.circuloPonto, weight: .medium))
                        .frame(width: Tela.painel.circulo, height: Tela.painel.circulo)
                        .background(Cor.circuloSite, in: Circle())
                        .accessibilityHidden(true)
                case .letter(let letter):
                    LetterCircle(
                        letter: letter, side: Tela.painel.circulo, size: Tela.painel.circuloLetra,
                        weight: Tela.painel.circuloLetraPeso)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(current ? Tipo.itemAtual.font : Tipo.item.font)
                    Text(detail).font(Tipo.detalhe.font).foregroundStyle(Cor.apoio)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Medida.linha.recuo)
            .frame(height: Medida.linha.altura)
            .background(
                current ? Cor.selecao : hover ? Cor.aoPassar : .clear,
                in: RoundedRectangle(cornerRadius: Medida.linha.canto, style: .circular)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hovering { hover = $0 }
        .accessibilityAddTraits(current ? .isSelected : [])
    }
}

/// Nothing yet today.
private struct EmptyDay: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Snail(side: Tela.painel.vazioCaracol)
            Text("O dia está limpo")
                .font(Fonts.font(Tela.painel.vazioTitulo, Tela.painel.vazioTituloPeso))
                .padding(.top, Tela.painel.vazioVao)
                .padding(.bottom, Tela.painel.vazioTituloBase)
            Text("Busque ou abra uma página. O caminho aparece aqui.")
                .font(Fonts.font(Tela.painel.vazioTexto, Tipo.detalhe.weight))
                .lineSpacing(Tela.painel.vazioEntrelinha)
                .foregroundStyle(Cor.apoio)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Tela.painel.vazioTopo)
        .padding(.horizontal, Tela.painel.subtituloLado)
    }
}
