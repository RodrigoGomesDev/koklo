import KokloCore
import SwiftUI

struct NewTabView: View {
    let model: BrowserModel
    /// What was chosen for this page, and the theme it is drawn in. Both come from outside: a page that has just
    /// been put on screen would miss a change made in that same instant, and the card around it does not.
    let chosen: Look.NewTab
    let theme: Theme
    @Local private var knock = SecretKnock()
    /// Said for a moment after the hidden search is turned on or off.
    @Local private var said: String?
    @Local private var allLater = false

    var body: some View {
        let photo = chosen.ground == .photo ? Wallpaper.image(chosen.photo, in: model.app.folders.data) : nil
        GeometryReader { area in
            let day = model.isPrivate ? nil : today
            ScrollView {
                VStack(spacing: 0) {
                    if chosen.logo {
                        Wordmark()
                            .frame(height: Tela.novaAbaTela.logoAltura)
                            .padding(.leading, Tela.novaAbaTela.logoRecuo)
                            .contentShape(Rectangle())
                            .onTapGesture { knocked() }
                    }
                    if chosen.clock || chosen.greeting {
                        Greeting(clock: chosen.clock, hello: chosen.greeting)
                            .padding(.top, chosen.logo ? Tela.novaAbaTela.sitesTopo : 0)
                    }
                    search.padding(.top, chosen.logo || chosen.clock || chosen.greeting ? Tela.novaAbaTela.buscaTopo : 0)
                    if let said {
                        Text(said)
                            .font(Tipo.detalhe.font)
                            .foregroundStyle(Cor.apoio)
                            .padding(.top, Tela.comando.base)
                    }
                    if !model.field.sections.isEmpty {
                        CommandRows(model: model, state: model.field, inBar: false)
                            .padding(.top, Tela.comando.base)
                    } else if let day {
                        if !chosen.note.isEmpty {
                            Text(chosen.note)
                                .font(Fonts.font(17, 500))
                                .italic()
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, Tela.novaAbaTela.sitesTopo)
                        }
                        kept(day)
                    } else {
                        privateNote.padding(.top, Tela.novaAbaTela.sitesTopo)
                    }
                }
                .frame(width: max(0, min(Tela.novaAbaTela.largura, area.size.width - 2 * Tela.novaAbaTela.margem)))
                // Over a photo, what there is to read gets a ground of its own.
                .background {
                    if chosen.ground == .photo && photo != nil {
                        RoundedRectangle(cornerRadius: Paint.shared.round(28))
                            .fill(Cor.superficie.opacity(0.88))
                            .padding(-Tela.novaAbaTela.margem)
                    }
                }
                .padding(.top, top(in: area.size.height, day))
                .padding(.bottom, 2 * Tela.novaAbaTela.margem)
                .frame(maxWidth: .infinity)
            }
        }
        .background(NewTabGround(ground: chosen.ground, photo: photo, veil: chosen.veil))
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
                    label: "Endereço, busca, memória ou comando",
                    focus: model.strip.activeID.hashValue &+ model.fieldFocus,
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
            Text("O que você abrir aqui não vai para a memória nem para o rastro.")
                .font(Fonts.font(Tela.painel.vazioTexto, 400))
                .foregroundStyle(Cor.apoio)
        }
    }

    /// What the page shows below the field.
    private struct Today {
        var sites: [(name: String, url: URL, pinned: Bool)]
        var room: Bool
        var stops: [Stop]
        var trails: [Trail]
        var later: [Later]

        var cardRows: Int { max(trails.count, min(later.count, 4)) }
    }

    private var today: Today {
        _ = model.app.changes
        let store = model.app.store
        let now = Date()
        let start = Calendar.current.startOfDay(for: now)
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: start) ?? start
        return Today(
            // What is kept is already in the sidebar, when it is there.
            sites: store.homeSites(kept: model.sidebarHidden),
            // A ninth would not fit in the row.
            room: store.pinned().count < 8,
            stops: chosen.trail ? PathBuilder.stops(in: store.visits(from: start, to: now.addingTimeInterval(60))) : [],
            trails: chosen.yesterday
                ? Array(PathBuilder.trails(excluding: nil, in: store.visits(from: yesterday, to: start)).prefix(4)) : [],
            later: chosen.later ? store.later() : [])
    }

    /// Where the page starts, so that what it holds sits a little above the middle of the window. It counts what
    /// is there before anything is typed, so the field does not move while the suggestions come and go.
    private func top(in height: CGFloat, _ day: Today?) -> CGFloat {
        let tela = Tela.novaAbaTela.self
        var content = Medida.buscaNovaAba.altura
        if chosen.logo { content += tela.logoAltura + tela.buscaTopo }
        if chosen.clock { content += 96 }
        if chosen.greeting { content += 56 }
        if !chosen.note.isEmpty { content += tela.sitesTopo + 24 }
        if chosen.sites { content += tela.sitesTopo + Medida.circuloSite + tela.siteVao + 20 }
        if chosen.trail, let day, !day.stops.isEmpty { content += tela.rastroTopo + tela.rastroAltura + 60 }
        if let day, day.cardRows > 0 {
            content += tela.cartoesTopo + CGFloat(day.cardRows) * tela.cartaoLinha + 60
        }
        return max(tela.topo, (height - content) * 0.4)
    }

    @ViewBuilder private func kept(_ day: Today) -> some View {
        if chosen.sites { sites(day).padding(.top, Tela.novaAbaTela.sitesTopo) }
        if !day.stops.isEmpty {
            Card(title: "Seu rastro de hoje") {
                DayTrail(stops: day.stops) { model.go($0.url) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, Tela.novaAbaTela.rastroTopo)
        }
        if day.cardRows > 0 {
            HStack(alignment: .top, spacing: Tela.novaAbaTela.cartaoVao) {
                if !day.trails.isEmpty { yesterdayCard(day.trails) }
                if !day.later.isEmpty { laterCard(day.later) }
            }
            // Both as tall as the taller one.
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, day.stops.isEmpty ? Tela.novaAbaTela.rastroTopo : Tela.novaAbaTela.cartaoVao)
        }
    }

    /// Side by side in the middle, however few they are.
    private func sites(_ day: Today) -> some View {
        let store = model.app.store
        return HStack(alignment: .top, spacing: 0) {
            ForEach(day.sites, id: \.url) { site in
                SiteButton(icons: model.app.icons, url: site.url, name: site.name) { model.go(site.url) }
                    .frame(maxWidth: Tela.novaAbaTela.siteLargura)
                    .contextMenu {
                        Button(site.pinned ? "Tirar Daqui" : "Fixar Aqui") {
                            if site.pinned { try? store.unpin(site.url) } else { try? store.pin(site.url) }
                            model.app.changed()
                        }
                    }
            }
            if day.room {
                AddSiteButton { addSite() }.frame(maxWidth: Tela.novaAbaTela.siteLargura)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Seus sites")
    }

    private func addSite() {
        let alert = NSAlert()
        alert.messageText = "Adicionar um site"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.placeholderString = "exemplo.com.br"
        alert.accessoryView = field
        alert.addButton(withTitle: "Adicionar")
        alert.addButton(withTitle: "Cancelar")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        guard case .address(let url)? = Omnibox.read(field.stringValue) else {
            return model.say("Isso não é um endereço")
        }
        try? model.app.store.pin(url)
        model.app.changed()
    }

    private func yesterdayCard(_ trails: [Trail]) -> some View {
        Card(title: "Continuar de ontem") {
            ForEach(trails) { trail in
                CardRow(title: trail.name, detail: PathText.pages(trail.pages)) { model.go(trail.url) }
            }
        }
    }

    private func laterCard(_ later: [Later]) -> some View {
        let minutes = later.compactMap(\.minutes).reduce(0, +)
        let shown = allLater ? later : Array(later.prefix(4))
        return Card(title: minutes > 0 ? "Para depois, \(minutes) min de leitura" : "Para depois") {
            ForEach(shown) { item in
                CardRow(title: item.title, detail: item.minutes.map { "\($0) min" } ?? "") {
                    drop(item)
                    model.go(item.url)
                }
                .contextMenu { Button("Tirar da Lista") { drop(item) } }
            }
            if later.count > shown.count {
                QuietButton(title: "Mostrar as \(later.count)") { allLater = true }
            }
        }
    }

    private func drop(_ item: Later) {
        try? model.app.store.removeLater(item.url)
        model.app.changed()
    }
}

/// The time, large, and a good morning with the date.
private struct Greeting: View {
    let clock: Bool
    let hello: Bool

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            let now = timeline.date
            VStack(spacing: 2) {
                if clock {
                    Text(PathText.clock(now, calendar: .current))
                        .font(Fonts.font(68, 300))
                        .monospacedDigit()
                }
                if hello {
                    Text(Self.words(now))
                        .font(Fonts.font(22, 650))
                    Text(now.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "pt_BR"))))
                        .font(Tipo.detalhe.font)
                        .foregroundStyle(Cor.apoio)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private static func words(_ date: Date) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<12: "Bom dia"
        case 12..<18: "Boa tarde"
        default: "Boa noite"
        }
    }
}

/// The day as a line: each search and each site, with the snail where it has got to.
private struct DayTrail: View {
    let stops: [Stop]
    let open: (Stop) -> Void

    /// Where the dots sit, high and low in turn.
    private static let high: CGFloat = 40
    private static let low: CGFloat = 58
    private static let lead: CGFloat = 8
    /// What the snail needs past the end of the line.
    private static let snail: CGFloat = 36

    var body: some View {
        GeometryReader { area in
            // Whether there are two stops or six, the line crosses the whole card.
            let step = (area.size.width - Self.lead - Self.snail) / CGFloat(max(1, stops.count))
            let points = stops.indices.map {
                CGPoint(x: Self.lead + CGFloat($0) * step, y: $0.isMultiple(of: 2) ? Self.low : Self.high)
            }
            let last = points.last ?? CGPoint(x: Self.lead, y: Self.low)
            let end = CGPoint(x: last.x + step, y: (Self.high + Self.low) / 2)
            ZStack(alignment: .topLeading) {
                wave(points + [end])
                    .stroke(Cor.foco, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .accessibilityHidden(true)
                ForEach(Array(zip(stops, points)), id: \.0.id) { stop, point in
                    mark(stop, at: point, width: max(64, min(2 * step - 10, 150)))
                }
                Snail(side: 36).position(x: end.x + 14, y: end.y - 9).accessibilityHidden(true)
            }
        }
        .frame(height: Tela.novaAbaTela.rastroAltura)
    }

    @ViewBuilder private func mark(_ stop: Stop, at point: CGPoint, width: CGFloat) -> some View {
        let above = point.y == Self.high
        // Near the left edge the words start under the dot, so they stay inside.
        let leading = point.x < width / 2
        let center = leading ? point.x - 8 + width / 2 : point.x
        Button {
            open(stop)
        } label: {
            Circle()
                .fill(stop.isSearch ? Cor.foco : Cor.cartao)
                .stroke(Cor.foco, lineWidth: 2)
                .frame(width: stop.isSearch ? 13 : 10, height: stop.isSearch ? 13 : 10)
                .frame(width: 26, height: 26)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .position(point)
        .accessibilityHidden(true)
        Button {
            open(stop)
        } label: {
            VStack(alignment: leading ? .leading : .center, spacing: 0) {
                Text(stop.label).font(Fonts.font(13, 600)).lineLimit(1)
                Text(PathText.clock(stop.at, calendar: .current))
                    .font(Fonts.font(11.5, 400))
                    .foregroundStyle(Cor.apoio)
            }
            .frame(width: width, alignment: leading ? .leading : .center)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(stop.url.absoluteString)
        .position(x: center, y: above ? point.y - 27 : point.y + 27)
    }

    private func wave(_ points: [CGPoint]) -> SwiftUI.Path {
        var path = SwiftUI.Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for (from, to) in zip(points, points.dropFirst()) {
            let half = (to.x - from.x) / 2
            path.addCurve(
                to: to, control1: CGPoint(x: from.x + half, y: from.y), control2: CGPoint(x: to.x - half, y: to.y))
        }
        return path
    }
}

private struct Card<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(Fonts.font(Tela.novaAbaTela.continuarTitulo, Tipo.itemAtual.weight))
                .foregroundStyle(Cor.apoio)
                .padding(.bottom, Tela.novaAbaTela.continuarTituloBase)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(Tela.novaAbaTela.cartaoRecuo)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Cor.cartao, in: RoundedRectangle(cornerRadius: Paint.shared.round(Tela.novaAbaTela.cartaoCanto), style: .circular))
    }
}

private struct CardRow: View {
    let title: String
    let detail: String
    let action: () -> Void
    @Local private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(title).font(Fonts.font(Tela.novaAbaTela.continuarTexto, Tipo.detalhe.weight)).lineLimit(1)
                Spacer(minLength: 0)
                Text(detail)
                    .font(Fonts.font(Tela.novaAbaTela.continuarPaginas, Tipo.detalhe.weight))
                    .foregroundStyle(Cor.apoio)
                    .fixedSize()
            }
            .frame(height: Tela.novaAbaTela.cartaoLinha)
            .background {
                if hover {
                    RoundedRectangle(cornerRadius: Medida.linha.canto, style: .circular)
                        .fill(Cor.aoPassar)
                        .padding(.horizontal, -8)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hovering { hover = $0 }
    }
}

private struct AddSiteButton: View {
    let action: () -> Void
    @Local private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: Tela.novaAbaTela.siteVao) {
                Image(systemName: "plus")
                    .font(.system(size: 18))
                    .frame(width: Medida.circuloSite, height: Medida.circuloSite)
                    .background(hover ? Cor.apertado : Cor.selecao, in: Circle())
                Text("Adicionar").font(Fonts.font(Tela.novaAbaTela.siteNome, Tipo.detalhe.weight)).lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hovering { hover = $0 }
        .accessibilityLabel("Adicionar um site")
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
