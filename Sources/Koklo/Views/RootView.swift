import KokloCore
import SwiftUI

struct RootView: View {
    let model: BrowserModel
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        GeometryReader { window in
            let paint = Paint.shared
            let right = paint.look.side == .right
            let hidden = model.sidebarHidden
            let room = window.size.width - (hidden ? 0 : paint.sidebar)
            ZStack(alignment: right ? .topTrailing : .topLeading) {
                HStack(spacing: 0) {
                    if !hidden && !right { sidebar(window: window.size.width) }
                    SurfaceView(model: model, floating: room < Tela.lado.painelSolto)
                        .padding(.vertical, paint.margin)
                        .padding(.leading, right || hidden ? paint.margin : 0)
                        .padding(.trailing, !right || hidden ? paint.margin : 0)
                        .background(WindowDrag())
                    if !hidden && right { sidebar(window: window.size.width) }
                }
                if hidden { peek(right: right) }
                ZStack {
                    CommandBarView(model: model, window: window.size)
                        .transition(.scale(scale: 0.96, anchor: .top).combined(with: .opacity))
                }
                .frame(maxWidth: .infinity)
                .animation(still ? nil : .easeOut(duration: Movimento.barraDeComando), value: model.command != nil)

                let _ = model.app.changes
                if !model.app.welcomed {
                    FirstRunView(model: model)
                }
                if model.hidden { ShellView(model: model) }
            }
        }
        .background(Backdrop())
        .foregroundStyle(Cor.texto)
        .ignoresSafeArea()
        .onChange(of: model.sidebarShows) { (model.window as? BrowserWindow)?.placeTrafficLights() }
    }

    /// The sidebar, with an edge that can be pulled to make it wider or narrower.
    private func sidebar(window: CGFloat) -> some View {
        let right = Paint.shared.look.side == .right
        return SidebarView(model: model)
            .overlay(alignment: right ? .leading : .trailing) {
                Color.clear
                    .frame(width: 6)
                    .contentShape(Rectangle())
                    .pointerStyle(.columnResize)
                    .gesture(
                        DragGesture(minimumDistance: 1, coordinateSpace: .global).onChanged { value in
                            let wanted = right ? window - value.location.x : value.location.x
                            model.app.restyle {
                                $0.sidebar = min(Look.widths.upperBound, max(Look.widths.lowerBound, wanted.rounded()))
                            }
                        }
                    )
                    .accessibilityHidden(true)
            }
            .transition(.move(edge: right ? .trailing : .leading))
    }

    /// With the sidebar away, its edge of the window brings it back over the page while the mouse stays there.
    private func peek(right: Bool) -> some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: right ? 14 : 0, bottomLeadingRadius: right ? 14 : 0,
            bottomTrailingRadius: right ? 0 : 14, topTrailingRadius: right ? 0 : 14)
        return ZStack(alignment: right ? .trailing : .leading) {
            Color.clear
                .frame(width: max(6, Paint.shared.margin))
                .contentShape(Rectangle())
                .hovering { inside in if inside { show(true) } }
            if model.peeking {
                SidebarView(model: model)
                    .background(Backdrop())
                    .clipShape(shape)
                    .shadow(color: .black.opacity(0.35), radius: 18, x: right ? -6 : 6)
                    .hovering { inside in if !inside && !model.libraryOpen { show(false) } }
                    .transition(.move(edge: right ? .trailing : .leading))
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func show(_ peeking: Bool) {
        withAnimation(still ? nil : .snappy(duration: 0.22)) { model.peeking = peeking }
    }
}

/// The card with the page, the panel beside it and, in a split, two pages. The settings cover it all.
private struct SurfaceView: View {
    let model: BrowserModel
    /// On a narrow window the panel floats over the page instead of pushing it.
    let floating: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    /// With no frame around it, the page meets the window with square corners.
    private var corner: CGFloat { Paint.shared.margin == 0 ? 0 : Paint.shared.corner }

    var body: some View {
        // The panel opens beside the sidebar, whichever side that is.
        let right = Paint.shared.look.side == .right
        let room = model.panel.map { $0.width + max(4, Paint.shared.margin) } ?? 0
        ZStack(alignment: right ? .topTrailing : .topLeading) {
            panes
                .padding(right ? .trailing : .leading, floating ? 0 : room)
            if let panel = model.panel {
                self.panel(panel, right: right).transition(.move(edge: right ? .trailing : .leading))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .bottom) {
            // One at a time: what was just said goes first.
            if model.notice == nil, model.peek == nil, let page = model.activePage {
                if page.erasing {
                    EraserPill(page: page).padding(.bottom, 18)
                } else if page.writing {
                    NoteEditor(page: page).padding(.bottom, 18)
                } else if page.note != nil, !page.noteDismissed {
                    NotePill(page: page).padding(.bottom, 18)
                } else if page.news != nil {
                    NewsPill(page: page).padding(.bottom, 18)
                } else if page.resume != nil {
                    ResumePill(page: page).padding(.bottom, 18)
                }
            }
        }
        .overlay {
            ZStack { PeekView(model: model) }
                .animation(still ? nil : .snappy(duration: 0.22), value: model.peek != nil)
        }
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
        .clipShape(RoundedRectangle(cornerRadius: corner))
        .overlay {
            ZStack {
                if let page = model.central {
                    CentralView(model: model, page: page)
                        .framed(corner)
                        .transition(.opacity)
                }
            }
            .animation(still ? nil : .easeOut(duration: Movimento.painel), value: model.central != nil)
        }
    }

    /// One page, or two side by side. The places keep their views, so changing tabs does not rebuild them.
    private var panes: some View {
        let visible = model.strip.visible
        return HStack(spacing: max(4, Paint.shared.margin)) {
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
                NewTabView(model: model, chosen: Paint.shared.look.newTab, theme: Paint.shared.theme)
                    .framed(corner)
            } else if let page = model.loadedPage(id) {
                if let failure = page.failure {
                    OfflineView(model: model, failure: failure)
                        .framed(corner)
                } else {
                    PageView(
                        page: page, arrivals: model.arrivals[id, default: 0], marked: split && active,
                        pressed: split ? { if !active { model.select(id) } } : nil,
                        corner: corner, theme: Paint.shared.theme
                    )
                    .overlay(alignment: .topTrailing) { if active { FindBar(model: model) } }
                }
            }
        }
    }

    @ViewBuilder private func panel(_ panel: Panel, right: Bool) -> some View {
        let view = Group {
            switch panel {
            case .path: PathPanelView(model: model)
            case .memory: MemoryPanelView(model: model)
            case .ask: AskPanelView(model: model)
            case .favorites: FavoritesPanelView(model: model)
            case .downloads: DownloadsPanelView(model: model)
            case .archive: ArchivePanelView(model: model)
            case .weight: WeightPanelView(model: model)
            case .notes: NotesPanelView(model: model)
            case .spent: SpentPanelView(model: model)
            }
        }
        if floating {
            view
                .clipShape(
                    UnevenRoundedRectangle(
                        topLeadingRadius: right ? Tela.painel.cantoSolto : 0,
                        topTrailingRadius: right ? 0 : Tela.painel.cantoSolto, style: .circular)
                )
                .shadow(
                    color: .black.opacity(Tela.painel.sombraOpacidade), radius: Tela.painel.sombraRaio,
                    x: right ? -Tela.painel.sombraX : Tela.painel.sombraX)
        } else {
            view.framed(corner)
        }
    }
}

extension View {
    /// A card of the window: its corners and the line around it.
    func framed(_ corner: CGFloat) -> some View {
        clipShape(RoundedRectangle(cornerRadius: corner))
            .overlay {
                RoundedRectangle(cornerRadius: corner).strokeBorder(Cor.divisoria, lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}
