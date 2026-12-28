import AppKit
import KokloCore
import SwiftUI

/// Everything marked and every note left, newest first.
struct NotesPanelView: View {
    let model: BrowserModel

    var body: some View {
        let _ = model.app.changes
        let all = model.app.store.annotations()

        PanelFrame(model: model, panel: .notes, subtitle: "O que você grifou e os seus bilhetes") {
            if all.isEmpty {
                EmptyNote(
                    title: "Nada grifado ainda",
                    text: "Selecione um trecho e use Shift, Command e H. Para um bilhete na página, Shift, Command e B."
                )
                .padding(.top, Tela.painel.vazioTopo - 120)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(all) { row($0) }
                        QuietButton(title: "Copiar tudo") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(Quoting.markdown(all), forType: .string)
                            model.say("Copiado")
                        }
                        .padding(.vertical, 12)
                    }
                    .padding(.horizontal, Tela.painel.listaLado)
                }
            }
        }
    }

    private func row(_ item: Annotation) -> some View {
        RowButton(height: nil, action: { model.open(item) }) {
            HStack(alignment: .top, spacing: 8) {
                // A bar for a passage of the page, a slip of paper for words of one's own.
                if item.isNote {
                    Image(systemName: "note.text").font(.system(size: 11)).frame(width: 12).padding(.top, 2)
                        .accessibilityHidden(true)
                } else {
                    Capsule().fill(Cor.foco).frame(width: 3).padding(.horizontal, 4.5)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.isNote ? item.note : item.quote).font(Fonts.font(13, 500)).lineLimit(4)
                    Text("\(item.title), \(Ago.text(item.at))")
                        .font(Tipo.detalhe.font)
                        .foregroundStyle(Cor.apoio)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 8)
        }
        .contextMenu {
            Button("Abrir em Nova Aba") { model.openInNewTab(item.url) }
            Button("Apagar") { model.remove(item) }
        }
    }
}
