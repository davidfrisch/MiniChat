import AppKit
import WebKit

/// "Corrige ce texte…": once the answer is written, it is copied to the clipboard,
/// ready to paste into Spark, Slack and the like.
extension WebManager {
    /// "/c text" in the quick bar becomes this request, so the answer is only the text.
    static func expandCorrectionCommand(_ prompt: String) -> String? {
        guard let range = prompt.range(of: "^/(c|corrige|correct)(\\s+|$)",
                                       options: [.regularExpression, .caseInsensitive]) else { return nil }
        let text = prompt[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        return "Corrige ce texte (orthographe, grammaire, accents, ponctuation) sans changer le ton ni la langue. "
            + "Réponds uniquement avec le texte corrigé, sans guillemets ni commentaire :\n\n" + text
    }

    /// The question asks for a correction anywhere in it ("fix", "corrige", "relis"…).
    static func isCorrectionRequest(_ text: String) -> Bool {
        let words = "corrig\\p{L}*|correct|correction|fix|relis|reformule|réécris|rewrite|proofread"
        return text.range(of: "(?<!\\p{L})(\(words))(?!\\p{L})",
                          options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static let lastAnswerScript = #"""
    const answers = document.querySelectorAll('[data-is-streaming="false"], [data-message-author-role="assistant"]');
    const last = answers[answers.length - 1];
    if (!last) return null;
    return { text: (last.innerText || '').trim(), html: last.innerHTML };
    """#

    /// Called when an answer is done: copies it if it answers a correction request.
    func answerFinished(_ service: Service) {
        guard correctionPending.remove(service) != nil else { return }
        webView(for: service).callAsyncJavaScript(Self.lastAnswerScript, arguments: [:], in: nil, in: .page) { result in
            guard case .success(let value) = result,
                  let body = value as? [String: Any],
                  let text = body["text"] as? String, !text.isEmpty else { return }
            CleanClipboard.write(text: text, html: body["html"] as? String)
            NSSound(named: "Pop")?.play()
        }
    }
}
