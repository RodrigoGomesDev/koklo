import SwiftUI

struct RootView: View {
    let model: BrowserModel

    var body: some View {
        GeometryReader { window in
            HStack(spacing: 0) {
                SidebarView(model: model)
                VStack(spacing: 0) {
                    TabStripView(model: model).frame(height: Medida.faixaAbas)
                    SurfaceView(model: model, floating: window.size.width < Medida.painelFlutuaAbaixoDe)
                }
            }
        }
        .background(Cor.faixa)
        .foregroundStyle(Cor.texto)
        .ignoresSafeArea()
    }
}

/// The address bar and what is under it: the panel and the page.
private struct SurfaceView: View {
    let model: BrowserModel
    /// On a narrow window the panel floats over the page instead of pushing it.
    let floating: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(spacing: 0) {
            AddressBarView(model: model)
            ZStack(alignment: .topLeading) {
                content
                    .padding(.leading, model.pathOpen && !floating ? Medida.painel : 0)
                if model.pathOpen {
                    panel.transition(.move(edge: .leading))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
            .animation(still ? nil : .easeOut(duration: Movimento.painel), value: model.pathOpen)
        }
        .background(Cor.superficie)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: Tela.barra.canto, style: .circular))
    }

    @ViewBuilder private var content: some View {
        if model.strip.active.isNew {
            NewTabView(model: model)
        } else {
            PageView(html: Sample.page(for: model.strip.active), rounded: model.pathOpen)
        }
    }

    @ViewBuilder private var panel: some View {
        if floating {
            PathPanelView(model: model)
                .clipShape(UnevenRoundedRectangle(topTrailingRadius: Tela.painel.cantoSolto, style: .circular))
                .shadow(
                    color: .black.opacity(Tela.painel.sombraOpacidade), radius: Tela.painel.sombraRaio,
                    x: Tela.painel.sombraX)
        } else {
            PathPanelView(model: model)
        }
    }
}
