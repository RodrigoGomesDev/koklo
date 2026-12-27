import KokloCore
import SwiftUI

struct NewTabView: View {
    let model: BrowserModel
    @Local private var knock = SecretKnock()
    /// Said for a moment after the hidden search is turned on or off.
    @Local private var said: String?

    var body: some View {
        GeometryReader { area in
            ScrollView {
                VStack(spacing: 0) {
                    Wordmark()
                        .frame(height: Tela.novaAbaTela.logoAltura)
                        .padding(.leading, Tela.novaAbaTela.logoRecuo)
                        .contentShape(Rectangle())
                        .onTapGesture { knocked() }
                    search.padding(.top, Tela.novaAbaTela.buscaTopo)
                    if let said {
                        Text(said)
                            .font(Tipo.detalhe.font)
                            .foregroundStyle(Cor.apoio)
                            .padding(.top, Tela.comando.base)
                    }
                    if !model.field.sections.isEmpty {
                        CommandRows(model: model, state: model.field, inBar: false)
                            .padding(.top, Tela.comando.base)
                    } else if model.isPrivate {
                        privateNote.padding(.top, Tela.novaAbaTela.sitesTopo)
                    } else {
                        kept
                    }
                }
                .frame(width: max(0, min(Tela.novaAbaTela.largura, area.size.width - 2 * Tela.novaAbaTela.margem)))
                .padding(.top, Tela.novaAbaTela.topo)
                .padding(.bottom, Tela.novaAbaTela.margem)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Cor.superficie)
    }

    /// Nothing on screen says it, on purpose: five clicks on the logo switch between the web engine and
    /// our own search.
    private func knocked() {
        guard model.app.searchbr != nil, knock.knock() else { return }
        model.app.useOwnSearch(!model.app.ownSearch)
        let text = model.app.ownSearch ? "Busca própria ligada" : "De volta ao \(model.app.engine.name)"
        said = text
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            if said == text { said = nil }
        }
    }

    private var search: some View {
        HStack(spacing: Tela.novaAbaTela.buscaVao) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: Tela.novaAbaTela.buscaPonto))
                .accessibilityHidden(true)
            // The Mac paints its own gray placeholder whatever color it is given, so this one is drawn here.
            ZStack(alignment: .leading) {
                if model.field.text.isEmpty {
                    Text(model.app.searchesOwn ? "Buscar no searchbr, abrir ou lembrar" : "Buscar, abrir ou lembrar")
                        .font(Tipo.buscaNovaAba.font)
                        .foregroundStyle(Cor.apoio)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                CommandField(
                    text: model.field.text, size: Tipo.buscaNovaAba.size,
                    label: "Endereço, busca, memória ou comando", focus: model.strip.activeID.hashValue,
                    change: { model.type($0, inBar: false) },
                    move: { model.moveSelection($0, inBar: false) },
                    submit: { model.choose(inBar: false, newTab: $0) },
                    cancel: { model.field = CommandState() },
                    shortcut: { model.searchNow(external: $0 == 2, inBar: false) })
            }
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

    private var privateNote: some View {
        VStack(spacing: Tela.painel.vazioTituloBase) {
            Text("Janela privada")
                .font(Fonts.font(Tela.painel.vazioTitulo, Tela.painel.vazioTituloPeso))
            Text("O que você abrir aqui não vai para a memória nem para o caminho.")
                .font(Fonts.font(Tela.painel.vazioTexto, 400))
                .foregroundStyle(Cor.apoio)
        }
    }

    @ViewBuilder private var kept: some View {
        let _ = model.app.changes
        let store = model.app.store
        let sites = store.topSites()
        let today = Calendar.current.startOfDay(for: Date())
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: today) ?? today
        let trails = PathBuilder.trails(excluding: nil, in: store.visits(from: yesterday, to: today)).prefix(3)

        if !sites.isEmpty {
            HStack(alignment: .top, spacing: 0) {
                ForEach(sites, id: \.url) { site in
                    SiteButton(icons: model.app.icons, url: site.url, name: site.name) { model.go(site.url) }
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, Tela.novaAbaTela.sitesTopo)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Seus sites")
        }
        if !trails.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Continuar de ontem")
                    .font(Fonts.font(Tela.novaAbaTela.continuarTitulo, Tipo.itemAtual.weight))
                    .foregroundStyle(Cor.apoio)
                    .padding(.bottom, Tela.novaAbaTela.continuarTituloBase)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(trails)) { trail in
                    ContinueRow(title: trail.title, pages: trail.pages) { model.go(trail.url) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, Tela.novaAbaTela.continuarTopo)
            .padding(.horizontal, Tela.novaAbaTela.continuarLado)
        }
    }
}

private struct SiteButton: View {
    let icons: SiteIcons
    let url: URL
    let name: String
    let action: () -> Void
    @Local private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: Tela.novaAbaTela.siteVao) {
                SiteCircle(
                    icons: icons, url: url, letter: Site.letter(url), side: Medida.circuloSite,
                    size: Tela.novaAbaTela.siteLetra, weight: Tela.novaAbaTela.siteLetraPeso,
                    fill: hover ? Cor.apertado : Cor.selecao)
                Text(name).font(Fonts.font(Tela.novaAbaTela.siteNome, Tipo.detalhe.weight)).lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hovering { hover = $0 }
        .help(url.absoluteString)
    }
}

private struct ContinueRow: View {
    let title: String
    let pages: Int
    let action: () -> Void
    @Local private var hover = false

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title).font(Fonts.font(Tela.novaAbaTela.continuarTexto, Tipo.detalhe.weight)).lineLimit(1)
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
