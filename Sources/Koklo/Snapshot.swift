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
    @MainActor enum Snapshot {
        static var requested: Bool {
            !Set(["--snapshot", "--selftest", "--web"]).isDisjoint(with: CommandLine.arguments)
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
                } else {
                    passed = await SelfTest(app: app).run()
                }
                try? FileManager.default.removeItem(at: app.browser.folders.data)
                exit(passed ? 0 : 1)
            }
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
