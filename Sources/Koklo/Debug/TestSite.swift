#if DEBUG
    import Foundation
    import Network

    /// A tiny web server on this Mac for the self test, so it never depends on the internet.
    final class TestSite: @unchecked Sendable {
        static let typedSecret = "segredo-campo-4821"
        static let passwordSecret = "segredo-senha-9917"
        static let noteSecret = "segredo-texto-3306"

        private let listener: NWListener
        private let queue = DispatchQueue(label: "koklo.test-site")

        init() throws {
            let parameters = NWParameters.tcp
            parameters.requiredInterfaceType = .loopback
            listener = try NWListener(using: parameters)
        }

        /// Starts and returns the address of the site.
        func start() async -> URL {
            listener.newConnectionHandler = { [weak self] connection in self?.serve(connection) }
            let port: UInt16 = await withCheckedContinuation { continuation in
                listener.stateUpdateHandler = { [weak self] state in
                    guard state == .ready, let port = self?.listener.port?.rawValue else { return }
                    self?.listener.stateUpdateHandler = nil
                    continuation.resume(returning: port)
                }
                listener.start(queue: queue)
            }
            return URL(string: "http://127.0.0.1:\(port)")!
        }

        private func serve(_ connection: NWConnection) {
            connection.start(queue: queue)
            connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { data, _, _, _ in
                let request = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                let parts = request.split(separator: " ")
                let path = parts.count > 1 ? String(parts[1].split(separator: "?")[0]) : "/"
                let reply = Self.reply(path)
                connection.send(content: reply, completion: .contentProcessed { _ in connection.cancel() })
            }
        }

        private static func answer(_ status: String, _ headers: [String], _ body: Data) -> Data {
            var head = "HTTP/1.1 \(status)\r\nContent-Length: \(body.count)\r\nConnection: close\r\n"
            headers.forEach { head += $0 + "\r\n" }
            return Data((head + "\r\n").utf8) + body
        }

        private static func page(_ title: String, _ body: String) -> Data {
            answer(
                "200 OK", ["Content-Type: text/html; charset=utf-8"],
                Data("<!doctype html><meta charset=\"utf-8\"><title>\(title)</title><body>\(body)".utf8))
        }

        /// Eight seconds of a WAV with nothing in it, so the tests can play a sound nobody hears.
        static let silence: Data = {
            let samples = 64_000
            func number(_ value: Int, _ bytes: Int) -> Data {
                Data((0..<bytes).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) })
            }
            var wav = Data("RIFF".utf8) + number(36 + samples, 4) + Data("WAVEfmt ".utf8)
            wav += number(16, 4) + number(1, 2) + number(1, 2) + number(8000, 4) + number(8000, 4)
            wav += number(1, 2) + number(8, 2) + Data("data".utf8) + number(samples, 4)
            return wav + Data(repeating: 128, count: samples)
        }()

        /// Set by the self test between two visits, so the page has something new.
        nonisolated(unsafe) static var changed = false

        private static func guide(_ more: Bool) -> String {
            var lines = [
                "O parque protege um trecho de Mata Atlântica na Serra do Mar.",
                "A trilha entra nos campos de altitude e o mato baixo deixa ver a serra.",
                "O abrigo do Açu fica cheio cedo nos fins de semana de inverno.",
                "Leve água para o começo do segundo dia de caminhada pela serra.",
            ]
            if more { lines.append("A travessia passou a exigir agendamento pelo site do parque.") }
            return "<article><h1>Guia do parque</h1>" + lines.map { "<p>\($0)</p>" }.joined() + "</article>"
        }

        private static func reply(_ path: String) -> Data {
            let filler = (1...40).map { "<p>Parágrafo de enchimento número \($0), só para a página ter rolagem.</p>" }
                .joined()
            switch path {
            case "/grifo":
                return page("Caderno", "<article><p>A trilha <b>começa</b> na portaria do parque.</p><p>Leve um casaco.</p></article>")
            case "/faixa":
                return page("Com faixa", "<div id=\"faixa\"><p>Assine já</p></div><article><p>O texto que interessa.</p></article>")
            case "/links":
                return page("Indicações", "<p><a href=\"/mudou\">O guia do parque</a></p><p><a href=\"/nunca\">Outro lugar</a></p>")
            case "/longa":
                return page("Relato comprido", "<article>" + filler + filler + filler + "</article>")
            case "/a":
                return page(
                    "Serra dos Órgãos",
                    """
                    <nav><p>Menu que não deve ser lembrado zzznavegacao</p></nav>
                    <article><h1>Serra dos Órgãos</h1>
                    <p>O parque protege um trecho de Mata Atlântica na Serra do Mar.</p>
                    <p><a id="b" href="/b">Travessia em três dias</a> <a id="blank" href="/c" target="_blank">Outra aba</a></p>
                    <p>A trilha entra nos campos de altitude e o mato baixo deixa ver a serra inteira.</p>
                    <form><input id="campo" value="\(typedSecret)"><input type="password" value="\(passwordSecret)">
                    <textarea>\(noteSecret)</textarea></form>
                    <div contenteditable="true">\(noteSecret)-editavel</div>
                    \(filler)</article>
                    """)
            case "/b":
                return page(
                    "Travessia em três dias",
                    "<article><h1>Travessia em três dias</h1><p>O segundo dia cruza a Pedra do Sino.</p></article>")
            case "/mudou":
                return page("Guia do parque", guide(changed))
            case "/c":
                return page("Outra página", "<article><h1>Outra página</h1><p>Aberta em outra aba.</p></article>")
            case "/redirect":
                return answer("302 Found", ["Location: /c"], Data())
            case "/arquivo":
                return answer(
                    "200 OK",
                    ["Content-Type: application/pdf", "Content-Disposition: attachment; filename=\"mapa.pdf\""],
                    Data("%PDF-1.4 arquivo de teste".utf8))
            case "/spa":
                return page(
                    "Aplicativo",
                    """
                    <p>Página que troca o próprio endereço.</p>
                    <script>setTimeout(function(){history.pushState({}, '', '/spa/segunda'); document.title='Segunda tela'}, 300)</script>
                    """)
            case "/trocar":
                return page(
                    "Endereço limpo",
                    """
                    <p>Página que limpa o próprio endereço.</p>
                    <script>setTimeout(function(){history.replaceState({}, '', '/trocado')}, 300)</script>
                    """)
            case "/conferir":
                return page(
                    "Conferindo",
                    """
                    <form id="f" method="get" action="/c"></form>
                    <script>setTimeout(function(){document.getElementById('f').submit()}, 300)</script>
                    """)
            case "/enviar":
                return page(
                    "Enviando",
                    """
                    <form id="f" method="post" action="/c"><input type="hidden" name="a" value="1"></form>
                    <script>setTimeout(function(){document.getElementById('f').submit()}, 300)</script>
                    """)
            case "/janela":
                return page(
                    "Abre uma janela",
                    "<p><button id=\"abrir\" onclick=\"window.open('/c', 'j', 'width=300,height=200')\">Abrir</button></p>")
            case "/som":
                return page(
                    "Um som",
                    "<audio id=\"som\" loop muted src=\"data:audio/wav;base64,\(silence.base64EncodedString())\"></audio>")
            case "/musica":
                return page(
                    "Música de teste",
                    """
                    <audio id="som" loop src="data:audio/wav;base64,\(silence.base64EncodedString())"></audio>
                    <script>navigator.mediaSession.metadata = new MediaMetadata({title: 'Faixa de teste', artist: 'Banda de teste'})</script>
                    """)
            case "/chamar":
                return page(
                    "Chamada",
                    "<p>Tenta abrir a busca do Koklo.</p><iframe src=\"koklo://search?q=teste\"></iframe>")
            default:
                return answer("404 Not Found", ["Content-Type: text/plain"], Data("não há".utf8))
            }
        }
    }
#endif
