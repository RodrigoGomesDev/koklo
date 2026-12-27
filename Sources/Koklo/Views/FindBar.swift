import SwiftUI

/// Find on the page, in the top right corner.
struct FindBar: View {
    let model: BrowserModel

    var body: some View {
        if let text = model.findText {
            HStack(spacing: Tela.achar.vao) {
                CommandField(
                    text: text, size: Tela.achar.texto, label: "Buscar na página", focus: model.findFocus,
                    change: {
                        model.findText = $0
                        model.findMissed = false
                    },
                    submit: { model.find(backwards: $0) },
                    cancel: { model.closeFind() })
                if model.findMissed {
                    Text("Nada encontrado").font(Tipo.detalhe.font).foregroundStyle(Cor.apoio).fixedSize()
                }
                button("chevron.up", "Anterior") { model.find(backwards: true) }
                button("chevron.down", "Próximo") { model.find(backwards: false) }
                button("xmark", "Fechar busca na página") { model.closeFind() }
            }
            .padding(.leading, Tela.achar.recuo)
            .padding(.trailing, Tela.achar.vao)
            .frame(width: Tela.achar.largura, height: Tela.achar.altura)
            .background {
                Capsule()
                    .fill(Cor.cartao)
                    .shadow(
                        color: .black.opacity(Tela.achar.sombraOpacidade), radius: Tela.achar.sombraRaio,
                        y: Tela.achar.sombraY)
            }
            .padding(.top, Tela.achar.topo)
            .padding(.trailing, Tela.achar.direita)
        }
    }

    private func button(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        RoundButton(symbol: symbol, label: label, side: Tela.achar.botao, pointSize: Tela.achar.ponto, action: action)
    }
}
