import AppKit
import CoreText
import SwiftUI

nonisolated struct TypeStyle {
    let size: CGFloat
    let weight: CGFloat
    @MainActor var font: Font { Fonts.font(size, weight) }
}

extension NSColor {
    nonisolated convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1)
    }
}

extension Color {
    /// A color that follows light and dark, and "Increase contrast" when a second pair is given.
    nonisolated static func dynamic(_ light: UInt32, _ dark: UInt32, increased: (UInt32, UInt32)? = nil) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let match = appearance.bestMatch(from: [
                    .aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
                ])
                let isDark = match == .darkAqua || match == .accessibilityHighContrastDarkAqua
                let wantsContrast =
                    match == .accessibilityHighContrastAqua || match == .accessibilityHighContrastDarkAqua
                if wantsContrast, let increased { return NSColor(hex: isDark ? increased.1 : increased.0) }
                return NSColor(hex: isDark ? dark : light)
            })
    }
}

/// Hanken Grotesk, shipped inside the app. It is a variable font, so any weight from 100 to 900 works.
@MainActor enum Fonts {
    private static var cache: [String: Font] = [:]

    static func register() {
        guard
            let url = Bundle.main.url(forResource: "HankenGrotesk-latino", withExtension: "ttf", subdirectory: "Fonts")
        else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }

    static func font(_ size: CGFloat, _ weight: CGFloat) -> Font {
        let key = "\(size)/\(weight)"
        if let cached = cache[key] { return cached }
        let font = Font(nsFont(size, weight) as CTFont)
        cache[key] = font
        return font
    }

    static func nsFont(_ size: CGFloat, _ weight: CGFloat) -> NSFont {
        let weightAxis = 0x7767_6874  // "wght"
        let descriptor = NSFontDescriptor(fontAttributes: [
            .family: Tipo.familia,
            NSFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [weightAxis: weight],
        ])
        return NSFont(descriptor: descriptor, size: size) ?? .systemFont(ofSize: size)
    }
}

/// The guide's logo files. "claro" is the light drawing, for dark backgrounds.
@MainActor enum Art {
    private static var cache: [String: NSImage] = [:]

    static func image(_ name: String) -> NSImage {
        if let cached = cache[name] { return cached }
        let url = Bundle.main.url(forResource: name, withExtension: "svg", subdirectory: "Logo")
        let image = url.flatMap { NSImage(contentsOf: $0) } ?? NSImage()
        cache[name] = image
        return image
    }
}

struct Wordmark: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Image(nsImage: Art.image(scheme == .dark ? "koklo-claro" : "koklo-escuro"))
            .resizable()
            .aspectRatio(contentMode: .fit)
            .accessibilityLabel("Koklo")
    }
}

/// The snail has three drawings: mini up to 20 px, medium up to 48 px, large above that.
struct Snail: View {
    let side: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let drawing = side <= 20 ? "mini" : side <= 48 ? "medio" : "grande"
        Image(nsImage: Art.image("caracol-\(drawing)-\(scheme == .dark ? "claro" : "escuro")"))
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }
}
