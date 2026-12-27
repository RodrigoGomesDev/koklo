#if DEBUG
    import AppKit
    import KokloCore
    import WebKit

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
            check("o caminho tem os dois passos, na ordem", way.map(\.url.path) == ["/a", "/b"])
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
            return finish()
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
            check("Command-T abre uma aba", model.strip.tabs.count == before + 1 && model.strip.active.isNew)
            for (character, code) in [("o", UInt16(31)), ("i", 34)] { await press(window, character, code) }
            check("o campo da aba nova recebe o que se digita", model.field.text == "oi")
            await press(window, "w", 13, .command)
            check("Command-W fecha a aba", model.strip.tabs.count == before)
            await press(window, "l", 37, .command)
            check("Command-L abre a barra de comando", model.command != nil)
            await press(window, "\u{1b}", 53)
            check("Esc fecha", model.command == nil)
            await press(window, "2", 19, [.command, .option])
            check("Option-Command-2 abre a memória", model.panel == .memory)
            await press(window, "1", 18, [.command, .option])
            check("Option-Command-1 abre o caminho", model.panel == .path)
            await press(window, "f", 3, .command)
            check("Command-F abre a busca na página", model.findText != nil)
            await press(window, "\u{1b}", 53)
            check("Esc fecha a busca na página", model.findText == nil)
        }
    }
#endif
