import KokloCore
import SwiftUI

struct NewTabView: View {
    @Bindable var model: BrowserModel
    @FocusState private var typing: Bool

    var body: some View {
        GeometryReader { area in
            ScrollView {
                VStack(spacing: 0) {
                    Wordmark()
                        .frame(height: Tela.novaAbaTela.logoAltura)
                        .padding(.leading, Tela.novaAbaTela.logoRecuo)
                    search.padding(.top, Tela.novaAbaTela.buscaTopo)
                    sites.padding(.top, Tela.novaAbaTela.sitesTopo)
                    yesterday
                        .padding(.top, Tela.novaAbaTela.continuarTopo)
                        .padding(.horizontal, Tela.novaAbaTela.continuarLado)
                }
                .frame(width: max(0, min(Tela.novaAbaTela.largura, area.size.width - 2 * Tela.novaAbaTela.margem)))
                .padding(.top, Tela.novaAbaTela.topo)
                .padding(.bottom, Tela.novaAbaTela.margem)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Cor.superficie)
        .onAppear { typing = true }
        .onChange(of: model.strip.activeID) { typing = true }
    }

    private var search: some View {
        HStack(spacing: Tela.novaAbaTela.buscaVao) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: Tela.novaAbaTela.buscaPonto))
                .accessibilityHidden(true)
            // The Mac paints its own gray placeholder whatever color it is given, so this one is drawn here.
            ZStack(alignment: .leading) {
                if model.draft.isEmpty {
                    Text("Buscar, abrir ou lembrar")
                        .foregroundStyle(Cor.apoio)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                TextField("", text: $model.draft)
                    .textFieldStyle(.plain)
                    .focused($typing)
                    .accessibilityLabel("Endereço, busca, memória ou comando")
            }
            .font(Tipo.buscaNovaAba.font)
        }
        .padding(.horizontal, Tela.novaAbaTela.buscaRecuo)
        .frame(height: Medida.buscaNovaAba.altura)
        .background {
            Capsule()
                .fill(Cor.cartao)
                .shadow(
                    color: .black.opacity(Tela.novaAbaTela.sombraOpacidade), radius: Tela.novaAbaTela.sombraRaio,
                    y: Tela.novaAbaTela.sombraY)
        }
    }

    private var sites: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Sample.sites, id: \.name) { site in
                SiteButton(letter: site.letter, name: site.name)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Seus sites")
    }

    private var yesterday: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Continuar de ontem")
                .font(Fonts.font(Tela.novaAbaTela.continuarTitulo, Tipo.itemAtual.weight))
                .foregroundStyle(Cor.apoio)
                .padding(.bottom, Tela.novaAbaTela.continuarTituloBase)
                .accessibilityAddTraits(.isHeader)
            ForEach(Sample.yesterday, id: \.title) { trail in
                ContinueRow(title: trail.title, pages: trail.pages)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SiteButton: View {
    let letter: String
    let name: String
    @Local private var hover = false

    var body: some View {
        Button {
        } label: {
            VStack(spacing: Tela.novaAbaTela.siteVao) {
                LetterCircle(
                    letter: letter, side: Medida.circuloSite, size: Tela.novaAbaTela.siteLetra,
                    weight: Tela.novaAbaTela.siteLetraPeso, fill: hover ? Cor.apertado : Cor.selecao)
                Text(name).font(Fonts.font(Tela.novaAbaTela.siteNome, Tipo.detalhe.weight)).lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hovering { hover = $0 }
    }
}

private struct ContinueRow: View {
    let title: String
    let pages: Int
    @Local private var hover = false

    var body: some View {
        Button {
        } label: {
            HStack {
                Text(title).font(Fonts.font(Tela.novaAbaTela.continuarTexto, Tipo.detalhe.weight))
                Spacer()
                Text(PathText.pages(pages))
                    .font(Fonts.font(Tela.novaAbaTela.continuarPaginas, Tipo.detalhe.weight))
                    .foregroundStyle(Cor.apoio)
            }
            .frame(height: Tela.novaAbaTela.continuarLinha)
            .background {
                if hover {
                    RoundedRectangle(cornerRadius: Medida.linha.canto, style: .circular)
                        .fill(Cor.aoPassar)
                        .padding(.horizontal, -Medida.linha.recuo)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hovering { hover = $0 }
    }
}
