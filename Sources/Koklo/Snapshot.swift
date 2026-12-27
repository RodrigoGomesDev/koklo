#if DEBUG
    import AppKit
    import KokloCore
    import ScreenCaptureKit

    private extension BrowserTab {
        /// The same page in another tab.
        func copy() -> BrowserTab { BrowserTab(title: title, url: url, letter: letter) }
    }

    /// Debug builds only.
    /// `Koklo --snapshot <folder>` saves one picture per guide screen and quits. It captures the app's own
    /// window, which macOS allows without the screen recording permission.
    /// `Koklo --selftest` clicks and types in the window, checks what happened and quits.
    @MainActor enum Snapshot {
        private struct Shot {
            var name: String
            var dark = false
            var size = Tela.janela.inicial
            var pathOpen = true
            var blankDay = false
            var tabs: TabStrip
        }

        static var requested: Bool {
            CommandLine.arguments.contains("--snapshot") || CommandLine.arguments.contains("--selftest")
        }

        private static var shots: [Shot] {
            let tabs = Sample.strip().tabs
            var newTab = TabStrip(Array(tabs.dropLast()))
            newTab.open()
            var many = Sample.strip()
            for _ in 0..<8 { many.open() }
            many.open(Sample.serra.copy())
            return [
                Shot(name: "pagina-com-caminho", tabs: Sample.strip()),
                Shot(name: "pagina-escuro", dark: true, tabs: Sample.strip()),
                Shot(name: "nova-aba", pathOpen: false, tabs: newTab),
                Shot(name: "nova-aba-escuro", dark: true, pathOpen: false, tabs: newTab),
                Shot(name: "janela-estreita", size: CGSize(width: 900, height: 680), tabs: Sample.strip()),
                Shot(name: "caminho-vazio", blankDay: true, tabs: TabStrip([.blank()])),
                // Not a guide screen: more tabs than fit, so the strip has to scroll.
                Shot(name: "muitas-abas", tabs: many),
            ]
        }

        static func run(window: BrowserWindow, model: BrowserModel) {
            window.keepsAnySize = true
            window.setFrameAutosaveName("")
            NSApp.activate()
            let arguments = CommandLine.arguments
            Task {
                if let flag = arguments.firstIndex(of: "--snapshot"), flag + 1 < arguments.count {
                    let folder = URL(fileURLWithPath: arguments[flag + 1], isDirectory: true)
                    exit(await save(window: window, model: model, into: folder) ? 0 : 1)
                }
                exit(await test(window: window, model: model) ? 0 : 1)
            }
        }

        private static func arrange(_ window: BrowserWindow, size: CGSize) async {
            let screen = window.screen?.visibleFrame ?? .zero
            window.setFrame(
                NSRect(x: screen.minX, y: screen.maxY - size.height, width: size.width, height: size.height),
                display: true)
            window.placeTrafficLights()
            window.makeKeyAndOrderFront(nil)
            try? await Task.sleep(for: .seconds(1.5))
        }

        private static func save(window: BrowserWindow, model: BrowserModel, into folder: URL) async -> Bool {
            var passed = true
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            // So that the mouse resting over the window does not light anything up in the pictures.
            Hover.ignored = true
            for shot in shots {
                NSApp.appearance = NSAppearance(named: shot.dark ? .darkAqua : .aqua)
                model.show(shot.tabs, pathOpen: shot.pathOpen, blankDay: shot.blankDay)
                await arrange(window, size: shot.size)
                do {
                    try await capture(window, to: folder.appending(path: "\(shot.name).png"))
                    print(shot.name, Int(window.frame.width), "x", Int(window.frame.height))
                } catch {
                    passed = false
                    print(shot.name, "failed:", error.localizedDescription)
                }
            }
            return passed
        }

        private static func capture(_ window: NSWindow, to file: URL) async throws {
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

        // MARK: - Clicks and keys sent to our own window

        private static func pause() async { try? await Task.sleep(for: .milliseconds(450)) }

        /// Clicks a point given from the top left corner, as in the guide screens.
        private static func click(_ window: NSWindow, _ x: CGFloat, _ y: CGFloat) async {
            let point = NSPoint(x: x, y: window.frame.height - y)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let event = NSEvent.mouseEvent(
                    with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                    pressure: type == .leftMouseDown ? 1 : 0)
                {
                    NSApp.postEvent(event, atStart: false)
                }
            }
            await pause()
        }

        private static func press(
            _ window: NSWindow, _ characters: String, _ keyCode: UInt16, _ modifiers: NSEvent.ModifierFlags = []
        ) async {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                if let event = NSEvent.keyEvent(
                    with: type, location: .zero, modifierFlags: modifiers,
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                    characters: characters, charactersIgnoringModifiers: characters, isARepeat: false,
                    keyCode: keyCode)
                {
                    NSApp.postEvent(event, atStart: false)
                }
            }
            await pause()
        }

        private static func test(window: BrowserWindow, model: BrowserModel) async -> Bool {
            var passed = true
            func check(_ what: String, _ condition: Bool) {
                print(condition ? "ok  " : "FAIL", what)
                if !condition { passed = false }
            }
            model.show(Sample.strip(), pathOpen: true)
            await arrange(window, size: Tela.janela.inicial)

            // Positions of the pieces in a 1440 x 900 window.
            await click(window, 1070, 27)
            check("the plus button opens a new tab", model.strip.tabs.count == 5 && model.strip.active.isNew)

            for (character, code) in [("o", UInt16(31)), ("i", 34)] { await press(window, character, code) }
            check("the new tab field takes the typing", model.draft == "oi")

            await press(window, "w", 13, .command)
            check("Command-W closes the tab", model.strip.tabs.count == 4)

            await click(window, 450, 27)
            check("a click picks a tab", model.strip.activeID == Sample.travessia.id)

            await press(window, "t", 17, .command)
            check("Command-T opens a new tab", model.strip.tabs.count == 5 && model.strip.active.isNew)
            await press(window, "w", 13, .command)

            await click(window, 38, 81)
            check("the Path button closes the panel", !model.pathOpen)
            await click(window, 38, 81)
            check("and opens it again", model.pathOpen)
            await click(window, 368, 142)
            check("the panel's close button closes it", !model.pathOpen)
            await press(window, "1", 18, [.command, .option])
            check("Option-Command-1 opens it", model.pathOpen)

            await click(window, 306, 27)
            await click(window, 450, 27)
            let before = model.strip.tabs.count
            let closing = model.strip.activeID
            await click(window, 545, 27)
            check(
                "the tab's close button closes that tab",
                model.strip.tabs.count == before - 1 && !model.strip.tabs.contains { $0.id == closing })

            model.show(TabStrip([Sample.serra]), pathOpen: true)
            await pause()
            await press(window, "w", 13, .command)
            check("Command-W on the only tab closes the window", !window.isVisible && model.strip.active.isNew)
            _ = NSApp.delegate?.applicationShouldHandleReopen?(NSApp, hasVisibleWindows: false)
            await pause()
            check("and the Dock icon brings it back", window.isVisible)

            return passed
        }
    }
#endif
