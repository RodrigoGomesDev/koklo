import SwiftUI

/// The pieces the settings pages are made of.
struct SectionTitle: View {
    let title: String
    /// The first one of a page already has the line of the page's title above it.
    let first: Bool

    init(_ title: String, first: Bool = false) {
        self.title = title
        self.first = first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !first {
                Hairline().padding(.top, Tela.ajustes.secaoTopo).padding(.bottom, Tela.ajustes.secaoLinha)
            }
            Text(title)
                .font(Fonts.font(Tela.ajustes.secao, 600))
                .foregroundStyle(Cor.apoio)
                .padding(.bottom, Tela.ajustes.secaoBase)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

struct Note: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(Tipo.detalhe.font)
            .foregroundStyle(Cor.apoio)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 4)
    }
}

/// A few choices side by side, one of them taken.
struct Segments<Value: Hashable>: View {
    let options: [(Value, String)]
    let chosen: Value
    let choose: (Value) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, label in
                let on = value == chosen
                Button {
                    choose(value)
                } label: {
                    Text(label)
                        .font(Fonts.font(13.5, on ? 650 : 500))
                        .lineLimit(1)
                        .foregroundStyle(on ? Cor.texto : Cor.apoio)
                        .padding(.horizontal, 14)
                        .frame(height: 30)
                        .background(on ? AnyShapeStyle(Chosen()) : AnyShapeStyle(.clear), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Cor.campo, in: Capsule())
    }
}

extension View {
    /// The words of a row of the settings start where the titles do; its ground goes a little past them.
    func flush() -> some View { padding(.horizontal, -Medida.linha.recuo) }
}

struct SwitchRow: View {
    let title: String
    let on: Bool
    var enabled = true
    let action: () -> Void

    var body: some View {
        RowButton(height: Tela.ajustes.linha, action: action) {
            HStack {
                Text(title).font(Fonts.font(Tela.ajustes.texto, 400)).lineLimit(1)
                Spacer()
                Capsule()
                    .fill(on ? Cor.ativo : Cor.apertado)
                    .frame(width: 34, height: 20)
                    .overlay(alignment: on ? .trailing : .leading) {
                        Circle().fill(on ? Cor.sobreAtivo : Cor.cartao).padding(2)
                    }
                    .accessibilityHidden(true)
            }
        }
        .flush()
        .disabled(!enabled)
        .opacity(enabled ? 1 : opacidadeDesligado)
        .accessibilityValue(on ? "ligado" : "desligado")
    }
}

struct ChoiceRow: View {
    let title: String
    let chosen: Bool
    let action: () -> Void

    var body: some View {
        RowButton(height: Tela.ajustes.linha, action: action) {
            HStack(spacing: Tela.painel.linhaVao) {
                Image(systemName: chosen ? "largecircle.fill.circle" : "circle").accessibilityHidden(true)
                Text(title).font(Fonts.font(Tela.ajustes.texto, chosen ? 600 : 400))
            }
        }
        .flush()
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

struct SliderRow: View {
    let title: String
    let value: Double
    let range: ClosedRange<Double>
    let shown: String
    let change: (Double) -> Void

    var body: some View {
        HStack(spacing: 14) {
            Text(title)
                .font(Fonts.font(Tela.ajustes.texto, 400))
                .lineLimit(1)
                .frame(width: 132, alignment: .leading)
            Slider(value: Binding(get: { value }, set: { change($0) }), in: range)
                .tint(Cor.ativo)
                .accessibilityLabel(title)
            Text(shown)
                .font(Tipo.detalhe.font)
                .monospacedDigit()
                .foregroundStyle(Cor.apoio)
                .frame(width: 50, alignment: .trailing)
        }
        .frame(height: Tela.ajustes.linha - 6)
    }
}

/// A capsule that is on or off.
struct Chip: View {
    let title: String
    var symbol: String?
    let on: Bool
    let action: () -> Void
    @Local private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let symbol { Image(systemName: symbol).font(.system(size: 12)).accessibilityHidden(true) }
                Text(title).font(Fonts.font(13.5, on ? 700 : 500)).lineLimit(1)
            }
            .foregroundStyle(Cor.texto)
            .padding(.horizontal, 13)
            .frame(height: 32)
            .background(on ? Cor.selecao : hover ? Cor.aoPassar : .clear, in: Capsule())
            .overlay { Capsule().strokeBorder(on ? Cor.apoio : Cor.divisoria, lineWidth: on ? 1.5 : 1) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .hovering { hover = $0 }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A sample to choose by looking at it, with its name below.
struct PickTile<Preview: View>: View {
    let title: String
    let chosen: Bool
    var height: CGFloat = 74
    let action: () -> Void
    @ViewBuilder let preview: () -> Preview
    @Local private var hover = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Paint.shared.round(12))
        Button(action: action) {
            VStack(spacing: 7) {
                preview()
                    .frame(height: height)
                    .frame(maxWidth: .infinity)
                    .clipShape(shape)
                    .overlay {
                        shape.strokeBorder(
                            chosen ? Cor.ativo : hover ? Cor.apoio : Cor.divisoria, lineWidth: chosen ? 3 : 1)
                    }
                Text(title).font(Fonts.font(12.5, chosen ? 700 : 500)).lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hovering { hover = $0 }
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
