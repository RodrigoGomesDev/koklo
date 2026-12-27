import KokloCore
import SwiftUI

/// The left side of the window: where you are, what you keep and the tabs of today.
struct SidebarView: View {
    let model: BrowserModel
    @Environment(\.accessibilityReduceMotion) private var still
    /// How far the lists are from their place while a change of space slides them in.
    @Local private var shift: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            SidebarHeader(model: model)
            AddressPill(model: model).padding(.horizontal, Tela.lado.recuo)
            if !model.isPrivate { Tiles(model: model).padding(.top, Tela.lado.recuo) }
            SpaceLists(model: model)
                .offset(x: shift)
                .opacity(1 - Double(abs(shift) / Tela.lado.deslize) * 0.7)
                .clipped()
                .padding(.top, 6)
            LiveStack(model: model)
            SidebarFooter(model: model)
        }
        .frame(width: Tela.lado.largura)
        .background(WindowDrag())
        .onChange(of: model.space) {
            guard !still else { return }
            shift = CGFloat(model.spaceStep) * Tela.lado.deslize
            withAnimation(.snappy(duration: 0.3)) { shift = 0 }
        }
    }
}

/// The fill of what is chosen in the sidebar. In the light the guide's selection color all but disappears on the
/// sidebar's ground, so there the card color lifts it.
private struct Chosen: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.colorScheme == .dark ? Cor.selecao : Cor.cartao
    }
}

// MARK: - Dragging

/// A tab or a pin being dragged, and the text that carries it. It has a space in it, so that a page it is
/// dropped on never takes it for an address.
enum Dragged {
    case tab(UUID), pin(Int64)

    var text: String {
        switch self {
        case .tab(let id): "koklo-tab \(id.uuidString)"
        case .pin(let id): "koklo-pin \(id)"
        }
    }

    init?(_ text: String) {
        let parts = text.split(separator: " ", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        switch parts[0] {
        case "koklo-tab":
            guard let id = UUID(uuidString: parts[1]) else { return nil }
            self = .tab(id)
        case "koklo-pin":
            guard let id = Int64(parts[1]) else { return nil }
            self = .pin(id)
        default: return nil
        }
    }
}

/// Where a tab or a pin may be let go. A line shows where it will land, or a ground that it goes inside.
private struct DropSpot: ViewModifier {
    enum Mark { case above, inside }
    let mark: Mark
    let action: (Dragged) -> Void
    @Local private var targeted = false

    func body(content: Content) -> some View {
        content
            .background {
                if targeted && mark == .inside {
                    RoundedRectangle(cornerRadius: Tela.lado.linhaCanto).fill(Cor.apertado)
                }
            }
            .overlay(alignment: .top) {
                if targeted && mark == .above {
                    Capsule().fill(Cor.foco).frame(height: 2).padding(.horizontal, 6).offset(y: -1.5)
                }
            }
            .dropDestination(for: String.self) { items, _ in
                guard let dragged = items.first.flatMap(Dragged.init) else { return false }
                action(dragged)
                return true
            } isTargeted: {
                targeted = $0
            }
    }
}

extension View {
    fileprivate func takes(_ mark: DropSpot.Mark = .above, _ action: @escaping (Dragged) -> Void) -> some View {
        modifier(DropSpot(mark: mark, action: action))
    }
}

// MARK: - Top

/// Room for the window buttons, then what moves through the pages.
private struct SidebarHeader: View {
    let model: BrowserModel

    var body: some View {
        let page = model.activePage
        HStack(spacing: 2) {
            Spacer().frame(width: Tela.lado.semaforo)
            button("sidebar.left", "Ocultar a barra lateral") { model.toggleSidebar() }
            Spacer(minLength: 0)
            button("chevron.left", "Voltar") { model.back() }.disabled(page?.canGoBack != true)
            button("chevron.right", "Avançar") { model.forward() }.disabled(page?.canGoForward != true)
            if page?.isLoading == true {
                button("xmark", "Parar") { model.stop() }
            } else {
                button("arrow.clockwise", "Recarregar") { model.reload() }.disabled(page == nil)
            }
        }
        .padding(.trailing, 6)
        .frame(height: Medida.faixaAbas)
    }

    private func button(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        RoundButton(symbol: symbol, label: label, side: Tela.lado.botao, pointSize: Tela.lado.ponto, action: action)
    }
}

/// The address of the page on screen. A click opens the command bar.
private struct AddressPill: View {
    let model: BrowserModel
    @Local private var hover = false

    var body: some View {
        let page = model.activePage
        let url = model.strip.active.url
        HStack(spacing: 4) {
            Button {
                model.openCommand()
            } label: {
                HStack(spacing: 8) {
                    if let url {
                        label(url)
                    } else {
                        Image(systemName: "magnifyingglass").font(.system(size: 12)).accessibilityHidden(true)
                        Text("Buscar ou abrir").font(Tipo.abaParada.font).foregroundStyle(Cor.apoio)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(url.map { "Endereço: \($0.absoluteString)" } ?? "Buscar ou abrir")
            .accessibilityHint("Abre a barra de comando")
            if model.currentURL != nil {
                let marked = model.isFavorite
                RoundButton(
                    symbol: marked ? "star.fill" : "star", label: marked ? "Tirar dos favoritos" : "Favoritar",
                    side: 26, pointSize: 12
                ) { model.toggleFavorite() }
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 5)
        .frame(height: Tela.lado.campo)
        .background(hover ? Cor.aoPassar : Cor.superficie)
        .overlay(alignment: .bottomLeading) {
            if let page, page.isLoading {
                GeometryReader { area in
                    Capsule().fill(Cor.foco)
                        .frame(width: area.size.width * max(0.08, page.progress), height: 2)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .animation(.easeOut(duration: 0.3), value: page.progress)
                }
                .accessibilityHidden(true)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Tela.lado.canto))
        .hovering { hover = $0 }
    }

    @ViewBuilder private func label(_ url: URL) -> some View {
        if let search = SearchEngine.search(in: url), search.engine == .searchbr {
            Image(systemName: "magnifyingglass").font(.system(size: 12)).accessibilityHidden(true)
            Text(search.query).font(Tipo.abaAtiva.font).lineLimit(1)
        } else {
            let address = Address(url)
            if address.isSecure {
                Image(systemName: "lock").font(.system(size: 11)).accessibilityLabel("Site seguro")
            }
            Text(address.host).font(Tipo.abaAtiva.font).lineLimit(1).truncationMode(.middle)
        }
    }
}

// MARK: - Tiles

/// What is kept at the top, the same in every space.
private struct Tiles: View {
    let model: BrowserModel

    var body: some View {
        let tiles = model.tiles
        Group {
            if tiles.isEmpty {
                Text("Arraste para cá o que você mais usa")
                    .font(Fonts.font(12.5, 500))
                    .foregroundStyle(Cor.apoio)
                    .frame(maxWidth: .infinity)
                    .frame(height: Tela.lado.azulejo)
                    .overlay {
                        RoundedRectangle(cornerRadius: Tela.lado.canto)
                            .strokeBorder(Cor.divisoria, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    }
            } else {
                let columns = Array(
                    repeating: GridItem(.flexible(), spacing: Tela.lado.azulejoVao), count: max(3, min(4, tiles.count)))
                LazyVGrid(columns: columns, spacing: Tela.lado.azulejoVao) {
                    ForEach(tiles) { pin in
                        Tile(model: model, pin: pin)
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                }
            }
        }
        .contentShape(Rectangle())
        .takes(.inside) { dragged in
            switch dragged {
            case .tab(let id): model.keep(id, in: nil)
            case .pin(let id): model.move(pin: id, to: nil)
            }
        }
        .padding(.horizontal, Tela.lado.recuo)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Fixados no topo")
    }
}

private struct Tile: View {
    let model: BrowserModel
    let pin: Pin
    @Local private var hover = false

    var body: some View {
        let tab = model.tab(showing: pin.id)
        let active = tab != nil && tab?.id == model.strip.activeID
        let name = Unread.without(pin.title.isEmpty ? PathText.siteName(pin.url.map(Site.name) ?? "") : pin.title)
        let unread = model.unread(pin: pin.id)
        Button {
            model.open(pin)
        } label: {
            SiteCircle(
                icons: model.app.icons, url: pin.url, letter: pin.url.map(Site.letter) ?? "",
                side: Tela.lado.azulejoIcone, size: 14
            )
            .frame(maxWidth: .infinity)
            .frame(height: Tela.lado.azulejo)
            .background(
                hover ? AnyShapeStyle(Cor.aoPassar) : tab != nil ? AnyShapeStyle(Chosen()) : AnyShapeStyle(Cor.superficie),
                in: RoundedRectangle(cornerRadius: Tela.lado.canto)
            )
            .overlay {
                if active {
                    RoundedRectangle(cornerRadius: Tela.lado.canto).strokeBorder(Cor.apoio, lineWidth: 1.5)
                }
            }
            .overlay(alignment: .topTrailing) {
                if let unread { Badge(count: unread).offset(x: 3, y: -3).transition(.scale) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hovering { hover = $0 }
        .help(name)
        .accessibilityLabel(unread.map { "\(name), \($0) não lidos" } ?? name)
        .accessibilityAddTraits(active ? .isSelected : [])
        .draggable(Dragged.pin(pin.id).text)
        .takes { dragged in
            switch dragged {
            case .tab(let id): model.keep(id, in: nil, before: pin.id)
            case .pin(let id): model.move(pin: id, to: nil, before: pin.id)
            }
        }
        .contextMenu {
            if let tab {
                if tab.url != pin.url { Button("Voltar ao Endereço Fixado") { model.goHome(pin) } }
                Button("Fechar Aba") { model.close(tab.id) }
                Divider()
            }
            Button("Tirar do Topo") { model.unpin(pin.id) }
        }
    }
}

// MARK: - The lists of a space

private struct SpaceLists: View {
    let model: BrowserModel

    var body: some View {
        let pins = model.pins
        let today = model.today
        let islands = model.islands
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 2) {
                    if !model.isPrivate {
                        SpaceHeader(model: model)
                        ForEach(pins.filter { $0.folder == nil }) { pin in
                            if pin.isFolder {
                                FolderRow(model: model, folder: pin)
                                if pin.open {
                                    ForEach(pins.filter { $0.folder == pin.id }) { inner in
                                        PinRow(model: model, pin: inner, indent: 16)
                                            .transition(.move(edge: .top).combined(with: .opacity))
                                    }
                                }
                            } else {
                                PinRow(model: model, pin: pin)
                                    .transition(.move(edge: .leading).combined(with: .opacity))
                            }
                        }
                        separator(today)
                    }
                    newTab(today)
                    ForEach(groups(today, islands)) { group in
                        if let island = group.island {
                            IslandGroup(model: model, island: island, tabs: group.tabs)
                        } else {
                            ForEach(group.tabs) { row($0) }
                        }
                    }
                    // The empty end of the list takes what is dropped on it.
                    Color.clear.frame(height: 48)
                        .contentShape(Rectangle())
                        .takes { dragged in
                            switch dragged {
                            case .tab(let id): model.move(id, before: nil)
                            case .pin(let id): model.unpin(id, before: nil)
                            }
                        }
                }
                .padding(.horizontal, Tela.lado.recuo)
            }
            .onChange(of: model.strip.activeID) { proxy.scrollTo(model.strip.activeID) }
        }
    }

    private func row(_ tab: BrowserTab) -> some View {
        TabRow(model: model, tab: tab)
            .id(tab.id)
            .transition(.move(edge: .leading).combined(with: .opacity))
    }

    /// Neighbouring tabs of an island stay together.
    private struct Group: Identifiable {
        var island: Island?
        var tabs: [BrowserTab]
        var id: String { island.map { "ilha \($0.id)" } ?? tabs.first?.id.uuidString ?? "" }
    }

    private func groups(_ today: [BrowserTab], _ islands: [Island]) -> [Group] {
        var result: [Group] = []
        for tab in today {
            let island = islands.first { $0.tabs.contains(tab.id) }
            if let island, result.last?.island?.id == island.id {
                result[result.count - 1].tabs.append(tab)
            } else {
                result.append(Group(island: island, tabs: [tab]))
            }
        }
        return result
    }

    /// Between what is kept and what is from today.
    private func separator(_ today: [BrowserTab]) -> some View {
        HStack(spacing: 8) {
            Rectangle().fill(Cor.divisoria).frame(height: 1)
            if !today.isEmpty {
                QuietButton(title: "Limpar", size: 12.5) { model.clearToday() }
                    .help("Guardar em Arquivadas todas as abas de hoje")
            }
        }
        .padding(.horizontal, 4)
        .frame(height: 24)
        .contentShape(Rectangle())
        .takes { dragged in
            switch dragged {
            case .tab(let id): model.keep(id, in: model.space)
            case .pin(let id): model.move(pin: id, to: model.space)
            }
        }
    }

    private func newTab(_ today: [BrowserTab]) -> some View {
        SideRow(title: "Nova aba", help: "Nova aba", active: model.strip.active.isNew, dim: true) {
            Image(systemName: "plus").font(.system(size: 13))
        } action: {
            model.summon()
        }
        .takes { dragged in
            switch dragged {
            case .tab(let id): model.move(id, before: today.first?.id)
            case .pin(let id): model.unpin(id, before: today.first?.id)
            }
        }
    }
}

private struct SpaceHeader: View {
    let model: BrowserModel
    @Local private var hover = false

    var body: some View {
        if let space = model.spaces.first(where: { $0.id == model.space }) {
            HStack(spacing: 8) {
                Image(systemName: space.symbol).font(.system(size: 12)).frame(width: Tela.lado.icone)
                    .accessibilityHidden(true)
                if model.renaming == .space(space.id) {
                    RenameField(model: model, what: .space(space.id), initial: space.name)
                } else {
                    Text(space.name).font(Fonts.font(Tela.lado.secao, 650)).lineLimit(1)
                }
                Spacer(minLength: 0)
                Menu {
                    SpaceMenu(model: model, space: space)
                } label: {
                    Image(systemName: "ellipsis")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .opacity(hover ? 1 : 0)
                .accessibilityLabel("Opções do espaço")
            }
            .foregroundStyle(Cor.apoio)
            .padding(.leading, 10)
            .padding(.trailing, 6)
            .frame(height: 30)
            .contentShape(Rectangle())
            .hovering { hover = $0 }
            .simultaneousGesture(TapGesture(count: 2).onEnded { model.renaming = .space(space.id) })
            .contextMenu { SpaceMenu(model: model, space: space) }
            .takes { dragged in
                switch dragged {
                case .tab(let id): model.keep(id, in: model.space, before: model.pins.first?.id)
                case .pin(let id): model.move(pin: id, to: model.space, before: model.pins.first?.id)
                }
            }
        }
    }
}

private struct SpaceMenu: View {
    let model: BrowserModel
    let space: Space

    var body: some View {
        Button("Renomear Espaço") { model.renaming = .space(space.id) }
        Menu("Ícone") {
            ForEach(Space.symbols, id: \.self) { symbol in
                Button {
                    model.wear(symbol, space: space.id)
                } label: {
                    Label(Self.names[symbol] ?? symbol, systemImage: symbol)
                }
            }
        }
        Button("Nova Pasta") { model.addFolder() }.disabled(space.id != model.space)
        Button("Novo Espaço") { model.addSpace() }
        if model.spaces.count > 1 {
            Divider()
            Button("Excluir Espaço", role: .destructive) { confirmRemoval() }
        }
    }

    private static let names = [
        "house": "Casa", "briefcase": "Trabalho", "book": "Livro", "graduationcap": "Estudo",
        "hammer": "Oficina", "paintbrush": "Arte", "gamecontroller": "Jogo", "music.note": "Música",
        "leaf": "Folha", "airplane": "Viagem", "cart": "Compras", "heart": "Coração",
    ]

    private func confirmRemoval() {
        let alert = NSAlert()
        alert.messageText = "Excluir o espaço \(space.name)?"
        alert.informativeText = "As abas, os fixados e o arquivo dele são apagados."
        alert.addButton(withTitle: "Excluir")
        alert.addButton(withTitle: "Cancelar")
        if alert.runModal() == .alertFirstButtonReturn { model.removeSpace(space.id) }
    }
}

private struct FolderRow: View {
    let model: BrowserModel
    let folder: Pin

    var body: some View {
        SideRow(
            title: folder.title, help: folder.title,
            renaming: model.renaming == .pin(folder.id) ? .pin(folder.id) : nil, model: model
        ) {
            Image(systemName: folder.open ? "folder" : "folder.fill").font(.system(size: 13))
        } action: {
            model.open(folder)
        } rename: {
            model.renaming = .pin(folder.id)
        }
        .accessibilityValue(folder.open ? "aberta" : "fechada")
        .draggable(Dragged.pin(folder.id).text)
        .takes(.inside) { dragged in
            switch dragged {
            case .tab(let id): model.keep(id, in: model.space, folder: folder.id)
            case .pin(let id):
                // A folder does not go inside another: it takes the place before it.
                if model.pins.first(where: { $0.id == id })?.isFolder == true {
                    model.move(pin: id, to: model.space, before: folder.id)
                } else {
                    model.move(pin: id, to: model.space, folder: folder.id)
                }
            }
        }
        .contextMenu {
            Button("Renomear") { model.renaming = .pin(folder.id) }
            Button("Desfazer a Pasta") { model.unpin(folder.id) }
        }
    }
}

private struct PinRow: View {
    let model: BrowserModel
    let pin: Pin
    var indent: CGFloat = 0

    var body: some View {
        let tab = model.tab(showing: pin.id)
        let loading = tab.flatMap { model.loadedPage($0.id)?.isLoading } == true
        let progress = tab.flatMap { model.loadedPage($0.id)?.progress }
        let title = Unread.without(pin.title.isEmpty ? PathText.siteName(pin.url.map(Site.name) ?? "") : pin.title)
        let unread = model.unread(pin: pin.id)
        SideRow(
            title: title, help: pin.url?.absoluteString ?? title,
            active: tab != nil && tab?.id == model.strip.activeID,
            paired: tab.map { model.strip.visible.contains($0.id) } == true,
            dim: tab == nil, indent: indent,
            note: unread.map { ", \($0) não lidos" } ?? "",
            mark: tab.flatMap { model.sounds[$0.id] }?.playing == true ? "speaker.wave.2.fill" : nil,
            badge: unread,
            trailing: tab.map { tab in ("xmark", "Fechar aba", { model.close(tab.id) }) },
            renaming: model.renaming == .pin(pin.id) ? .pin(pin.id) : nil, model: model
        ) {
            if loading {
                SnailSpinner(progress: progress, side: Tela.lado.icone)
            } else {
                SiteCircle(
                    icons: model.app.icons, url: pin.url, letter: pin.url.map(Site.letter) ?? "",
                    side: Tela.lado.icone, size: Tela.lado.letra)
            }
        } action: {
            model.open(pin)
        } rename: {
            model.renaming = .pin(pin.id)
        }
        .draggable(Dragged.pin(pin.id).text)
        .takes { dragged in
            switch dragged {
            case .tab(let id): model.keep(id, in: model.space, folder: pin.folder, before: pin.id)
            case .pin(let id): model.move(pin: id, to: model.space, folder: pin.folder, before: pin.id)
            }
        }
        .contextMenu {
            if let tab {
                SplitMenu(model: model, tab: tab)
                if tab.url != pin.url { Button("Voltar ao Endereço Fixado") { model.goHome(pin) } }
                Button("Fechar Aba") { model.close(tab.id) }
                Divider()
            }
            Button("Renomear") { model.renaming = .pin(pin.id) }
            if model.spaces.count > 1 {
                Menu("Mover para") {
                    ForEach(model.spaces.filter { $0.id != model.space }) { space in
                        Button(space.name) { model.move(pin: pin.id, to: space.id) }
                    }
                }
            }
            Button("Desafixar") { model.unpin(pin.id) }
        }
    }
}

private struct SplitMenu: View {
    let model: BrowserModel
    let tab: BrowserTab

    var body: some View {
        if model.strip.pair.contains(tab.id) {
            Button("Desfazer a Divisão") { model.endSplit() }
        } else {
            Button("Abrir ao Lado") { model.openBeside(tab.id) }
                .disabled(tab.id == model.strip.activeID || model.strip.active.isNew || tab.isNew)
        }
    }
}

private struct TabRow: View {
    let model: BrowserModel
    let tab: BrowserTab

    var body: some View {
        // Only plain values go into the row: a view that keeps the page would not let a sleeping tab go.
        let loading = model.loadedPage(tab.id)?.isLoading == true
        let progress = model.loadedPage(tab.id)?.progress
        let loaded = model.loadedPage(tab.id) != nil
        let asleep = model.asleep[tab.id] != nil
        let active = tab.id == model.strip.activeID
        let paired = model.strip.pair.contains(tab.id)
        SideRow(
            title: tab.label, help: asleep ? "\(tab.label) (dormindo)" : tab.label, active: active,
            paired: paired, dim: false, faded: asleep,
            note: "\(loading ? ", carregando" : "")\(asleep ? ", dormindo" : "")\(paired ? ", tela dividida" : "")",
            mark: model.sounds[tab.id]?.playing == true
                ? "speaker.wave.2.fill" : paired ? "rectangle.split.2x1" : nil,
            trailing: ("xmark", "Fechar aba", { model.close(tab.id) }),
            renaming: model.renaming == .tab(tab.id) ? .tab(tab.id) : nil, model: model
        ) {
            if loading {
                SnailSpinner(progress: progress, side: Tela.lado.icone)
            } else {
                SiteCircle(
                    icons: model.app.icons, url: tab.url, letter: tab.letter, side: Tela.lado.icone,
                    size: Tela.lado.letra)
            }
        } action: {
            model.select(tab.id)
        } rename: {
            model.renaming = .tab(tab.id)
        }
        .draggable(Dragged.tab(tab.id).text)
        .takes { dragged in
            switch dragged {
            case .tab(let id): model.move(id, before: tab.id)
            case .pin(let id): model.unpin(id, before: tab.id)
            }
        }
        .contextMenu {
            let kept = ["http", "https"].contains(tab.url?.scheme ?? "")
            if !model.isPrivate {
                Button("Fixar") { model.keep(tab.id, in: model.space) }.disabled(!kept)
                Button("Fixar no Topo") { model.keep(tab.id, in: nil) }.disabled(!kept)
            }
            SplitMenu(model: model, tab: tab)
            Button("Renomear") { model.renaming = .tab(tab.id) }
            Button("Duplicar Aba") { if let url = tab.url { model.openInNewTab(url) } }.disabled(tab.url == nil)
            if model.spaces.count > 1 {
                Menu("Mover para") {
                    ForEach(model.spaces.filter { $0.id != model.space }) { space in
                        Button(space.name) { model.send(tab.id, to: space.id) }
                    }
                }
            }
            Button("Deixar para Depois") { model.keepForLater([tab.id]) }.disabled(!kept)
            if loaded {
                Toggle(
                    "Manter Acordada",
                    isOn: Binding(
                        get: { model.loadedPage(tab.id)?.keptAwake == true },
                        set: { model.loadedPage(tab.id)?.keptAwake = $0 }))
            }
            Divider()
            Button("Fechar Aba") { model.close(tab.id) }
        }
    }
}

/// The tabs that grew from one search, together under what was searched.
private struct IslandGroup: View {
    let model: BrowserModel
    let island: Island
    let tabs: [BrowserTab]
    @Local private var open = false

    var body: some View {
        VStack(spacing: 2) {
            Button {
                open.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 10)).accessibilityHidden(true)
                    Text(Islands.name(island.query)).font(Fonts.font(11.5, 650)).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Cor.apoio)
                .padding(.horizontal, 10)
                .frame(height: 22)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(island.query)
            .accessibilityLabel("Ilha \(island.query), \(island.tabs.count) abas")
            .popover(isPresented: Binding(get: { open }, set: { open = $0 }), arrowEdge: .trailing) { card }
            ForEach(tabs) { tab in
                TabRow(model: model, tab: tab)
                    .id(tab.id)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .background(Cor.apertado.opacity(0.28))
        .overlay(alignment: .leading) { Rectangle().fill(Cor.foco).frame(width: 2) }
        .clipShape(RoundedRectangle(cornerRadius: Tela.lado.linhaCanto))
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(island.query).font(Fonts.font(14, 650)).lineLimit(2)
            Text("\(PathText.pages(island.tabs.count)), desde \(PathText.clock(island.startedAt, calendar: .current))")
                .font(Tipo.detalhe.font)
                .foregroundStyle(Cor.apoio)
                .padding(.top, 2)
                .padding(.bottom, 12)
            HStack(spacing: 8) {
                CapsuleButton(title: "Guardar para depois", height: 30) {
                    open = false
                    model.keepForLater(island.tabs)
                }
                CapsuleButton(title: "Fechar ilha", height: 30) {
                    open = false
                    model.closeIsland(island)
                }
            }
        }
        .padding(14)
        .foregroundStyle(Cor.texto)
        .background(Cor.superficie)
    }
}

// MARK: - A row

/// One line of the sidebar: an icon, a name and, with the mouse over it, what can be done.
private struct SideRow<Icon: View>: View {
    let title: String
    let help: String
    var active = false
    /// Its page is on screen beside the active one.
    var paired = false
    /// Kept but not open.
    var dim = false
    /// Asleep.
    var faded = false
    var indent: CGFloat = 0
    /// Added to the name for VoiceOver.
    var note = ""
    var mark: String?
    var badge: Int?
    var trailing: (symbol: String, label: String, action: () -> Void)?
    var renaming: Renaming?
    var model: BrowserModel?
    @ViewBuilder let icon: () -> Icon
    let action: () -> Void
    var rename: (() -> Void)?
    @Local private var hover = false

    var body: some View {
        HStack(spacing: 10) {
            icon().frame(width: Tela.lado.icone, height: Tela.lado.icone).opacity(faded ? 0.5 : 1)
            if let renaming, let model {
                RenameField(model: model, what: renaming, initial: title)
            } else {
                Text(title)
                    .font(active ? Tipo.abaAtiva.font : Tipo.abaParada.font)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .opacity(faded ? 0.55 : 1)
            }
            if let mark {
                Image(systemName: mark).font(.system(size: 10)).foregroundStyle(Cor.apoio).accessibilityHidden(true)
            }
            if let badge {
                Badge(count: badge).accessibilityHidden(true)
            }
            if let trailing, hover || active {
                RoundButton(
                    symbol: trailing.symbol, label: trailing.label, side: Tela.abas.fechar,
                    pointSize: Tela.abas.fecharPonto, action: trailing.action)
            }
        }
        .foregroundStyle(active ? Cor.texto : dim ? Cor.apoio : Cor.texto.opacity(0.85))
        .padding(.leading, 10 + indent)
        .padding(.trailing, 6)
        .frame(height: Tela.lado.linha)
        .background {
            if active || paired || hover {
                RoundedRectangle(cornerRadius: Tela.lado.linhaCanto)
                    .fill(
                        active ? AnyShapeStyle(Chosen()) : AnyShapeStyle(paired ? Cor.superficie : Cor.aoPassar))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .simultaneousGesture(TapGesture(count: 2).onEnded { rename?() })
        .hovering { hover = $0 }
        .help(help)
        .accessibilityElement(children: renaming == nil ? .ignore : .contain)
        .accessibilityLabel(title + note)
        .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { action() }
    }
}

/// Typing a new name in place. Return and leaving keep it, Escape does not.
private struct RenameField: View {
    let model: BrowserModel
    let what: Renaming
    let initial: String
    @Local private var text: String?

    var body: some View {
        CommandField(
            text: text ?? initial, size: Tipo.abaParada.size, label: "Nome",
            change: { text = $0 },
            submit: { _ in keep() },
            cancel: { model.renaming = nil },
            ended: { if model.renaming == what { keep() } }
        )
        .frame(maxWidth: .infinity)
    }

    private func keep() { model.rename(what, to: text ?? initial) }
}

// MARK: - Bottom

private struct SidebarFooter: View {
    let model: BrowserModel

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(
                    [
                        ("text.alignleft", Panel.path), ("bookmark", .memory), ("bubble.left", .ask),
                        ("star", .favorites), ("arrow.down.to.line", .downloads), ("archivebox", .archive),
                        ("slider.horizontal.3", .settings),
                    ], id: \.1
                ) { symbol, panel in
                    RoundButton(
                        symbol: symbol, label: panel.label, side: Tela.lado.rodape, pointSize: Tela.lado.ponto,
                        on: model.panel == panel
                    ) { model.toggle(panel) }
                }
            }
            if model.isPrivate {
                Text("Janela privada")
                    .font(Fonts.font(12.5, 600))
                    .padding(.horizontal, 14)
                    .frame(height: Tela.lado.espaco)
                    .background(Cor.selecao, in: Capsule())
            } else {
                spaces
            }
        }
        .padding(.top, 8)
        .padding(.bottom, Tela.lado.recuo)
    }

    private var spaces: some View {
        HStack(spacing: 4) {
            ForEach(model.spaces) { space in
                SpaceDot(model: model, space: space)
            }
            RoundButton(symbol: "plus", label: "Novo espaço", side: Tela.lado.espaco, pointSize: 11) {
                model.addSpace()
            }
            .foregroundStyle(Cor.apoio)
        }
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
