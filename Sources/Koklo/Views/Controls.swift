import AppKit
import SwiftUI

/// Local view state. SwiftUI's @State is a macro that only ships with Xcode, so the project wraps State itself
/// and builds with the Command Line Tools alone.
@propertyWrapper
struct Local<Value>: DynamicProperty {
    private var state: State<Value>

    init(wrappedValue: Value) { state = State(initialValue: wrappedValue) }

    var wrappedValue: Value {
        get { state.wrappedValue }
        nonmutating set { state.wrappedValue = newValue }
    }
}

@MainActor enum Hover {
    /// Set while pictures of the window are taken.
    static var ignored = false
}

extension View {
    func hovering(_ update: @escaping (Bool) -> Void) -> some View {
        onHover { inside in if !Hover.ignored { update(inside) } }
    }
}

/// A round icon button with the guide's states: hover, pressed, keyboard focus, disabled and switched on.
struct RoundButton: View {
    let symbol: String
    let label: String
    let side: CGFloat
    let pointSize: CGFloat
    var on = false
    var action: () -> Void = {}
    @Local private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: pointSize, weight: .regular))
        }
        .buttonStyle(RoundStyle(side: side, on: on, hover: hover))
        .focusEffectDisabled()
        .hovering { hover = $0 }
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct RoundStyle: ButtonStyle {
    let side: CGFloat
    let on: Bool
    let hover: Bool

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, style: self)
    }

    private struct Face: View {
        let configuration: Configuration
        let style: RoundStyle
        @Environment(\.isFocused) private var focused
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .frame(width: style.side, height: style.side)
                .foregroundStyle(style.on ? Cor.sobreAtivo : Cor.texto)
                .background(fill, in: Circle())
                .overlay {
                    if focused { FocusRing(shape: Circle()) }
                }
                .contentShape(Circle())
                .opacity(enabled ? 1 : opacidadeDesligado)
        }

        private var fill: Color {
            if style.on { return configuration.isPressed ? Cor.texto : style.hover ? Cor.ativoAoPassar : Cor.ativo }
            return configuration.isPressed ? Cor.apertado : style.hover ? Cor.aoPassar : .clear
        }
    }
}

/// A 3 px ring with a 2 px gap around the focused piece.
struct FocusRing<S: InsettableShape>: View {
    let shape: S

    var body: some View {
        shape
            .inset(by: -(Medida.focoFolga + Medida.focoAnel / 2))
            .stroke(Cor.foco, lineWidth: Medida.focoAnel)
    }
}

/// The empty parts of the top of the window drag it, and a double click does what the Mac is set to do.
struct WindowDrag: NSViewRepresentable {
    final class Surface: NSView {
        override var mouseDownCanMoveWindow: Bool { false }

        override func mouseDown(with event: NSEvent) {
            guard event.clickCount == 2 else {
                window?.performDrag(with: event)
                return
            }
            switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
            case "Minimize": window?.performMiniaturize(nil)
            case "None": break
            default: window?.performZoom(nil)
            }
        }
    }

    func makeNSView(context: Context) -> Surface { Surface() }
    func updateNSView(_ view: Surface, context: Context) {}
}

/// A circle with the first letter of a site, until real site icons arrive.
struct LetterCircle: View {
    let letter: String
    let side: CGFloat
    let size: CGFloat
    let weight: CGFloat
    var fill = Cor.circuloSite

    var body: some View {
        Text(letter)
            .font(Fonts.font(size, weight))
            .foregroundStyle(Cor.texto)
            .frame(width: side, height: side)
            .background(fill, in: Circle())
            .accessibilityHidden(true)
    }
}
