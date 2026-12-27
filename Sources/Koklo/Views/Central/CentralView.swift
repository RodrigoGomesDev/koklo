import KokloCore
import SwiftUI

/// Everything that can be set, in one place over the page. The sidebar stays beside it, so a change shows at once.
struct CentralView: View {
    let model: BrowserModel
    let page: Central

    var body: some View {
        GeometryReader { area in
            // On a narrow window the list of pages keeps only its icons.
            let narrow = area.size.width < 640
            HStack(spacing: 0) {
                pages(narrow: narrow)
                Rectangle().fill(Cor.divisoria).frame(width: 1)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(page.label)
                            .font(Tipo.tituloPainel.font)
                            .tracking(Tela.painel.tituloEspacamento)
                            .accessibilityAddTraits(.isHeader)
                        Hairline().padding(.vertical, Tela.ajustes.secaoLinha)
                        content
                    }
                    .frame(maxWidth: 720, alignment: .leading)
                    .padding(.horizontal, narrow ? 18 : 30)
                    .padding(.vertical, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                // Each page starts at its top.
                .id(page)
            }
            .overlay(alignment: .topTrailing) {
                RoundButton(
                    symbol: "xmark", label: "Fechar os ajustes", side: Tela.painel.fechar,
                    pointSize: Tela.painel.fecharPonto
                ) { model.closeCentral() }
                .padding(14)
            }
        }
        .background(Cor.superficie)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Ajustes")
    }

    private func pages(narrow: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Central.allCases, id: \.self) { item in
                RowButton(
                    selected: item == page, height: Paint.shared.row, corner: Paint.shared.rowCorner, inset: 11,
                    action: { model.openCentral(item) }
                ) {
                    HStack(spacing: 10) {
                        Image(systemName: item.symbol).font(.system(size: 13)).frame(width: 18).accessibilityHidden(true)
                        if !narrow {
                            Text(item.label).font(item == page ? Tipo.abaAtiva.font : Tipo.abaParada.font).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: narrow ? .center : .leading)
                }
                .help(item.label)
                .accessibilityLabel(item.label)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .padding(.top, 14)
        .frame(width: narrow ? 58 : 176)
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .themes: ThemesPage(model: model)
        case .shapes: ShapesPage(model: model)
        case .newTab: NewTabPage(model: model)
        case .tabs: TabsPage(model: model)
        case .search: SearchPage(model: model)
        case .memory: MemoryPage(model: model)
        case .shortcuts: ShortcutsPage()
        case .general: GeneralPage()
        }
    }
}
