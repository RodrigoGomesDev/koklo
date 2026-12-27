import KokloCore
import SwiftUI

/// Where the sidebar goes, how roomy and round things are, the letters and the texture.
struct ShapesPage: View {
    let model: BrowserModel

    private let columns = [GridItem(.adaptive(minimum: 112, maximum: 150), spacing: 12)]

    var body: some View {
        let look = Paint.shared.look

        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Barra lateral", first: true)
            Segments(options: [(Look.Side.left, "Na esquerda"), (.right, "Na direita")], chosen: look.side) { side in
                model.app.restyle { $0.side = side }
            }
            SliderRow(
                title: "Largura", value: look.sidebar, range: Look.widths, shown: "\(Int(look.sidebar))"
            ) { value in model.app.restyle { $0.sidebar = value.rounded() } }
            .padding(.top, 8)
            Note("Também dá para puxar a borda da barra com o mouse.")

            SectionTitle("Altura das linhas")
            Segments(
                options: [(Look.Density.compact, "Justa"), (.normal, "Normal"), (.roomy, "Folgada")],
                chosen: look.density
            ) { density in model.app.restyle { $0.density = density } }

            SectionTitle("Cantos")
            Segments(
                options: [(Look.Corners.square, "Retos"), (.soft, "Suaves"), (.round, "Redondos")],
                chosen: look.corners
            ) { corners in model.app.restyle { $0.corners = corners } }

            SectionTitle("Moldura da página")
            Segments(options: [(0.0, "Sem"), (8, "Fina"), (16, "Larga")], chosen: look.margin) { margin in
                model.app.restyle { $0.margin = margin }
            }

            SectionTitle("Letra")
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(Look.Face.allCases, id: \.self) { face in
                    PickTile(title: Self.name(face), chosen: face == look.face, height: 58) {
                        model.app.restyle { $0.face = face }
                    } preview: {
                        ZStack {
                            Cor.cartao
                            Text("Aa 123").font(Font(Fonts.nsFont(21, 600, face: face) as CTFont))
                        }
                    }
                }
            }
            SliderRow(
                title: "Tamanho", value: look.scale, range: 0.85...1.25,
                shown: "\(Int((look.scale * 100).rounded()))%"
            ) { value in model.app.restyle { $0.scale = (value * 20).rounded() / 20 } }
            .padding(.top, 8)

            SectionTitle("Textura")
            SliderRow(
                title: "Granulado", value: look.grain, range: 0...1, shown: "\(Int((look.grain * 100).rounded()))%"
            ) { value in model.app.restyle { $0.grain = value } }
            SwitchRow(title: "Vidro: o que está atrás da janela aparece", on: look.glass) {
                model.app.restyle { $0.glass.toggle() }
            }

            SectionTitle("Topo da barra")
            SwitchRow(title: "Mostrar o endereço", on: look.address) { model.app.restyle { $0.address.toggle() } }
            HStack(spacing: 14) {
                Text("Fixados por linha").font(Fonts.font(Tela.ajustes.texto, 400))
                Segments(options: (2...6).map { ($0, "\($0)") }, chosen: look.tilesPerRow) { count in
                    model.app.restyle { $0.tilesPerRow = count }
                }
            }
            .padding(.leading, Medida.linha.recuo)
            .frame(height: Tela.ajustes.linha)

            SectionTitle("Atalhos no rodapé")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 122), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) {
                ForEach(Panel.allCases, id: \.self) { panel in
                    let on = look.footer.contains(panel.rawValue)
                    Chip(title: panel.label, symbol: panel.symbol, on: on) {
                        model.app.restyle { look in
                            look.footer = Look.footerButtons.filter {
                                $0 == panel.rawValue ? !on : look.footer.contains($0)
                            }
                        }
                    }
                }
            }
            Note("Todos ficam no botão de quadradinhos. Aqui você deixa a um clique os que mais usa.")
        }
    }

    private static func name(_ face: Look.Face) -> String {
        switch face {
        case .koklo: "Koklo"
        case .system: "Do Mac"
        case .rounded: "Arredondada"
        case .serif: "Com serifa"
        case .mono: "De máquina"
        }
    }
}
