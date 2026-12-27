import SwiftUI

/// The mini snail drawing as lines, so its spiral can grow while a page loads.
private nonisolated struct SnailPath: Shape {
    /// The points of one of the drawing's strokes, in the drawing's own coordinates.
    let points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        // The drawing's view box is "112 150 760 764".
        let scale = min(rect.width / 760, rect.height / 764)
        func place(_ point: CGPoint) -> CGPoint {
            CGPoint(x: rect.minX + (point.x - 112) * scale, y: rect.minY + (point.y - 150) * scale)
        }
        path.move(to: place(first))
        points.dropFirst().forEach { path.addLine(to: place($0)) }
        return path
    }
}

@MainActor private enum SnailStrokes {
    /// The spiral first, then the two antennas, read from the guide's file.
    static let all: [[CGPoint]] = {
        guard
            let url = Bundle.main.url(forResource: "caracol-mini-escuro", withExtension: "svg", subdirectory: "Logo"),
            let text = try? String(contentsOf: url, encoding: .utf8)
        else { return [] }
        return text.matches(of: /d="([^"]+)"/).map { match in
            let numbers = String(match.1).split { "ML ".contains($0) }.compactMap { Double($0) }
            return stride(from: 0, to: numbers.count - 1, by: 2).map {
                CGPoint(x: numbers[$0], y: numbers[$0 + 1])
            }
        }
    }()
}

/// The spiral grows with the page. With no progress to follow it curls again and again; with "Reduce
/// motion" it stands still.
struct SnailSpinner: View {
    let progress: Double?
    let side: CGFloat
    @Environment(\.accessibilityReduceMotion) private var still
    @Local private var curled = false

    private static let curl = Animation.timingCurve(0.4, 0, 0.2, 1, duration: Movimento.enrolar.duracao)

    var body: some View {
        let strokes = SnailStrokes.all
        let shown = still ? 1 : progress.map { max(0.18, $0) } ?? (curled ? 1 : 0.18)
        ZStack {
            if let spiral = strokes.first {
                SnailPath(points: spiral)
                    .trim(from: 0, to: shown)
                    .stroke(Cor.texto, style: StrokeStyle(lineWidth: side * 128 / 764, lineCap: .round, lineJoin: .round))
            }
            ForEach(Array(strokes.dropFirst().enumerated()), id: \.offset) { _, antenna in
                SnailPath(points: antenna)
                    .trim(from: 0, to: shown >= 1 ? 1 : 0)
                    .stroke(Cor.texto, style: StrokeStyle(lineWidth: side * 76.8 / 764, lineCap: .round))
            }
        }
        .animation(still ? nil : Self.curl, value: shown)
        .frame(width: side, height: side)
        .onAppear {
            guard progress == nil, !still else { return }
            withAnimation(Self.curl.repeatForever(autoreverses: true)) { curled = true }
        }
        .accessibilityLabel("Carregando")
    }
}
