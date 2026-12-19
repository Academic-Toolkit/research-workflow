import Foundation

/// The behaviours of Python's standard library that the Python scripts relied on, reproduced exactly, so that
/// a Swift command prints byte for byte what the script it replaces printed (#42).
public enum Py {
    // MARK: whitespace

    /// The characters Python's `str.isspace`, `str.split()` and `re` `\s` treat as whitespace.
    public static func isSpace(_ s: Unicode.Scalar) -> Bool {
        switch s.value {
        case 0x09...0x0D, 0x1C...0x20, 0x85, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000:
            return true
        default:
            return false
        }
    }

    /// `text.split()`: runs of non-whitespace.
    public static func split(_ text: String) -> [String] {
        var words: [String] = []
        var current = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            if isSpace(scalar) {
                if !current.isEmpty { words.append(String(current)); current = String.UnicodeScalarView() }
            } else {
                current.append(scalar)
            }
        }
        if !current.isEmpty { words.append(String(current)) }
        return words
    }

    /// `re.sub(r"\s+", " ", text).strip()`.
    public static func collapseSpace(_ text: String) -> String {
        split(text).joined(separator: " ")
    }

    // MARK: statistics.quantiles(values, n=4, method="inclusive")

    public static func quartiles(_ sorted: [Int]) -> (q1: Double, median: Double, q3: Double) {
        let n = 4
        let m = sorted.count - 1
        var result: [Double] = []
        for i in 1..<n {
            let j = (i * m) / n
            let delta = i * m - j * n
            let value = (Double(sorted[j]) * Double(n - delta) + Double(sorted[j + 1]) * Double(delta)) / Double(n)
            result.append(value)
        }
        return (result[0], result[1], result[2])
    }

    // MARK: float repr

    /// `repr(float)`.
    public static func repr(_ value: Double) -> String {
        if value.isNaN { return "NaN" }
        if value.isInfinite { return value < 0 ? "-Infinity" : "Infinity" }
        if value == value.rounded(), abs(value) < 1e16 {
            return String(format: "%.1f", value)
        }
        return "\(value)"
    }

    // MARK: html.unescape

    /// `html.unescape`, with CPython's rules for numeric references and its HTML5 entity table.
    public static func htmlUnescape(_ text: String) -> String {
        guard text.contains("&") else { return text }
        let scalars = Array(text.unicodeScalars)
        var out = String.UnicodeScalarView()
        var i = 0
        while i < scalars.count {
            if scalars[i] == "&", let (replacement, end) = charref(scalars, i + 1) {
                out.append(contentsOf: replacement.unicodeScalars)
                i = end
            } else {
                out.append(scalars[i])
                i += 1
            }
        }
        return String(out)
    }

    /// Match `&(#[0-9]+;?|#[xX][0-9a-fA-F]+;?|[^\t\n\f <&#;]{1,32};?)` at `start` (just after `&`).
    private static func charref(_ s: [Unicode.Scalar], _ start: Int) -> (String, Int)? {
        guard start < s.count else { return nil }
        if s[start] == "#" {
            var k = start + 1
            var hex = false
            if k < s.count, s[k] == "x" || s[k] == "X" { hex = true; k += 1 }
            let digitsStart = k
            while k < s.count, isDigit(s[k], hex: hex) { k += 1 }
            guard k > digitsStart else { return nil }
            let digits = String(String.UnicodeScalarView(s[digitsStart..<k]))
            if k < s.count, s[k] == ";" { k += 1 }
            return (numeric(digits, hex: hex), k)
        }
        var k = start
        while k < s.count, k - start < 32, !"\t\n\u{0C} <&#;".unicodeScalars.contains(s[k]) { k += 1 }
        guard k > start else { return nil }
        var name = String(String.UnicodeScalarView(s[start..<k]))
        if k < s.count, s[k] == ";" { name += ";"; k += 1 }
        if let value = HTMLEntities.html5[name] { return (value, k) }
        let nameScalars = Array(name.unicodeScalars)
        var x = nameScalars.count - 1
        while x > 1 {
            let prefix = String(String.UnicodeScalarView(nameScalars[0..<x]))
            if let value = HTMLEntities.html5[prefix] {
                return (value + String(String.UnicodeScalarView(nameScalars[x...])), k)
            }
            x -= 1
        }
        return ("&" + name, k)
    }

    private static func isDigit(_ c: Unicode.Scalar, hex: Bool) -> Bool {
        switch c {
        case "0"..."9": return true
        case "a"..."f", "A"..."F": return hex
        default: return false
        }
    }

    private static func numeric(_ digits: String, hex: Bool) -> String {
        let trimmed = digits.drop(while: { $0 == "0" })
        // A number too long to be a code point is above 0x10FFFF.
        guard trimmed.count <= 8, let num = UInt32(trimmed.isEmpty ? "0" : String(trimmed), radix: hex ? 16 : 10) else {
            return "\u{FFFD}"
        }
        if let mapped = HTMLEntities.invalidCharrefs[num] { return mapped }
        if (0xD800...0xDFFF).contains(num) || num > 0x10FFFF { return "\u{FFFD}" }
        if HTMLEntities.invalidCodepoints.contains(num) { return "" }
        return Unicode.Scalar(num).map { String($0) } ?? "\u{FFFD}"
    }
}
