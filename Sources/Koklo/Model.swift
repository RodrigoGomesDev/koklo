import KokloCore
import Observation
import SwiftUI

@MainActor @Observable
final class BrowserModel {
    private(set) var strip = Sample.strip()
    private(set) var pathOpen = true
    var draft = ""
    /// A day with nothing in it yet, to see the empty panel.
    private(set) var blankDay = false

    var steps: [PathStep] { blankDay ? [] : Sample.steps(for: strip.active) }
    var earlier: [Trail] { blankDay ? [] : Sample.earlier }

    func select(_ id: BrowserTab.ID) {
        draft = ""
        strip.select(id)
    }

    func newTab() {
        draft = ""
        animate(.easeOut(duration: Movimento.abaNova)) { strip.open() }
    }

    /// False when it was the only tab, so the window should close.
    @discardableResult
    func close(_ id: BrowserTab.ID) -> Bool {
        var kept = true
        animate(.easeOut(duration: Movimento.abaNova)) { kept = strip.close(id) }
        return kept
    }

    func togglePath() { pathOpen.toggle() }

    /// With "Reduce motion" on, things change without moving.
    private func animate(_ animation: Animation, _ change: () -> Void) {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            change()
        } else {
            withAnimation(animation, change)
        }
    }

    #if DEBUG
        /// Puts the window in a known state for the captures.
        func show(_ tabs: TabStrip, pathOpen: Bool, blankDay: Bool = false) {
            strip = tabs
            self.pathOpen = pathOpen
            self.blankDay = blankDay
            draft = ""
        }
    #endif
}
