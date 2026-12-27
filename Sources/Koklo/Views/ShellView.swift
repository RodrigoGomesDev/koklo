import SwiftUI

/// The snail pulled into its shell: a plain face over everything, with the hour.
struct ShellView: View {
    let model: BrowserModel

    var body: some View {
        ZStack {
            Cor.pagina
            VStack(spacing: 18) {
                Snail(side: 72)
                TimelineView(.periodic(from: .now, by: 20)) { time in
                    Text(time.date.formatted(.dateTime.hour().minute().locale(Locale(identifier: "pt_BR"))))
                        .font(Fonts.font(64, 300))
                        .monospacedDigit()
                }
            }
            VStack {
                Spacer()
                Text("⇧⌘E").font(Fonts.font(12, 500)).foregroundStyle(Cor.apoio).opacity(0.6).padding(.bottom, 18)
            }
        }
        .contentShape(Rectangle())
        .background(WindowDrag())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Koklo escondido. Shift, Command e E para voltar.")
    }
}
