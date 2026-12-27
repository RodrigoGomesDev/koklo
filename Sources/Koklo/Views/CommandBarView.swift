import KokloCore
import SwiftUI

/// The command bar, grown from the address field, with a veil over the page.
struct CommandBarView: View {
    let model: BrowserModel
    /// Where the address field is, in the window.
    let field: CGRect
    let window: CGSize

    var body: some View {
        if let state = model.command {
            let width = min(Tela.comando.largura, window.width - Medida.barraLateral - 2 * Tela.comando.recuo)
            let left = max(
                Medida.barraLateral + Tela.comando.recuo,
                min(field.midX + Tela.comando.desvio - width / 2, window.width - width - Tela.comando.recuo))
            ZStack(alignment: .topLeading) {
                Cor.superficie.opacity(Tela.comando.veu)
                    .padding(.leading, Medida.barraLateral)
                    .padding(.top, Medida.faixaAbas + Medida.barraEndereco)
                    .contentShape(Rectangle())
                    .onTapGesture { model.command = nil }
                    .accessibilityLabel("Fechar a barra de comando")
                VStack(spacing: 0) {
                    HStack(spacing: Tela.comando.campoVao) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: Tela.novaAbaTela.buscaPonto))
                            .accessibilityHidden(true)
                        CommandField(
                            text: state.text, size: Tela.comando.campoTexto,
                            label: "Endereço, busca, memória ou comando",
                            change: { model.type($0, inBar: true) },
                            move: { model.moveSelection($0, inBar: true) },
                            submit: { model.choose(inBar: true, newTab: $0) },
                            cancel: { model.command = nil },
                            shortcut: { model.searchNow(external: $0 == 2, inBar: true) })
                    }
                    .padding(.horizontal, Tela.comando.campoRecuo)
                    .frame(height: Tela.comando.campoAltura)
                    .padding(.bottom, Tela.comando.secaoBase)
                    CommandRows(model: model, state: state, inBar: true)
                }
                .padding(.horizontal, Tela.comando.recuo)
                .padding(.bottom, state.sections.isEmpty ? 0 : Tela.comando.base)
                .frame(width: width)
                .background {
                    // The only piece with the system's material, as the guide asks.
                    RoundedRectangle(cornerRadius: Tela.comando.canto, style: .circular)
                        .fill(Cor.cartao.opacity(0.9))
                        .background(
                            .regularMaterial, in: RoundedRectangle(cornerRadius: Tela.comando.canto, style: .circular))
                        .shadow(
                            color: .black.opacity(Tela.comando.sombraOpacidade), radius: Tela.comando.sombraRaio,
                            y: Tela.comando.sombraY)
                }
                .offset(x: left, y: Tela.comando.topo)
            }
        }
    }
}

struct CommandRows: View {
    let model: BrowserModel
    let state: CommandState
    let inBar: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(state.sections) { section in
                if !section.title.isEmpty {
                    Text(section.title)
                        .font(Fonts.font(Tela.comando.secao, 600))
                        .foregroundStyle(Cor.apoio)
                        .padding(.top, Tela.comando.secaoTopo)
                        .padding(.horizontal, Tela.comando.linhaRecuo)
                        .padding(.bottom, Tela.comando.secaoBase)
                        .accessibilityAddTraits(.isHeader)
                }
                ForEach(section.rows) { row in
                    RowButton(
                        selected: state.selection == row.id, height: Tela.comando.linha,
                        corner: Tela.comando.linhaCanto, inset: Tela.comando.linhaRecuo,
                        action: { model.choose(row, inBar: inBar) }
                    ) {
                        content(row)
                    }
                }
            }
        }
    }

    private func content(_ row: CommandRow) -> some View {
        HStack(spacing: Tela.comando.campoVao) {
            switch row.icon {
            case .letter(let letter):
                SiteCircle(
                    icons: model.app.icons, url: address(row), letter: letter, side: Tela.comando.circulo,
                    size: Tela.comando.circuloLetra)
            case .symbol(let name):
                Image(systemName: name)
                    .font(.system(size: Tela.comando.circuloLetra))
                    .frame(width: Tela.comando.circulo, height: Tela.comando.circulo)
                    .accessibilityHidden(true)
            }
            HStack(spacing: Tela.comando.campoVao / 2) {
                Text(title(row)).font(Fonts.font(Tela.comando.titulo, 450)).lineLimit(1)
                Text(row.note).font(Fonts.font(Tela.comando.nota, 400)).foregroundStyle(Cor.apoio).lineLimit(1)
                    .layoutPriority(-1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(row.trailing).font(Fonts.font(Tela.comando.direita, 400)).foregroundStyle(Cor.apoio)
        }
    }

    /// What was typed stands out in the names of open tabs and read pages.
    private func title(_ row: CommandRow) -> AttributedString {
        var title = AttributedString(row.title)
        switch row.action {
        case .open where row.id != "go", .switchTo: break
        default: return title
        }
        let typed = state.text.trimmingCharacters(in: .whitespaces)
        if !typed.isEmpty, let found = title.range(of: typed, options: [.caseInsensitive, .diacriticInsensitive]) {
            title[found].font = Fonts.font(Tela.comando.titulo, 700)
        }
        return title
    }

    private func address(_ row: CommandRow) -> URL? {
        if case .open(let url) = row.action { return url }
        if case .switchTo(let id) = row.action { return model.strip[id]?.url }
        return nil
    }
}
