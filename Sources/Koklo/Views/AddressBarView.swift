import KokloCore
import SwiftUI

struct AddressBarView: View {
    let model: BrowserModel

    var body: some View {
        GeometryReader { bar in
            // What is left for the field after the margins, the four buttons and the gaps around them.
            let room = bar.size.width - 2 * Tela.barra.recuo - 4 * Tela.barra.botao - 6 * Tela.barra.vao
            HStack(spacing: Tela.barra.vao) {
                button("chevron.left", "Voltar")
                button("chevron.right", "Avançar")
                button("arrow.clockwise", "Recarregar")
                Spacer(minLength: 0)
                if let url = model.strip.active.url {
                    AddressField(address: Address(url))
                        .frame(width: max(0, min(Medida.campo.larguraMaxima, room - Tela.barra.folgaCampo)))
                    Spacer(minLength: 0)
                    button("star", "Favoritar")
                }
            }
            .padding(.horizontal, Tela.barra.recuo)
            .frame(maxHeight: .infinity)
        }
        .frame(height: Medida.barraEndereco)
    }

    private func button(_ symbol: String, _ label: String) -> some View {
        RoundButton(symbol: symbol, label: label, side: Tela.barra.botao, pointSize: Tela.barra.ponto)
    }
}

private struct AddressField: View {
    let address: Address
    @Local private var hover = false

    var body: some View {
        Button {
        } label: {
            HStack(spacing: Tela.barra.campoVao) {
                if address.isSecure {
                    Image(systemName: "lock")
                        .font(.system(size: Tela.barra.cadeadoPonto))
                        .accessibilityLabel("Site seguro")
                }
                Text(text).lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Tela.barra.campoRecuo)
            .frame(height: Medida.campo.altura)
            .background(hover ? Cor.aoPassar : Cor.campo, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .hovering { hover = $0 }
    }

    private var text: AttributedString {
        var host = AttributedString(address.host)
        host.font = Tipo.endereco.font
        var rest = AttributedString(address.rest)
        rest.font = Fonts.font(Tipo.endereco.size, Tela.barra.pesoResto)
        rest.foregroundColor = Cor.apoio
        return host + rest
    }
}
