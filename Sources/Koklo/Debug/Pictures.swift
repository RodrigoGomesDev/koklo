#if DEBUG
    import AppKit
    import KokloCore
    import ScreenCaptureKit

    /// Fills a throwaway memory with the guide's example day and saves one picture per screen, light and dark.
    @MainActor final class Pictures {
        private let app: AppDelegate
        private let folder: URL
        private var browser: Browser { app.browser }
        private var passed = true
        private let now = Date()
        private let day = Calendar.current.startOfDay(for: Date())

        init(app: AppDelegate, folder: URL) {
            self.app = app
            self.folder = folder
        }

        // MARK: - The example pages

        private static func address(_ text: String) -> URL { URL(string: text)! }

        private let serra = address("https://pt.wikipedia.org/wiki/Parque_Nacional_da_Serra_dos_%C3%93rg%C3%A3os")
        private let travessia = address("https://mochileiros.com/travessia-petropolis-teresopolis")
        private let previsao = address("https://portal.inmet.gov.br/")
        private let polvilho = address("https://panelinha.com.br/receita/polvilho")
        private let nuvens = address("https://oeco.org.br/um-caminho-entre-as-nuvens")
        private let itatiaia = address("https://pt.wikipedia.org/wiki/Parque_Nacional_do_Itatiaia")

        private let question = "Quantos dias leva e qual é a parte mais difícil?"

        private var article: String {
            let url = Bundle.main.url(forResource: "serra", withExtension: "html", subdirectory: "Example")
            return url.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        }

        private func note(_ title: String, _ paragraphs: [String]) -> String {
            let body = "<article><h1>\(title)</h1>" + paragraphs.map { "<p class=\"gap\">\($0)</p>" }.joined() + "</article>"
            guard let start = article.range(of: "<main>"), let end = article.range(of: "</main>") else { return body }
            return article.replacingCharacters(in: start.upperBound..<end.lowerBound, with: body)
                .replacingOccurrences(of: "<title>Parque Nacional da Serra dos Órgãos</title>", with: "<title>\(title)</title>")
        }

        private let nuvensText = [
            "O primeiro dia é só subida. A mata fecha, depois abre, e a neblina decide o que você vai ver.",
            "O abrigo do Açu fica cheio cedo nos fins de semana de inverno.",
            "Leve água para o começo do segundo dia.",
            "Depois dos Castelos do Açu, a trilha entra nos campos de altitude e o mato baixo deixa ver a serra inteira.",
            "Dali até a Pedra do Sino, o caminho é de pedra, vento e pouca sombra.",
        ]
        private let travessiaText = [
            "O roteiro clássico: Petrópolis até os Castelos do Açu, depois Pedra do Sino, depois Teresópolis.",
            "O segundo dia é quase todo em campos de altitude.",
            "São cerca de 30 quilômetros, quase sempre em três dias.",
        ]

        private var pages: [URL: String] {
            [
                serra: article,
                travessia: note("Travessia Petrópolis–Teresópolis em três dias", travessiaText),
                previsao: note("Previsão para Teresópolis", ["Manhã de neblina, tarde com pancadas de chuva."]),
                polvilho: note("Polvilho azedo ou doce", ["O azedo cresce mais e dá casca; o doce deixa macio."]),
                nuvens: note("Um caminho entre as nuvens na Serra dos Órgãos", nuvensText),
                itatiaia: note("Parque Nacional do Itatiaia", ["Na parte alta ficam os campos de altitude."]),
            ]
        }

        // MARK: - The example day

        private func visit(_ title: String, _ url: String, pages: Int, minutesAgo: Double, earliest: Double) {
            // Never before today began: just after midnight, `earliest` says how far into the day so far.
            let sofar = now.timeIntervalSince(day)
            let start = max(day.addingTimeInterval(sofar * earliest), now.addingTimeInterval(-minutesAgo * 60))
            let tab = UUID()
            var parent: Int64?
            for index in 0..<pages {
                let address = URL(string: index == 0 ? url : "\(url)/\(index)")!
                parent = try? browser.store.addVisit(
                    tab: tab, url: address, title: index == pages - 1 ? title : "\(title), parte \(index + 1)", parent: parent,
                    now: start.addingTimeInterval(Double(index)))
            }
        }

        private func seed() {
            let store = browser.store
            visit("Parcelar DAS atrasado do MEI", "https://www.gov.br/mei", pages: 3, minutesAgo: 500, earliest: 0.2)
            visit("Polvilho azedo ou doce", "https://panelinha.com.br/polvilho", pages: 4, minutesAgo: 190, earliest: 0.6)

            // Yesterday, and sites opened often, for the new tab page.
            let yesterday = day.addingTimeInterval(-12 * 3600)
            for (title, url, count) in [
                ("Geladeira que gasta menos", "https://www.gov.br/geladeira", 6),
                ("Rabanada de forno", "https://panelinha.com.br/rabanada", 3),
                ("Animar uma lista no Mac", "https://github.com/lista", 9),
            ] {
                var parent: Int64?
                let tab = UUID()
                for index in 0..<count {
                    parent = try? store.addVisit(
                        tab: tab, url: URL(string: index == 0 ? url : "\(url)/\(index)")!,
                        title: title, parent: parent, now: yesterday.addingTimeInterval(Double(index)))
                }
            }
            for (url, count) in [("https://oeco.org.br/", 4), ("https://portal.inmet.gov.br/", 3)] {
                for index in 0..<count {
                    _ = try? store.addVisit(
                        tab: UUID(), url: URL(string: url)!, title: "", parent: nil,
                        now: day.addingTimeInterval(-(48 + Double(index)) * 3600))
                }
            }

            // Searches of the day, for the trail of the new tab page, and pages set aside for later.
            for (query, url, title, minutesAgo, earliest) in [
                ("como guardar banana", "https://www.tudogostoso.com.br/banana", "Banana vai na geladeira?", 95.0, 0.75),
                ("clima hoje", "https://g1.globo.com/tempo", "O tempo hoje", 40.0, 0.85),
            ] {
                let start = max(
                    day.addingTimeInterval(now.timeIntervalSince(day) * earliest),
                    now.addingTimeInterval(-minutesAgo * 60))
                let tab = UUID()
                let search = try? store.addVisit(
                    tab: tab, url: SearchEngine.google.url(for: query), title: "", parent: nil, now: start)
                _ = try? store.addVisit(
                    tab: tab, url: URL(string: url)!, title: title, parent: search, now: start.addingTimeInterval(20))
            }
            try? store.keepForLater(
                Self.address("https://pt.wikipedia.org/wiki/Caracol"), title: "Como os caracóis constroem a concha",
                minutes: 6, now: now.addingTimeInterval(-7200))
            try? store.keepForLater(
                Self.address("https://panelinha.com.br/fermentacao"), title: "Guia de fermentação natural", minutes: 8,
                now: now.addingTimeInterval(-3600))

            func ago(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }
            for when in [ago(5), ago(2)] {
                try? store.remember(
                    url: nuvens, title: "Um caminho entre as nuvens na Serra dos Órgãos", paragraphs: nuvensText,
                    seconds: 330, scroll: 1, search: "trekking no rio", now: when)
            }
            try? store.remember(
                url: travessia, title: "Travessia Petrópolis–Teresópolis em três dias", paragraphs: travessiaText,
                seconds: 360, scroll: 0.9, search: "travessia petrópolis dias", now: now.addingTimeInterval(-600))
            try? store.remember(
                url: itatiaia, title: "Parque Nacional do Itatiaia",
                paragraphs: ["Na parte alta ficam os campos de altitude."], seconds: 120, scroll: 0.6, search: nil,
                now: ago(130))

            for (url, title) in [
                ("https://www.gov.br/empresas-e-negocios", "Portal do Empreendedor"),
                ("https://panelinha.com.br/receita/bolo-de-fuba", "Bolo de fubá cremoso"),
                (previsao.absoluteString, "Previsão para Teresópolis"),
            ] {
                _ = try? store.toggleFavorite(URL(string: url)!, title: title)
            }

            let downloads = browser.folders.downloads
            try? FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
            for (name, size, when) in [("ficha-de-visita.pdf", 214_000, ago(1)), ("guia-das.pdf", 820_000, now)] {
                let file = downloads.appending(path: name)
                FileManager.default.createFile(atPath: file.path, contents: Data(count: size))
                if let id = try? store.addDownload(name: name, path: file.path, url: previsao, now: when) {
                    try? store.finishDownload(id, bytes: Int64(size))
                }
            }
        }

        /// What someone keeps in the sidebar after a while.
        private func keep() {
            let store = browser.store
            for (url, title) in [
                ("https://mail.google.com/", "E-mail"), ("https://calendar.google.com/", "Agenda"),
                ("https://github.com/", "GitHub"), ("https://youtube.com/", "YouTube"),
            ] {
                _ = try? store.addPin(Self.address(url), title: title, space: nil)
            }
            _ = try? store.addPin(Self.address("https://portal.inmet.gov.br/"), title: "Previsão do tempo", space: 1)
            if let folder = try? store.addPin(nil, title: "Receitas", space: 1) {
                for (url, title) in [
                    ("https://panelinha.com.br/rabanada", "Rabanada de forno"),
                    ("https://panelinha.com.br/receita/bolo-de-fuba", "Bolo de fubá"),
                ] {
                    _ = try? store.addPin(Self.address(url), title: title, space: 1, folder: folder.id)
                }
            }
            if let trip = try? store.addSpace(name: "Viagem", symbol: "airplane") {
                _ = try? store.addPin(itatiaia, title: "Itatiaia", space: trip.id)
                _ = try? store.addPin(travessia, title: "Roteiro da travessia", space: trip.id)
            }
        }

        /// Music in another tab, a download on its way and mail waiting.
        private func live(_ window: BrowserWindow) async {
            let tabs = window.model
            let mail = Self.address("https://mail.google.com/")
            let music = Self.address("https://musica.exemplo.org/")
            TabPage.simulated[mail] = "<title>Caixa de entrada (4) - nome@exemplo.org - Gmail</title><p>Correio</p>"
            TabPage.simulated[music] = """
                <title>Rádio do Caracol</title><p>Música</p>
                <audio id="som" loop src="data:audio/wav;base64,\(TestSite.silence.base64EncodedString())"></audio>
                <script>navigator.mediaSession.metadata = new MediaMetadata({title: 'Manhã na serra', artist: 'Rádio do Caracol'})</script>
                """
            let before = tabs.strip.activeID
            tabs.wakeMessages()
            tabs.openInNewTab(music)
            await loaded(tabs)
            let playing = tabs.strip.activeID
            _ = try? await tabs.activePage?.web.evaluateJavaScript("document.getElementById('som').play(); 1")
            await Snapshot.pause(1500)
            await tabs.listen()
            tabs.select(before)
            await loaded(tabs)
            browser.downloads.stage()
            await Snapshot.pause(500)
            await shot("ao-vivo", window)
            browser.downloads.unstage()
            tabs.close(playing)
        }

        /// The settings, some themes and the other ways of arranging the window.
        private func looks(_ window: BrowserWindow) async {
            let tabs = window.model
            for page in Central.allCases {
                tabs.openCentral(page)
                await shot("ajustes-\(page.rawValue)", window)
            }
            tabs.openCentral(.themes)
            browser.restyle { look in
                look.custom = [
                    Theme(
                        "meu", "Meu tema 1", Theme.mine, hue: 300, tint: 0.8, accent: 45, punch: 0.9, wash: [330, 250],
                        washStrength: 0.8)
                ]
                look.theme = "meu"
                look.footer = ["memory", "downloads"]
            }
            await shot("tema-meu", window)
            await shot("tema-meu-estreita", window, size: CGSize(width: 900, height: 680))
            // Tall enough to show what comes below the themes.
            await shot("tema-editor", window, size: CGSize(width: 1440, height: 1900))
            tabs.closeCentral()
            for id in ["aurora", "vapor", "ipe", "terminal"] {
                browser.restyle { $0.theme = id }
                await shot("tema-\(id)", window)
            }
            browser.restyle { look in
                look.theme = "caju"
                look.side = .right
                look.density = .compact
                look.corners = .square
                look.margin = 0
                look.face = .serif
                look.grain = 0.6
                look.tilesPerRow = 6
            }
            tabs.toggle(.path)
            await shot("formas-direita", window)
            tabs.panel = nil
            browser.restyle { look in
                look = Look()
                look.theme = "goiaba"
                look.density = .roomy
                look.corners = .round
                look.margin = 16
                look.face = .rounded
                look.sidebar = 300
            }
            await shot("formas-folgadas", window)

            browser.restyle { look in
                look = Look()
                look.theme = "aurora"
                look.glass = true
                look.grain = 0.4
            }
            await shot("vidro", window)
            tabs.libraryOpen = true
            await popover(of: window, to: "biblioteca")
            tabs.libraryOpen = false

            tabs.newTab()
            browser.restyle { look in
                look = Look()
                look.theme = "mare"
                look.newTab.ground = .waves
                look.newTab.clock = true
                look.newTab.greeting = true
                look.newTab.note = "Devagar também se chega."
            }
            await shot("nova-aba-ondas", window)
            browser.restyle { look in
                look.theme = "acai"
                look.newTab.ground = .shells
                look.newTab.logo = false
                look.newTab.trail = false
            }
            await shot("nova-aba-caracois", window)
            drawPhoto()
            browser.restyle { look in
                look = Look()
                look.newTab.ground = .photo
                look.newTab.photo = "serra.png"
                look.newTab.clock = true
            }
            await shot("nova-aba-foto", window)
            browser.restyle { $0 = Look() }
            tabs.close(tabs.strip.activeID)
        }

        /// What only Koklo does: news in a page read before, the peek and the shell.
        private func ownThings(_ window: BrowserWindow) async {
            let tabs = window.model
            guard let page = tabs.activePage else { return }
            page.news = News(texts: travessiaText, since: now.addingTimeInterval(-5 * 86_400))
            await shot("o-que-mudou", window)
            page.news = nil
            tabs.peek(travessia, from: page)
            await Snapshot.pause(900)
            await shot("espiar", window)
            tabs.closePeek()
            tabs.hide(true)
            await shot("casco", window)
            tabs.hide(false)
            if let other = tabs.today.first(where: { $0.id != tabs.strip.activeID }) { tabs.sleep(other.id) }
            browser.store.weightLimit = 2
            tabs.toggle(.weight)
            await Snapshot.pause(900)
            await shot("peso", window)
            tabs.toggle(.weight)
            browser.store.weightLimit = 0
            guard let read = tabs.activePage else { return }
            read.resume = Resume(seen: 0.4, since: now.addingTimeInterval(-2 * 86_400))
            await shot("onde-parei", window)
            read.resume = nil
            try? browser.store.remember(
                url: travessia, title: "Travessia", paragraphs: travessiaText, seconds: 60, scroll: 1, search: nil)
            _ = try? await read.web.evaluateJavaScript("document.querySelector('p a').href = '\(travessia)'; 1")
            await read.markRead()
            await shot("ja-li", window)
            let passage = "O trecho entre o Açu e o Sino é o mais exigente"
            try? browser.store.mark(passage, on: read.web.url!, title: "Serra dos Órgãos")
            try? browser.store.leaveNote("Ver o agendamento antes de maio", on: read.web.url!, title: "Serra dos Órgãos")
            read.loadAnnotations()
            await read.paintMarks()
            browser.changed()
            tabs.toggle(.notes)
            await Snapshot.pause(900)
            await shot("anotacoes", window)
            tabs.toggle(.notes)
            for (number, back) in [(0, 0), (1, 0), (2, 0), (3, 1), (4, 2), (5, 3), (6, 4), (7, 5)] {
                let url = [travessia, polvilho, nuvens, itatiaia, previsao][number % 5]
                if let id = try? browser.store.addVisit(
                    tab: UUID(), url: url, title: "", parent: nil, now: now.addingTimeInterval(Double(-back) * 86_400))
                {
                    try? browser.store.addVisitSeconds(id, Double(400 + (number * 977) % 2600))
                }
            }
            browser.changed()
            tabs.toggle(.spent)
            await Snapshot.pause(900)
            await shot("tempo", window)
            tabs.toggle(.spent)
            read.erasing = true
            await shot("borracha", window)
            read.erasing = false
            for item in browser.store.annotations() { try? browser.store.removeAnnotation(item.id) }
            read.loadAnnotations()
            await read.paintMarks()
        }

        /// The little window that opens over the sidebar, pictured by itself.
        private func popover(of window: NSWindow, to name: String) async {
            await Snapshot.pause(900)
            guard let found = NSApp.windows.first(where: { $0 !== window && $0.isVisible && $0.parent === window }) else {
                print(name, "não abriu")
                return
            }
            do {
                try await capture(found, to: folder.appending(path: "\(name).png"))
                print("\(name).png")
            } catch {
                print(name, "failed:", error.localizedDescription)
            }
        }

        /// A picture to stand in for a photo of one's own.
        private func drawPhoto() {
            let size = NSSize(width: 1600, height: 1000)
            let image = NSImage(size: size, flipped: false) { rect in
                NSGradient(colors: [.systemOrange, .systemPink, .systemIndigo])?.draw(in: rect, angle: 90)
                for (index, color) in [NSColor.systemPurple, .systemBlue, .black].enumerated() {
                    color.withAlphaComponent(0.75).setFill()
                    let hill = NSBezierPath()
                    let base = CGFloat(420 - index * 130)
                    hill.move(to: NSPoint(x: 0, y: 0))
                    hill.line(to: NSPoint(x: 0, y: base))
                    for x in stride(from: CGFloat(0), through: 1600, by: 200) {
                        hill.line(to: NSPoint(x: x + 100, y: base + (Int(x / 200) % 2 == index % 2 ? 160 : 30)))
                    }
                    hill.line(to: NSPoint(x: 1600, y: 0))
                    hill.fill()
                }
                return true
            }
            let folder = Wallpaper.folder(in: browser.folders.data)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if let tiff = image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(
                using: .png, properties: [:])
            {
                try? png.write(to: folder.appending(path: "serra.png"))
            }
        }

        // MARK: - Pictures

        private func loaded(_ model: BrowserModel) async {
            await Snapshot.wait(20) { model.activePage.map { !$0.web.isLoading && $0.web.url != nil } ?? true }
            await Snapshot.pause(500)
        }

        private func shot(_ name: String, _ window: BrowserWindow, size: CGSize = Tela.janela.inicial) async {
            for dark in [false, true] {
                if !window.model.isPrivate {
                    NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                } else if !dark {
                    continue
                }
                await Snapshot.arrange(window, size: size)
                await Snapshot.pause(900)
                let file = folder.appending(path: "\(name)\(dark && !window.model.isPrivate ? "-escuro" : "").png")
                do {
                    try await capture(window, to: file)
                    print(file.lastPathComponent, Int(window.frame.width), "x", Int(window.frame.height))
                } catch {
                    passed = false
                    print(file.lastPathComponent, "failed:", error.localizedDescription)
                }
                fflush(stdout)
            }
            NSApp.appearance = NSAppearance(named: .aqua)
        }

        private func capture(_ window: NSWindow, to file: URL) async throws {
            let content = try await SCShareableContent.currentProcess
            guard let target = content.windows.first(where: { $0.windowID == CGWindowID(window.windowNumber) }) else {
                throw CocoaError(.fileNoSuchFile)
            }
            let settings = SCStreamConfiguration()
            settings.width = Int(window.frame.width * 2)
            settings.height = Int(window.frame.height * 2)
            settings.showsCursor = false
            settings.ignoreShadowsSingleWindow = true
            settings.colorSpaceName = CGColorSpace.sRGB
            let image = try await SCScreenshotManager.captureImage(
                contentFilter: SCContentFilter(desktopIndependentWindow: target), configuration: settings)
            guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
                throw CocoaError(.fileWriteUnknown)
            }
            try png.write(to: file)
        }

        /// A field given focus selects its text; the guide shows the cursor after it.
        private func caretToEnd(_ window: NSWindow) async {
            await Snapshot.pause(500)
            guard let editor = window.firstResponder as? NSTextView else { return }
            editor.setSelectedRange(NSRange(location: (editor.string as NSString).length, length: 0))
        }

        private func saved(_ url: URL, _ title: String, active: Bool = false) -> Store.SavedTab {
            Store.SavedTab(url: url, title: title, letter: Site.letter(url), state: nil, active: active)
        }

        private var guideTabs: [Store.SavedTab] {
            [
                saved(serra, "Serra dos Órgãos", active: true), saved(travessia, "Petrópolis–Teresópolis"),
                saved(previsao, "Previsão para Teresópolis"), saved(polvilho, "Polvilho azedo ou doce"),
            ]
        }

        /// Real sites, typed into the address field one after the other in one tab.
        func browse(_ addresses: [String]) async -> Bool {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            Hover.ignored = true
            TabPage.assumeVisible = true
            browser.icons.enabled = true
            browser.welcome()
            let window = app.makeWindow()
            let model = window.model
            await Snapshot.arrange(window)
            for (number, address) in addresses.enumerated() {
                model.type(address, inBar: false)
                model.choose(inBar: false)
                await Snapshot.pause(800)
                await Snapshot.wait(30) { model.activePage.map { !$0.web.isLoading } ?? false }
                await Snapshot.pause(5000)
                let page = model.activePage
                let text = page.map { $0.web.url?.absoluteString ?? "" } ?? ""
                print(number, address, "->", text.prefix(120), "|", page?.title ?? "", "|", page?.failure?.message ?? "",
                    page?.web.isLoading == true ? "| ainda carregando" : "")
                do { try await capture(window, to: folder.appending(path: "site-\(number).png")) } catch {
                    passed = false
                    print("capture failed:", error.localizedDescription)
                }
                fflush(stdout)
            }
            for visit in browser.store.visits(onDayOf: Date(), calendar: .current) {
                print("visita", visit.id, visit.parent ?? 0, visit.url.absoluteString.prefix(110), "|", visit.title.prefix(40))
            }
            return passed
        }

        func take() async -> Bool {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            // So that the mouse resting over the window does not light anything up in the pictures.
            Hover.ignored = true
            TabPage.assumeVisible = true
            TabPage.simulated = pages
            NSApp.appearance = NSAppearance(named: .aqua)

            let window = app.makeWindow()
            await shot("primeira-vez", window)
            browser.welcome()
            seed()
            keep()
            window.performClose(nil)

            let main = app.makeWindow(tabs: guideTabs)
            let tabs = main.model
            await loaded(tabs)
            // The article is loaded to give its tab a picture; that load is not part of the way to it.
            try? browser.store.db.run("DELETE FROM visits WHERE url = ?", [.text(serra.absoluteString)])
            // The way to the article: a search, a page from its results and a link from there.
            if browser.searchbr != nil {
                tabs.search(.searchbr, "travessia petrópolis dias")
            } else {
                tabs.go(travessia)
            }
            await Snapshot.wait(20) { tabs.activePage?.web.url?.scheme != "https" }
            await loaded(tabs)
            let results = tabs.activePage?.visit
            tabs.go(travessia, arrival: .link)
            await loaded(tabs)
            if let visit = tabs.activePage?.visit {
                try? browser.store.addVisitSeconds(visit, 360)
                // Two ways that were left on the side.
                _ = try? browser.store.addVisit(
                    tab: UUID(), url: previsao, title: "Previsão para Teresópolis", parent: visit, now: Date())
                _ = try? browser.store.addVisit(
                    tab: UUID(), url: nuvens, title: "Um caminho entre as nuvens", parent: results, now: Date())
            }
            tabs.go(serra, arrival: .link)
            await loaded(tabs)
            tabs.activePage?.tick(secondsToRead: 1)
            await Snapshot.wait { self.browser.store.rememberedPage(self.serra) != nil }
            browser.changed()
            await shot("pagina-com-rastro", main)

            tabs.openCommand("serra dos ór")
            await caretToEnd(main)
            await shot("barra-de-comando", main)
            tabs.command = nil

            tabs.openFind()
            tabs.findText = "campos de altitude"
            tabs.find(backwards: false)
            await caretToEnd(main)
            await shot("buscar-na-pagina", main)
            tabs.closeFind()

            tabs.toggle(.memory)
            tabs.memoryQuery = "campos de altitude"
            if let hit = browser.store.recall("campos de altitude").first(where: { $0.page.url == nuvens }) {
                tabs.openHit(hit)
                await loaded(tabs)
                tabs.explained = hit.id
            }
            await caretToEnd(main)
            await shot("memoria", main)
            tabs.go(serra, arrival: .link)
            await loaded(tabs)

            tabs.toggle(.ask)
            tabs.ask(question)
            await Snapshot.wait(90) { tabs.questions.last?.answer != nil }
            print("resposta:", tabs.questions.last?.answer?.text ?? "sem resposta")
            await shot("perguntar", main)

            for (panel, name) in [(Panel.favorites, "favoritos"), (.downloads, "baixados")] {
                tabs.toggle(panel)
                await shot(name, main)
            }
            tabs.toggle(.downloads)

            if browser.searchbr != nil {
                tabs.search(.searchbr, "travessia petrópolis")
                await Snapshot.wait(20) { tabs.activePage?.web.url?.scheme == "koklo" }
                await loaded(tabs)
                await shot("busca-searchbr", main)
            }

            tabs.go(previsao)
            await loaded(tabs)
            tabs.activePage?.failure = TabPage.Failure(
                title: "Sem internet agora", message: "Esta página não abriu. O que você já leu continua aqui.",
                address: previsao)
            await shot("sem-internet", main)
            tabs.activePage?.failure = nil

            tabs.go(serra)
            await loaded(tabs)
            tabs.toggle(.path)
            await shot("janela-estreita", main, size: CGSize(width: 900, height: 680))

            tabs.newTab()
            tabs.panel = nil
            await shot("nova-aba", main)
            await shot("nova-aba-estreita", main, size: CGSize(width: 900, height: 680))
            tabs.type("serra", inBar: false)
            await caretToEnd(main)
            await shot("nova-aba-digitando", main)
            tabs.field = CommandState()

            // One at a time, as keys arrive: the views only redraw between one and the next.
            tabs.field = CommandState()
            for url in [polvilho, nuvens, itatiaia, previsao, travessia, polvilho, nuvens, itatiaia, previsao] {
                tabs.openInNewTab(url)
                await Snapshot.pause(150)
            }
            if let first = tabs.today.first { tabs.select(first.id) }
            await loaded(tabs)
            await shot("muitas-abas", main)

            tabs.summon()
            tabs.type("serra", inBar: true)
            await caretToEnd(main)
            await shot("nova-aba-pela-barra", main)
            tabs.command = nil

            if let other = tabs.today.dropFirst().first {
                tabs.openBeside(other.id)
                await loaded(tabs)
                await shot("tela-dividida", main)
                tabs.endSplit()
            }

            await live(main)
            await looks(main)
            await ownThings(main)

            tabs.toggleSidebar()
            await shot("barra-escondida", main)
            tabs.toggleSidebar()

            tabs.clearToday()
            tabs.toggle(.archive)
            await shot("arquivadas", main)
            tabs.toggle(.archive)

            if let trip = tabs.spaces.last {
                tabs.show(space: trip.id)
                if let pin = tabs.pins.first { tabs.open(pin) }
                await loaded(tabs)
                await shot("outro-espaco", main)
                tabs.show(space: 1)
            }

            if browser.searchbr != nil {
                let other = app.makeWindow()
                let isle = other.model
                isle.panel = nil
                await Snapshot.arrange(other)
                isle.search(.searchbr, "travessia petrópolis")
                await Snapshot.wait(20) { isle.activePage?.web.url?.scheme == "koklo" }
                await loaded(isle)
                if let results = isle.activePage {
                    isle.open(travessia, from: results, activate: false)
                    isle.open(nuvens, from: results, activate: false)
                }
                await Snapshot.pause(900)
                isle.openInNewTab(previsao)
                await loaded(isle)
                if isle.today.count > 1 { isle.select(isle.today[1].id) }
                await loaded(isle)
                await shot("ilhas", other)
                for tab in isle.strip.tabs { isle.sleep(tab.id) }
                await shot("abas-dormindo", other)
                other.performClose(nil)
                await Snapshot.pause()
            }

            let secret = app.makeWindow(isPrivate: true)
            await shot("janela-privada", secret)
            secret.performClose(nil)

            try? browser.store.forgetEverything()
            // And someone who has not kept anything yet.
            try? browser.store.db.run("DELETE FROM pins")
            try? browser.store.db.run("DELETE FROM spaces WHERE id != 1")
            main.performClose(nil)
            let empty = app.makeWindow()
            empty.model.panel = .path
            browser.changed()
            await shot("rastro-vazio", empty)

            // The new tab page of someone who has just started: little to show must not look broken.
            for item in browser.store.later() { try? browser.store.removeLater(item.url) }
            empty.model.panel = nil
            for (number, query) in ["horário do museu", "conversor de medidas", "trilha perto de mim", "receita de sopa"]
                .enumerated()
            {
                _ = try? browser.store.addVisit(
                    tab: UUID(), url: SearchEngine.google.url(for: query), title: "", parent: nil,
                    now: now.addingTimeInterval(Double(number - 4)))
                browser.changed()
                if number == 0 { await shot("nova-aba-uma-busca", empty) }
            }
            await shot("nova-aba-pouca-coisa", empty)
            return passed
        }
    }
#endif
