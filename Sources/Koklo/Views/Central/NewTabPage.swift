import KokloCore
import SwiftUI

/// What the new tab page stands on and what it shows.
struct NewTabPage: View {
    let model: BrowserModel

    private let columns = [GridItem(.adaptive(minimum: 112, maximum: 150), spacing: 12)]

    var body: some View {
        let chosen = Paint.shared.look.newTab
        let photo = Wallpaper.image(chosen.photo, in: model.app.folders.data)

        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Fundo", first: true)
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(Look.NewTab.Ground.allCases, id: \.self) { ground in
                    PickTile(title: Self.name(ground), chosen: ground == chosen.ground) {
                        if ground == .photo && photo == nil {
                            choose()
                        } else {
                            set { $0.ground = ground }
                        }
                    } preview: {
                        NewTabGround(ground: ground, photo: photo, veil: chosen.veil, scale: 0.55)
                    }
                }
            }
            if chosen.ground == .photo {
                CapsuleButton(title: "Escolher outra foto", height: 34) { choose() }.padding(.top, 12)
                SliderRow(
                    title: "Véu sobre a foto", value: chosen.veil, range: 0...0.8,
                    shown: "\(Int((chosen.veil * 100).rounded()))%"
                ) { value in set { $0.veil = value } }
                .padding(.top, 8)
            }

            SectionTitle("O que aparece")
            row("Logo do Koklo", chosen.logo) { $0.logo.toggle() }
            row("Relógio", chosen.clock) { $0.clock.toggle() }
            row("Saudação e data", chosen.greeting) { $0.greeting.toggle() }
            row("Seus sites", chosen.sites) { $0.sites.toggle() }
            row("Seu rastro de hoje", chosen.trail) { $0.trail.toggle() }
            row("Continuar de ontem", chosen.yesterday) { $0.yesterday.toggle() }
            row("Para depois", chosen.later) { $0.later.toggle() }

            SectionTitle("Um bilhete seu")
            TextField(
                "Uma frase para ler toda vez que abrir uma aba",
                text: Binding(get: { chosen.note }, set: { text in set { $0.note = text } })
            )
            .textFieldStyle(.plain)
            .font(Fonts.font(Tela.ajustes.texto, 400))
            .padding(.horizontal, 16)
            .frame(height: 40)
            .background(Cor.campo, in: Capsule())
        }
    }

    private func row(_ title: String, _ on: Bool, _ change: @escaping (inout Look.NewTab) -> Void) -> some View {
        SwitchRow(title: title, on: on) { set(change) }
    }

    private func set(_ change: (inout Look.NewTab) -> Void) {
        model.app.restyle { change(&$0.newTab) }
    }

    private func choose() {
        guard let name = Wallpaper.choose(into: model.app.folders.data) else { return }
        set {
            $0.photo = name
            $0.ground = .photo
        }
    }

    private static func name(_ ground: Look.NewTab.Ground) -> String {
        switch ground {
        case .plain: "Liso"
        case .wash: "Degradê"
        case .dots: "Pontos"
        case .waves: "Ondas"
        case .shells: "Caracóis"
        case .photo: "Uma foto"
        }
    }
}
