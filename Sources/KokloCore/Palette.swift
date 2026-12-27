import Foundation

/// A color as the screen draws it, each part from 0 to 1.
public struct RGB: Equatable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }

    public var hex: UInt32 {
        let part = { (value: Double) in UInt32((min(1, max(0, value)) * 255).rounded()) }
        return part(red) << 16 | part(green) << 8 | part(blue)
    }

    public var text: String { String(format: "#%06X", hex) }

    /// Lightness, chroma and hue as the eye sees them (OKLCH). A chroma the screen cannot show is lowered until
    /// it can, so lightness and hue hold.
    public static func oklch(_ lightness: Double, _ chroma: Double, _ hue: Double) -> RGB {
        let angle = hue * .pi / 180
        func linear(_ chroma: Double) -> (Double, Double, Double) {
            let a = chroma * cos(angle)
            let b = chroma * sin(angle)
            let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
            let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
            let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
            return (
                4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
        }
        func fits(_ c: (Double, Double, Double)) -> Bool {
            [c.0, c.1, c.2].allSatisfy { $0 >= -0.0005 && $0 <= 1.0005 }
        }
        var color = linear(chroma)
        if !fits(color) {
            var low = 0.0
            var high = chroma
            for _ in 0..<20 {
                let middle = (low + high) / 2
                if fits(linear(middle)) { low = middle } else { high = middle }
            }
            color = linear(low)
        }
        func encode(_ value: Double) -> Double {
            let v = min(1, max(0, value))
            return v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055
        }
        return RGB(red: encode(color.0), green: encode(color.1), blue: encode(color.2))
    }

    /// How well two colors read against each other, as the web accessibility rules measure it: 1 to 21.
    public func contrast(with other: RGB) -> Double {
        func light(_ color: RGB) -> Double {
            func part(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * part(color.red) + 0.7152 * part(color.green) + 0.0722 * part(color.blue)
        }
        let a = light(self)
        let b = light(other)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}

/// What each color of the app is for, with the names the guide gives them.
public enum Role: String, CaseIterable, Sendable {
    case faixa, superficie, pagina, cartao, campo, selecao, aoPassar, apertado, marcaTexto, circuloSite, divisoria
    case texto, apoio, ativo, ativoAoPassar, sobreAtivo, foco
}

/// Every color of a theme, in the light and in the dark.
public struct Palette: Equatable, Sendable {
    public var light: [Role: RGB]
    public var dark: [Role: RGB]
    /// The colors washed behind the sidebar, from its top to its bottom. Empty for a flat ground.
    public var lightWash: [RGB]
    public var darkWash: [RGB]

    public init(light: [Role: RGB], dark: [Role: RGB], lightWash: [RGB] = [], darkWash: [RGB] = []) {
        self.light = light
        self.dark = dark
        self.lightWash = lightWash
        self.darkWash = darkWash
    }
}

extension Theme {
    /// The colors, grown from the theme's hues. The lightness of each role is fixed, so that whatever the hues,
    /// the words stay readable.
    public var palette: Palette {
        let t = min(1, max(0, tint))
        let p = min(1, max(0, punch))
        let lightTint = 0.05 * t
        let darkTint = 0.06 * t
        func ground(_ l: Double, _ c: Double) -> RGB { .oklch(l, c, hue) }
        func stand(_ l: Double, _ c: Double) -> RGB { .oklch(l, c, accent) }

        // Yellows and limes turn to mud when darkened: there the fill stays bright and takes dark words.
        let bright = (65...135).contains(accent.truncatingRemainder(dividingBy: 360)) && p > 0.3

        let light: [Role: RGB] = [
            .faixa: ground(0.918 - 0.03 * t, lightTint),
            .superficie: ground(0.972 - 0.008 * t, lightTint * 0.34),
            .pagina: ground(1 - 0.006 * t, lightTint * 0.1),
            .cartao: ground(0.998 - 0.004 * t, lightTint * 0.08),
            .campo: ground(0.935 - 0.02 * t, lightTint * 0.7),
            .selecao: ground(0.915 - 0.025 * t, lightTint * 0.85),
            .aoPassar: ground(0.945 - 0.02 * t, lightTint * 0.65),
            .apertado: ground(0.86 - 0.02 * t, lightTint),
            .marcaTexto: stand(0.875, 0.035 + 0.07 * p),
            .circuloSite: ground(0.87 - 0.02 * t, lightTint * 0.95),
            .divisoria: ground(0.835 - 0.02 * t, lightTint * 0.8),
            .texto: ground(0.22, 0.015 + lightTint * 0.6),
            .apoio: ground(0.44, 0.025 + lightTint * 0.8),
            .ativo: bright ? stand(0.83, 0.17 * p) : stand(0.45, 0.17 * p),
            .ativoAoPassar: bright ? stand(0.77, 0.16 * p) : stand(0.52, 0.16 * p),
            .sobreAtivo: bright ? stand(0.2, 0.03) : stand(0.985, 0.008),
            .foco: stand(bright ? 0.66 : 0.6, 0.04 + 0.12 * p),
        ]
        let dark: [Role: RGB] = [
            .faixa: ground(black ? 0 : 0.215, black ? 0 : darkTint * 0.8),
            .superficie: ground(black ? 0.165 : 0.268, darkTint * (black ? 0.5 : 1)),
            .pagina: ground(black ? 0 : 0.212, black ? 0 : darkTint * 0.65),
            .cartao: ground(black ? 0.215 : 0.32, darkTint * (black ? 0.6 : 1)),
            .campo: ground(black ? 0.13 : 0.243, darkTint * (black ? 0.4 : 0.8)),
            .selecao: ground(black ? 0.262 : 0.352, darkTint),
            .aoPassar: ground(black ? 0.21 : 0.312, darkTint * 0.9),
            .apertado: ground(black ? 0.33 : 0.425, darkTint),
            .marcaTexto: stand(0.43, 0.035 + 0.07 * p),
            .circuloSite: ground(black ? 0.33 : 0.415, darkTint),
            .divisoria: ground(black ? 0.29 : 0.4, darkTint * 0.85),
            .texto: ground(0.915, 0.006 + darkTint * 0.2),
            .apoio: ground(0.785, 0.012 + darkTint * 0.45),
            .ativo: stand(bright ? 0.83 : 0.72, 0.17 * p),
            .ativoAoPassar: stand(bright ? 0.89 : 0.79, 0.15 * p),
            .sobreAtivo: stand(0.19, 0.03),
            .foco: stand(0.68, 0.04 + 0.12 * p),
        ]

        let s = min(1, max(0, washStrength))
        let hues = s > 0 ? Array(wash.prefix(3)) : []
        // One hue alone washes from the ground into it.
        func washed(_ l: Double, _ c: Double, flat: RGB) -> [RGB] {
            let colors = hues.map { RGB.oklch(l, c, $0) }
            return colors.count == 1 ? [colors[0], flat] : colors
        }
        return Palette(
            light: light, dark: dark,
            lightWash: washed(0.915 - 0.035 * s, 0.015 + 0.095 * s, flat: light[.faixa]!),
            darkWash: washed(black ? 0.12 + 0.1 * s : 0.235 + 0.045 * s, 0.015 + 0.085 * s, flat: dark[.faixa]!))
    }
}
