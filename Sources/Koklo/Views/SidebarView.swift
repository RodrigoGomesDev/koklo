import SwiftUI

struct SidebarView: View {
    let model: BrowserModel

    var body: some View {
        VStack(spacing: Tela.lateral.vao) {
            button("text.alignleft", "Caminho", on: model.pathOpen) { model.togglePath() }
            button("bookmark", "Memória")
            button("bubble.left", "Perguntar")
            Spacer(minLength: 0)
            button("star", "Favoritos")
            button("arrow.down.to.line", "Baixados")
            button("slider.horizontal.3", "Ajustes")
        }
        .padding(.top, Tela.lateral.topo)
        .padding(.bottom, Tela.lateral.base)
        .frame(width: Medida.barraLateral)
        .background(WindowDrag())
    }

    private func button(
        _ symbol: String, _ label: String, on: Bool = false, action: @escaping () -> Void = {}
    ) -> some View {
        RoundButton(
            symbol: symbol, label: label, side: Medida.botaoRedondo, pointSize: Tela.lateral.ponto, on: on,
            action: action)
    }
}
