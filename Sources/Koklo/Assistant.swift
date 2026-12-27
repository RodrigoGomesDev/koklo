import Foundation
import FoundationModels
import KokloCore

/// The model that ships with macOS. It runs on this Mac; nothing is sent anywhere.
@MainActor enum Assistant {
    /// nil when the model can be used; otherwise what to tell the person.
    static var problem: String? {
        switch SystemLanguageModel.default.availability {
        case .available:
            nil
        case .unavailable(.appleIntelligenceNotEnabled):
            "Ligue o Apple Intelligence nos Ajustes do Mac para perguntar."
        case .unavailable(.modelNotReady):
            "O modelo do Mac ainda está sendo baixado. Tente mais tarde."
        case .unavailable(.deviceNotEligible):
            "Este Mac não tem o modelo da Apple."
        case .unavailable:
            "O modelo do Mac não está disponível agora."
        }
    }

    static func answer(_ question: String, passages: [Asking.Passage]) async -> Asking.Answer {
        func say(_ text: String) -> Asking.Answer { Asking.Answer(text: text, sources: [], found: false) }
        if let problem { return say(problem) }
        guard !passages.isEmpty else { return say(Asking.notFound) }
        // A long list of passages can overflow the model's window: then try again with fewer.
        var given = passages
        while true {
            do {
                let session = LanguageModelSession(instructions: Asking.instructions)
                let reply = try await session.respond(
                    to: Asking.prompt(question, passages: given), options: GenerationOptions(temperature: 0))
                return Asking.read(reply.content, passages: given)
            } catch LanguageModelSession.GenerationError.exceededContextWindowSize where given.count > 2 {
                given = Array(given.prefix(given.count / 2))
            } catch LanguageModelSession.GenerationError.guardrailViolation {
                return say("O modelo do Mac não respondeu a essa pergunta.")
            } catch {
                return say("Não consegui responder agora. Tente de novo.")
            }
        }
    }
}
