import KokloCore
import SwiftUI

/// The first time Koklo opens: what it does, which engine searches the web and where the data stays.
struct FirstRunView: View {
    let model: BrowserModel
    @Local private var engine = SearchEngine.google

    private let features = [
        ("text.alignleft", "Caminho", "Como você chegou em cada página"),
        ("bookmark", "Memória", "Busque qualquer frase que já leu"),
        ("bubble.left", "Perguntar", "Respostas só com o que você leu"),
    ]

    var body: some View {
        GeometryReader { area in
            // The guide draws it at 1440 wide; narrower windows close in on the two columns.
            let room = area.size.width - Tela.primeiraVez.largura - Tela.primeiraVez.cartaoLargura
            let side = max(
                Tela.primeiraVez.margem,
                min(Tela.primeiraVez.esquerda, (room - Tela.primeiraVez.margem) / 2))
            ScrollView {
                HStack(alignment: .top, spacing: 0) {
                    intro.padding(.leading, side)
                    Spacer(minLength: Tela.primeiraVez.margem)
                    card.padding(.trailing, side)
                }
                .padding(.vertical, max(Tela.primeiraVez.margem, (area.size.height - Tela.primeiraVez.alto) / 2))
            }
        }
        .background(Cor.superficie)
        .background(WindowDrag())
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 0) {
            Wordmark()
                .frame(height: Tela.primeiraVez.marca)
            Text("Ele lembra o que você leu\ne mostra o caminho até lá.")
                .font(Fonts.font(Tela.primeiraVez.lema, 400))
                .tracking(-Tela.primeiraVez.lema / 100)
                .padding(.top, Tela.primeiraVez.lemaTopo)
                .padding(.bottom, Tela.primeiraVez.lemaBase)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: Tela.primeiraVez.itemVao) {
                ForEach(features, id: \.1) { symbol, title, text in
                    HStack(spacing: Tela.primeiraVez.itemLado) {
                        Image(systemName: symbol)
                            .font(.system(size: Tela.lateral.ponto))
                            .frame(width: Tela.primeiraVez.itemCirculo, height: Tela.primeiraVez.itemCirculo)
                            .background(Cor.selecao, in: Circle())
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title).font(Fonts.font(Tela.primeiraVez.itemTitulo, 600))
                            Text(text)
                                .font(Fonts.font(Tela.primeiraVez.itemTexto, 400))
                                .foregroundStyle(Cor.apoio)
                        }
                    }
                }
            }
        }
        .fixedSize()
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Buscar na web")
                .font(Fonts.font(Tela.primeiraVez.cartaoTitulo, 650))
                .padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
            Text("Escolha um buscador. O searchbr, que roda neste Mac, fica no ⌘1.")
                .font(Fonts.font(Tela.primeiraVez.cartaoTexto, 400))
                .foregroundStyle(Cor.apoio)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, Tela.primeiraVez.botoesTopo)
            ForEach(SearchEngine.external, id: \.self) { option($0) }
            CapsuleButton(title: "Começar", filled: true, height: Tela.primeiraVez.botao, wide: true) {
                model.app.use(engine)
                model.app.welcome()
            }
            .padding(.top, Tela.primeiraVez.botoesTopo)
            .keyboardShortcut(.defaultAction)
            Button {
                DefaultBrowser.ask()
            } label: {
                Text("Usar como navegador padrão")
                    .font(Fonts.font(Tela.primeiraVez.cartaoTexto - 0.5, 600))
                    .frame(maxWidth: .infinity)
                    .frame(height: Tela.primeiraVez.botaoSimples)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
            Text("Nada do que você lê sai deste Mac.")
                .font(Fonts.font(Tela.primeiraVez.nota, 400))
                .foregroundStyle(Cor.apoio)
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
        }
        .padding(Tela.primeiraVez.cartaoRecuo)
        .frame(width: Tela.primeiraVez.cartaoLargura)
        .background(Cor.faixa, in: RoundedRectangle(cornerRadius: Tela.primeiraVez.cartaoCanto, style: .circular))
    }

    private func option(_ choice: SearchEngine) -> some View {
        let chosen = engine == choice
        return Button {
            engine = choice
        } label: {
            HStack(spacing: 14) {
                Image(systemName: chosen ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 17))
                    .accessibilityHidden(true)
                Text(choice.name).font(Fonts.font(Tela.primeiraVez.opcaoTexto, chosen ? 650 : 500))
                Spacer()
            }
            .padding(.horizontal, Tela.primeiraVez.opcaoRecuo)
            .frame(height: Tela.primeiraVez.opcao)
            .background {
                if chosen {
                    RoundedRectangle(cornerRadius: Tela.primeiraVez.opcaoCanto, style: .circular)
                        .fill(Cor.cartao)
                        .shadow(
                            color: .black.opacity(Tela.novaAbaTela.sombraOpacidade),
                            radius: Tela.novaAbaTela.sombraRaio, y: Tela.novaAbaTela.sombraY)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.bottom, 4)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
