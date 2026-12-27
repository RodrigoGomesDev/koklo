import AppKit
import KokloCore
import WebKit

extension TabPage: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let address = action.request.url else { return .cancel }
        let scheme = address.scheme?.lowercased() ?? ""
        let mainFrame = action.targetFrame?.isMainFrame ?? false

        // Koklo's own pages show what is kept on this Mac; a site cannot send you to them. A load the app
        // asked for still names the site on screen as its source, so it is recognized by its address.
        let own = address == asked
        if own { asked = nil }
        let from = action.sourceFrame.request.url?.scheme?.lowercased()
        if scheme == "koklo", !own, from == "http" || from == "https", action.navigationType != .backForward {
            return .cancel
        }
        if !["http", "https", "koklo", "about", "data", "blob", "file"].contains(scheme) {
            // Mail, telephone and other apps, only on a click and after asking.
            if action.navigationType == .linkActivated { await openElsewhere(address) }
            return .cancel
        }
        if action.shouldPerformDownload { return .download }
        // Option and a click peek at the page without leaving this one.
        if action.navigationType == .linkActivated, action.modifierFlags.contains(.option),
            !action.modifierFlags.contains(.command), ["http", "https"].contains(scheme)
        {
            model?.peek(address, from: self)
            return .cancel
        }
        // The last word wins: a form that redirects ends on a page that can simply be loaded again.
        if mainFrame { sending = action.request.httpMethod == "POST" }
        if action.navigationType == .linkActivated, action.modifierFlags.contains(.command) {
            model?.open(address, from: self, activate: action.modifierFlags.contains(.shift))
            return .cancel
        }
        if mainFrame {
            switch action.navigationType {
            case .linkActivated: arrival = .link
            // A form sent as soon as the page opens was sent by the page, like a redirect.
            case .formSubmitted, .formResubmitted:
                if Date().timeIntervalSince(visitStarted) > 2.5 { arrival = .link }
            case .backForward: arrival = .history
            case .reload: arrival = .reload
            default: break
            }
        }
        return .allow
    }

    func webView(_ webView: WKWebView, decidePolicyFor answer: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        let disposition = (answer.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")
        let attached = disposition?.lowercased().hasPrefix("attachment") == true
        return attached || !answer.canShowMIMEType ? .download : .allow
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        model?.app.downloads.take(download, isPrivate: model?.isPrivate ?? true)
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        model?.app.downloads.take(download, isPrivate: model?.isPrivate ?? true)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        failure = nil
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) { committed() }

    /// Called by WebKit when a page changes its own address. The public delegate has nothing that tells
    /// going somewhere new from rewriting the address of where you are.
    @objc(_webView:navigation:didSameDocumentNavigation:)
    func sameDocument(_ webView: WKWebView, navigation: WKNavigation?, type: Int) {
        if let how = SameDocument(rawValue: type) { moved(how) }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finished() }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        failed(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // A tab nobody is looking at waits asleep instead of loading again.
        if model?.sleep(id) == true { return }
        arrival = .reload
        webView.reload()
    }

    func webView(
        _ webView: WKWebView, didReceive challenge: URLAuthenticationChallenge
    ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        let method = challenge.protectionSpace.authenticationMethod
        guard method == NSURLAuthenticationMethodHTTPBasic || method == NSURLAuthenticationMethodHTTPDigest,
            challenge.previousFailureCount < 3
        else { return (.performDefaultHandling, nil) }
        let alert = NSAlert()
        alert.messageText = "\(challenge.protectionSpace.host) pede usuário e senha"
        let user = NSTextField(frame: NSRect(x: 0, y: 30, width: 260, height: 24))
        user.placeholderString = "Usuário"
        let password = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        password.placeholderString = "Senha"
        let fields = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 54))
        fields.addSubview(user)
        fields.addSubview(password)
        alert.accessoryView = fields
        alert.addButton(withTitle: "Entrar")
        alert.addButton(withTitle: "Cancelar")
        guard await show(alert) == .alertFirstButtonReturn else { return (.cancelAuthenticationChallenge, nil) }
        // Kept only while the app is open.
        return (.useCredential, URLCredential(user: user.stringValue, password: password.stringValue, persistence: .forSession))
    }

    private func openElsewhere(_ address: URL) async {
        guard let app = NSWorkspace.shared.urlForApplication(toOpen: address) else { return }
        let alert = NSAlert()
        alert.messageText = "Abrir no \(FileManager.default.displayName(atPath: app.path))?"
        alert.informativeText = String(address.absoluteString.prefix(200))
        alert.addButton(withTitle: "Abrir")
        alert.addButton(withTitle: "Cancelar")
        if await show(alert) == .alertFirstButtonReturn { NSWorkspace.shared.open(address) }
    }

    private func show(_ alert: NSAlert) async -> NSApplication.ModalResponse {
        guard let window = web.window else { return .cancel }
        return await alert.beginSheetModal(for: window)
    }
}

extension TabPage: WKUIDelegate {
    /// A link that asks for a new window opens a new tab.
    func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for action: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        // A script that opens a window keeps talking to it, unlike a link to a new tab.
        model?.openChild(of: self, configuration: configuration, byScript: action.navigationType != .linkActivated)
    }

    func webViewDidClose(_ webView: WKWebView) { model?.close(id) }

    private func panel(_ text: String, frame: WKFrameInfo) -> NSAlert {
        let alert = NSAlert()
        let host = frame.securityOrigin.host
        alert.messageText = host.isEmpty ? "A página diz" : "\(host) diz"
        alert.informativeText = String(text.prefix(2000))
        return alert
    }

    func webView(
        _ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo
    ) async {
        let alert = panel(message, frame: frame)
        alert.addButton(withTitle: "OK")
        _ = await show(alert)
    }

    func webView(
        _ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo
    ) async -> Bool {
        let alert = panel(message, frame: frame)
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancelar")
        return await show(alert) == .alertFirstButtonReturn
    }

    func webView(
        _ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
        initiatedByFrame frame: WKFrameInfo
    ) async -> String? {
        let alert = panel(prompt, frame: frame)
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = defaultText ?? ""
        alert.accessoryView = field
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancelar")
        return await show(alert) == .alertFirstButtonReturn ? field.stringValue : nil
    }

    func webView(
        _ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo
    ) async -> [URL]? {
        guard let window = web.window else { return nil }
        let chooser = NSOpenPanel()
        chooser.canChooseFiles = true
        chooser.canChooseDirectories = parameters.allowsDirectories
        chooser.allowsMultipleSelection = parameters.allowsMultipleSelection
        return await chooser.beginSheetModal(for: window) == .OK ? chooser.urls : nil
    }

    func webView(
        _ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin,
        initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType
    ) async -> WKPermissionDecision {
        let what =
            switch type {
            case .camera: "a câmera"
            case .microphone: "o microfone"
            default: "a câmera e o microfone"
            }
        let alert = NSAlert()
        alert.messageText = "\(origin.host) quer usar \(what)"
        alert.addButton(withTitle: "Permitir")
        alert.addButton(withTitle: "Não permitir")
        return await show(alert) == .alertFirstButtonReturn ? .grant : .deny
    }
}
