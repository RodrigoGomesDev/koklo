import KokloCore
import SwiftUI

/// Every theme, the ones made here and the colors of those.
struct ThemesPage: View {
    let model: BrowserModel
    /// Whether what is picked is only for this space. nil follows what the space has.
    @Local private var onlyHere: Bool?

    private let columns = [GridItem(.adaptive(minimum: 112, maximum: 150), spacing: 12)]

    var body: some View {
        let look = Paint.shared.look
        let spaces = model.spaces
        let space = model.space
        let local = spaces.count > 1 && (onlyHere ?? (look.spaceThemes[String(space)] != nil))
        let chosen = local ? look.theme(space: space).id : look.theme
        let groups = Theme.all.map(\.group).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }

        VStack(alignment: .leading, spacing: 0) {
            Segments(
                options: [(Look.Mode.auto, "Como o Mac"), (.light, "Claro"), (.dark, "Escuro")], chosen: look.mode
            ) { mode in model.app.restyle { $0.mode = mode } }

            if spaces.count > 1, let here = spaces.first(where: { $0.id == space }) {
                Segments(options: [(false, "Em todos os espaços"), (true, "Só em \(here.name)")], chosen: local) { only in
                    onlyHere = only
                    model.app.restyle { look in
                        if only {
                            look.spaceThemes[String(space)] = look.theme(space: space).id
                        } else {
                            look.spaceThemes[String(space)] = nil
                        }
                    }
                }
                .padding(.top, 10)
                if local { Note("Este espaço veste um tema só dele. Troque de espaço para escolher o de cada um.") }
            }

            SectionTitle(Theme.mine)
            if !look.custom.isEmpty {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(look.custom) { theme in tile(theme, chosen: chosen, local: local) }
                }
                .padding(.bottom, 12)
            }
            HStack(spacing: 8) {
                CapsuleButton(title: "Criar um tema", height: 36) { create(from: chosen, local: local) }
                CapsuleButton(title: "Sortear", height: 36) { draw(local: local) }
            }

            if let theme = look.custom.first(where: { $0.id == chosen }) {
                ThemeEditor(model: model, theme: theme)
            } else {
                Note("Crie um tema para mexer nas cores dele como quiser.")
            }

            ForEach(groups, id: \.self) { group in
                SectionTitle(group)
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(Theme.all.filter { $0.group == group }) { theme in
                        tile(theme, chosen: chosen, local: local)
                    }
                }
            }
        }
    }

    private func tile(_ theme: Theme, chosen: String, local: Bool) -> some View {
        PickTile(title: theme.name.isEmpty ? "Sem nome" : theme.name, chosen: theme.id == chosen) {
            wear(theme.id, local: local)
        } preview: {
            ThemeSwatch(palette: Paint.palette(theme))
        }
        .contextMenu {
            Button("Criar um Tema a Partir Deste") { create(from: theme.id, local: local) }
            if theme.isMine {
                Button("Apagar") { model.app.restyle { $0.remove(custom: theme.id) } }
            }
        }
    }

    private func wear(_ id: String, local: Bool) {
        let space = String(model.space)
        model.app.restyle { look in
            if local { look.spaceThemes[space] = id } else { look.theme = id }
        }
    }

    /// A theme of one's own that starts as the one on screen.
    private func create(from id: String, local: Bool) {
        let look = Paint.shared.look
        var theme = look.themes.first { $0.id == id } ?? Theme.house
        theme.id = UUID().uuidString
        theme.name = "Meu tema \(look.custom.count + 1)"
        theme.group = Theme.mine
        add(theme, local: local)
    }

    /// Hues by chance. The one drawn before gives its place, unless it was given a name.
    private func draw(local: Bool) {
        var generator = SystemRandomNumberGenerator()
        add(.random(id: UUID().uuidString, name: "Sorteado", using: &generator), local: local)
    }

    private func add(_ theme: Theme, local: Bool) {
        let space = String(model.space)
        model.app.restyle { look in
            if theme.name == "Sorteado" {
                for old in look.custom where old.name == "Sorteado" { look.remove(custom: old.id) }
            }
            look.custom.append(theme)
            if local { look.spaceThemes[space] = theme.id } else { look.theme = theme.id }
        }
    }
}

/// A theme drawn small: the sidebar, the page and what stands out.
struct ThemeSwatch: View {
    let palette: Palette
    @Environment(\.colorScheme) private var scheme

    private func color(_ role: Role) -> Color { Color((scheme == .dark ? palette.dark : palette.light)[role]!) }

    var body: some View {
        let wash = scheme == .dark ? palette.darkWash : palette.lightWash
        ZStack {
            color(.faixa)
            if !wash.isEmpty {
                LinearGradient(colors: wash.map { Color($0) }, startPoint: .top, endPoint: .bottom)
            }
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 4) {
                    Capsule().fill(color(.superficie)).frame(height: 8)
                    RoundedRectangle(cornerRadius: 3).fill(color(.cartao)).frame(height: 10)
                    Capsule().fill(color(.texto)).frame(width: 24, height: 3)
                    Capsule().fill(color(.apoio)).frame(width: 18, height: 3)
                    Spacer(minLength: 0)
                    HStack(spacing: 3) {
                        Circle().fill(color(.ativo)).frame(width: 10, height: 10)
                        Circle().fill(color(.foco)).frame(width: 10, height: 10)
                    }
                }
                .frame(width: 32)
                RoundedRectangle(cornerRadius: 6)
                    .fill(color(.pagina))
                    .overlay(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 5) {
                            Capsule().fill(color(.texto)).frame(width: 34, height: 4)
                            Capsule().fill(color(.marcaTexto)).frame(width: 44, height: 6)
                            Capsule().fill(color(.apoio)).frame(width: 28, height: 3)
                            Capsule().fill(color(.ativo)).frame(width: 24, height: 10)
                        }
                        .padding(8)
                    }
            }
            .padding(7)
        }
        .accessibilityHidden(true)
    }
}
