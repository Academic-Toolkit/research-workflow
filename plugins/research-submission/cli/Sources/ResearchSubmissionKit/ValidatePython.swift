import Foundation

/// The Python behaviours that `scripts/validate.py` relies on, for the `validate` command (#42): `repr` and
/// `str` of a loaded value, truthiness, `dict.get` and iteration with the exceptions they raise, code-point
/// string order, `re` with Python's `$`, and `datetime.date.fromisoformat`.
enum ValidatePy {
    // MARK: repr / str

    /// Python's `repr` of a value loaded from YAML or JSON.
    static func repr(_ v: JSONValue) -> String {
        switch v {
        case .null: return "None"
        case let .bool(b): return b ? "True" : "False"
        case let .int(i): return String(i)
        case let .double(d): return floatRepr(d)
        case let .string(s): return reprString(s)
        case let .array(items): return "[" + items.map(repr).joined(separator: ", ") + "]"
        case let .object(pairs):
            return "{" + pairs.map { reprString($0.0) + ": " + repr($0.1) }.joined(separator: ", ") + "}"
        }
    }

    /// Python's `str`: a string as itself, everything else as its repr.
    static func str(_ v: JSONValue) -> String {
        if case let .string(s) = v { return s }
        return repr(v)
    }

    static func floatRepr(_ d: Double) -> String {
        if d.isNaN { return "nan" }
        if d.isInfinite { return d < 0 ? "-inf" : "inf" }
        return Py.repr(d)
    }

    /// `repr(str)`: CPython's quote choice and escapes, with `str.isprintable`.
    static func reprString(_ s: String) -> String {
        let quote: Unicode.Scalar = (s.contains("'") && !s.contains("\"")) ? "\"" : "'"
        var out = String(Character(quote))
        for c in s.unicodeScalars {
            switch c {
            case quote, "\\": out += "\\" + String(Character(c))
            case "\t": out += "\\t"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            default:
                if c.value < 0x20 || c.value == 0x7F {
                    out += String(format: "\\x%02x", c.value)
                } else if c.value < 0x7F {
                    out.unicodeScalars.append(c)
                } else if isPrintable(c) {
                    out.unicodeScalars.append(c)
                } else if c.value < 0x100 {
                    out += String(format: "\\x%02x", c.value)
                } else if c.value < 0x10000 {
                    out += String(format: "\\u%04x", c.value)
                } else {
                    out += String(format: "\\U%08x", c.value)
                }
            }
        }
        out.unicodeScalars.append(quote)
        return out
    }

    /// `str.isprintable` for one character: not in Cc, Cf, Cs, Co, Cn, Zl, Zp, or Zs other than the space.
    static func isPrintable(_ c: Unicode.Scalar) -> Bool {
        if c == " " { return true }
        switch c.properties.generalCategory {
        case .control, .format, .surrogate, .privateUse, .unassigned,
             .lineSeparator, .paragraphSeparator, .spaceSeparator:
            return false
        default:
            return true
        }
    }

    /// The name `type(x).__name__` gives.
    static func typeName(_ v: JSONValue) -> String {
        switch v {
        case .null: return "NoneType"
        case .bool: return "bool"
        case .int: return "int"
        case .double: return "float"
        case .string: return "str"
        case .array: return "list"
        case .object: return "dict"
        }
    }

    // MARK: truthiness, get, iteration

    static func truthy(_ v: JSONValue?) -> Bool {
        guard let v else { return false }
        switch v {
        case .null: return false
        case let .bool(b): return b
        case let .int(i): return i != 0
        case let .double(d): return d != 0
        case let .string(s): return !s.isEmpty
        case let .array(a): return !a.isEmpty
        case let .object(o): return !o.isEmpty
        }
    }

    /// `x.get(key, default)`; a value that is not a dict raises AttributeError.
    static func get(_ v: JSONValue, _ key: String, _ fallback: JSONValue? = nil) throws -> JSONValue? {
        guard case let .object(pairs) = v else {
            throw ValidateCrash("AttributeError: '\(typeName(v))' object has no attribute 'get'")
        }
        return pairs.first(where: { $0.0 == key })?.1 ?? fallback
    }

    /// `x[key]` on a dict; a missing key raises KeyError.
    static func item(_ v: JSONValue, _ key: String) throws -> JSONValue {
        guard case let .object(pairs) = v else {
            throw ValidateCrash("TypeError: '\(typeName(v))' object is not subscriptable")
        }
        guard let value = pairs.first(where: { $0.0 == key })?.1 else { throw ValidateCrash("KeyError: \(reprString(key))") }
        return value
    }

    /// `for x in v`: a list's items, a dict's keys, a string's characters.
    static func iterate(_ v: JSONValue) throws -> [JSONValue] {
        switch v {
        case let .array(items): return items
        case let .object(pairs): return pairs.map { .string($0.0) }
        case let .string(s): return s.unicodeScalars.map { .string(String($0)) }
        default: throw ValidateCrash("TypeError: '\(typeName(v))' object is not iterable")
        }
    }

    /// Python's `a < b` on two strings: by code point.
    static func less(_ a: String, _ b: String) -> Bool {
        a.utf8.lexicographicallyPrecedes(b.utf8)
    }

    // MARK: re

    /// A regular expression searched as Python's `re.search` / `re.match` does: `$` also matches before a final
    /// `\n` only (not before other line terminators).
    struct Regex: @unchecked Sendable {
        let regex: NSRegularExpression

        init(_ pattern: String) {
            regex = try! NSRegularExpression(pattern: pattern, options: [.useUnixLineSeparators])
        }

        init(checking pattern: String) throws {
            regex = try NSRegularExpression(pattern: pattern, options: [.useUnixLineSeparators])
        }

        func search(_ text: String) -> Bool {
            regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
        }

        /// `re.match`: a match that starts at the beginning.
        func matchAtStart(_ text: String) -> Bool {
            regex.firstMatch(in: text, options: [.anchored], range: NSRange(text.startIndex..., in: text)) != nil
        }
    }

    // MARK: dates

    /// A proleptic Gregorian date as Python's `date.toordinal()` counts it.
    static func ordinal(_ y: Int, _ m: Int, _ d: Int) -> Int {
        let y1 = y - 1
        let before = [0, 0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334]
        var days = y1 * 365 + y1 / 4 - y1 / 100 + y1 / 400 + before[m] + d
        if m > 2 && isLeap(y) { days += 1 }
        return days
    }

    static func isLeap(_ y: Int) -> Bool { y % 4 == 0 && (y % 100 != 0 || y % 400 == 0) }

    static func daysIn(_ y: Int, _ m: Int) -> Int {
        [0, 31, isLeap(y) ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][m]
    }

    /// `datetime.date.fromisoformat(s).toordinal()` (CPython 3.13): `YYYY-MM-DD`, `YYYYMMDD`, `YYYY-Www`,
    /// `YYYYWww`, `YYYY-Www-D`, `YYYYWwwD`. Raises the ValueError Python raises (week-date errors are reported as an invalid string, as the C code does).
    static func fromISOFormat(_ s: String) throws -> Int {
        let invalid = ValidateCrash("ValueError: Invalid isoformat string: \(reprString(s))")
        let c = Array(s.unicodeScalars)
        guard [7, 8, 10].contains(c.count), c.allSatisfy(\.isASCII) else { throw invalid }
        func num(_ a: Int, _ n: Int) throws -> Int {
            guard a + n <= c.count else { throw invalid }
            var v = 0
            for k in a..<a + n {
                guard ("0"..."9").contains(c[k]) else { throw invalid }
                v = v * 10 + Int(c[k].value - 48)
            }
            return v
        }
        let year = try num(0, 4)
        let sep = c[4] == "-"
        var pos = sep ? 5 : 4
        if pos < c.count, c[pos] == "W" {
            pos += 1
            let week = try num(pos, 2)
            pos += 2
            var day = 1
            if pos < c.count {
                guard (c[pos] == "-") == sep else { throw invalid }
                if sep { pos += 1 }
                day = try num(pos, 1)
                pos += 1
            }
            guard pos == c.count else { throw invalid }
            guard (1...9999).contains(year) else { throw invalid }
            if !(1...52).contains(week) {
                let first = ordinal(year, 1, 1) % 7
                guard week == 53, first == 4 || (first == 3 && isLeap(year)) else { throw invalid }
            }
            guard (1...7).contains(day) else { throw invalid }
            let jan4 = ordinal(year, 1, 4)
            let monday = jan4 - ((jan4 + 6) % 7)
            return monday + (week - 1) * 7 + (day - 1)
        }
        let month = try num(pos, 2)
        pos += 2
        guard pos < c.count, (c[pos] == "-") == sep else { throw invalid }
        if sep { pos += 1 }
        let day = try num(pos, 2)
        guard pos + 2 == c.count else { throw invalid }
        guard (1...9999).contains(year) else { throw ValidateCrash("ValueError: year \(year) is out of range") }
        guard (1...12).contains(month) else { throw ValidateCrash("ValueError: month must be in 1..12") }
        guard (1...daysIn(year, month)).contains(day) else {
            throw ValidateCrash("ValueError: day is out of range for month")
        }
        return ordinal(year, month, day)
    }
}

/// An uncaught Python exception in validate.py: the run ends with exit status 1, keeping what it had printed.
struct ValidateCrash: Error {
    let message: String
    init(_ message: String) { self.message = message }
}
