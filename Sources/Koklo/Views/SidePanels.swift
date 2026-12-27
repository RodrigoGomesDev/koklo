import KokloCore
import SwiftUI

struct FavoritesPanelView: View {
    let model: BrowserModel

    var body: some View {
        let _ = model.app.changes
        let favorites = model.app.store.favorites()

        PanelFrame(model: model, panel: .favorites, subtitle: "O que você marcou com a estrela") {
            if favorites.isEmpty {
                EmptyNote(title: "Nada marcado ainda", text: "Toque na estrela ao lado do endereço para guardar.")
                    .padding(.top, Tela.painel.vazioTopo - 120)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(favorites) { favorite in
                            RowButton(action: { model.go(favorite.url) }) {
                                PathLine(
                                    icons: model.app.icons, url: favorite.url, letter: Site.letter(favorite.url),
                                    search: false, title: favorite.title, detail: Site.name(favorite.url),
                                    current: false)
                            }
                            .contextMenu {
                                Button("Abrir em Nova Aba") { model.openInNewTab(favorite.url) }
                                Button("Tirar dos Favoritos") {
                                    _ = try? model.app.store.toggleFavorite(favorite.url, title: favorite.title)
                                    model.app.changed()
                                }
                            }
                        }
                    }
                    .padding(.horizontal, Tela.painel.listaLado)
                }
            }
        }
    }
}

struct ArchivePanelView: View {
    let model: BrowserModel

    var body: some View {
        let _ = model.app.changes
        let kept = model.app.store.archived()

        PanelFrame(model: model, panel: .archive, subtitle: "Abas que você limpou ou deixou paradas") {
            if kept.isEmpty {
                EmptyNote(
                    title: "Nada arquivado ainda",
                    text: "Uma aba parada por muito tempo vem para cá, e volta quando você clicar."
                )
                .padding(.top, Tela.painel.vazioTopo - 120)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(kept) { item in
                            RowButton(action: { model.bringBack(item) }) {
                                PathLine(
                                    icons: model.app.icons, url: item.url, letter: Site.letter(item.url),
                                    search: false, title: item.title,
                                    detail: "\(PathText.day(item.at, now: Date(), calendar: .current)), \(Site.name(item.url))",
                                    current: false)
                            }
                            .contextMenu {
                                Button("Tirar da Lista") {
                                    try? model.app.store.removeArchived(item.id)
                                    model.app.changed()
                                }
                            }
                        }
                        QuietButton(title: "Esvaziar") {
                            try? model.app.store.clearArchive()
                            model.app.changed()
                        }
                        .padding(.vertical, 12)
                    }
                    .padding(.horizontal, Tela.painel.listaLado)
                }
            }
        }
    }
}

struct DownloadsPanelView: View {
    let model: BrowserModel

    var body: some View {
        let downloads = model.app.downloads
        let _ = downloads.changes
        let finished = model.app.store.downloads().filter(\.done)

        PanelFrame(model: model, panel: .downloads, subtitle: "Ficam na sua pasta Downloads") {
            if downloads.running.isEmpty && finished.isEmpty {
                EmptyNote(title: "Nada baixado ainda", text: "Os arquivos que você baixar aparecem aqui.")
                    .padding(.top, Tela.painel.vazioTopo - 120)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(downloads.running) { running($0) }
                        ForEach(finished) { FinishedDownload(model: model, download: $0) }
                    }
                    .padding(.horizontal, Tela.painel.listaLado)
                }
            }
        }
    }

    private func running(_ download: Downloads.Running) -> some View {
        let part = download.expected > 0 ? Double(download.received) / Double(download.expected) : 0
        return HStack(alignment: .top, spacing: Tela.painel.linhaVao) {
            DocumentCircle()
            VStack(alignment: .leading, spacing: 0) {
                Text(download.name).font(Fonts.font(Tela.baixados.nome, 550)).lineLimit(1).truncationMode(.middle)
                GeometryReader { bar in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Cor.circuloSite)
                        Capsule().fill(Cor.ativo).frame(width: bar.size.width * min(1, part))
                    }
                }
                .frame(height: Tela.baixados.barra)
                .padding(.top, 8)
                .padding(.bottom, 6)
                .accessibilityElement()
                .accessibilityLabel("Baixando")
                .accessibilityValue("\(Int(part * 100)) por cento")
                Text(
                    download.expected > 0
                        ? "\(FileNames.size(download.received)) de \(FileNames.size(download.expected))"
                        : FileNames.size(download.received)
                )
                .font(Tipo.detalhe.font)
                .foregroundStyle(Cor.apoio)
            }
            RoundButton(
                symbol: "xmark", label: "Cancelar download", side: Tela.abas.fechar, pointSize: Tela.abas.fecharPonto
            ) { model.app.downloads.cancel(download.id) }
        }
        .padding(.horizontal, Tela.baixados.recuo)
        .padding(.vertical, Tela.baixados.alto)
        .background(Cor.selecao, in: RoundedRectangle(cornerRadius: Tela.baixados.canto, style: .circular))
    }
}

private struct DocumentCircle: View {
    var body: some View {
        Image(systemName: "doc")
            .font(.system(size: Tela.painel.circuloPonto))
            .frame(width: Tela.painel.circulo, height: Tela.painel.circulo)
            .background(Cor.circuloSite, in: Circle())
            .accessibilityHidden(true)
    }
}

private struct FinishedDownload: View {
    let model: BrowserModel
    let download: Store.Download

    var body: some View {
        let file = URL(fileURLWithPath: download.path)
        let exists = FileManager.default.fileExists(atPath: download.path)
        RowButton(
            height: nil, corner: Tela.baixados.canto, inset: Tela.baixados.recuo,
            action: { if exists { NSWorkspace.shared.open(file) } }
        ) {
            HStack(alignment: .top, spacing: Tela.painel.linhaVao) {
                DocumentCircle()
                VStack(alignment: .leading, spacing: 1) {
                    Text(download.name).font(Fonts.font(Tela.baixados.nome, 550)).lineLimit(1)
                        .truncationMode(.middle)
                    Text(detail(exists: exists)).font(Tipo.detalhe.font).foregroundStyle(Cor.apoio)
                }
            }
            .padding(.vertical, Tela.baixados.alto)
        }
        .contextMenu {
            Button("Mostrar no Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }.disabled(!exists)
            Button("Tirar da Lista") {
                try? model.app.store.removeDownload(download.id)
                model.app.changed()
            }
        }
    }

    private func detail(exists: Bool) -> String {
        guard exists else { return "não está mais na pasta" }
        let day = PathText.day(download.at, now: Date(), calendar: .current)
        return "\(day), \(FileNames.size(download.bytes))"
    }
}
