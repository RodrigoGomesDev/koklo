import AppKit
import KokloCore
import Observation
import SwiftUI

/// What the app wears right now: the look that was chosen and the colors of its theme. The views read it while
/// they draw, through `Cor`, `Fonts` and the measures below, so they draw again when it changes.
/// Written on the main actor only.
@Observable nonisolated final class Paint: @unchecked Sendable {
    static let shared = Paint()

    private(set) var look = Look()
    private(set) var theme = Theme.house
    private var colors = Paint.colors(Theme.house)
    /// Washed over the window's ground, from top to bottom. Empty for a flat one.
    private(set) var wash: [Color] = []
    /// The space whose theme shows.
    @ObservationIgnored private var space: Int64?

    func wear(_ look: Look) {
        self.look = look
        dress()
    }

    func follow(space: Int64?) {
        self.space = space
        dress()
    }

    private func dress() {
        let next = look.theme(space: space)
        guard next != theme else { return }
        theme = next
        colors = Self.colors(next)
        let palette = Self.palette(next)
        wash = zip(palette.lightWash, palette.darkWash).map { Color.dynamic($0.hex, $1.hex) }
    }

    func color(_ role: Role) -> Color { colors[role]! }

    /// The two colors of a role as text, light and dark, for the app's own web pages.
    func hex(_ role: Role) -> (String, String) {
        let palette = Self.palette(theme)
        return (palette.light[role]!.text, palette.dark[role]!.text)
    }

    /// The guide drew its own theme by hand; the others grow from their hues.
    static func palette(_ theme: Theme) -> Palette {
        guard theme.id == Theme.house.id else { return theme.palette }
        var light: [Role: RGB] = [:]
        var dark: [Role: RGB] = [:]
        for role in Role.allCases {
            let pair = Cor.hex[role.rawValue]!
            light[role] = RGB(hex: UInt32(pair.0.dropFirst(), radix: 16)!)
            dark[role] = RGB(hex: UInt32(pair.1.dropFirst(), radix: 16)!)
        }
        return Palette(light: light, dark: dark)
    }

    private static func colors(_ theme: Theme) -> [Role: Color] {
        let palette = palette(theme)
        return Dictionary(
            uniqueKeysWithValues: Role.allCases.map { role in
                // With "Increase contrast" on, the supporting color becomes the text color.
                let increased =
                    role == .apoio ? (palette.light[.texto]!.hex, palette.dark[.texto]!.hex) : nil
                return (role, Color.dynamic(palette.light[role]!.hex, palette.dark[role]!.hex, increased: increased))
            })
    }

    // MARK: - Measures that can be chosen

    var sidebar: CGFloat { look.sidebar }
    var margin: CGFloat { look.margin }

    /// Of the page card, the address field and the tiles.
    var corner: CGFloat {
        switch look.corners {
        case .square: 4
        case .soft: Tela.lado.canto
        case .round: 20
        }
    }

    var rowCorner: CGFloat {
        switch look.corners {
        case .square: 3
        case .soft: Tela.lado.linhaCanto
        case .round: 17
        }
    }

    /// Any other corner of the guide, squarer or rounder along with the rest.
    func round(_ radius: CGFloat) -> CGFloat {
        switch look.corners {
        case .square: radius * 0.25
        case .soft: radius
        case .round: radius * 1.5
        }
    }

    /// The height of a line in the sidebar.
    var row: CGFloat {
        switch look.density {
        case .compact: 29
        case .normal: Tela.lado.linha
        case .roomy: 41
        }
    }

    var tile: CGFloat {
        switch look.density {
        case .compact: 40
        case .normal: Tela.lado.azulejo
        case .roomy: 54
        }
    }
}
