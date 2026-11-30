import AppKit

/// Text copied from the chat keeps its structure (bold, italics, lists, links, headings)
/// but drops the page's fonts, sizes and colors, so it pastes in the style of the app
/// you paste into (Spark, Mail, Slack…).
@MainActor
enum CleanClipboard {
    /// Copy happened in the chat (⌘C or a copy button): clean whatever it wrote.
    /// The page may write a moment later (copy buttons are asynchronous), so check twice.
    static func cleanSoon(after changeCount: Int) {
        for delay in [0.15, 0.6] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                let pasteboard = NSPasteboard.general
                guard AppState.shared.neutralCopy,
                      pasteboard.changeCount != changeCount,
                      pasteboard.changeCount != lastCleaned else { return }
                cleanPasteboard()
            }
        }
    }

    /// Writes clean HTML and plain text (used by copy-on-select).
    static func write(text: String, html: String?) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if AppState.shared.neutralCopy, let html, !html.isEmpty {
            pasteboard.setString(wrap(clean(html)), forType: .html)
        }
        pasteboard.setString(text, forType: .string)
        lastCleaned = pasteboard.changeCount
    }

    private static var lastCleaned = -1

    private static func cleanPasteboard() {
        let pasteboard = NSPasteboard.general
        let text = pasteboard.string(forType: .string)
        guard let html = pasteboard.string(forType: .html) else {
            // Rich text without HTML: fall back to plain text.
            if pasteboard.data(forType: .rtf) != nil, let text {
                pasteboard.clearContents()
                pasteboard.setString(text, forType: .string)
                lastCleaned = pasteboard.changeCount
            }
            return
        }
        pasteboard.clearContents()
        pasteboard.setString(wrap(clean(html)), forType: .html)
        if let text { pasteboard.setString(text, forType: .string) }
        lastCleaned = pasteboard.changeCount
    }

    private static func wrap(_ body: String) -> String {
        "<html><head><meta charset=\"utf-8\"></head><body>\(body)</body></html>"
    }

    /// Tags kept as structure; every other tag is removed but its text stays.
    private static let keptTags: Set<String> = [
        "p", "br", "b", "strong", "i", "em", "u", "s", "a", "ul", "ol", "li",
        "h1", "h2", "h3", "h4", "h5", "h6", "blockquote", "pre", "code",
        "table", "thead", "tbody", "tr", "th", "td", "hr",
    ]

    static func clean(_ html: String) -> String {
        var s = html
        // Whole elements that never belong in a pasted message.
        for tag in ["head", "style", "script", "svg", "button", "noscript"] {
            s = s.replacingOccurrences(of: "<\(tag)\\b[^>]*>[\\s\\S]*?</\(tag)>",
                                       with: "", options: [.regularExpression, .caseInsensitive])
        }
        s = s.replacingOccurrences(of: "<!--[\\s\\S]*?-->", with: "", options: .regularExpression)

        // Rebuild every tag: keep allowed ones without attributes (links keep href).
        let regex = try! NSRegularExpression(pattern: "<(/?)([a-zA-Z][a-zA-Z0-9]*)([^>]*)>")
        let ns = s as NSString
        var out = ""
        var last = 0
        for match in regex.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: match.range.location - last))
            last = match.range.location + match.range.length
            let closing = ns.substring(with: match.range(at: 1))
            let name = ns.substring(with: match.range(at: 2)).lowercased()
            let attributes = ns.substring(with: match.range(at: 3))
            if name == "div" {
                // Blocks: keep the line break they made.
                if !closing.isEmpty { out += "<br>" }
                continue
            }
            guard keptTags.contains(name) else { continue }
            if name == "a", closing.isEmpty, let href = hrefValue(in: attributes) {
                out += "<a href=\"\(href)\">"
            } else {
                out += "<\(closing)\(name)>"
            }
        }
        out += ns.substring(from: last)
        return out
    }

    private static func hrefValue(in attributes: String) -> String? {
        guard let range = attributes.range(of: "href\\s*=\\s*(\"[^\"]*\"|'[^']*')",
                                           options: [.regularExpression, .caseInsensitive]) else { return nil }
        let value = attributes[range].drop(while: { $0 != "\"" && $0 != "'" })
        return String(value.dropFirst().dropLast())
    }
}
