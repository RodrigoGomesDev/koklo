import SwiftUI

struct RootView: View {
    let model: BrowserModel
    /// Where the address field is, so the command bar grows from it.
    @Local private var field = CGRect.zero
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        GeometryReader { window in
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    SidebarView(model: model)
                    VStack(spacing: 0) {
                        TabStripView(model: model).frame(height: Medida.faixaAbas)
                        SurfaceView(
                            model: model, floating: window.size.width < Medida.painelFlutuaAbaixoDe,
                            place: { field = $0 })
                    }
                }
                ZStack(alignment: .topLeading) {
                    CommandBarView(model: model, field: field, window: window.size)
                        .transition(.scale(scale: 0.96, anchor: .top).combined(with: .opacity))
                }
                .animation(still ? nil : .easeOut(duration: Movimento.barraDeComando), value: model.command != nil)

                let _ = model.app.changes
                if !model.app.welcomed {
                    FirstRunView(model: model)
                }
            }
            .coordinateSpace(name: "janela")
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
    let place: (CGRect) -> Void
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(spacing: 0) {
            AddressBarView(model: model, place: place)
            ZStack(alignment: .topLeading) {
                content
                    .padding(.leading, floating ? 0 : model.panel?.width ?? 0)
                if let panel = model.panel {
                    self.panel(panel).transition(.move(edge: .leading))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .overlay(alignment: .bottom) {
                if let notice = model.notice {
                    Text(notice)
                        .font(Tipo.abaAtiva.font)
                        .padding(.horizontal, 18)
                        .frame(height: 36)
                        .background {
                            Capsule().fill(Cor.cartao)
                                .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
                        }
                        .padding(.bottom, 18)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .animation(still ? nil : .easeOut(duration: Movimento.painel), value: model.notice)
            .clipped()
            .animation(still ? nil : .easeOut(duration: Movimento.painel), value: model.panel)
        }
        .background(Cor.superficie)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: Tela.barra.canto, style: .circular))
    }

    @ViewBuilder private var content: some View {
        if model.strip.active.isNew {
            NewTabView(model: model)
        } else if let page = model.activePage {
            if let failure = page.failure {
                OfflineView(model: model, failure: failure)
            } else {
                PageView(page: page, rounded: model.panel != nil, arrivals: model.arrivals)
                    .overlay(alignment: .topTrailing) { FindBar(model: model) }
            }
        }
    }

    @ViewBuilder private func panel(_ panel: Panel) -> some View {
        let view = Group {
            switch panel {
            case .path: PathPanelView(model: model)
            case .memory: MemoryPanelView(model: model)
            case .ask: AskPanelView(model: model)
            case .favorites: FavoritesPanelView(model: model)
            case .downloads: DownloadsPanelView(model: model)
            case .settings: SettingsPanelView(model: model)
            }
        }
        if floating {
            view
                .clipShape(UnevenRoundedRectangle(topTrailingRadius: Tela.painel.cantoSolto, style: .circular))
                .shadow(
                    color: .black.opacity(Tela.painel.sombraOpacidade), radius: Tela.painel.sombraRaio,
                    x: Tela.painel.sombraX)
        } else {
            view
        }
    }
}
