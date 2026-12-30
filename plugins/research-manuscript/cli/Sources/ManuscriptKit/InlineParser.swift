import Foundation

/// The inline markup, a closed list: `*italic*`, `\*` for a star, `[@key]`, `[@key, p. 3; @other]`, `@key`, `{@key}`, `[cite: …]`.
public enum InlineParser {
    static let keyCharacters = Set("abcdefghijklmnopqrstuvwxyz0123456789")

    public static func parse(_ raw: String, place: String) throws -> [Inline] {
        let s = Array(raw)
        var out: [Inline] = [], buffer = "", italic = false, i = 0
        func flush() { if !buffer.isEmpty { out.append(.text(buffer, italic: italic)); buffer = "" } }
        func key(at start: Int) -> (String, Int)? {
            var j = start
            while j < s.count, keyCharacters.contains(s[j]) { j += 1 }
            guard j > start, s[start].isLetter else { return nil }
            return (String(s[start..<j]), j)
        }
        while i < s.count {
            let c = s[i]
            if c == "\\" {
                guard i + 1 < s.count, "*@[]{}\\_$<`-.".contains(s[i + 1]) else { throw ManuscriptError("\(place)：反斜線後面只能接 * @ [ ] { } _ $ < ` - . 或反斜線") }
                buffer.append(s[i + 1]); i += 2; continue
            }
            if c == "*" {
                if i + 1 < s.count, s[i + 1] == "*" { throw ManuscriptError("\(place)：不支援粗體（**）；APA 的正文不用粗體強調。要印星號請寫 \\*") }
                // `1.30* or 0.80*`: two stars after numbers would pair up, vanish, and set the words between them in italics.
                let after: Character = i + 1 < s.count ? s[i + 1] : " "
                if !italic, after.isWhitespace || (i > 0 && s[i - 1].isNumber && !after.isLetter) { throw ManuscriptError("\(place)：這個星號後面不是要斜體的字；印出來的星號要寫成 \\*：\(String(s[max(0, i - 12)...min(s.count - 1, i + 8)]))") }
                flush(); italic.toggle(); i += 1; continue
            }
            if c == "[" || c == "{" {
                let close: Character = c == "[" ? "]" : "}"
                let rest = String(s[(i + 1)...])
                if c == "[", rest.hasPrefix("cite: ") {
                    guard let end = s[i...].firstIndex(of: "]") else { throw ManuscriptError("\(place)：[cite: …] 沒有結束的 ]") }
                    flush(); out.append(.missing(String(s[(i + 7)..<end]))); i = end + 1; continue
                }
                if rest.hasPrefix("@") {
                    guard let end = s[i...].firstIndex(of: close) else { throw ManuscriptError("\(place)：引用沒有結束的 \(close)") }
                    let body = String(s[(i + 1)..<end])
                    let items = try body.components(separatedBy: ";").map { try item($0.trimmingCharacters(in: .whitespaces), place: place) }
                    flush(); out.append(.cite(Citation(c == "[" ? .parenthetical : .bare, items))); i = end + 1; continue
                }
                if c == "[", rest.contains("@"), let end = s[i...].firstIndex(of: "]"), s[i..<end].contains("@") {
                    throw ManuscriptError("\(place)：引用的方括號要以 @ 開頭：\(String(s[i...end]))")
                }
            }
            if c == "@" {
                let before = i > 0 ? s[i - 1] : " "
                guard !before.isLetter, !before.isNumber, let (k, end) = key(at: i + 1) else { throw ManuscriptError("\(place)：@ 後面要接 citekey（小寫字母開頭）；要印 @ 請寫 \\@") }
                flush(); out.append(.cite(Citation(.narrative, [.init(key: k)]))); i = end; continue
            }
            buffer.append(c); i += 1
        }
        if italic { throw ManuscriptError("\(place)：斜體的星號沒有成對") }
        flush()
        return out
    }

    /// Markup of other languages. It is not read here, so it would be printed as it stands; the writer has to see it.
    static let unknown: [(pattern: String, name: String)] = [
        (#"\[(?!cite: \S)\s*[Cc][Ii][Tt][Ee]\b"#, "還沒讀過的來源要寫成 [cite: 說明]"), (#"\]\(|\[(?!@|cite: )[^\[\]]*\]\[(?!@|cite: )"#, "不支援連結"), (#"\[\^"#, "不支援註腳"), (#"(?<![A-Za-z0-9_])_[^_\s](?:[^_]*[^_\s])?_(?![A-Za-z0-9_])|__"#, "斜體寫成 *文字*，不用底線"),
        (#"\$[^\s$]([^$]*[^\s$])?\$(?![A-Za-z0-9])"#, "不支援 LaTeX 的數學式"), (#"(?i)<!--|<!doctype|</[a-z][^<>]*>|<[a-z][a-z0-9]*(\s[^<>]*)?/>|<[a-z][a-z0-9]*\s+[a-z-]+=[^<>]*>|<(a|b|i|u|s|p|q|em|strong|small|mark|del|ins|cite|sub|sup|br|hr|div|span|section|article|img|figure|figcaption|code|pre|table|caption|thead|tbody|t[rdh]|[uod]l|li|d[td]|h[1-6]|blockquote|center|font)>"#, "不支援 HTML；註解要自己占一行"), (#"&(#\d+|#x[0-9A-Fa-f]+|[A-Za-z]{2,});"#, "不支援 HTML 的字元代碼，直接打那個字"),
        ("`", "不支援反引號"), ("~~", "不支援刪除線"), (#"\^[^\s^]+\^|(?<!\S)~[^\s~]+~|(?<=\w)~[^\s~]+~(?=\w|$)"#, "不支援上標與下標；直接打 ² 或 ₂ 這類字"), ("==", "不支援螢光標記"), ("--", "破折號直接打 – 或 —"), ("<<|>>|,,", "這個寫法 LaTeX 會換成別的符號"), (#"^[=*_]{3,}$"#, "不支援分隔線"),
    ]
    public static func rejectUnknown(_ s: String, place: String) throws {
        if let r = s.range(of: #"<https?://[^\s<>]*>"#, options: .regularExpression) { throw ManuscriptError("\(place)：網址兩邊不加角括號：\(String(s[r].prefix(40)))") }
        // An address keeps its signs, and a sign after a backslash is the writer's own.
        let s = s.replacingOccurrences(of: #"https?://\S+|\\."#, with: "x", options: .regularExpression)
        for u in unknown { if let r = s.range(of: u.pattern, options: .regularExpression) { throw ManuscriptError("\(place)：\(u.name)：\(String(s[r].prefix(40)))") } }
    }
    /// A value of the analysis is printed as it stands: a star after a number is a star.
    static func literal(_ s: String) -> String { s.map { "\\*@[]{}".contains($0) ? "\\\($0)" : String($0) }.joined() }

    static func item(_ s: String, place: String) throws -> Citation.Item {
        guard s.hasPrefix("@") else { throw ManuscriptError("\(place)：引用要寫成 @citekey：\(s)") }
        let parts = s.dropFirst().split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        guard let key = parts.first, let f = key.first, f.isLetter, key.allSatisfy({ keyCharacters.contains($0) }) else { throw ManuscriptError("\(place)：citekey 不合格式：\(s)") }
        return .init(key: key, locator: parts.count > 1 ? parts[1] : nil)
    }

    /// `n = 80` and `p < .001` are not broken over two lines: the spaces around the sign become no-break spaces.
    static func bound(_ parts: [Inline]) -> [Inline] {
        parts.map { p in
            guard case .text(let t, let italic) = p else { return p }
            return .text(t.replacingOccurrences(of: #"(?:^|(?<=\S)) ([=<>≤≥]) (?=[−.0-9])"#, with: "\u{00A0}$1\u{00A0}", options: .regularExpression), italic: italic)
        }
    }

    /// Straight quotes become curly ones here, because LaTeX turns them and Word does not.
    public static func curlQuotes(_ s: String) -> String {
        var out = "", previous: Character = " "
        for c in s {
            let opens = previous.isWhitespace || "([{—–“‘".contains(previous)
            switch c {
            case "\"": out.append(opens ? "“" : "”")
            case "'": out.append(opens ? "‘" : "’")
            default: out.append(c)
            }
            if c != "*" { previous = c }                                                    // the star of italics is not printed
        }
        return out
    }

    public static func plain(_ inlines: [Inline]) -> String {
        inlines.map { if case .text(let t, _) = $0 { return t } else { return "" } }.joined()
    }
}
