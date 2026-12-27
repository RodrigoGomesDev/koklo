import Foundation
import Testing

@testable import KokloCore

private let grounds: [Role] = [.faixa, .superficie, .pagina, .cartao]

/// What must be readable, whatever the hues.
private func readable(_ theme: Theme, _ comment: Comment) {
    let palette = theme.palette
    for (colors, wash) in [(palette.light, palette.lightWash), (palette.dark, palette.darkWash)] {
        for ground in grounds.map({ colors[$0]! }) + wash {
            #expect(colors[.texto]!.contrast(with: ground) >= 7, comment)
            #expect(colors[.apoio]!.contrast(with: ground) >= 4.5, comment)
        }
        #expect(colors[.texto]!.contrast(with: colors[.selecao]!) >= 7, comment)
        #expect(colors[.sobreAtivo]!.contrast(with: colors[.ativo]!) >= 4.5, comment)
        #expect(colors.count == Role.allCases.count, comment)
    }
}

@Test func everyThemeCanBeRead() {
    for theme in Theme.all { readable(theme, Comment(rawValue: theme.name)) }
}

@Test func anyHuesCanBeRead() {
    for hue in stride(from: 0.0, to: 360, by: 15) {
        for (tint, punch, black) in [(0.0, 0.0, false), (1.0, 1.0, false), (1.0, 1.0, true)] {
            readable(
                Theme("x", "x", Theme.mine, hue: hue, tint: tint, accent: hue, punch: punch, wash: [hue, hue + 60],
                    washStrength: 1, black: black),
                "matiz \(hue), \(tint), \(punch)")
        }
    }
}

@Test func colorsByLightnessChromaAndHue() {
    #expect(RGB.oklch(1, 0, 0).hex == 0xFFFFFF)
    #expect(RGB.oklch(0, 0, 0).hex == 0)
    // sRGB red, as published for OKLCH.
    #expect(RGB.oklch(0.6279554, 0.2576833, 29.23388).hex == 0xFF0000)
    // More color than the screen has keeps the lightness and the hue.
    let loud = RGB.oklch(0.7, 0.6, 140)
    #expect(loud.green > loud.red && loud.green > loud.blue)
    #expect(RGB(hex: 0x1B263B).text == "#1B263B")
}

@Test func lookIsReadOverItsDefaults() {
    #expect(Look.read(nil) == Look())
    #expect(Look.read("lixo") == Look())
    var look = Look.read(#"{"theme":"mata","sidebar":9999,"newTab":{"clock":true},"spaceThemes":{"2":"acai"}}"#)
    #expect(look.theme == "mata" && look.sidebar == 380)
    #expect(look.newTab.clock && look.newTab.logo && look.newTab.sites)
    #expect(look.theme(space: 1).id == "mata" && look.theme(space: 2).id == "acai")
    look.custom = [Theme("meu", "Meu", Theme.mine, hue: 10, tint: 1, accent: 20, punch: 1)]
    look.theme = "meu"
    look.spaceThemes["3"] = "meu"
    #expect(Look.read(look.written) == look)
    look.remove(custom: "meu")
    #expect(look.theme == "koklo" && look.spaceThemes == ["2": "acai"] && look.custom.isEmpty)
}

@Test func themesHaveTheirOwnNames() {
    #expect(Set(Theme.all.map(\.id)).count == Theme.all.count)
    #expect(Set(Theme.all.map(\.name)).count == Theme.all.count)
    var generator = SystemRandomNumberGenerator()
    for _ in 0..<200 { readable(.random(id: "r", name: "r", using: &generator), "sorteado") }
}
