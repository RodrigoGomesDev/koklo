import SwiftUI

struct SidebarView: View {
    let model: BrowserModel

    var body: some View {
        VStack(spacing: Tela.lateral.vao) {
            button("text.alignleft", .path)
            button("bookmark", .memory)
            button("bubble.left", .ask)
            Spacer(minLength: 0)
            button("star", .favorites)
            button("arrow.down.to.line", .downloads)
            button("slider.horizontal.3", .settings)
        }
        .padding(.top, Tela.lateral.topo)
        .padding(.bottom, Tela.lateral.base)
        .frame(width: Medida.barraLateral)
        .background(WindowDrag())
    }

    private func button(_ symbol: String, _ panel: Panel) -> some View {
        RoundButton(
            symbol: symbol, label: panel.label, side: Medida.botaoRedondo, pointSize: Tela.lateral.ponto,
            on: model.panel == panel
        ) { model.toggle(panel) }
    }
}
