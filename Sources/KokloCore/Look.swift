import Foundation

/// A set of colors by its seeds. The one called "koklo" is the guide's own, drawn by hand.
public struct Theme: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var group: String
    /// Hue of the grounds, in degrees, and how much of it they take, 0 to 1.
    public var hue: Double
    public var tint: Double
    /// Hue and strength of what stands out.
    public var accent: Double
    public var punch: Double
    /// Hues washed behind the sidebar, up to three, and how strong.
    public var wash: [Double]
    public var washStrength: Double
    /// In the dark, true black.
    public var black: Bool

    public init(
        _ id: String, _ name: String, _ group: String, hue: Double, tint: Double, accent: Double, punch: Double,
        wash: [Double] = [], washStrength: Double = 0, black: Bool = false
    ) {
        self.id = id
        self.name = name
        self.group = group
        self.hue = hue
        self.tint = tint
        self.accent = accent
        self.punch = punch
        self.wash = wash
        self.washStrength = washStrength
        self.black = black
    }

    public static let mine = "Meus temas"

    public var isMine: Bool { group == Self.mine }

    public static let house = Theme("koklo", "Koklo", "Da casa", hue: 255, tint: 0.55, accent: 255, punch: 0.45)

    public static let all: [Theme] = [
        house,
        Theme("papel", "Papel", "Da casa", hue: 75, tint: 0.45, accent: 45, punch: 0.55),
        Theme("grafite", "Grafite", "Da casa", hue: 260, tint: 0.05, accent: 260, punch: 0.12),
        Theme("meia-noite", "Meia-noite", "Da casa", hue: 272, tint: 0.95, accent: 255, punch: 0.85),
        Theme("preto", "Preto", "Da casa", hue: 260, tint: 0, accent: 250, punch: 0.65, black: true),
        Theme("contraste", "Alto contraste", "Da casa", hue: 0, tint: 0, accent: 95, punch: 1, black: true),

        Theme("mata", "Mata", "Natureza", hue: 155, tint: 0.75, accent: 155, punch: 0.8),
        Theme("mare", "Maré", "Natureza", hue: 215, tint: 0.65, accent: 205, punch: 0.8, wash: [205, 170], washStrength: 0.55),
        Theme("serra", "Serra", "Natureza", hue: 238, tint: 0.4, accent: 230, punch: 0.55, wash: [255, 200], washStrength: 0.35),
        Theme("cerrado", "Cerrado", "Natureza", hue: 55, tint: 0.7, accent: 40, punch: 0.85),
        Theme("ipe", "Ipê", "Natureza", hue: 98, tint: 0.6, accent: 92, punch: 0.95, wash: [98, 70], washStrength: 0.55),
        Theme("jacaranda", "Jacarandá", "Natureza", hue: 300, tint: 0.6, accent: 297, punch: 0.8, wash: [292, 262], washStrength: 0.55),
        Theme("musgo", "Musgo", "Natureza", hue: 125, tint: 0.45, accent: 138, punch: 0.45),
        Theme("areia", "Areia", "Natureza", hue: 82, tint: 0.6, accent: 58, punch: 0.6, wash: [85, 55], washStrength: 0.3),
        Theme("aurora", "Aurora", "Natureza", hue: 230, tint: 0.6, accent: 170, punch: 0.9, wash: [170, 240, 312], washStrength: 0.85),

        Theme("acai", "Açaí", "Doces", hue: 325, tint: 0.9, accent: 330, punch: 0.75, wash: [325, 292], washStrength: 0.6),
        Theme("goiaba", "Goiaba", "Doces", hue: 12, tint: 0.7, accent: 8, punch: 0.85),
        Theme("caju", "Caju", "Doces", hue: 42, tint: 0.75, accent: 34, punch: 0.95, wash: [30, 72], washStrength: 0.6),
        Theme("limao", "Limão", "Doces", hue: 122, tint: 0.65, accent: 118, punch: 1),
        Theme("chiclete", "Chiclete", "Doces", hue: 345, tint: 0.75, accent: 352, punch: 0.9, wash: [345, 230], washStrength: 0.75),
        Theme("brigadeiro", "Brigadeiro", "Doces", hue: 50, tint: 0.55, accent: 62, punch: 0.45),
        Theme("pitaya", "Pitaya", "Doces", hue: 355, tint: 0.85, accent: 350, punch: 1, wash: [356, 302], washStrength: 0.65),

        Theme("vapor", "Vapor", "Neon", hue: 295, tint: 0.95, accent: 200, punch: 0.95, wash: [335, 282, 222], washStrength: 1),
        Theme("terminal", "Terminal", "Neon", hue: 150, tint: 0.5, accent: 145, punch: 1, black: true),
        Theme("brasa", "Brasa", "Neon", hue: 20, tint: 0.35, accent: 24, punch: 1, wash: [20], washStrength: 0.45),
        Theme("ultravioleta", "Ultravioleta", "Neon", hue: 285, tint: 1, accent: 305, punch: 1, wash: [272, 322], washStrength: 0.85),
        Theme("por-do-sol", "Pôr do sol", "Neon", hue: 22, tint: 0.8, accent: 36, punch: 0.95, wash: [68, 12, 312], washStrength: 0.95),
        Theme("eletrico", "Elétrico", "Neon", hue: 262, tint: 0.95, accent: 225, punch: 1, wash: [262, 205], washStrength: 0.75),
    ]

    /// A theme of one's own, with hues drawn by chance.
    public static func random(id: String, name: String, using generator: inout some RandomNumberGenerator) -> Theme {
        let hue = Double.random(in: 0..<360, using: &generator).rounded()
        // What stands out keeps near the grounds or faces them.
        let turn = [0.0, 30, -30, 150, 180, 210].randomElement(using: &generator)!
        var wash: [Double] = []
        if Bool.random(using: &generator) {
            let spread = Double.random(in: 30...90, using: &generator).rounded()
            wash = [hue, (hue + spread).truncatingRemainder(dividingBy: 360)]
            if Bool.random(using: &generator) { wash.append((hue + 2 * spread).truncatingRemainder(dividingBy: 360)) }
        }
        return Theme(
            id, name, mine, hue: hue, tint: Double.random(in: 0.35...1, using: &generator),
            accent: (hue + turn + 360).truncatingRemainder(dividingBy: 360),
            punch: Double.random(in: 0.6...1, using: &generator), wash: wash,
            washStrength: wash.isEmpty ? 0 : Double.random(in: 0.4...1, using: &generator))
    }
}

/// How the person likes the app to look. Kept as one piece of text, and read over the defaults, so that a setting
/// added later finds its default in what was saved before.
public struct Look: Codable, Equatable, Sendable {
    public enum Mode: String, Codable, CaseIterable, Sendable { case auto, light, dark }
    public enum Side: String, Codable, CaseIterable, Sendable { case left, right }
    public enum Density: String, Codable, CaseIterable, Sendable { case compact, normal, roomy }
    public enum Corners: String, Codable, CaseIterable, Sendable { case square, soft, round }
    public enum Face: String, Codable, CaseIterable, Sendable { case koklo, system, rounded, serif, mono }

    public struct NewTab: Codable, Equatable, Sendable {
        public enum Ground: String, Codable, CaseIterable, Sendable { case plain, wash, dots, waves, shells, photo }

        public var ground = Ground.plain
        /// The file of the photo, in the app's folder.
        public var photo = ""
        /// How much the photo is covered, so words stay readable over it.
        public var veil = 0.25
        public var logo = true
        public var clock = false
        public var greeting = false
        public var sites = true
        public var trail = true
        public var yesterday = true
        public var later = true
        /// A line of one's own.
        public var note = ""

        public init() {}
    }

    public static let widths = 200.0...380.0
    /// The panels that can be kept at the foot of the sidebar, one click away.
    public static let footerButtons = ["path", "memory", "ask", "favorites", "downloads", "archive", "weight", "notes", "spent"]

    public var theme = Theme.house.id
    /// Spaces that wear a theme of their own, by their number.
    public var spaceThemes: [String: String] = [:]
    public var custom: [Theme] = []
    public var mode = Mode.auto
    public var side = Side.left
    public var sidebar = 248.0
    public var density = Density.normal
    public var corners = Corners.soft
    /// Around the page.
    public var margin = 8.0
    public var face = Face.koklo
    public var scale = 1.0
    public var grain = 0.0
    public var glass = false
    public var tilesPerRow = 4
    public var address = true
    public var footer: [String] = []
    public var newTab = NewTab()

    public init() {}

    public var themes: [Theme] { Theme.all + custom }

    /// What a space wears: its own theme, or everyone's.
    public func theme(space: Int64?) -> Theme {
        let own = space.flatMap { spaceThemes[String($0)] }
        return themes.first { $0.id == own } ?? themes.first { $0.id == theme } ?? Theme.house
    }

    /// Takes a theme of one's own away, along with every place that wore it.
    public mutating func remove(custom id: String) {
        custom.removeAll { $0.id == id }
        spaceThemes = spaceThemes.filter { $0.value != id }
        if theme == id { theme = Theme.house.id }
    }

    public static func read(_ text: String?) -> Look {
        let fallback = Look()
        guard let text, let saved = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
            let base = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(fallback)) as? [String: Any]
        else { return fallback }
        func merged(_ base: [String: Any], _ over: [String: Any]) -> [String: Any] {
            var out = base
            for (key, value) in over {
                // Only the settings' own groups are merged; a list of names by number is taken as it is.
                if key == "newTab", let inner = base[key] as? [String: Any], let value = value as? [String: Any] {
                    out[key] = merged(inner, value)
                } else {
                    out[key] = value
                }
            }
            return out
        }
        guard let data = try? JSONSerialization.data(withJSONObject: merged(base, saved)),
            var look = try? JSONDecoder().decode(Look.self, from: data)
        else { return fallback }
        look.sidebar = min(widths.upperBound, max(widths.lowerBound, look.sidebar))
        look.tilesPerRow = min(6, max(2, look.tilesPerRow))
        look.scale = min(1.25, max(0.85, look.scale))
        look.margin = min(16, max(0, look.margin))
        look.grain = min(1, max(0, look.grain))
        look.newTab.veil = min(0.8, max(0, look.newTab.veil))
        return look
    }

    public var written: String {
        (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }
}

extension Store {
    public var look: Look {
        get { Look.read(setting("look")) }
        set { try? set("look", newValue.written) }
    }
}
