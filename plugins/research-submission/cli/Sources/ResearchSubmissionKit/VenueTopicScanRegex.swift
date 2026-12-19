import Foundation

/// A user's `--pair` pattern, written for Python's `re`, run on NSRegularExpression (ICU) (#42).
///
/// The two engines read most patterns the same way. Where Python's syntax differs, the pattern is rewritten
/// before ICU compiles it, so that it means what it meant to Python:
/// - `(?P<name>…)` → `(?<name>…)`, `(?P=name)` → `\k<name>`;
/// - `\Z` (Python: end of string) → `\z`; `\v` → U+000B; `\b` in a class → U+0008; octal escapes → `\x{…}`;
/// - a `{` that is not a quantifier is a literal; `{,n}` → `{0,n}`; `{,}` → `{0,}`; `{}` and `}` are literals;
/// - in a class, `[`, `&`, `{`, `}` and a leading `]` or `:` are literals (ICU would read nested sets,
///   intersections, strings and POSIX classes);
/// - `$` and `.` treat only `\n` as a line end (ICU's unix-lines mode), as Python does;
/// - `\s` and `\S` are Python's whitespace set (`\S` inside a class stays ICU's).
/// Patterns Python rejects and this rewrite can see — an unknown ASCII-letter escape, `(?<name>` — are rejected
/// with Python's message. What stays different: case-insensitive matching, where ICU folds fully and Python
/// simply (`straße` matches `STRASSE`, `İ` matches `i̇` in ICU only), and `\w` on some marks.
/// Python-only constructs (conditionals `(?(1)…)`, `(?a)`, `(?L)`) are rejected by ICU, and ICU-only ones not
/// listed above may be accepted; an invalid pattern's message is ICU's, not Python's.
public struct VenueTopicScanRegex: @unchecked Sendable {
    let regex: NSRegularExpression

    public struct Invalid: Error, CustomStringConvertible {
        public let description: String
    }

    public init(python pattern: String, ignoreCase: Bool) throws {
        let translated = try Self.translate(pattern)
        var options: NSRegularExpression.Options = [.useUnixLineSeparators]
        if ignoreCase { options.insert(.caseInsensitive) }
        do {
            regex = try NSRegularExpression(pattern: translated, options: options)
        } catch {
            throw Invalid(description: "ICU rejects the pattern: \((error as NSError).localizedDescription)")
        }
    }

    public func search(_ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    /// Python's `\s` (`str.isspace`), which ICU's `\s` does not match exactly (U+001C–U+001F, U+0085).
    static let pySpaceRanges = "\\t\\n\\x{0b}\\f\\r\\x{1c}-\\x{20}\\x{85}\\x{a0}\\x{1680}\\x{2000}-\\x{200a}"
        + "\\x{2028}\\x{2029}\\x{202f}\\x{205f}\\x{3000}"
    static let pythonLetterEscapes = Set("abBdDfnrsStvwWxuUNAZ")
    static let classLetterEscapes = Set("abdDfnrsStvwWxuUN")

    static func isOctal(_ c: Character) -> Bool { ("0"..."7").contains(c) }
    static func isDigit(_ c: Character) -> Bool { c.isASCII && c.isNumber }

    static func hex(_ value: Int) -> String { "\\x{" + String(value, radix: 16) + "}" }

    /// Rewrite a Python `re` pattern as an ICU pattern with the same meaning (see the type's comment).
    public static func translate(_ pattern: String) throws -> String {
        let s = pattern.unicodeScalars.map(Character.init)
        var out = ""
        var i = 0
        var inClass = false
        var classStart = 0
        var classOpen = 0
        while i < s.count {
            let c = s[i]
            if c == "\\" {
                guard i + 1 < s.count else { throw Invalid(description: "bad escape (end of pattern) at position \(i)") }
                let e = s[i + 1]
                if e.isASCII, e.isLetter {
                    let allowed = inClass ? classLetterEscapes : pythonLetterEscapes
                    guard allowed.contains(e) else { throw Invalid(description: "bad escape \\\(e) at position \(i)") }
                    switch e {
                    case "N":
                        // \N{NAME}: copied whole, so the braces are not read as a quantifier.
                        guard i + 2 < s.count, s[i + 2] == "{", let close = s[(i + 2)...].firstIndex(of: "}") else {
                            throw Invalid(description: "missing { at position \(i + 2)")
                        }
                        out += "\\N" + String(s[(i + 2)...close])
                        i = close + 1
                        continue
                    case "s" where inClass: out += pySpaceRanges
                    case "s": out += "[" + pySpaceRanges + "]"
                    case "S" where !inClass: out += "[^" + pySpaceRanges + "]"
                    case "Z": out += "\\z"
                    case "v": out += hex(0x0B)
                    case "b" where inClass: out += hex(0x08)
                    default: out += "\\" + String(e)
                    }
                    i += 2
                    continue
                }
                if isDigit(e) {
                    // Octal: \0 plus up to two octal digits, or three octal digits; otherwise a group reference.
                    var j = i + 1
                    var digits = ""
                    if e == "0" {
                        while j < s.count, digits.count < 3, isOctal(s[j]) { digits.append(s[j]); j += 1 }
                        out += hex(Int(digits, radix: 8)!)
                        i = j
                        continue
                    }
                    if i + 3 < s.count, isOctal(s[i + 1]), isOctal(s[i + 2]), isOctal(s[i + 3]) {
                        let value = Int(String([s[i + 1], s[i + 2], s[i + 3]]), radix: 8)!
                        guard value <= 0o377 else {
                            throw Invalid(description: "octal escape value \\\(String([s[i + 1], s[i + 2], s[i + 3]])) "
                                + "outside of range 0-0o377 at position \(i)")
                        }
                        out += hex(value)
                        i += 4
                        continue
                    }
                    if inClass {
                        throw Invalid(description: "bad escape \\\(e) at position \(i)")
                    }
                    out += "\\" + String(e)
                    i += 2
                    if i < s.count, isDigit(s[i]) { out.append(s[i]); i += 1 }
                    continue
                }
                out += "\\" + String(e)
                i += 2
                continue
            }
            if inClass {
                let first = i == classStart
                switch c {
                case "]" where first: out += "\\]"
                case "]": out += "]"; inClass = false
                case ":" where first, "[", "&", "{", "}": out += "\\" + String(c)
                default: out.append(c)
                }
                i += 1
                continue
            }
            switch c {
            case "[":
                classOpen = i
                out += "["
                i += 1
                if i < s.count, s[i] == "^" { out += "^"; i += 1 }
                inClass = true
                classStart = i
            case "{":
                var j = i + 1
                var lo = "", hi = ""
                while j < s.count, isDigit(s[j]) { lo.append(s[j]); j += 1 }
                var comma = false
                if j < s.count, s[j] == "," {
                    comma = true
                    j += 1
                    while j < s.count, isDigit(s[j]) { hi.append(s[j]); j += 1 }
                } else {
                    hi = lo
                }
                if j < s.count, s[j] == "}", !(lo.isEmpty && !comma) {
                    let low = lo.isEmpty ? "0" : lo
                    out += "{" + low + (comma || lo.isEmpty ? "," + hi : "") + "}"
                    i = j + 1
                } else {
                    out += "\\{"
                    i += 1
                }
            case "}":
                out += "\\}"
                i += 1
            case "(" where i + 2 < s.count && s[i + 1] == "?" && s[i + 2] == "P":
                if i + 3 < s.count, s[i + 3] == "<" {
                    out += "(?<"
                    i += 4
                } else if i + 3 < s.count, s[i + 3] == "=" {
                    var j = i + 4
                    var name = ""
                    while j < s.count, s[j] != ")" { name.append(s[j]); j += 1 }
                    guard j < s.count else { throw Invalid(description: "missing ), unterminated name at position \(i + 4)") }
                    out += "\\k<" + name + ">"
                    i = j + 1
                } else {
                    throw Invalid(description: "unknown extension ?P\(i + 3 < s.count ? String(s[i + 3]) : "") at position \(i + 1)")
                }
            case "(" where i + 2 < s.count && s[i + 1] == "?" && s[i + 2] == "<":
                if i + 3 < s.count, s[i + 3] == "=" || s[i + 3] == "!" {
                    out += "(?<"
                    i += 3
                } else {
                    throw Invalid(description: "unknown extension ?<\(i + 3 < s.count ? String(s[i + 3]) : "") at position \(i + 1)")
                }
            default:
                out.append(c)
                i += 1
            }
        }
        if inClass { throw Invalid(description: "unterminated character set at position \(classOpen)") }
        return out
    }
}
