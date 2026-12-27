import KokloCore
import SwiftUI

/// The foot of the sidebar: everything that was kept on one side, the spaces in the middle and the settings on the
/// other.
struct SidebarFooter: View {
    let model: BrowserModel

    var body: some View {
        let pinned = Paint.shared.look.footer.compactMap(Panel.init(rawValue:))
        VStack(spacing: 6) {
            if !pinned.isEmpty {
                HStack(spacing: 2) {
                    ForEach(pinned, id: \.self) { panel in
                        RoundButton(
                            symbol: panel.symbol, label: panel.label, side: Tela.lado.rodape, pointSize: Tela.lado.ponto,
                            on: model.panel == panel && model.central == nil
                        ) { model.toggle(panel) }
                    }
                }
            }
            HStack(spacing: 4) {
                RoundButton(
                    symbol: "square.grid.2x2", label: "Rastro, memória e o resto", side: Tela.lado.rodape,
                    pointSize: Tela.lado.ponto,
                    on: model.central == nil && model.panel.map { !pinned.contains($0) } == true
                ) { model.libraryOpen.toggle() }
                .popover(
                    isPresented: Binding(get: { model.libraryOpen }, set: { model.libraryOpen = $0 }), arrowEdge: .top
                ) { Library(model: model) }

                spaces.frame(maxWidth: .infinity)

                RoundButton(
                    symbol: "gearshape", label: "Ajustes", side: Tela.lado.rodape, pointSize: Tela.lado.ponto,
                    on: model.central != nil
                ) { model.toggleCentral() }
            }
            .padding(.horizontal, Tela.lado.recuo)
        }
        .padding(.top, 8)
        .padding(.bottom, Tela.lado.recuo)
    }

    @ViewBuilder private var spaces: some View {
        if model.isPrivate {
            Text("Janela privada")
                .font(Fonts.font(12.5, 600))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(height: Tela.lado.espaco)
                .background(Cor.selecao, in: Capsule())
        } else {
            let dots = HStack(spacing: 4) {
                ForEach(model.spaces) { space in
                    SpaceDot(model: model, space: space)
                }
                RoundButton(symbol: "plus", label: "Novo espaço", side: Tela.lado.espaco, pointSize: 11) {
                    model.addSpace()
                }
                .foregroundStyle(Cor.apoio)
            }
            // With more spaces than fit, the row slides.
            ViewThatFits(in: .horizontal) {
                dots
                ScrollView(.horizontal, showsIndicators: false) { dots }
            }
        }
    }
}

/// The panels, each with its name.
struct Library: View {
    let model: BrowserModel
    private let columns = Array(repeating: GridItem(.fixed(84), spacing: 6), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(Panel.allCases, id: \.self) { panel in
                LibraryButton(panel: panel, on: model.panel == panel && model.central == nil) { model.toggle(panel) }
            }
        }
        .padding(10)
        .foregroundStyle(Cor.texto)
        .background(Cor.superficie)
    }
}

private struct LibraryButton: View {
    let panel: Panel
    let on: Bool
    let action: () -> Void
    @Local private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: panel.symbol).font(.system(size: 17)).accessibilityHidden(true)
                Text(panel.label).font(Fonts.font(12, on ? 650 : 500)).lineLimit(1)
            }
            .foregroundStyle(on ? Cor.sobreAtivo : Cor.texto)
            .frame(width: 84, height: 62)
            .background(
                on ? Cor.ativo : hover ? Cor.selecao : Cor.cartao,
                in: RoundedRectangle(cornerRadius: Paint.shared.rowCorner + 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hovering { hover = $0 }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct SpaceDot: View {
    let model: BrowserModel
    let space: Space
    @Local private var hover = false

    var body: some View {
        let current = space.id == model.space
        Button {
            model.show(space: space.id)
        } label: {
            Image(systemName: space.symbol)
                .font(.system(size: 12.5))
                .foregroundStyle(current ? Cor.texto : Cor.apoio)
                .opacity(current || hover ? 1 : 0.65)
                .frame(width: Tela.lado.espaco, height: Tela.lado.espaco)
                .background(
                    current ? AnyShapeStyle(Chosen()) : AnyShapeStyle(hover ? Cor.aoPassar : .clear), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .hovering { hover = $0 }
        .help(space.name)
        .accessibilityLabel("Espaço \(space.name)")
        .accessibilityAddTraits(current ? .isSelected : [])
        .contextMenu { SpaceMenu(model: model, space: space) }
        .takes(.inside) { dragged in
            switch dragged {
            case .tab(let id): model.send(id, to: space.id)
            case .pin(let id): model.move(pin: id, to: space.id)
            }
        }
    }
}
