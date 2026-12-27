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

/// The line between two blocks, as wide as what is above and below it.
struct Hairline: View {
    var body: some View {
        Rectangle().fill(Cor.divisoria).frame(height: 1).accessibilityHidden(true)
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

/// A site's icon in its circle, or the first letter of its name while there is none.
struct SiteCircle: View {
    let icons: SiteIcons
    let url: URL?
    let letter: String
    let side: CGFloat
    let size: CGFloat
    var weight: CGFloat = 700
    var fill = Cor.circuloSite

    var body: some View {
        if let image = icons.image(for: url) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: side * 0.62, height: side * 0.62)
                .clipShape(RoundedRectangle(cornerRadius: side * 0.1))
                .frame(width: side, height: side)
                .background(side > 30 ? fill : .clear, in: Circle())
                .accessibilityHidden(true)
        } else {
            LetterCircle(letter: letter, side: side, size: size, weight: weight, fill: fill)
        }
    }
}

/// The filled and the soft capsule buttons of the guide.
struct CapsuleButton: View {
    let title: String
    var filled = false
    var height: CGFloat = 44
    var wide = false
    let action: () -> Void
    @Local private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Fonts.font(14.5, 600))
                .padding(.horizontal, 22)
                .frame(maxWidth: wide ? .infinity : nil)
                .frame(height: height)
                .foregroundStyle(filled ? Cor.sobreAtivo : Cor.texto)
                .background(fill, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .hovering { hover = $0 }
    }

    private var fill: Color {
        if filled { return hover ? Cor.ativoAoPassar : Cor.ativo }
        return hover ? Cor.apertado : Cor.selecao
    }
}

/// A text button in the softer color, such as "Por que aqui?".
struct QuietButton: View {
    let title: String
    var size: CGFloat = 14.5
    let action: () -> Void
    @Local private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Fonts.font(size, 600))
                .foregroundStyle(hover ? Cor.texto : Cor.apoio)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hovering { hover = $0 }
    }
}

/// A row with the guide's hover and selection backgrounds.
struct RowButton<Content: View>: View {
    var selected = false
    var height: CGFloat? = Medida.linha.altura
    var corner = Medida.linha.canto
    var inset = Medida.linha.recuo
    var rest = Color.clear
    let action: () -> Void
    @ViewBuilder let content: () -> Content
    @Local private var hover = false

    var body: some View {
        Button(action: action) {
            content()
                .padding(.horizontal, inset)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: height)
                .frame(minHeight: height == nil ? 0 : nil)
                .background(
                    selected ? Cor.selecao : hover ? Cor.aoPassar : rest,
                    in: RoundedRectangle(cornerRadius: corner, style: .circular)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hovering { hover = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Nothing to show yet: the snail, a short line and what to do.
struct EmptyNote: View {
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Snail(side: Tela.painel.vazioCaracol)
            Text(title)
                .font(Fonts.font(Tela.painel.vazioTitulo, Tela.painel.vazioTituloPeso))
                .padding(.top, Tela.painel.vazioVao)
                .padding(.bottom, Tela.painel.vazioTituloBase)
            Text(text)
                .font(Fonts.font(Tela.painel.vazioTexto, Tipo.detalhe.weight))
                .lineSpacing(Tela.painel.vazioEntrelinha)
                .foregroundStyle(Cor.apoio)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Tela.painel.subtituloLado)
    }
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
