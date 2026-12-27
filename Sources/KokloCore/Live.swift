import Foundation

/// What a site says about itself while it is open: how much is waiting to be read.
public enum Unread {
    /// Where mail and messages live. One of these, kept at the top or pinned, stays open behind the scenes so
    /// that its count is true.
    private static let messaging: Set<String> = [
        "mail.google.com", "chat.google.com", "web.whatsapp.com", "web.telegram.org", "discord.com",
        "app.slack.com", "outlook.live.com", "outlook.office.com", "teams.microsoft.com", "teams.live.com",
        "www.messenger.com",
    ]

    public static func isMessaging(_ url: URL) -> Bool {
        url.scheme == "https" && messaging.contains(url.host()?.lowercased() ?? "")
    }

    /// The count a page puts in its title, as in "(3) WhatsApp". Gmail writes it in the middle:
    /// "Caixa de entrada (3) - nome@gmail.com - Gmail". nil when nothing is waiting.
    public static func count(title: String, url: URL) -> Int? {
        if let found = title.firstMatch(of: /^\s*\((\d{1,3}(?:[.,]\d{3})*)\+?\)/) {
            return number(found.1)
        }
        // The last one before the address: what comes first is a label's name, which can have its own.
        if url.host()?.lowercased() == "mail.google.com",
            let found = title.matches(of: /\((\d{1,3}(?:[.,]\d{3})*)\)\s+-\s+/).last
        {
            return number(found.1)
        }
        return nil
    }

    private static func number(_ text: Substring) -> Int? {
        let value = Int(text.filter(\.isNumber)) ?? 0
        return value > 0 ? value : nil
    }

    /// The title without the count in front, for where the count is shown apart.
    public static func without(_ title: String) -> String {
        let bare = title.replacing(/^\s*\(\d[\d.,]*\+?\)\s*/, with: "")
        return bare.isEmpty ? title : bare
    }
}

extension Store {
    /// Whether mail and messages that are pinned stay open. Yes unless turned off.
    public var messagesStayOn: Bool {
        get { setting("messages") != "no" }
        set { try? set("messages", newValue ? "yes" : "no") }
    }
}
