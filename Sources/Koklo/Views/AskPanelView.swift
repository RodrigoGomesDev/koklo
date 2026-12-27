import KokloCore
import SwiftUI

struct AskPanelView: View {
    let model: BrowserModel

    var body: some View {
        PanelFrame(model: model, panel: .ask, subtitle: "Responde só com o que você leu") {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if model.questions.isEmpty {
                            EmptyNote(
                                title: "Pergunte sobre o que leu",
                                text: Assistant.problem
                                    ?? "A resposta vem do modelo deste Mac, só com as suas páginas e sempre com os links."
                            )
                            .padding(.top, 40)
                        }
                        ForEach(model.questions) { question in
                            exchange(question).id(question.id)
                        }
                    }
                }
                .onChange(of: model.questions) {
                    if let last = model.questions.last { proxy.scrollTo(last.id, anchor: .top) }
                }
            }
            input
        }
    }

    private func exchange(_ question: BrowserModel.Question) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(question.text)
                .font(Fonts.font(Tela.perguntar.texto, 550))
                .padding(.horizontal, Tela.perguntar.perguntaLado)
                .padding(.vertical, Tela.perguntar.perguntaAlto)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Cor.selecao, in: RoundedRectangle(cornerRadius: Tela.perguntar.perguntaCanto))
                .padding(.top, 4)
                .padding(.bottom, 18)
            if let answer = question.answer {
                Text(answer.text)
                    .font(Fonts.font(Tela.perguntar.texto, 400))
                    .lineSpacing(Tela.perguntar.entrelinha)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Tela.perguntar.recuo)
                    .padding(.bottom, 20)
                if !answer.sources.isEmpty { sources(answer.sources) }
            } else {
                HStack(spacing: 10) {
                    SnailSpinner(progress: nil, side: 18)
                    Text("Procurando no que você leu")
                        .font(Fonts.font(Tela.perguntar.texto, 400))
                        .foregroundStyle(Cor.apoio)
                }
                .padding(.horizontal, Tela.perguntar.recuo)
                .padding(.bottom, 20)
            }
        }
        .padding(.horizontal, Tela.perguntar.lado)
    }

    private func sources(_ passages: [Asking.Passage]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("De onde veio")
                .font(Fonts.font(Tela.perguntar.secao, 600))
                .foregroundStyle(Cor.apoio)
                .padding(.horizontal, Tela.perguntar.recuo)
                .accessibilityAddTraits(.isHeader)
            ForEach(passages, id: \.number) { passage in
                RowButton(
                    height: Tela.perguntar.fonte, corner: Tela.perguntar.fonteCanto,
                    inset: Tela.perguntar.fonteRecuo, rest: Cor.cartao,
                    action: { open(passage) }
                ) {
                    HStack(spacing: Tela.perguntar.fonteRecuo) {
                        SiteCircle(
                            icons: model.app.icons, url: passage.page.url, letter: Site.letter(passage.page.url),
                            side: Tela.perguntar.circulo, size: 15)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(passage.page.title).font(Fonts.font(15, 550)).lineLimit(1)
                            Text("\(when(passage)), \(passage.paragraph)º trecho")
                            .font(Tipo.detalhe.font)
                            .foregroundStyle(Cor.apoio)
                        }
                    }
                }
            }
        }
        .padding(.bottom, 24)
    }

    /// "agora" for the page on screen, else the day it was read.
    private func when(_ passage: Asking.Passage) -> String {
        if let url = model.currentURL, Store.pageKey(url) == Store.pageKey(passage.page.url) { return "agora" }
        return PathText.day(passage.page.lastRead, now: Date(), calendar: .current)
    }

    private func open(_ passage: Asking.Passage) {
        let words = Asking.keywords(passage.text)
        model.openHit(
            MemoryHit(
                page: passage.page, paragraph: passage.paragraph, text: passage.text, wholePhrase: false,
                words: model.questions.last.map { Asking.keywords($0.text) } ?? words))
    }

    private var input: some View {
        ZStack(alignment: .leading) {
            if model.draftQuestion.isEmpty {
                Text("Perguntar sobre o que li")
                    .font(Fonts.font(Tela.perguntar.campoTexto, 400))
                    .foregroundStyle(Cor.apoio)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            CommandField(
                text: model.draftQuestion, size: Tela.perguntar.campoTexto, label: "Perguntar sobre o que li",
                change: { model.draftQuestion = $0 },
                submit: { _ in model.ask(model.draftQuestion) },
                cancel: { model.draftQuestion = "" })
        }
        .padding(.horizontal, 18)
        .frame(height: Tela.perguntar.campoAltura)
        .background(Cor.campo, in: Capsule())
        .padding(.horizontal, Tela.perguntar.campoLado)
        .padding(.bottom, Tela.perguntar.campoBase)
        .padding(.top, 10)
    }
}
