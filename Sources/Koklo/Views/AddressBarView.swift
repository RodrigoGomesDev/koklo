import KokloCore
import SwiftUI

struct AddressBarView: View {
    let model: BrowserModel
    /// Where the field is in the window, so the command bar can grow from it.
    let place: (CGRect) -> Void

    var body: some View {
        let page = model.activePage
        let url = model.strip.active.url
        GeometryReader { bar in
            // What is left for the field after the margins, the four buttons and the gaps around them.
            let room = bar.size.width - 2 * Tela.barra.recuo - 4 * Tela.barra.botao - 6 * Tela.barra.vao
            HStack(spacing: Tela.barra.vao) {
                button("chevron.left", "Voltar") { model.back() }.disabled(page?.canGoBack != true)
                button("chevron.right", "Avançar") { model.forward() }.disabled(page?.canGoForward != true)
                if page?.isLoading == true {
                    button("xmark", "Parar") { model.stop() }
                } else {
                    button("arrow.clockwise", "Recarregar") { model.reload() }.disabled(page == nil)
                }
                Spacer(minLength: 0)
                if let url {
                    AddressField(url: url) { model.openCommand() }
                        .frame(width: max(0, min(Medida.campo.larguraMaxima, room - Tela.barra.folgaCampo)))
                        .onGeometryChange(for: CGRect.self) {
                            $0.frame(in: .named("janela"))
                        } action: {
                            place($0)
                        }
                    Spacer(minLength: 0)
                    let marked = model.isFavorite
                    button(marked ? "star.fill" : "star", marked ? "Tirar dos favoritos" : "Favoritar") {
                        model.toggleFavorite()
                    }
                    .disabled(model.currentURL == nil)
                }
            }
            .padding(.horizontal, Tela.barra.recuo)
            .frame(maxHeight: .infinity)
        }
        .frame(height: Medida.barraEndereco)
    }

    private func button(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        RoundButton(
            symbol: symbol, label: label, side: Tela.barra.botao, pointSize: Tela.barra.ponto, action: action)
    }
}

private struct AddressField: View {
    let url: URL
    let open: () -> Void
    @Local private var hover = false

    var body: some View {
        let search = SearchEngine.search(in: url).flatMap { $0.engine == .searchbr ? $0 : nil }
        let address = Address(url)
        Button(action: open) {
            HStack(spacing: Tela.barra.campoVao) {
                if let search {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: Tela.barra.cadeadoPonto))
                        .accessibilityHidden(true)
                    Text(search.query).font(Tipo.endereco.font).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(search.engine.name)
                        .font(Fonts.font(Tipo.endereco.size, Tela.barra.pesoResto))
                        .foregroundStyle(Cor.apoio)
                } else {
                    if address.isSecure {
                        Image(systemName: "lock")
                            .font(.system(size: Tela.barra.cadeadoPonto))
                            .accessibilityLabel("Site seguro")
                    }
                    Text(text(address)).lineLimit(1).truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, Tela.barra.campoRecuo)
            .frame(height: Medida.campo.altura)
            .background(hover ? Cor.aoPassar : Cor.campo, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .hovering { hover = $0 }
        .accessibilityHint("Abre a barra de comando")
    }

    private func text(_ address: Address) -> AttributedString {
        var host = AttributedString(address.host)
        host.font = Tipo.endereco.font
        var rest = AttributedString(address.rest)
        rest.font = Fonts.font(Tipo.endereco.size, Tela.barra.pesoResto)
        rest.foregroundColor = Cor.apoio
        return host + rest
    }
}
