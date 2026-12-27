import KokloCore
import SwiftUI

struct TabStripView: View {
    let model: BrowserModel

    var body: some View {
        GeometryReader { area in
            let plus = Tela.botaoNovaAba.lado + Tela.botaoNovaAba.margem + Tela.abas.vao
            let marker = model.isPrivate ? Tela.abas.marcaPrivada : 0
            let available = area.size.width - Tela.abas.esquerda - Tela.abas.direita - plus - marker
            let count = model.strip.tabs.count
            let width = TabLayout.width(
                count: count, available: available, gap: Tela.abas.vao,
                widest: Medida.aba.largura, narrowest: Medida.aba.larguraMinima)
            let scrolls = TabLayout.overflows(
                count: count, available: available, gap: Tela.abas.vao, narrowest: Medida.aba.larguraMinima)

            HStack(spacing: Tela.abas.vao) {
                if scrolls {
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) { tabs(width: width) }
                            .onAppear { follow(proxy) }
                            .onChange(of: model.strip.activeID) { follow(proxy) }
                            .onChange(of: count) { follow(proxy) }
                    }
                    .frame(width: max(0, available))
                } else {
                    tabs(width: width)
                }
                RoundButton(
                    symbol: "plus", label: "Nova aba", side: Tela.botaoNovaAba.lado,
                    pointSize: Tela.botaoNovaAba.ponto
                ) { model.newTab() }
                .padding(.leading, Tela.botaoNovaAba.margem)
                Spacer(minLength: 0)
                if model.isPrivate {
                    Text("Privada")
                        .font(Fonts.font(Tipo.detalhe.size, Tipo.abaAtiva.weight))
                        .padding(.horizontal, Tela.abas.recuoEsquerdo)
                        .frame(height: Tela.botaoNovaAba.lado)
                        .background(Cor.selecao, in: Capsule())
                        .accessibilityLabel("Janela privada")
                }
            }
            .padding(.leading, Tela.abas.esquerda)
            .padding(.trailing, model.isPrivate ? Tela.abas.direita : 0)
            .padding(.top, Tela.abas.topo)
        }
        .background(WindowDrag())
    }

    /// Keeps the active tab in sight. Again once a new tab has grown, since it has no place to scroll to before.
    private func follow(_ proxy: ScrollViewProxy) {
        proxy.scrollTo(model.strip.activeID)
        Task {
            try? await Task.sleep(for: .seconds(Movimento.abaNova * 1.5))
            proxy.scrollTo(model.strip.activeID)
        }
    }

    private func tabs(width: CGFloat) -> some View {
        let tabs = model.strip.tabs
        let active = model.strip.activeID
        return HStack(spacing: Tela.abas.vao) {
            ForEach(Array(tabs.enumerated()), id: \.element.id) { index, tab in
                // A hairline separates two resting tabs.
                let next = index + 1 < tabs.count ? tabs[index + 1].id : nil
                TabItem(
                    model: model, tab: tab, position: (index + 1, tabs.count), active: tab.id == active,
                    divider: tab.id != active && next != nil && next != active
                )
                .frame(width: width)
                .zIndex(tab.id == active ? 1 : 0)
                .id(tab.id)
                // Not from zero: AppKit cannot work with a view squeezed to nothing.
                .transition(.scale(scale: 0.02, anchor: .leading))
            }
        }
    }
}

private struct TabItem: View {
    let model: BrowserModel
    let tab: BrowserTab
    let position: (Int, Int)
    let active: Bool
    let divider: Bool
    @Local private var hover = false

    var body: some View {
        let page = model.loadedPage(tab.id)
        let loading = page?.isLoading == true
        HStack(spacing: Tela.abas.vaoInterno) {
            Button {
                model.select(tab.id)
            } label: {
                HStack(spacing: Tela.abas.vaoInterno) {
                    if loading {
                        SnailSpinner(progress: page?.progress, side: Tela.abas.icone)
                    } else if tab.isNew {
                        Snail(side: Tela.abas.icone)
                    } else {
                        SiteCircle(
                            icons: model.app.icons, url: tab.url, letter: tab.letter, side: Tela.abas.icone,
                            size: Tela.abas.letra)
                    }
                    Text(tab.title)
                        .font(active ? Tipo.abaAtiva.font : Tipo.abaParada.font)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(active ? .isSelected : [])
            .accessibilityLabel(
                "\(tab.title), aba \(position.0) de \(position.1)\(loading ? ", carregando" : "")")

            if active || hover {
                RoundButton(
                    symbol: "xmark", label: "Fechar aba", side: Tela.abas.fechar,
                    pointSize: Tela.abas.fecharPonto
                ) { model.close(tab.id) }
            }
        }
        .padding(.leading, Tela.abas.recuoEsquerdo)
        .padding(.trailing, Tela.abas.recuoDireito)
        .frame(height: Medida.aba.altura)
        .foregroundStyle(active ? Cor.texto : Cor.apoio)
        .background {
            if active {
                ActiveTabShape().fill(Cor.superficie)
            } else if hover {
                UnevenRoundedRectangle(topLeadingRadius: Medida.aba.canto, topTrailingRadius: Medida.aba.canto)
                    .fill(Cor.aoPassar)
            }
        }
        .overlay(alignment: .trailing) {
            if divider {
                Rectangle()
                    .fill(Cor.divisoria)
                    .frame(width: 1, height: Tela.abas.divisoriaAltura)
                    .offset(x: Tela.abas.vao - 1)
            }
        }
        .hovering { hover = $0 }
        .help(tab.title)
        .draggable(tab.id.uuidString) {
            Text(tab.title).font(Tipo.abaAtiva.font).padding(Tela.abas.recuoEsquerdo)
                .background(Cor.superficie, in: Capsule())
        }
        .dropDestination(for: String.self) { items, _ in
            guard let dragged = items.first.flatMap(UUID.init(uuidString:)) else { return false }
            model.move(dragged, to: tab.id)
            return true
        }
        .contextMenu {
            Button("Nova Aba") { model.newTab() }
            Button("Duplicar Aba") { if let url = tab.url { model.openInNewTab(url) } }.disabled(tab.url == nil)
            Divider()
            Button("Fechar Aba") { model.close(tab.id) }
        }
    }
}

/// Rounded on top, flaring out at the bottom so the tab runs into the address bar.
private nonisolated struct ActiveTabShape: Shape {
    func path(in r: CGRect) -> SwiftUI.Path {
        let corner = Medida.aba.canto
        let flare = Tela.abas.curva
        var path = SwiftUI.Path()
        path.move(to: CGPoint(x: r.minX - flare, y: r.maxY))
        path.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - flare), control: CGPoint(x: r.minX, y: r.maxY))
        path.addLine(to: CGPoint(x: r.minX, y: r.minY + corner))
        path.addArc(
            tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.minX + corner, y: r.minY),
            radius: corner)
        path.addLine(to: CGPoint(x: r.maxX - corner, y: r.minY))
        path.addArc(
            tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY + corner),
            radius: corner)
        path.addLine(to: CGPoint(x: r.maxX, y: r.maxY - flare))
        path.addQuadCurve(to: CGPoint(x: r.maxX + flare, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        path.closeSubpath()
        return path
    }
}
