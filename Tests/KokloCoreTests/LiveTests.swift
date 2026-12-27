import Foundation
import Testing

@testable import KokloCore

@Test func countsInTitles() {
    let mail = URL(string: "https://mail.google.com/mail/u/0/#inbox")!
    let chat = URL(string: "https://web.whatsapp.com/")!
    let other = URL(string: "https://exemplo.org/")!
    #expect(Unread.count(title: "(3) WhatsApp", url: chat) == 3)
    #expect(Unread.count(title: "(1.204) Fórum", url: other) == 1204)
    #expect(Unread.count(title: "(20+) Mensagens", url: other) == 20)
    #expect(Unread.count(title: "Caixa de entrada (12) - nome@exemplo.org - Gmail", url: mail) == 12)
    #expect(Unread.count(title: "Contas (2019) (4) - nome@exemplo.org - Gmail", url: mail) == 4)
    #expect(Unread.count(title: "Caixa de entrada - nome@exemplo.org - Gmail", url: mail) == nil)
    #expect(Unread.count(title: "Relatório (2026) - exemplo", url: other) == nil)
    #expect(Unread.count(title: "(0) WhatsApp", url: chat) == nil)
    #expect(Unread.count(title: "WhatsApp", url: chat) == nil)
}

@Test func titleWithoutItsCount() {
    #expect(Unread.without("(3) WhatsApp") == "WhatsApp")
    #expect(Unread.without("Lei (2026)") == "Lei (2026)")
    #expect(Unread.without("(3)") == "(3)")
}

@Test func whatStaysOpen() {
    #expect(Unread.isMessaging(URL(string: "https://mail.google.com/mail/u/0/")!))
    #expect(Unread.isMessaging(URL(string: "https://web.whatsapp.com/")!))
    #expect(!Unread.isMessaging(URL(string: "http://mail.google.com/")!))
    #expect(!Unread.isMessaging(URL(string: "https://mail.google.com.exemplo.org/")!))
    #expect(!Unread.isMessaging(URL(string: "https://www.google.com/")!))
}
