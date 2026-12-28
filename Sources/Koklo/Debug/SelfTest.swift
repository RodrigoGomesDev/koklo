#if DEBUG
    import AppKit
    import KokloCore
    import WebKit

    /// Something being dragged over one of our windows, as AppKit would describe it.
    @MainActor private final class Drag: NSObject, @preconcurrency NSDraggingInfo {
        let draggingDestinationWindow: NSWindow?
        let draggingLocation: NSPoint
        let draggingPasteboard = NSPasteboard(name: NSPasteboard.Name("koklo-selftest"))

        init(_ text: String, window: NSWindow, at point: NSPoint) {
            draggingDestinationWindow = window
            draggingLocation = point
            draggingPasteboard.clearContents()
            draggingPasteboard.setString(text, forType: .string)
        }

        var draggingSourceOperationMask: NSDragOperation { [.copy, .move, .generic] }
        var draggedImageLocation: NSPoint { draggingLocation }
        var draggedImage: NSImage? { nil }
        var draggingSource: Any? { nil }
        var draggingSequenceNumber: Int { 1 }
        var draggingFormation: NSDraggingFormation = .default
        var animatesToDestination = false
        var numberOfValidItemsForDrop = 1
        var springLoadingHighlight: NSSpringLoadingHighlight { .none }
        func slideDraggedImage(to screenPoint: NSPoint) {}
        func resetSpringLoading() {}
        func enumerateDraggingItems(
            options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass],
            searchOptions: [NSPasteboard.ReadingOptionKey: Any],
            using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
        ) {}
    }

    /// Browses the local test site in real windows and checks what happened and what was kept.
    @MainActor final class SelfTest {
        private let app: AppDelegate
        private var browser: Browser { app.browser }
        private var passed = true
        private var count = 0

        init(app: AppDelegate) { self.app = app }

        private func check(_ what: String, _ condition: Bool) {
            count += 1
            print(condition ? "ok  " : "FAIL", what)
            fflush(stdout)
            if !condition { passed = false }
        }

        private func visits() -> [Visit] { browser.store.visits(onDayOf: Date(), calendar: .current) }

        /// Every text column of the file on disk, to look for things that must never be there.
        private func everythingKept() -> Data {
            try? browser.store.db.execute("PRAGMA wal_checkpoint(TRUNCATE)")
            let files = (try? FileManager.default.contentsOfDirectory(
                at: browser.folders.data, includingPropertiesForKeys: nil)) ?? []
            return files.filter { $0.lastPathComponent.hasPrefix("koklo.sqlite") }
                .compactMap { try? Data(contentsOf: $0) }.reduce(Data(), +)
        }

        private func kept(_ text: String) -> Bool { everythingKept().range(of: Data(text.utf8)) != nil }

        private func loaded(_ model: BrowserModel, _ path: String) async -> Bool {
            await Snapshot.wait {
                guard let page = model.activePage else { return false }
                return page.web.url?.path == path && !page.web.isLoading && !page.isLoading
            }
        }

        private func script(_ model: BrowserModel, _ code: String) async -> Any? {
            try? await model.activePage?.web.evaluateJavaScript(code)
        }

        func run() async -> Bool {
            guard let site = try? TestSite() else { return false }
            let base = await site.start()
            let a = base.appending(path: "a")
            TabPage.assumeVisible = true
            browser.welcome()

            let window = app.makeWindow()
            let model = window.model
            await Snapshot.arrange(window)

            print("# navegar")
            model.go(typed: a.absoluteString)
            check("um endereço digitado abre a página", await loaded(model, "/a"))
            check("a aba ganha o título da página", await Snapshot.wait { model.strip.active.title == "Serra dos Órgãos" })
            _ = await script(model, "document.getElementById('b').click()")
            check("um link abre a página seguinte", await loaded(model, "/b"))
            var way = PathBuilder.steps(to: model.activePage?.visit, in: visits())
            check("o rastro tem os dois passos, na ordem", way.map(\.url.path) == ["/a", "/b"])
            model.back()
            check("voltar volta", await loaded(model, "/a"))
            check(
                "voltar não cria passo novo",
                await Snapshot.wait { visits().count == 2 })
            model.forward()
            check("avançar avança", await loaded(model, "/b"))
            model.reload()
            await Snapshot.pause(600)
            check("recarregar não cria passo novo", visits().count == 2)
            model.go(base.appending(path: "redirect"))
            check("um redirecionamento termina no destino", await loaded(model, "/c"))
            check("e conta como um passo só", visits().count == 3)
            model.go(base.appending(path: "trocar"))
            let rewritten = await Snapshot.wait { visits().last?.url.path == "/trocado" }
            check("um endereço reescrito pela página não vira outro passo", rewritten && visits().count == 4)
            model.go(base.appending(path: "conferir"))
            let sent = await loaded(model, "/c")
            check("um formulário que a página envia sozinha conta um passo só", sent && visits().count == 5)
            model.go(base.appending(path: "spa"))
            check(
                "uma página que troca o próprio endereço vira dois passos",
                await Snapshot.wait { visits().map(\.url.path).suffix(2) == ["/spa", "/spa/segunda"] })

            print("# abas")
            model.go(a)
            _ = await loaded(model, "/a")
            let tabsBefore = model.strip.tabs.count
            _ = await script(model, "document.getElementById('blank').click()")
            check(
                "um link para outra aba abre uma aba ao lado",
                await Snapshot.wait { model.strip.tabs.count == tabsBefore + 1 })
            check("e ela carrega", await loaded(model, "/c"))
            way = PathBuilder.steps(to: model.activePage?.visit, in: visits())
            check("o caminho da aba nova continua de onde veio", way.map(\.url.path).suffix(2) == ["/a", "/c"])
            model.close(model.strip.activeID)
            check("fechar a aba volta para a anterior", model.strip.tabs.count == tabsBefore)
            model.reopen()
            check("reabrir traz a aba fechada", await loaded(model, "/c"))
            model.close(model.strip.activeID)

            print("# memória")
            _ = await loaded(model, "/a")
            model.activePage?.tick(secondsToRead: 1)
            check(
                "o que foi lido entra na memória",
                await Snapshot.wait { browser.store.rememberedPage(a) != nil })
            let hits = browser.store.recall("campos de altitude")
            check("a frase é achada", hits.first?.page.url == a && hits.first?.wholePhrase == true)
            check("sem acento também acha", !browser.store.recall("mata atlantica").isEmpty)
            check("o menu da página não entra", browser.store.recall("zzznavegacao").isEmpty)
            check("o que foi digitado num campo não é guardado", !kept(TestSite.typedSecret))
            check("a senha não é guardada", !kept(TestSite.passwordSecret))
            check("nem caixa de texto nem área editável", !kept(TestSite.noteSecret))
            if let hit = hits.first {
                model.openInNewTab(base.appending(path: "b"))
                _ = await loaded(model, "/b")
                model.openHit(hit)
                _ = await loaded(model, "/a")
                await Snapshot.pause(900)
                let scrolled = await script(model, "window.scrollY") as? Double ?? 0
                let marked = await script(model, "CSS.highlights ? CSS.highlights.size : 0") as? Int
                check("abrir da memória leva ao parágrafo", marked != nil && (scrolled > 0 || marked != 0))
                model.close(model.strip.activeID)
            }

            print("# barra de comando")
            model.openCommand("")
            model.type("serra", inBar: true)
            let sections = model.command?.sections ?? []
            check("mostra a aba aberta ou a página lida", sections.contains { $0.rows.contains { $0.title.contains("Serra") } })
            check(
                "de fábrica só oferece o buscador da web",
                sections.first { $0.title == "Buscar" }?.rows.map(\.id) == ["external"])
            model.command = nil
            model.type("campos de altitude", inBar: false)
            check(
                "sem aba com esse nome, Retorno busca na web",
                model.field.selection == "external")
            model.field = CommandState()
            check(
                "o buscador padrão é o Google",
                browser.primaryEngine == .google && browser.primaryEngine.url(for: "a b").host == "www.google.com")

            print("# searchbr")
            if browser.searchbr == nil {
                print("skip o índice do searchbr não está neste Mac")
            } else {
                browser.useOwnSearch(true)
                model.type("campos de altitude", inBar: false)
                check(
                    "com a busca própria ligada, Retorno usa o searchbr",
                    model.field.selection == "searchbr" && browser.primaryEngine == .searchbr)
                model.field = CommandState()
                model.search(.searchbr, "travessia petrópolis")
                check(
                    "a busca local mostra resultados",
                    await Snapshot.wait(20) { model.activePage?.web.isLoading == false && model.activePage?.web.url?.scheme == "koklo" })
                await Snapshot.pause(500)
                let found = await script(model, "document.querySelectorAll('a[href^=\"http\"]').length") as? Int ?? 0
                check("com links para os sites", found > 0)
                let step = PathBuilder.steps(to: model.activePage?.visit, in: visits()).last
                check("e a busca entra no caminho", step?.source == .search(engine: "searchbr"))
            }
            let served = KokloScheme.served
            model.go(base.appending(path: "chamar"))
            _ = await loaded(model, "/chamar")
            await Snapshot.pause(800)
            check("um site não consegue abrir a busca local por dentro", KokloScheme.served == served)

            print("# na página")
            model.go(a)
            _ = await loaded(model, "/a")
            model.openFind()
            model.findText = "Mata Atlântica"
            model.find(backwards: false)
            await Snapshot.pause(600)
            check("buscar na página acha o texto", !model.findMissed)
            model.findText = "xyzzy"
            model.find(backwards: false)
            check("e avisa quando não acha", await Snapshot.wait { model.findMissed })
            model.closeFind()
            model.zoom(1)
            check("aumentar a página", (model.activePage?.web.pageZoom ?? 1) > 1)
            model.zoom(0)
            check("e voltar ao tamanho real", model.activePage?.web.pageZoom == 1)

            print("# baixar")
            model.go(base.appending(path: "arquivo"))
            let file = browser.folders.downloads.appending(path: "mapa.pdf")
            check("um anexo é baixado para a pasta", await Snapshot.wait { FileManager.default.fileExists(atPath: file.path) })
            check("e aparece em Baixados", await Snapshot.wait { browser.store.downloads().first?.done == true })
            check("com um aviso na barra lateral", browser.downloads.finished.map(\.name) == ["mapa.pdf"])
            check("sem tirar a página da tela", model.activePage?.web.url?.path == "/a")

            print("# favoritos")
            model.toggleFavorite()
            check("a estrela marca a página", model.isFavorite && browser.store.favorites().first?.url == a)
            model.toggleFavorite()
            check("e desmarca", !model.isFavorite)

            print("# sem abrir")
            model.go(URL(string: "http://127.0.0.1:59999/")!)
            check(
                "um endereço que não responde mostra o aviso",
                await Snapshot.wait { model.activePage?.failure?.title == "O site não respondeu" })
            if model.activePage?.failure?.title != "O site não respondeu" {
                print("    aviso:", model.activePage?.failure?.title ?? "nenhum")
            }
            model.back()
            check("e voltar sai do aviso", await Snapshot.wait { model.activePage?.failure == nil })

            print("# janela privada")
            let before = (visits().count, browser.store.rememberedCount(), browser.store.downloads().count)
            let secretWindow = app.makeWindow(isPrivate: true)
            let secret = secretWindow.model
            await Snapshot.arrange(secretWindow)
            secret.go(base.appending(path: "c").appending(queryItems: [URLQueryItem(name: "privado", value: "sim7741")]))
            check("a janela privada navega", await loaded(secret, "/c"))
            secret.activePage?.tick(secondsToRead: 1)
            await Snapshot.pause(800)
            check(
                "e nada dela é guardado",
                (visits().count, browser.store.rememberedCount(), browser.store.downloads().count) == before
                    && !kept("sim7741"))
            secretWindow.performClose(nil)
            await Snapshot.pause()
            check("fechar a janela privada não muda o que fica salvo", !browser.store.loadSession().joined().contains { $0.url?.query()?.contains("sim7741") == true })

            await naps(a, base)
            await side(a, base)

            print("# apagar")
            check("antes de apagar, a página está lá", browser.store.rememberedPage(a) != nil)
            try? browser.store.forget(page: a)
            check("apagar uma página", browser.store.rememberedPage(a) == nil && browser.store.recall("campos de altitude").isEmpty)
            check("e o texto some do arquivo", !kept("campos de altitude"))
            model.go(a)
            _ = await loaded(model, "/a")
            try? browser.store.exclude("127.0.0.1")
            model.activePage?.tick(secondsToRead: 1)
            await Snapshot.pause(800)
            check("um site excluído não é lembrado", browser.store.rememberedPage(a) == nil)
            try? browser.store.include("127.0.0.1")
            try? browser.store.forget(site: "127.0.0.1")
            check("apagar um site limpa o caminho dele", visits().allSatisfy { $0.url.host() != "127.0.0.1" })
            browser.remember(false)
            model.go(base.appending(path: "b"))
            _ = await loaded(model, "/b")
            model.activePage?.tick(secondsToRead: 1)
            await Snapshot.pause(800)
            check("com a memória desligada nada é lido", browser.store.rememberedCount() == 0)
            browser.remember(true)
            try? browser.store.forget(dayOf: Date(), calendar: .current)
            check("apagar o dia limpa o caminho", visits().isEmpty)

            print("# reabrir")
            model.go(a)
            _ = await loaded(model, "/a")
            model.go(base.appending(path: "c"))
            _ = await loaded(model, "/c")
            model.openInNewTab(base.appending(path: "b"))
            _ = await loaded(model, "/b")
            browser.save()
            let saved = browser.store.loadSession()
            check("as abas ficam salvas", saved.first?.map { $0.url?.path ?? "" } == model.strip.tabs.map { $0.url?.path ?? "" })
            window.performClose(nil)
            await Snapshot.pause()
            app.restoreWindows()
            guard let again = app.windows.first else {
                check("a janela volta", false)
                return finish()
            }
            await Snapshot.arrange(again)
            check("as abas voltam", await loaded(again.model, "/b") && again.model.strip.tabs.count == saved[0].count)
            again.model.select(number: 1)
            check("a outra aba volta quando é escolhida", await loaded(again.model, "/c"))
            check(
                "com o voltar dela",
                await Snapshot.wait { again.model.activePage?.canGoBack == true })

            await keys(again)
            await looks(again)
            await ownThings(base)
            await weighing(base)
            await already(base)
            await annotating(base)
            await rubbing(base)
            return finish()
        }

        /// What sounds out of sight and what waits to be read.
        private func live(_ model: BrowserModel, _ a: URL, _ base: URL) async {
            print("# ao vivo")
            let music = model.strip.activeID
            model.select(music)
            model.go(base.appending(path: "musica"))
            _ = await loaded(model, "/musica")
            _ = await script(model, "document.getElementById('som').play(); 1")
            await Snapshot.pause(1500)
            await model.listen()
            check("o que toca é notado, com o nome que a página dá", model.sounds[music]?.title == "Faixa de teste")
            check("na própria aba não aparece o tocador", model.nowPlaying.isEmpty)
            model.openInNewTab(a)
            _ = await loaded(model, "/a")
            let card = model.nowPlaying.first
            check(
                "em outra aba aparece, com quem toca",
                card?.id == music && card?.subtitle == "Banda de teste" && card?.sound.playing == true)
            await browser.sleepIdle(after: 0)
            check("e não dorme", model.asleep[music] == nil)
            let web = { model.loadedPage(music)?.web }
            func paused() async -> Bool? {
                try? await web()?.evaluateJavaScript("document.getElementById('som').paused") as? Bool
            }
            await model.togglePlay(music)
            var now = await paused()
            check("pausar pelo tocador pausa a página", now == true && model.nowPlaying.first?.sound.playing == false)
            await Snapshot.pause(800)
            await model.listen()
            check("e o tocador continua ali", model.nowPlaying.first?.id == music)
            await model.togglePlay(music)
            now = await paused()
            check("tocar volta", now == false && model.nowPlaying.first?.sound.playing == true)
            await model.toggleMute(music)
            let muted = try? await web()?.evaluateJavaScript("document.getElementById('som').muted") as? Bool
            check("tirar o som", muted == true && model.nowPlaying.first?.sound.muted == true)
            await model.toggleMute(music)
            check("e devolver", model.nowPlaying.first?.sound.muted == false)
            model.close(music)
            check("fechar a aba tira o tocador", model.nowPlaying.isEmpty && model.sounds.isEmpty)

            // A mail page kept at the top, simulated: its count changes a moment after it opens.
            let mail = URL(string: "https://mail.google.com/mail/u/0/")!
            TabPage.simulated[mail] = """
                <title>Caixa de entrada - nome@exemplo.org - Gmail</title><p>Correio de teste</p>
                <script>setTimeout(function(){document.title='Caixa de entrada (4) - nome@exemplo.org - Gmail'}, 800)</script>
                """
            guard let pin = (try? browser.store.addPin(mail, title: "Gmail", space: nil, folder: nil, before: nil))?.id else {
                return check("o correio pôde ser fixado", false)
            }
            browser.changed()
            let steps = visits().count
            model.wakeMessages()
            let counted = await Snapshot.wait { model.unread(pin: pin) == 4 }
            check("o correio fixado abre sem aparecer e conta o que falta ler", counted)
            check("sem entrar no rastro", visits().count == steps)
            await browser.sleepIdle(after: 0.001)
            check(
                "e fica ligado",
                model.tab(showing: pin).map { model.loadedPage($0.id) != nil && model.asleep[$0.id] == nil } == true)
            browser.keepMessagesOn(false)
            await browser.sleepIdle(after: 0.001)
            check("desligado nos ajustes, dorme como as outras", model.tab(showing: pin).map { model.asleep[$0.id] != nil } == true)
            browser.keepMessagesOn(true)
            if let kept = browser.store.keptPin(pin), let other = try? browser.store.addSpace(name: "Outro", symbol: "star") {
                model.open(kept)
                let first = model.strip.activeID
                let web = model.loadedPage(first)?.web
                browser.changed()
                model.show(space: other.id)
                model.open(kept)
                check(
                    "o ícone do topo leva a mesma aba para outro espaço",
                    model.strip.activeID == first && web != nil && model.loadedPage(first)?.web === web)
                model.removeSpace(other.id)
            }
            model.unpin(pin)
            if let tab = model.strip.tabs.first(where: { $0.url?.host() == "mail.google.com" }) { model.close(tab.id) }
        }

        /// Tabs that sleep, islands and reading later, each in a window of its own.
        private func naps(_ a: URL, _ base: URL) async {
            print("# abas que dormem")
            let window = app.makeWindow()
            let model = window.model
            await Snapshot.arrange(window)
            model.go(a)
            _ = await loaded(model, "/a")
            let first = model.strip.activeID
            let step = model.activePage?.visit
            model.openInNewTab(base.appending(path: "b"))
            _ = await loaded(model, "/b")
            let second = model.strip.activeID
            await browser.sleepIdle(after: 600)
            check("uma aba vista há pouco não dorme", model.asleep.isEmpty)
            weak let web = model.loadedPage(first)?.web
            await browser.sleepIdle(after: 0)
            check("uma aba parada dorme", model.asleep[first] != nil && model.loadedPage(first) == nil)
            check("e a página dela é solta", await Snapshot.wait { web == nil })
            check("a aba que está na tela não", model.asleep[second] == nil && model.loadedPage(second) != nil)
            model.select(first)
            let woke = await loaded(model, "/a")
            check("escolher a aba traz a página de volta", woke && model.asleep[first] == nil)
            check("no mesmo ponto do rastro", await Snapshot.wait { model.activePage?.visit == step })

            _ = await script(model, "document.getElementById('campo').focus(); document.execCommand('insertText', false, 'oi')")
            await Snapshot.pause(300)
            model.select(second)
            await browser.sleepIdle(after: 0)
            check("quem tem algo digitado fica acordado", model.asleep[first] == nil)
            model.select(first)
            model.go(base.appending(path: "enviar"))
            _ = await loaded(model, "/c")
            model.select(second)
            await browser.sleepIdle(after: 0)
            check("quem veio de um formulário enviado também", model.asleep[first] == nil)
            model.select(first)
            model.go(base.appending(path: "janela"))
            _ = await loaded(model, "/janela")
            let tabs = model.strip.tabs.count
            _ = await script(model, "document.getElementById('abrir').click()")
            let opened = await Snapshot.wait { model.strip.tabs.count == tabs + 1 }
            _ = await loaded(model, "/c")
            let child = model.strip.activeID
            model.select(second)
            await browser.sleepIdle(after: 0)
            check(
                "uma janela aberta por script e quem a abriu ficam acordadas",
                opened && model.asleep[first] == nil && model.asleep[child] == nil)
            model.close(child)
            model.select(first)
            model.go(a)
            _ = await loaded(model, "/a")
            _ = await script(model, "document.getElementById('blank').click()")
            _ = await Snapshot.wait { model.strip.activeID != first && model.strip.activeID != second }
            _ = await loaded(model, "/c")
            let kid = model.strip.activeID
            _ = await script(model, "window.marca = 7")
            await browser.sleepIdle(after: 0)
            let mark = await script(model, "window.marca") as? Int
            check("dormir uma aba não derruba a que ela abriu", model.asleep[first] != nil && mark == 7)
            model.close(kid)
            model.select(first)
            _ = await loaded(model, "/a")
            model.go(base.appending(path: "som"))
            _ = await loaded(model, "/som")
            _ = await script(model, "const s = document.getElementById('som'); s.muted = false; s.play(); 1")
            await Snapshot.pause(1500)
            model.select(second)
            await browser.sleepIdle(after: 0)
            check("quem está tocando fica acordado", model.asleep[first] == nil)
            model.select(first)
            _ = await script(model, "document.getElementById('som').muted = true")
            await Snapshot.pause(1500)
            model.select(second)
            await browser.sleepIdle(after: 0)
            check("som mudo não segura a aba", model.asleep[first] != nil)
            browser.letTabsSleep(false)
            model.select(first)
            _ = await loaded(model, "/som")
            model.select(second)
            await browser.sleepIdle(after: 0)
            check("desligado nos ajustes, ninguém dorme", model.asleep.isEmpty)
            browser.letTabsSleep(true)

            await live(model, a, base)

            print("# para depois")
            model.select(first)
            model.go(a)
            _ = await loaded(model, "/a")
            model.keepForLater([first])
            check(
                "a página fica para depois, com o tempo de leitura",
                await Snapshot.wait { browser.store.later().first.map { $0.url == a && ($0.minutes ?? 0) >= 1 } == true })
            try? browser.store.removeLater(a)
            window.performClose(nil)
            await Snapshot.pause()

            print("# ilhas")
            let search = URL(string: "https://www.google.com/search?q=como+guardar+banana")!
            TabPage.simulated[search] = "<title>como guardar banana</title><p>Resultados de mentira.</p>"
            let other = app.makeWindow()
            let isle = other.model
            await Snapshot.arrange(other)
            isle.go(search)
            _ = await loaded(isle, "/search")
            if let results = isle.activePage {
                isle.open(base.appending(path: "b"), from: results, activate: false)
                isle.open(base.appending(path: "c"), from: results, activate: false)
            }
            check(
                "abas da mesma busca viram uma ilha",
                await Snapshot.wait {
                    isle.islands.first?.tabs.count == 3 && isle.islands.first?.query == "como guardar banana"
                })
            await Snapshot.pause(600)
            await browser.sleepIdle(after: 0)
            check("e continuam na ilha depois de dormir", isle.asleep.count == 2 && isle.islands.first?.tabs.count == 3)
            if let island = isle.islands.first { isle.closeIsland(island) }
            check("fechar a ilha fecha as abas dela", isle.strip.tabs.count == 1 && isle.strip.active.isNew)
            other.performClose(nil)
            await Snapshot.pause()
            TabPage.simulated = [:]
        }

        /// Pins, tiles, spaces, the split and the archive, in a window of their own.
        private func side(_ a: URL, _ base: URL) async {
            print("# barra lateral")
            let window = app.makeWindow()
            let model = window.model
            await Snapshot.arrange(window)
            let home = model.space
            model.go(a)
            _ = await loaded(model, "/a")
            model.openInNewTab(base.appending(path: "b"))
            _ = await loaded(model, "/b")
            model.openInNewTab(base.appending(path: "c"))
            _ = await loaded(model, "/c")
            let first = model.strip.tabs[0].id
            let second = model.strip.tabs[1].id
            let third = model.strip.tabs[2].id

            model.keep(first, in: home)
            check(
                "fixar tira a aba das de hoje",
                model.pins.map(\.url?.path) == ["/a"] && model.today.map(\.id) == [second, third])
            model.keep(second, in: nil)
            check("fixar no topo vale para todo espaço", model.tiles.map(\.url?.path) == ["/b"])
            // Rows of the sidebar, counted from the top of the window with one tile and one pin in it.
            let lists = Medida.faixaAbas + Tela.lado.campo + Tela.lado.vao + Tela.lado.azulejo + Tela.lado.respiro + 1 + Tela.lado.listaTopo
            let pinRow = lists + 32 + Tela.lado.linha / 2
            await Snapshot.pause(800)
            let dropped = await drop(.tab(third), on: window, fromTop: pinRow)
            check("uma aba solta sobre uma fixada é fixada antes dela", dropped && model.pins.map(\.url?.path) == ["/c", "/a"])
            if let pin = model.pins.first {
                // With two pins, "Nova aba" sits one row and the line below the first.
                let newTabRow = pinRow + 2 * (Tela.lado.linha + 2) + 22
                let back = await drop(.pin(pin.id), on: window, fromTop: newTabRow)
                check(
                    "e solta sobre as de hoje ela volta",
                    back && model.pins.map(\.url?.path) == ["/a"] && model.today.map(\.id) == [third])
            }

            model.close(first)
            check("fechar uma fixada deixa ela na barra", model.pins.count == 1 && model.tab(first) == nil)
            if let pin = model.pins.first { model.open(pin) }
            check("e um clique abre de novo", await loaded(model, "/a") && model.today.count == 1)

            model.addSpace()
            let other = model.space
            check(
                "um espaço novo começa vazio, com os mesmos do topo",
                other != home && model.today.isEmpty && model.pins.isEmpty && model.tiles.count == 1)
            model.go(base.appending(path: "c"))
            _ = await loaded(model, "/c")
            model.renaming = .space(other)
            model.rename(.space(other), to: "Estudo")
            check("o espaço ganha o nome digitado", model.spaces.last?.name == "Estudo")
            model.show(space: home)
            check("voltar ao primeiro traz as abas dele", model.today.map(\.id) == [third] && model.pins.count == 1)
            model.send(third, to: other)
            check("uma aba vai para outro espaço", model.today.isEmpty)
            model.show(space: other)
            check("e aparece lá", model.today.contains { $0.id == third })

            model.select(third)
            _ = await loaded(model, "/c")
            let left = model.strip.activeID
            model.openInNewTab(base.appending(path: "b"))
            _ = await loaded(model, "/b")
            let right = model.strip.activeID
            model.openBeside(left)
            await Snapshot.pause(600)
            check(
                "duas abas lado a lado, as duas com a página",
                model.strip.visible == [right, left] && model.loadedPage(left) != nil && model.loadedPage(right) != nil)
            await browser.sleepIdle(after: 0)
            check("nenhum lado dorme", model.asleep[left] == nil && model.asleep[right] == nil)
            check("um clique no outro lado passa a valer nele", await click(window, on: left) && model.strip.activeID == left)
            check("sem trocar os lados", model.strip.visible == [right, left])
            model.endSplit()
            check("desfazer a divisão deixa só a escolhida", model.strip.visible == [left])

            model.renaming = .tab(left)
            model.rename(.tab(left), to: "Meu nome")
            check("uma aba aceita outro nome", model.tab(left)?.label == "Meu nome")

            model.clearToday()
            check(
                "limpar guarda as abas de hoje em Arquivadas",
                model.today.isEmpty && browser.store.archived().contains { $0.title == "Meu nome" })
            if let item = browser.store.archived().first(where: { $0.title == "Meu nome" }) { model.bringBack(item) }
            _ = await loaded(model, "/c")
            check("e de lá elas voltam", model.today.count == 1)
            model.openInNewTab(base.appending(path: "b"))
            _ = await loaded(model, "/b")
            let kept = model.strip.activeID
            model.archiveExpired(now: Date().addingTimeInterval(13 * 3600))
            check("uma aba parada há muito vai sozinha, a da tela fica", model.today.map(\.id) == [kept])

            model.toggleSidebar()
            await Snapshot.pause(500)
            check(
                "esconder a barra esconde também os botões da janela",
                model.sidebarHidden && window.standardWindowButton(.closeButton)?.isHidden == true)
            model.toggleSidebar()
            await Snapshot.pause(500)
            check("e mostrar traz os dois de volta", window.standardWindowButton(.closeButton)?.isHidden == false)

            model.removeSpace(other)
            check("excluir o espaço volta ao que sobrou", model.space == home && model.spaces.count == 1)
            model.pins.forEach { model.unpin($0.id) }
            model.tiles.forEach { model.unpin($0.id) }
            try? browser.store.clearArchive()
            window.performClose(nil)
            await Snapshot.pause()
        }

        /// Lets something go over a place of the sidebar, the way AppKit hands a drop to a view.
        private func drop(_ item: Dragged, on window: BrowserWindow, fromTop: CGFloat) async -> Bool {
            let point = NSPoint(x: Tela.lado.largura / 2, y: window.frame.height - fromTop)
            func under(_ view: NSView) -> NSView? {
                for child in view.subviews.reversed() { if let found = under(child) { return found } }
                return !view.registeredDraggedTypes.isEmpty && view.convert(view.bounds, to: nil).contains(point)
                    ? view : nil
            }
            guard let target = window.contentView.flatMap(under) else { return false }
            let drag = Drag(item.text, window: window, at: point)
            guard target.draggingEntered(drag) != [], target.draggingUpdated(drag) != [] else { return false }
            await Snapshot.pause(200)
            guard target.prepareForDragOperation(drag), target.performDragOperation(drag) else { return false }
            target.concludeDragOperation(drag)
            await Snapshot.pause(900)
            return true
        }

        /// A real click in the middle of the page a tab shows.
        private func click(_ window: BrowserWindow, on tab: UUID) async -> Bool {
            guard let web = window.model.loadedPage(tab)?.web else { return false }
            let point = web.convert(NSPoint(x: web.bounds.midX, y: web.bounds.midY), to: nil)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let event = NSEvent.mouseEvent(
                    with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
                {
                    window.sendEvent(event)
                }
            }
            await Snapshot.pause(600)
            return true
        }

        /// Whether a color drawn in this window is the one a theme gives for a role.
        private func wears(_ color: NSColor?, _ role: Role, _ window: NSWindow) -> Bool {
            var drawn: NSColor?
            window.effectiveAppearance.performAsCurrentDrawingAppearance { drawn = color?.usingColorSpace(.sRGB) }
            let palette = Paint.palette(Paint.shared.theme)
            let dark = window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            guard let drawn, let wanted = (dark ? palette.dark : palette.light)[role] else { return false }
            return abs(drawn.redComponent - wanted.red) < 0.01 && abs(drawn.greenComponent - wanted.green) < 0.01
                && abs(drawn.blueComponent - wanted.blue) < 0.01
        }

        private func looks(_ window: BrowserWindow) async {
            print("# aparência e ajustes")
            let model = window.model
            browser.restyle { $0.theme = "mata" }
            await Snapshot.pause()
            check("um tema veste a janela", wears(window.backgroundColor, .faixa, window))
            check("e o fundo das páginas", wears(model.activePage?.web.underPageBackgroundColor, .pagina, window))
            check("a aparência fica salva", Look.read(browser.store.setting("look")) == Paint.shared.look)

            let first = model.space
            if let other = try? browser.store.addSpace(name: "Outro", symbol: "leaf") {
                browser.changed()
                browser.restyle { $0.spaceThemes[String(other.id)] = "goiaba" }
                check("o tema de um espaço só vale nele", Paint.shared.theme.id == "mata")
                model.show(space: other.id)
                await Snapshot.pause()
                check("e aparece ao entrar nele", Paint.shared.theme.id == "goiaba")
                model.show(space: first)
                await Snapshot.pause()
                check("e sai ao voltar", Paint.shared.theme.id == "mata")
                model.removeSpace(other.id)
            }

            browser.restyle {
                $0.custom = [Theme("meu", "Meu", Theme.mine, hue: 30, tint: 1, accent: 200, punch: 1)]
                $0.theme = "meu"
            }
            await Snapshot.pause()
            check("um tema criado aqui veste a janela", wears(window.backgroundColor, .faixa, window))
            browser.restyle { $0.remove(custom: "meu") }
            check("apagado, volta o do Koklo", Paint.shared.theme.id == Theme.house.id)

            browser.restyle { $0.mode = .dark }
            await Snapshot.pause()
            check("dá para deixar sempre escuro", NSApp.appearance?.name == .darkAqua)
            browser.restyle { $0.mode = .auto }
            check("ou como o Mac", NSApp.appearance == nil)

            browser.restyle { $0.side = .right }
            await Snapshot.pause(600)
            let light = window.standardWindowButton(.closeButton)
            let left = light.map { $0.convert($0.bounds, to: nil).minX } ?? 0
            check("com a barra na direita, os botões da janela vão junto", left > window.frame.width - Paint.shared.sidebar)
            browser.restyle { $0.side = .left }
            await Snapshot.pause(600)
            check("e voltam", (light.map { $0.convert($0.bounds, to: nil).minX } ?? 999) < 40)

            await press(window, ",", 43, .command)
            check("Command-vírgula abre os ajustes", model.central != nil)
            await press(window, "\u{1b}", 53)
            check("Esc fecha", model.central == nil)
            model.openCentral(.shapes)
            await Snapshot.pause()
            model.select(number: 1)
            check("escolher uma aba fecha os ajustes", model.central == nil)
            model.openCentral()
            check("e eles voltam onde estavam", model.central == .shapes)
            let open = model.strip.tabs.count
            await press(window, "w", 13, .command)
            check("Command-W fecha os ajustes, não a aba", model.central == nil && model.strip.tabs.count == open)
            model.openCentral()
            model.libraryOpen = true
            model.toggle(.favorites)
            check("um painel pedido aparece no lugar dos ajustes", model.central == nil && model.panel == .favorites && !model.libraryOpen)
            model.toggle(.favorites)
            check("e fecha", model.panel == nil)
            browser.restyle { $0 = Look() }
        }

        private func ownThings(_ base: URL) async {
            print("# o que mudou, espiar e casco")
            let model = browser.windows.first { !$0.isPrivate && $0.window?.isVisible == true }
            guard let model else { return check("há uma janela para testar", false) }
            let guide = base.appending(path: "mudou")
            TestSite.changed = false
            model.go(guide)
            _ = await loaded(model, "/mudou")
            _ = await Snapshot.wait {
                model.activePage?.tick(secondsToRead: 1)
                return browser.store.rememberedPage(guide) != nil
            }
            check("a página lida é guardada", browser.store.paragraphs(of: guide).count >= 4)
            check("a primeira visita não avisa nada", model.activePage?.news == nil)
            model.go(base.appending(path: "b"))
            _ = await loaded(model, "/b")
            try? browser.store.db.run("UPDATE pages SET last_read = last_read - 172800")
            TestSite.changed = true
            model.go(guide)
            _ = await loaded(model, "/mudou")
            let told = await Snapshot.wait { model.activePage?.news != nil }
            check("voltar a uma página que mudou avisa o trecho novo", told && model.activePage?.news?.texts.count == 1)
            model.activePage?.showNews()
            check("e leva até ele", model.activePage?.news?.at == 0)

            guard let page = model.activePage else { return check("há uma página para espiar dela", false) }
            let tabs = model.strip.tabs.count
            let steps = visits().count
            let other = base.appending(path: "c")
            model.peek(other, from: page)
            let seen = await Snapshot.wait { model.peek?.page.web.url?.path == "/c" && model.peek?.page.isLoading == false }
            check("espiar não abre aba nem entra no rastro", seen && model.strip.tabs.count == tabs && visits().count == steps)
            model.closePeek()
            check("fechar a espiada deixa tudo como estava", model.peek == nil && model.activePage === page)
            model.peek(other, from: page)
            _ = await Snapshot.wait { model.peek?.page.isLoading == false }
            let peeked = model.peek?.page
            model.keepPeek()
            check(
                "abrir em aba aproveita a página já carregada",
                model.strip.tabs.count == tabs + 1 && model.activePage === peeked)
            check("e aí ela entra no rastro", visits().count == steps + 1)

            model.hide(true)
            check("o casco esconde", model.hidden)
            model.hide(false)
            check("e devolve", !model.hidden && model.activePage === peeked)
        }

        private func weighing(_ base: URL) async {
            print("# peso")
            let model = browser.windows.first { !$0.isPrivate && $0.window?.isVisible == true }
            guard let model else { return check("há uma janela para testar", false) }
            model.openInNewTab(base.appending(path: "a"))
            _ = await loaded(model, "/a")
            let left = model.strip.activeID
            model.openInNewTab(base.appending(path: "b"))
            _ = await loaded(model, "/b")
            await model.weigh()
            let row = model.weighed.first { $0.id == left }
            check("cada aba tem o seu peso", (row?.bytes ?? 0) > 1_048_576 && row?.state == .idle)
            check("o total soma o app e as páginas", model.weight > (row?.bytes ?? .max))
            check(
                "a que está na tela não se recolhe",
                model.weighed.first { $0.id == model.strip.activeID }?.state == .onScreen)
            await model.rest(left)
            check("recolher devolve a memória da aba", model.weighed.first { $0.id == left }?.state == .asleep)
            model.select(left)
            _ = await loaded(model, "/a")
            model.openInNewTab(base.appending(path: "c"))
            _ = await loaded(model, "/c")
            await browser.keepUnderLimit(after: 0, bytes: 0)
            check("sem limite nada se recolhe sozinho", model.asleep[left] == nil)
            await browser.keepUnderLimit(after: 0, bytes: 1)
            check("passando do limite as paradas entram no casco", model.asleep[left] != nil)
            check("e a da tela fica", model.activePage != nil)
        }

        private func already(_ base: URL) async {
            print("# já li, onde parei e já procurei")
            let model = browser.windows.first { !$0.isPrivate && $0.window?.isVisible == true }
            guard let model else { return check("há uma janela para testar", false) }
            model.go(base.appending(path: "links"))
            _ = await loaded(model, "/links")
            let marked = await model.activePage?.markRead()
            check("o link já lido ganha um ponto, o outro não", marked == 1)
            let leaked = await script(model, "document.querySelector('koklo-marks').shadowRoot === null")
            check("a página não enxerga quais", leaked as? Bool == true)
            browser.store.marksRead = false
            let none = await model.activePage?.markRead()
            check("e dá para desligar", none == 0)
            browser.store.marksRead = true

            let long = base.appending(path: "longa")
            try? browser.store.remember(
                url: long, title: "Relato comprido", paragraphs: ["Um relato."], seconds: 40, scroll: 0.6, search: nil,
                now: Date().addingTimeInterval(-2 * 86_400))
            model.go(long)
            _ = await loaded(model, "/longa")
            let offered = await Snapshot.wait { model.activePage?.resume != nil }
            check("voltar a um texto pela metade oferece continuar", offered)
            model.activePage?.continueReading()
            await Snapshot.pause(1500)
            let down = await script(model, "scrollY > innerHeight")
            check("e leva até lá", down as? Bool == true && model.activePage?.resume == nil)

            let past = Date().addingTimeInterval(-86_400)
            let search = try? browser.store.addVisit(
                tab: UUID(), url: SearchEngine.google.url(for: "mirante da pedra"), title: "", parent: nil, now: past)
            _ = try? browser.store.addVisit(tab: UUID(), url: long, title: "Relato", parent: search, now: past)
            model.openCommand()
            model.type("mirante da pedra", inBar: true)
            let section = model.command?.sections.first { $0.title == "Da última vez que busquei isso" }
            check("repetir uma busca mostra o que foi aberto", section?.rows.count == 1)
            model.command = nil
        }

        private func annotating(_ base: URL) async {
            print("# grifos, bilhete e fonte")
            let model = browser.windows.first { !$0.isPrivate && $0.window?.isVisible == true }
            guard let model else { return check("há uma janela para testar", false) }
            let url = base.appending(path: "grifo")
            model.go(url)
            _ = await loaded(model, "/grifo")
            _ = await script(model, "getSelection().selectAllChildren(document.querySelector('p')); 1")
            await model.activePage?.mark()
            check("o trecho selecionado é grifado", browser.store.annotations(on: url).count == 1)
            model.activePage?.writeNote()
            model.activePage?.keepNote("voltar em maio")
            check("o bilhete fica na página", model.activePage?.note?.note == "voltar em maio")
            model.go(base.appending(path: "b"))
            _ = await loaded(model, "/b")
            check("e não em outra", model.activePage?.note == nil)
            model.go(url)
            _ = await loaded(model, "/grifo")
            let painted = await model.activePage?.paintMarks()
            check("ao voltar, o grifo e o bilhete estão lá", painted == 1 && model.activePage?.note != nil)
            _ = await script(model, "getSelection().selectAllChildren(document.querySelector('p')); 1")
            // What was on the clipboard is given back.
            let held = NSPasteboard.general.string(forType: .string)
            await model.activePage?.copyWithSource()
            let copied = NSPasteboard.general.string(forType: .string) ?? ""
            NSPasteboard.general.clearContents()
            if let held { NSPasteboard.general.setString(held, forType: .string) }
            check("copiar leva a fonte junto", copied.contains("começa") && copied.contains("#:~:text="))
            _ = await script(model, "getSelection().selectAllChildren(document.querySelector('p')); 1")
            await model.activePage?.mark()
            check("grifar de novo tira o grifo", browser.store.annotations(on: url).map(\.isNote) == [true])
        }

        private func rubbing(_ base: URL) async {
            print("# borracha e tempo")
            let model = browser.windows.first { !$0.isPrivate && $0.window?.isVisible == true }
            guard let model else { return check("há uma janela para testar", false) }
            let url = base.appending(path: "faixa")
            model.go(url)
            _ = await loaded(model, "/faixa")
            let shown = "getComputedStyle(document.getElementById('faixa')).display"
            model.activePage?.startErasing()
            await Snapshot.pause(600)
            _ = await script(model, "document.querySelector('#faixa p').click(); 1")
            _ = await Snapshot.wait { browser.store.erased(on: Site.name(url)).count == 1 }
            await Snapshot.pause(300)
            let gone = await script(model, "getComputedStyle(document.querySelector('#faixa p')).display")
            check("clicar apaga o pedaço", gone as? String == "none")
            model.activePage?.stopErasing()
            model.go(base.appending(path: "b"))
            _ = await loaded(model, "/b")
            model.go(url)
            _ = await loaded(model, "/faixa")
            await Snapshot.pause(500)
            let still = await script(model, "getComputedStyle(document.querySelector('#faixa p')).display")
            check("e continua apagado na volta", still as? String == "none")
            model.activePage?.restoreErased()
            await Snapshot.pause(500)
            let back = await script(model, shown.replacingOccurrences(of: "getElementById('faixa')", with: "querySelector('#faixa p')"))
            check("trazer de volta devolve", back as? String == "block")
            check("o tempo do dia é contado por site", browser.store.spent(days: 1).total > 0)
        }

        private func finish() -> Bool {
            print(passed ? "\(count) verificações, tudo certo" : "houve falhas")
            return passed
        }

        // MARK: - Keys, sent to our own window

        /// Goes the way a real key goes (the focused field, then the menus, then the window), without needing
        /// the app to be the one in front.
        private func press(
            _ window: NSWindow, _ characters: String, _ keyCode: UInt16, _ modifiers: NSEvent.ModifierFlags = []
        ) async {
            if let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode)
            {
                let taken =
                    modifiers.contains(.command)
                    && (window.performKeyEquivalent(with: event)
                        || NSApp.mainMenu?.performKeyEquivalent(with: event) == true)
                if !taken { window.sendEvent(event) }
            }
            await Snapshot.pause()
        }

        private func keys(_ window: BrowserWindow) async {
            print("# teclado")
            window.makeKeyAndOrderFront(nil)
            await Snapshot.pause()
            let model = window.model
            let before = model.strip.tabs.count
            await press(window, "t", 17, .command)
            check(
                "Command-T abre a barra para uma aba nova",
                model.command?.opensNew == true && model.strip.tabs.count == before)
            for (character, code) in [("o", UInt16(31)), ("i", 34)] { await press(window, character, code) }
            check("e ela recebe o que se digita", model.command?.text == "oi")
            await press(window, "\u{1b}", 53)
            model.newTab()
            await Snapshot.pause()
            for (character, code) in [("o", UInt16(31)), ("i", 34)] { await press(window, character, code) }
            check("o campo da aba nova recebe o que se digita", model.field.text == "oi")
            await press(window, "w", 13, .command)
            check("Command-W fecha a aba", model.strip.tabs.count == before)
            await press(window, "s", 1, .command)
            check("Command-S esconde a barra lateral", model.sidebarHidden)
            await press(window, "s", 1, .command)
            check("e mostra de novo", !model.sidebarHidden)
            await press(window, "l", 37, .command)
            check("Command-L abre a barra de comando", model.command != nil)
            await press(window, "\u{1b}", 53)
            check("Esc fecha", model.command == nil)
            await press(window, "2", 19, [.command, .option])
            check("Option-Command-2 abre a memória", model.panel == .memory)
            await press(window, "1", 18, [.command, .option])
            check("Option-Command-1 abre o rastro", model.panel == .path)
            await press(window, "f", 3, .command)
            check("Command-F abre a busca na página", model.findText != nil)
            await press(window, "\u{1b}", 53)
            check("Esc fecha a busca na página", model.findText == nil)
        }
    }
#endif
