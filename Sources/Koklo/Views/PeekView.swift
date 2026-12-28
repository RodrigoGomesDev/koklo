import KokloCore
import SwiftUI

/// A page looked at over the one you are on: read it, then let it go or keep it as a tab.
struct PeekView: View {
    let model: BrowserModel

    var body: some View {
        if let peek = model.peek {
            let title = peek.page.heading.isEmpty ? peek.page.title : peek.page.heading
            let url = peek.page.url
            let read = url.flatMap { model.app.store.rememberedPage($0)?.lastRead }
            ZStack {
                Color.black.opacity(0.35)
                    .contentShape(Rectangle())
                    .onTapGesture { model.closePeek() }
                    .accessibilityHidden(true)
                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(title).font(Tipo.abaAtiva.font).lineLimit(1)
                            HStack(spacing: 6) {
                                Text(url.map(Site.name) ?? "").lineLimit(1)
                                // Only the memory can say this.
                                if let read { Text("você já leu, \(Ago.text(read))").lineLimit(1) }
                            }
                            .font(Fonts.font(12, 500))
                            .foregroundStyle(Cor.apoio)
                        }
                        Spacer(minLength: 0)
                        CapsuleButton(title: "Abrir em aba", height: 30) { model.keepPeek() }
                            .help("Command e Retorno")
                        RoundButton(
                            symbol: "xmark", label: "Fechar a espiada", side: Tela.painel.fechar,
                            pointSize: Tela.painel.fecharPonto
                        ) { model.closePeek() }
                    }
                    .padding(.leading, 16)
                    .padding(.trailing, 8)
                    .frame(height: 52)
                    Hairline()
                    PageView(page: peek.page, arrivals: 0, theme: Paint.shared.theme)
                }
                .background(Cor.superficie)
                .framed(Paint.shared.corner)
                .shadow(color: .black.opacity(0.4), radius: 30, y: 14)
                .frame(maxWidth: 920)
                .padding(.horizontal, 48)
                .padding(.vertical, 32)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Espiando \(title)")
            .transition(.opacity.combined(with: .scale(scale: 0.97)))
        }
    }
}

/// Says that a page read before has something new, and takes you to it.
struct NewsPill: View {
    let page: TabPage

    var body: some View {
        if let news = page.news {
            let many = news.texts.count
            HStack(spacing: 10) {
                Snail(side: 18)
                Text("\(many == 1 ? "1 trecho novo" : "\(many) trechos novos") desde que você leu, \(Ago.text(news.since))")
                    .font(Tipo.abaAtiva.font)
                    .lineLimit(1)
                CapsuleButton(title: news.at.map { "Próximo, \($0 + 1) de \(many)" } ?? "Ver", height: 28) {
                    page.showNews()
                }
                RoundButton(symbol: "xmark", label: "Dispensar o aviso", side: 26, pointSize: 10) { page.news = nil }
            }
            .modifier(PillShape())
        }
    }
}

/// Offers to go back to where the reading stopped.
struct ResumePill: View {
    let page: TabPage

    var body: some View {
        if let resume = page.resume {
            HStack(spacing: 10) {
                Snail(side: 18)
                Text("Você leu até \(Int((resume.seen * 100).rounded()))%, \(Ago.text(resume.since))")
                    .font(Tipo.abaAtiva.font)
                    .lineLimit(1)
                CapsuleButton(title: "Continuar", height: 28) { page.continueReading() }
                RoundButton(symbol: "xmark", label: "Dispensar o aviso", side: 26, pointSize: 10) { page.resume = nil }
            }
            .modifier(PillShape())
        }
    }
}

/// Says what a click does while pieces are being rubbed out.
struct EraserPill: View {
    let page: TabPage

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "eraser").accessibilityHidden(true)
            Text("Clique no que quer apagar").font(Tipo.abaAtiva.font).lineLimit(1)
            QuietButton(title: "Trazer tudo de volta", size: 13) { page.restoreErased() }
            CapsuleButton(title: "Pronto", height: 28) { page.stopErasing() }
                .help("Esc")
        }
        .padding(.trailing, 2)
        .modifier(PillShape())
    }
}

/// The note left on this page, there again when you come back.
struct NotePill: View {
    let page: TabPage

    var body: some View {
        if let note = page.note {
            HStack(spacing: 10) {
                Image(systemName: "note.text").accessibilityHidden(true)
                Text(note.note).font(Tipo.abaAtiva.font).lineLimit(2).frame(maxWidth: 420, alignment: .leading)
                    .fixedSize(horizontal: true, vertical: false)
                CapsuleButton(title: "Editar", height: 28) { page.writing = true }
                RoundButton(symbol: "xmark", label: "Esconder o bilhete", side: 26, pointSize: 10) {
                    page.noteDismissed = true
                }
            }
            .modifier(PillShape())
        }
    }
}

/// Writing the note. Return keeps it, Escape does not; keeping it empty takes it away.
struct NoteEditor: View {
    let page: TabPage
    @Local private var text: String?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "note.text").accessibilityHidden(true)
            CommandField(
                text: text ?? page.note?.note ?? "", size: Tipo.abaAtiva.size, label: "Bilhete nesta página",
                change: { text = $0 },
                submit: { _ in page.keepNote(text ?? page.note?.note ?? "") },
                cancel: { page.writing = false },
                ended: {}
            )
            .frame(width: 320)
            CapsuleButton(title: "Guardar", height: 28) { page.keepNote(text ?? page.note?.note ?? "") }
            RoundButton(symbol: "xmark", label: "Desistir", side: 26, pointSize: 10) { page.writing = false }
        }
        .modifier(PillShape())
    }
}

private struct PillShape: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .frame(height: 40)
            .background {
                Capsule().fill(Cor.cartao).shadow(color: .black.opacity(0.22), radius: 10, y: 4)
            }
            .overlay { Capsule().strokeBorder(Cor.divisoria, lineWidth: 1) }
            .fixedSize()
    }
}

enum Ago {
    /// "hoje", "ontem", "há 5 dias" or the date.
    static func text(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let days =
            calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)
            ).day ?? 0
        switch days {
        case ..<1: return "hoje"
        case 1: return "ontem"
        case 2..<30: return "há \(days) dias"
        default:
            return date.formatted(
                .dateTime.day().month(.wide).year().locale(Locale(identifier: "pt_BR")))
        }
    }
}
