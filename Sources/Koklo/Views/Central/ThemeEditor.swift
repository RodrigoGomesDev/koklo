import KokloCore
import SwiftUI

/// The colors of a theme of one's own: a wheel where each dot's angle is its hue and its distance from the middle
/// is its strength.
struct ThemeEditor: View {
    let model: BrowserModel
    let theme: Theme
    @Local private var dot = Dot.ground

    enum Dot: Hashable {
        case ground, accent, wash(Int)

        var label: String {
            switch self {
            case .ground: "Fundo"
            case .accent: "Destaque"
            case .wash(let index): "Degradê \(index + 1)"
            }
        }
    }

    private var dots: [Dot] { [.ground, .accent] + theme.wash.indices.prefix(3).map { .wash($0) } }

    var body: some View {
        let selected = dots.contains(dot) ? dot : .ground

        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Do seu jeito")
            TextField("Nome do tema", text: Binding(get: { theme.name }, set: { name in change { $0.name = name } }))
                .textFieldStyle(.plain)
                .font(Fonts.font(16, 600))
                .padding(.horizontal, 14)
                .frame(maxWidth: 320)
                .frame(height: 36)
                .background(Cor.campo, in: Capsule())
                .padding(.bottom, 12)

            HStack(spacing: 6) {
                ForEach(dots, id: \.self) { item in
                    Chip(title: item.label, on: item == selected) { dot = item }
                }
                if theme.wash.count < 3 {
                    Chip(title: "Degradê", symbol: "plus", on: false) { addWash() }
                }
                if case .wash(let index) = selected {
                    Chip(title: "Tirar", symbol: "minus", on: false) {
                        dot = .ground
                        change { $0.wash.remove(at: index) }
                    }
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 28) {
                    wheel(selected)
                    sliders.frame(minWidth: 280, maxWidth: 380)
                }
                VStack(alignment: .leading, spacing: 16) {
                    wheel(selected)
                    sliders
                }
            }
            .padding(.top, 16)
        }
    }

    private func wheel(_ selected: Dot) -> some View {
        HueWheel(
            points: dots.map { item in
                switch item {
                case .ground: .init(id: item, hue: theme.hue, strength: theme.tint)
                case .accent: .init(id: item, hue: theme.accent, strength: theme.punch)
                case .wash(let index): .init(id: item, hue: theme.wash[index], strength: theme.washStrength)
                }
            },
            selected: selected, pick: { dot = $0 }
        ) { item, hue, strength in
            change { theme in
                switch item {
                case .ground:
                    theme.hue = hue
                    theme.tint = strength
                case .accent:
                    theme.accent = hue
                    theme.punch = strength
                case .wash(let index):
                    guard theme.wash.indices.contains(index) else { return }
                    theme.wash[index] = hue
                    theme.washStrength = max(0.15, strength)
                }
            }
        }
    }

    private var sliders: some View {
        VStack(alignment: .leading, spacing: 0) {
            SliderRow(title: "Cor no fundo", value: theme.tint, range: 0...1, shown: percent(theme.tint)) { value in
                change { $0.tint = value }
            }
            SliderRow(title: "Força do destaque", value: theme.punch, range: 0...1, shown: percent(theme.punch)) { value in
                change { $0.punch = value }
            }
            if !theme.wash.isEmpty {
                SliderRow(
                    title: "Força do degradê", value: theme.washStrength, range: 0...1,
                    shown: percent(theme.washStrength)
                ) { value in change { $0.washStrength = value } }
            }
            SwitchRow(title: "Preto de verdade no escuro", on: theme.black) { change { $0.black.toggle() } }
                .padding(.top, 4)
            QuietButton(title: "Apagar este tema", size: 13.5) {
                model.app.restyle { $0.remove(custom: theme.id) }
            }
            .padding(.top, 8)
            .padding(.leading, Medida.linha.recuo)
        }
    }

    private func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }

    private func addWash() {
        let hue = ((theme.wash.last ?? theme.hue) + (theme.wash.isEmpty ? 0 : 60)).truncatingRemainder(dividingBy: 360)
        dot = .wash(theme.wash.count)
        change { theme in
            theme.wash.append(hue)
            theme.washStrength = max(0.5, theme.washStrength)
        }
    }

    private func change(_ edit: (inout Theme) -> Void) {
        let id = theme.id
        model.app.restyle { look in
            if let index = look.custom.firstIndex(where: { $0.id == id }) { edit(&look.custom[index]) }
        }
    }
}

private struct HueWheel: View {
    struct Point: Identifiable {
        let id: ThemeEditor.Dot
        let hue: Double
        let strength: Double
    }

    let points: [Point]
    let selected: ThemeEditor.Dot
    let pick: (ThemeEditor.Dot) -> Void
    let move: (ThemeEditor.Dot, _ hue: Double, _ strength: Double) -> Void
    /// The dot under the mouse when it went down.
    @Local private var held: ThemeEditor.Dot?

    private static let side: CGFloat = 220
    private static let reach: CGFloat = side / 2 - 14

    private static let rainbow = stride(from: 0.0, through: 360, by: 15).map { Color(RGB.oklch(0.72, 0.15, $0)) }

    var body: some View {
        ZStack {
            Circle().fill(AngularGradient(colors: Self.rainbow, center: .center))
            Circle().fill(
                RadialGradient(
                    colors: [Color(RGB.oklch(0.75, 0, 0)), .clear], center: .center, startRadius: 0,
                    endRadius: Self.side / 2))
            // The chosen one on top.
            ForEach(points.filter { $0.id != selected } + points.filter { $0.id == selected }) { point in
                let big = point.id == selected
                Circle()
                    .fill(Color(RGB.oklch(0.68, 0.02 + 0.16 * point.strength, point.hue)))
                    .strokeBorder(.white, lineWidth: big ? 3.5 : 2)
                    .frame(width: big ? 30 : 20, height: big ? 30 : 20)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .position(Self.place(point))
            }
        }
        .frame(width: Self.side, height: Self.side)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let item = held ?? nearest(value.startLocation) ?? selected
                    if held == nil {
                        held = item
                        pick(item)
                    }
                    let dx = value.location.x - Self.side / 2
                    let dy = value.location.y - Self.side / 2
                    let hue = (atan2(dy, dx) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
                    move(item, hue.rounded(), min(1, hypot(dx, dy) / Self.reach))
                }
                .onEnded { _ in held = nil }
        )
        .accessibilityElement()
        .accessibilityLabel("Roda de cores: \(selected.label)")
        .accessibilityAdjustableAction { direction in
            guard let point = points.first(where: { $0.id == selected }) else { return }
            let step = direction == .increment ? 10.0 : -10
            move(selected, (point.hue + step + 360).truncatingRemainder(dividingBy: 360), point.strength)
        }
    }

    private static func place(_ point: Point) -> CGPoint {
        let angle = point.hue * .pi / 180
        let distance = point.strength * reach
        return CGPoint(x: side / 2 + cos(angle) * distance, y: side / 2 + sin(angle) * distance)
    }

    private func nearest(_ location: CGPoint) -> ThemeEditor.Dot? {
        let found = points.map { point in
            let place = Self.place(point)
            return (id: point.id, distance: hypot(place.x - location.x, place.y - location.y))
        }.min { $0.distance < $1.distance }
        guard let found, found.distance < 18 else { return nil }
        // Among dots on top of each other, the chosen one stays.
        if let mine = points.first(where: { $0.id == selected }) {
            let place = Self.place(mine)
            if hypot(place.x - location.x, place.y - location.y) < 18 { return selected }
        }
        return found.id
    }
}
