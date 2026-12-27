import AppKit
import SwiftUI

/// A plain text field that also hears the arrows, Return, Escape and the command bar's shortcuts.
struct CommandField: NSViewRepresentable {
    let text: String
    let size: CGFloat
    let label: String
    /// Changes of this value move the cursor here again.
    var focus = 0
    let change: (String) -> Void
    var move: (Int) -> Void = { _ in }
    var submit: (_ command: Bool) -> Void = { _ in }
    var cancel: () -> Void = {}
    var shortcut: (Int) -> Void = { _ in }
    /// The cursor left the field.
    var ended: () -> Void = {}

    final class Field: NSTextField {
        var keys: ((NSEvent) -> Bool)?
        var wantsFocus = true

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            takeFocus()
        }

        func takeFocus() {
            guard window != nil else { return }
            wantsFocus = false
            Task { @MainActor [weak self] in
                guard let self, let window else { return }
                window.makeFirstResponder(self)
            }
        }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            if currentEditor() != nil, keys?(event) == true { return true }
            return super.performKeyEquivalent(with: event)
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: CommandField
        var focus: Int

        init(_ parent: CommandField) {
            self.parent = parent
            focus = parent.focus
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.change(field.stringValue)
        }

        func controlTextDidEndEditing(_ notification: Notification) { parent.ended() }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveUp(_:)): parent.move(-1)
            case #selector(NSResponder.moveDown(_:)): parent.move(1)
            case #selector(NSResponder.insertNewline(_:)): parent.submit(false)
            case #selector(NSResponder.cancelOperation(_:)): parent.cancel()
            default: return false
            }
            return true
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingTail
        field.cell?.isScrollable = true
        field.delegate = context.coordinator
        field.setAccessibilityLabel(label)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        field.font = Fonts.nsFont(size, 400)
        field.textColor = NSColor(Cor.texto)
        if field.stringValue != text { field.stringValue = text }
        if coordinator.focus != focus {
            coordinator.focus = focus
            field.takeFocus()
        }
        field.keys = { event in
            guard event.modifierFlags.intersection([.command, .option, .control]) == .command else { return false }
            switch event.charactersIgnoringModifiers {
            case "1": coordinator.parent.shortcut(1)
            case "2": coordinator.parent.shortcut(2)
            case "\r": coordinator.parent.submit(true)
            default: return false
            }
            return true
        }
    }
}
