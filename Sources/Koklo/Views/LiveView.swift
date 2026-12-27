import AppKit
import KokloCore
import SwiftUI

/// What is going on right now, above the bottom of the sidebar: what sounds in another tab and what is being
/// saved. When nothing happens it takes no room.
struct LiveStack: View {
    let model: BrowserModel
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let cards = model.nowPlaying
        let downloads = model.app.downloads
        let running = Array(downloads.running.prefix(3))
        let finished = Array(downloads.finished.suffix(2))
        VStack(spacing: Tela.vivo.vao) {
            ForEach(cards) { card in
                SoundCard(model: model, card: card).transition(rising)
            }
            ForEach(running) { download in
                Card {
                    symbol("arrow.down.circle")
                    VStack(alignment: .leading, spacing: 5) {
                        name(download.name)
                        bar(download.expected > 0 ? Double(download.received) / Double(download.expected) : 0)
                    }
                    button("xmark", "Cancelar \(download.name)") { downloads.cancel(download.id) }
                }
                .transition(rising)
            }
            ForEach(finished) { done in
                Card {
                    symbol("checkmark.circle.fill")
                    VStack(alignment: .leading, spacing: 1) {
                        name(done.name)
                        Text("Baixado").font(Fonts.font(Tela.vivo.nota, 500)).foregroundStyle(Cor.apoio)
                    }
                    Spacer(minLength: 0)
                    button("folder", "Mostrar \(done.name) no Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([done.file])
                        downloads.dismiss(done.id)
                    }
                }
                .transition(rising)
            }
        }
        .padding(.horizontal, Tela.lado.recuo)
        .padding(.top, cards.isEmpty && running.isEmpty && finished.isEmpty ? 0 : Tela.lado.respiro)
        .animation(still ? nil : .snappy(duration: 0.26), value: running.map(\.id) + finished.map(\.id))
    }

    private var rising: AnyTransition { .move(edge: .bottom).combined(with: .opacity) }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 16)).frame(width: Tela.lado.icone).accessibilityHidden(true)
    }

    private func name(_ text: String) -> some View {
        Text(text).font(Fonts.font(Tela.vivo.titulo, 650)).lineLimit(1).truncationMode(.middle)
    }

    private func bar(_ part: Double) -> some View {
        GeometryReader { area in
            Capsule().fill(Cor.apertado)
                .overlay(alignment: .leading) {
                    Capsule().fill(Cor.foco).frame(width: area.size.width * min(1, max(0.04, part)))
                }
        }
        .frame(height: Tela.vivo.barra)
        .accessibilityElement()
        .accessibilityValue("\(Int(min(1, part) * 100)) por cento")
    }

    private func button(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        RoundButton(symbol: symbol, label: label, side: Tela.vivo.botao, pointSize: Tela.vivo.ponto, action: action)
    }
}

/// The ground of one of those things.
private struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: Tela.lado.dentro) { content }
            .padding(.leading, Tela.lado.dentro)
            .padding(.trailing, 6)
            .padding(.vertical, Tela.vivo.recuo)
            .background(Cor.superficie, in: RoundedRectangle(cornerRadius: Paint.shared.corner))
    }
}

/// A tab that sounds while you are somewhere else: what it is, and the two things one wants to do about it.
private struct SoundCard: View {
    let model: BrowserModel
    let card: NowPlaying

    var body: some View {
        Card {
            Button {
                model.select(card.id)
            } label: {
                HStack(spacing: 8) {
                    SiteCircle(
                        icons: model.app.icons, url: card.url, letter: card.letter, side: Tela.lado.icone,
                        size: Tela.lado.letra)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(card.title).font(Fonts.font(Tela.vivo.titulo, 650)).lineLimit(1)
                        HStack(spacing: 4) {
                            if card.sound.playing && !card.sound.muted {
                                Image(systemName: "waveform")
                                    .font(.system(size: 10))
                                    .symbolEffect(.variableColor.iterative)
                                    .accessibilityHidden(true)
                            }
                            Text(card.subtitle).font(Fonts.font(Tela.vivo.nota, 500)).lineLimit(1)
                        }
                        .foregroundStyle(Cor.apoio)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Ir para a aba")
            .accessibilityLabel("\(card.title), \(card.subtitle). Ir para a aba")
            if card.sound.controllable {
                RoundButton(
                    symbol: card.sound.muted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                    label: card.sound.muted ? "Ligar o som" : "Tirar o som",
                    side: Tela.vivo.botao, pointSize: Tela.vivo.ponto
                ) { Task { await model.toggleMute(card.id) } }
                RoundButton(
                    symbol: card.sound.playing ? "pause.fill" : "play.fill",
                    label: card.sound.playing ? "Pausar" : "Tocar",
                    side: Tela.vivo.botao, pointSize: Tela.vivo.ponto
                ) { Task { await model.togglePlay(card.id) } }
            }
        }
    }
}

/// How much waits to be read.
struct Badge: View {
    let count: Int

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(Fonts.font(Tela.vivo.seloTexto, 700))
            .monospacedDigit()
            .contentTransition(.numericText())
            .foregroundStyle(Cor.pagina)
            .padding(.horizontal, 4)
            .frame(minWidth: Tela.vivo.selo, minHeight: Tela.vivo.selo)
            .background(Cor.texto, in: Capsule())
    }
}
