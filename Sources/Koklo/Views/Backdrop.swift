import AppKit
import KokloCore
import SwiftUI

extension Color {
    init(_ rgb: RGB) { self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue) }
}

/// The window's ground, behind the sidebar and around the page: the theme's color, its wash and, if chosen, the
/// desktop showing through and a grain over it all.
struct Backdrop: View {
    var body: some View {
        let paint = Paint.shared
        let glass = paint.look.glass
        ZStack {
            if glass { Glass() }
            Cor.faixa.opacity(glass ? 0.6 : 1)
            if !paint.wash.isEmpty {
                LinearGradient(colors: paint.wash, startPoint: .top, endPoint: .bottom).opacity(glass ? 0.65 : 1)
            }
            if paint.look.grain > 0 {
                Image(nsImage: Noise.image)
                    .resizable(resizingMode: .tile)
                    .opacity(paint.look.grain * 0.45)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

private struct Glass: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// Light and dark specks, the same ones every time.
@MainActor private enum Noise {
    static let image: NSImage = {
        let side = 192
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        for pixel in 0..<(side * side) {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let value = Int(seed >> 56)
            let alpha = UInt8(abs(value - 127) / 2)
            let ink: UInt8 = value > 127 ? alpha : 0
            bytes.replaceSubrange((pixel * 4)..<(pixel * 4 + 4), with: [ink, ink, ink, alpha])
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
            let picture = CGImage(
                width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { return NSImage() }
        // Two specks to a point, as fine as a Retina screen shows.
        return NSImage(cgImage: picture, size: NSSize(width: side / 2, height: side / 2))
    }()
}

/// What the new tab page stands on.
struct NewTabGround: View {
    let ground: Look.NewTab.Ground
    var photo: NSImage?
    var veil = 0.25
    /// Smaller drawings for the samples in the settings.
    var scale: CGFloat = 1

    var body: some View {
        ZStack {
            Cor.superficie
            switch ground {
            case .plain: EmptyView()
            case .wash:
                LinearGradient(
                    colors: Paint.shared.wash.isEmpty ? [Cor.marcaTexto, Cor.superficie] : Paint.shared.wash,
                    startPoint: .topLeading, endPoint: .bottomTrailing)
            case .dots: dots
            case .waves: waves
            case .shells: shells
            case .photo:
                if let photo {
                    Color.clear
                        .overlay { Image(nsImage: photo).resizable().scaledToFill() }
                        .clipped()
                    Cor.superficie.opacity(veil)
                } else {
                    Image(systemName: "photo").font(.system(size: 22 * scale)).foregroundStyle(Cor.apoio)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var dots: some View {
        let ink = Cor.divisoria
        let step = 22 * scale
        return Canvas { context, size in
            var path = SwiftUI.Path()
            for x in stride(from: step / 2, to: size.width, by: step) {
                for y in stride(from: step / 2, to: size.height, by: step) {
                    path.addEllipse(in: CGRect(x: x, y: y, width: 2.4, height: 2.4))
                }
            }
            context.fill(path, with: .color(ink))
        }
    }

    private var waves: some View {
        let ink = Cor.divisoria
        let step = 38 * scale
        return Canvas { context, size in
            for (row, y) in stride(from: step / 2, to: size.height + step, by: step).enumerated() {
                var path = SwiftUI.Path()
                for x in stride(from: 0, through: size.width + 6, by: 6) {
                    let point = CGPoint(x: x, y: y + sin(x / (26 * scale) + Double(row) * 0.9) * 7 * scale)
                    if x == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
                context.stroke(path, with: .color(ink.opacity(0.7)), lineWidth: 1.4)
            }
        }
    }

    /// Snail shells, the app's own animal.
    private var shells: some View {
        let ink = Cor.divisoria
        let cell = 78 * scale
        return Canvas { context, size in
            var shell = SwiftUI.Path()
            for step in 0...90 {
                let turn = Double(step) / 90 * 5 * .pi
                let radius = Double(step) / 90 * 17 * scale
                let point = CGPoint(x: cos(turn) * radius, y: sin(turn) * radius)
                if step == 0 { shell.move(to: point) } else { shell.addLine(to: point) }
            }
            for (row, y) in stride(from: cell / 2, to: size.height + cell, by: cell * 0.86).enumerated() {
                for x in stride(from: row.isMultiple(of: 2) ? cell / 2 : 0, to: size.width + cell, by: cell) {
                    var copy = context
                    copy.translateBy(x: x, y: y)
                    copy.stroke(shell, with: .color(ink.opacity(0.75)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                }
            }
        }
    }
}

/// The photo of the new tab page, read once from the app's folder.
@MainActor enum Wallpaper {
    private static var cache: (path: String, image: NSImage)?

    static func folder(in data: URL) -> URL { data.appending(path: "wallpaper") }

    static func image(_ name: String, in data: URL) -> NSImage? {
        guard !name.isEmpty else { return nil }
        let path = folder(in: data).appending(path: name).path
        if let cache, cache.path == path { return cache.image }
        guard let image = NSImage(contentsOfFile: path) else { return nil }
        cache = (path, image)
        return image
    }

    /// Asks for a picture and keeps a copy of it, so moving or deleting the original changes nothing.
    static func choose(into data: URL) -> String? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.prompt = "Usar"
        guard panel.runModal() == .OK, let chosen = panel.url else { return nil }
        let files = FileManager.default
        let folder = folder(in: data)
        let name = "\(UUID().uuidString).\(chosen.pathExtension.lowercased())"
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            try files.copyItem(at: chosen, to: folder.appending(path: name))
        } catch {
            return nil
        }
        // Only the one in use is kept.
        for other in (try? files.contentsOfDirectory(atPath: folder.path)) ?? [] where other != name {
            try? files.removeItem(at: folder.appending(path: other))
        }
        return name
    }
}
