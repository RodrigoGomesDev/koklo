import KokloCore
import SwiftUI

/// What the app takes of the Mac's memory, tab by tab, and a limit to keep it under.
struct WeightPanelView: View {
    let model: BrowserModel
    /// The limit is kept in the store, which the views do not watch.
    @Local private var chosen: Int?

    var body: some View {
        let limit = chosen ?? model.app.store.weightLimit
        let heaviest = model.weighed.first?.bytes ?? 0
        // With no limit, the meter is against all the memory of the Mac.
        let whole = limit > 0 ? limit * Weight.gigabyte : Int(ProcessInfo.processInfo.physicalMemory)

        PanelFrame(model: model, panel: .weight, subtitle: "Quanto o Koklo está usando") {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(model.weight > 0 ? Weight.text(model.weight) : "…")
                        .font(Fonts.font(30, 650))
                        .monospacedDigit()
                    Text("de \(Weight.text(whole))\(limit > 0 ? "" : " do Mac")")
                        .font(Tipo.detalhe.font)
                        .foregroundStyle(Cor.apoio)
                }
                Meter(part: Double(model.weight) / Double(max(1, whole)), height: 10)
                    .padding(.top, 8)
                Text("Limite").font(Fonts.font(12, 600)).foregroundStyle(Cor.apoio).padding(.top, 14).padding(.bottom, 6)
                Segments(options: Weight.limits.map { ($0, $0 == 0 ? "Sem" : "\($0) GB") }, chosen: limit) { value in
                    chosen = value
                    model.app.store.weightLimit = value
                    Task {
                        await model.app.keepUnderLimit()
                        await model.weigh()
                    }
                }
                Text(
                    limit > 0
                        ? "Passando disso, as abas paradas há mais tempo entram no casco."
                        : "Com um limite, as abas paradas entram no casco para não passar dele."
                )
                .font(Tipo.detalhe.font)
                .foregroundStyle(Cor.apoio)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            }
            .padding(.horizontal, Tela.painel.subtituloLado)
            .padding(.bottom, 12)

            Hairline().padding(.horizontal, Tela.painel.listaLado)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.weighed) { row($0, heaviest: heaviest) }
                }
                .padding(.horizontal, Tela.painel.listaLado)
                .padding(.vertical, 6)
            }
        }
        .task {
            while !Task.isCancelled {
                await model.weigh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func row(_ tab: BrowserModel.Weighed, heaviest: Int) -> some View {
        let asleep = tab.state == .asleep
        return VStack(spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    model.select(tab.id)
                } label: {
                    HStack(spacing: 8) {
                        SiteCircle(
                            icons: model.app.icons, url: tab.url, letter: tab.letter, side: Tela.lado.icone,
                            size: Tela.lado.letra)
                        Text(tab.title).font(Fonts.font(13, 550)).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(tab.title)
                if asleep {
                    Snail(side: 14)
                    Text("no casco").font(Tipo.detalhe.font)
                } else {
                    Text(Weight.text(tab.bytes)).font(Tipo.detalhe.font).monospacedDigit().foregroundStyle(Cor.apoio)
                }
            }
            if !asleep {
                HStack(spacing: 8) {
                    Meter(part: Double(tab.bytes) / Double(max(1, heaviest)), height: 6)
                    switch tab.state {
                    case .idle:
                        QuietButton(title: "Recolher", size: 12) { Task { await model.rest(tab.id) } }
                    case .onScreen:
                        Text("na tela").font(Fonts.font(12, 500)).foregroundStyle(Cor.apoio)
                    case .held(let why):
                        Text(why).font(Fonts.font(12, 500)).foregroundStyle(Cor.apoio).lineLimit(1)
                    case .asleep:
                        EmptyView()
                    }
                }
                .frame(height: 20)
            }
        }
        .foregroundStyle(asleep ? Cor.apoio : Cor.texto)
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
    }
}

private struct Meter: View {
    let part: Double
    let height: CGFloat

    var body: some View {
        GeometryReader { bar in
            ZStack(alignment: .leading) {
                Capsule().fill(Cor.circuloSite)
                Capsule().fill(Cor.ativo).frame(width: bar.size.width * min(1, max(0, part)))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}
