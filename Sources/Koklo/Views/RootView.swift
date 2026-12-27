import SwiftUI

struct RootView: View {
    let model: BrowserModel
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        GeometryReader { window in
            let hidden = model.sidebarHidden
            let room = window.size.width - (hidden ? 0 : Tela.lado.largura)
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    if !hidden {
                        SidebarView(model: model).transition(.move(edge: .leading))
                    }
                    SurfaceView(model: model, floating: room < Tela.lado.painelSolto)
                        .padding([.top, .trailing, .bottom], Tela.lado.margem)
                        .padding(.leading, hidden ? Tela.lado.margem : 0)
                        .background(WindowDrag())
                }
                if hidden { peek }
                ZStack {
                    CommandBarView(model: model, window: window.size)
                        .transition(.scale(scale: 0.96, anchor: .top).combined(with: .opacity))
                }
                .animation(still ? nil : .easeOut(duration: Movimento.barraDeComando), value: model.command != nil)

                let _ = model.app.changes
                if !model.app.welcomed {
                    FirstRunView(model: model)
                }
            }
        }
        .background(Cor.faixa)
        .foregroundStyle(Cor.texto)
        .ignoresSafeArea()
        .onChange(of: model.sidebarShows) { (model.window as? BrowserWindow)?.placeTrafficLights() }
    }

    /// With the sidebar away, the left edge brings it back over the page while the mouse stays there.
    private var peek: some View {
        ZStack(alignment: .leading) {
            Color.clear
                .frame(width: Tela.lado.margem)
                .contentShape(Rectangle())
                .hovering { inside in if inside { show(true) } }
            if model.peeking {
                SidebarView(model: model)
                    .background(Cor.faixa)
                    .clipShape(UnevenRoundedRectangle(bottomTrailingRadius: 14, topTrailingRadius: 14))
                    .shadow(color: .black.opacity(0.35), radius: 18, x: 6)
                    .hovering { inside in if !inside { show(false) } }
                    .transition(.move(edge: .leading))
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func show(_ peeking: Bool) {
        withAnimation(still ? nil : .snappy(duration: 0.22)) { model.peeking = peeking }
    }
}

/// The card with the page, the panel beside it and, in a split, two pages.
private struct SurfaceView: View {
    let model: BrowserModel
    /// On a narrow window the panel floats over the page instead of pushing it.
    let floating: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack(alignment: .topLeading) {
            panes
                .padding(.leading, floating ? 0 : model.panel.map { $0.width + Tela.lado.margem } ?? 0)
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
        .animation(still ? nil : .easeOut(duration: Movimento.painel), value: model.panel)
        .clipShape(RoundedRectangle(cornerRadius: Tela.lado.canto))
    }

    /// One page, or two side by side. The places keep their views, so changing tabs does not rebuild them.
    private var panes: some View {
        let visible = model.strip.visible
        return HStack(spacing: Tela.lado.margem) {
            ForEach(Array(visible.enumerated()), id: \.offset) { _, id in
                pane(id, split: visible.count > 1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder private func pane(_ id: UUID, split: Bool) -> some View {
        let active = id == model.strip.activeID
        if let tab = model.strip[id] {
            if tab.isNew {
                NewTabView(model: model)
                    .clipShape(RoundedRectangle(cornerRadius: Tela.lado.canto))
            } else if let page = model.loadedPage(id) {
                if let failure = page.failure {
                    OfflineView(model: model, failure: failure)
                        .clipShape(RoundedRectangle(cornerRadius: Tela.lado.canto))
                } else {
                    PageView(
                        page: page, arrivals: model.arrivals[id, default: 0], marked: split && active,
                        pressed: split ? { if !active { model.select(id) } } : nil
                    )
                    .overlay(alignment: .topTrailing) { if active { FindBar(model: model) } }
                }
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
            case .archive: ArchivePanelView(model: model)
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
            view.clipShape(RoundedRectangle(cornerRadius: Tela.lado.canto))
        }
    }
}
