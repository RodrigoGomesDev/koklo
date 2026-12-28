import KokloCore
import SwiftUI

/// Where the reading time went, today or along the week.
struct SpentPanelView: View {
    let model: BrowserModel
    @Local private var days = 1

    var body: some View {
        let _ = model.app.changes
        let week = model.app.store.spent(days: 7)
        let spent = days == 7 ? week : model.app.store.spent(days: 1)
        let longest = spent.sites.first?.seconds ?? 0

        PanelFrame(model: model, panel: .spent, subtitle: "Páginas na tela, com o Koklo na frente") {
            VStack(alignment: .leading, spacing: 0) {
                Segments(options: [(1, "Hoje"), (7, "7 dias")], chosen: days) { days = $0 }
                Text(Spent.text(spent.total))
                    .font(Fonts.font(30, 650))
                    .monospacedDigit()
                    .padding(.top, 12)
                if days == 7 { bars(week.days) }
            }
            .padding(.horizontal, Tela.painel.subtituloLado)
            .padding(.bottom, 14)

            Hairline().padding(.horizontal, Tela.painel.listaLado)

            if spent.sites.isEmpty {
                EmptyNote(title: "Nada contado ainda", text: "O tempo aparece conforme você lê.")
                    .padding(.top, 24)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(spent.sites.prefix(30)) { row($0, longest: longest) }
                    }
                    .padding(.horizontal, Tela.painel.listaLado)
                    .padding(.vertical, 6)
                }
            }
        }
    }

    private func bars(_ days: [Spent.Day]) -> some View {
        let most = max(1, days.map(\.seconds).max() ?? 1)
        return HStack(alignment: .bottom, spacing: 6) {
            ForEach(days) { day in
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Calendar.current.isDateInToday(day.date) ? Cor.ativo : Cor.circuloSite)
                        .frame(height: max(3, 56 * day.seconds / most))
                    Text(day.date.formatted(.dateTime.weekday(.narrow).locale(Locale(identifier: "pt_BR"))))
                        .font(Fonts.font(11, 600))
                        .foregroundStyle(Cor.apoio)
                }
                .frame(maxWidth: .infinity)
                .help(Spent.text(day.seconds))
                .accessibilityElement()
                .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "pt_BR"))))
                .accessibilityValue(Spent.text(day.seconds))
            }
        }
        .frame(height: 76, alignment: .bottom)
        .padding(.top, 10)
    }

    private func row(_ item: Spent.Site, longest: TimeInterval) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                SiteCircle(
                    icons: model.app.icons, url: item.url, letter: Site.letter(item.url), side: Tela.lado.icone,
                    size: Tela.lado.letra)
                Text(PathText.siteName(item.site)).font(Fonts.font(13, 550)).lineLimit(1)
                Spacer(minLength: 0)
                Text(Spent.text(item.seconds)).font(Tipo.detalhe.font).monospacedDigit().foregroundStyle(Cor.apoio)
            }
            GeometryReader { bar in
                ZStack(alignment: .leading) {
                    Capsule().fill(Cor.circuloSite)
                    Capsule().fill(Cor.ativo).frame(width: bar.size.width * item.seconds / max(1, longest))
                }
            }
            .frame(height: 6)
            .accessibilityHidden(true)
        }
        .padding(8)
    }
}
