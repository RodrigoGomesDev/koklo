#if DEBUG
    import AppKit
    import KokloCore
    import ScreenCaptureKit
    import WebKit

    /// Debug builds only, and always on a throwaway data folder.
    /// `Koklo --snapshot <folder>` saves one picture per guide screen and quits. It captures the app's own
    /// window, which macOS allows without the screen recording permission.
    /// `Koklo --selftest` browses a local test site, checks what was kept and quits.
    /// `Koklo --web <folder> <address>...` opens real sites, pictures each one and quits.
    /// `Koklo --weigh <address>...` opens each in a tab, then puts them to sleep, pausing for a memory reading.
    @MainActor enum Snapshot {
        static var requested: Bool {
            !Set(["--snapshot", "--selftest", "--web", "--weigh"]).isDisjoint(with: CommandLine.arguments)
        }

        static func run(_ app: AppDelegate) {
            NSApp.activate()
            app.browser.icons.enabled = false
            let arguments = CommandLine.arguments
            Task {
                var passed = false
                if let flag = arguments.firstIndex(of: "--snapshot"), flag + 1 < arguments.count {
                    let folder = URL(fileURLWithPath: arguments[flag + 1], isDirectory: true)
                    passed = await Pictures(app: app, folder: folder).take()
                } else if let flag = arguments.firstIndex(of: "--web"), flag + 1 < arguments.count {
                    let folder = URL(fileURLWithPath: arguments[flag + 1], isDirectory: true)
                    passed = await Pictures(app: app, folder: folder).browse(Array(arguments[(flag + 2)...]))
                } else if let flag = arguments.firstIndex(of: "--weigh") {
                    await weigh(app, Array(arguments[(flag + 1)...]))
                    passed = true
                } else {
                    passed = await SelfTest(app: app).run()
                }
                try? FileManager.default.removeItem(at: app.browser.folders.data)
                exit(passed ? 0 : 1)
            }
        }

        /// The reading itself is taken from outside, when a line starting with "MEDIR" shows up.
        private static func weigh(_ app: AppDelegate, _ addresses: [String]) async {
            func say(_ line: String) {
                print(line)
                fflush(stdout)
            }
            app.browser.welcome()
            let window = app.makeWindow()
            let model = window.model
            await arrange(window)
            for (number, address) in addresses.compactMap(URL.init(string:)).enumerated() {
                if number == 0 { model.go(address) } else { model.openInNewTab(address) }
                await pause(1000)
                await wait(30) { model.activePage?.web.isLoading == false }
                await pause(5000)
                say("aberta \(address.absoluteString) | \(model.activePage?.title ?? "")")
            }
            model.select(number: 1)
            await pause(15000)
            say("MEDIR antes")
            await pause(8000)
            for tab in model.strip.tabs where tab.id != model.strip.activeID {
                let why = await model.loadedPage(tab.id)?.whyAwake()
                say("\(why.map { "fica acordada: \($0)" } ?? "pode dormir") | \(tab.title)")
            }
            await app.browser.sleepIdle(after: 0)
            say("dormindo \(model.asleep.count) de \(model.strip.tabs.count)")
            await pause(10000)
            say("MEDIR depois-10s")
            await pause(60000)
            say("MEDIR depois-70s")
            await pause(8000)
            let start = Date()
            model.select(number: 2)
            await pause(100)
            await wait(30) { model.activePage.map { !$0.web.isLoading && $0.web.url != nil } ?? false }
            say(String(format: "acordou em %.1f s", Date().timeIntervalSince(start)))
        }

        static func pause(_ milliseconds: Int = 450) async {
            try? await Task.sleep(for: .milliseconds(milliseconds))
        }

        /// Waits until something becomes true, for up to `seconds`.
        @discardableResult
        static func wait(_ seconds: Double = 8, until condition: () -> Bool) async -> Bool {
            let end = Date().addingTimeInterval(seconds)
            while !condition() {
                if Date() > end { return false }
                await pause(50)
            }
            return true
        }

        static func arrange(_ window: BrowserWindow, size: CGSize = Tela.janela.inicial) async {
            window.keepsAnySize = true
            window.setFrameAutosaveName("")
            let screen = window.screen?.visibleFrame ?? .zero
            window.setFrame(
                NSRect(x: screen.minX, y: screen.maxY - size.height, width: size.width, height: size.height),
                display: true)
            window.placeTrafficLights()
            window.makeKeyAndOrderFront(nil)
            await pause(300)
        }
    }
#endif
