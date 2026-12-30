import Foundation

// The pieces of CPython that scripts/sample_review_times.py relies on, reproduced exactly for its Swift port (#42):
// the Mersenne Twister behind `random.Random(seed).shuffle`, `datetime.strptime` for the script's four formats,
// `int()` and `float()` as argparse applies them, `bytes.decode("utf-8", "ignore")` and the checks of `time.sleep`.

// MARK: random.Random

/// `random.Random(seed)`: MT19937 seeded by `init_by_array` with the 32-bit words of `abs(seed)`.
public struct SampleReviewTimesRandom: Sendable {
    private var mt = [UInt32](repeating: 0, count: 624)
    private var index = 625

    /// `seedWords`: the 32-bit words of `abs(seed)`, least significant first (`[0]` for seed 0).
    public init(seedWords: [UInt32]) {
        initGenrand(19_650_218)
        let key = seedWords.isEmpty ? [0] : seedWords
        var i = 1, j = 0
        for _ in 0..<max(624, key.count) {
            mt[i] = (mt[i] ^ ((mt[i - 1] ^ (mt[i - 1] >> 30)) &* 1_664_525)) &+ key[j] &+ UInt32(truncatingIfNeeded: j)
            i += 1; j += 1
            if i >= 624 { mt[0] = mt[623]; i = 1 }
            if j >= key.count { j = 0 }
        }
        for _ in 0..<623 {
            mt[i] = (mt[i] ^ ((mt[i - 1] ^ (mt[i - 1] >> 30)) &* 1_566_083_941)) &- UInt32(truncatingIfNeeded: i)
            i += 1
            if i >= 624 { mt[0] = mt[623]; i = 1 }
        }
        mt[0] = 0x8000_0000
    }

    /// `random.Random(seed)` for a seed that fits in an Int.
    public init(seed: Int) {
        self.init(seedWords: SampleReviewTimesInt.words(ofMagnitude: seed.magnitude))
    }

    private mutating func initGenrand(_ s: UInt32) {
        mt[0] = s
        for i in 1..<624 {
            mt[i] = 1_812_433_253 &* (mt[i - 1] ^ (mt[i - 1] >> 30)) &+ UInt32(i)
        }
        index = 624
    }

    /// `genrand_uint32`.
    public mutating func next32() -> UInt32 {
        if index >= 624 {
            for k in 0..<624 {
                let y = (mt[k] & 0x8000_0000) | (mt[(k + 1) % 624] & 0x7FFF_FFFF)
                mt[k] = mt[(k + 397) % 624] ^ (y >> 1) ^ ((y & 1) != 0 ? 0x9908_B0DF : 0)
            }
            index = 0
        }
        var y = mt[index]
        index += 1
        y ^= y >> 11
        y ^= (y << 7) & 0x9D2C_5680
        y ^= (y << 15) & 0xEFC6_0000
        y ^= y >> 18
        return y
    }

    /// `getrandbits(k)` for 0 ≤ k ≤ 64.
    public mutating func getrandbits(_ k: Int) -> UInt64 {
        precondition((0...64).contains(k))
        if k == 0 { return 0 }
        if k <= 32 { return UInt64(next32() >> (32 - k)) }
        var result: UInt64 = 0
        var left = k
        var shift: UInt64 = 0
        while left > 0 {
            var r = next32()
            if left < 32 { r >>= (32 - left) }
            result |= UInt64(r) << shift
            shift += 32
            left -= 32
        }
        return result
    }

    /// `_randbelow_with_getrandbits(n)` for n > 0.
    public mutating func randbelow(_ n: Int) -> Int {
        let k = Int.bitWidth - n.leadingZeroBitCount
        var r = getrandbits(k)
        while r >= UInt64(n) { r = getrandbits(k) }
        return Int(r)
    }

    /// `shuffle(x)`.
    public mutating func shuffle<T>(_ x: inout [T]) {
        guard x.count > 1 else { return }
        for i in stride(from: x.count - 1, through: 1, by: -1) {
            let j = randbelow(i + 1)
            x.swapAt(i, j)
        }
    }
}

// MARK: int() and float() as argparse calls them

/// An integer as Python's `int(text)` reads it, kept exactly (it may be larger than an Int).
public struct SampleReviewTimesInt: Equatable, Sendable {
    public let negative: Bool
    /// Decimal digits of the magnitude, without leading zeros ("0" for zero).
    public let digits: String

    /// `str(n)`.
    public var text: String { (negative ? "-" : "") + digits }
    public var isZero: Bool { digits == "0" }
    /// The value, clamped to the range of Int.
    public var clamped: Int {
        if let v = Int(text) { return v }
        return negative ? -Int.max : Int.max
    }

    /// `int(text)` (base 10): surrounding whitespace, a sign, decimal digits of any script, single underscores
    /// between digits. Nil where Python raises ValueError.
    public init?(_ raw: String) {
        let s = Array(SampleReviewTimesText.strip(raw).unicodeScalars)
        var i = 0
        var negative = false
        if i < s.count, s[i] == "+" || s[i] == "-" { negative = s[i] == "-"; i += 1 }
        var digits = ""
        var lastWasDigit = false
        guard i < s.count else { return nil }
        while i < s.count {
            if let d = SampleReviewTimesText.decimalValue(s[i]) {
                digits.append(Character(String(d)))
                lastWasDigit = true
            } else if s[i] == "_", lastWasDigit, i + 1 < s.count, SampleReviewTimesText.decimalValue(s[i + 1]) != nil {
                lastWasDigit = false
            } else {
                return nil
            }
            i += 1
        }
        let trimmed = String(digits.drop(while: { $0 == "0" }))
        self.digits = trimmed.isEmpty ? "0" : trimmed
        self.negative = negative && !trimmed.isEmpty
    }

    /// The 32-bit words of `abs(n)`, least significant first; `[0]` for zero.
    public var magnitudeWords: [UInt32] {
        var decimal = digits.compactMap { $0.wholeNumberValue }
        var words: [UInt32] = []
        while !(decimal.count == 1 && decimal[0] == 0) && !decimal.isEmpty {
            // divide the decimal number by 2^32
            var quotient: [Int] = []
            var remainder: UInt64 = 0
            for d in decimal {
                let cur = remainder * 10 + UInt64(d)
                let q = cur >> 32
                remainder = cur & 0xFFFF_FFFF
                if !(quotient.isEmpty && q == 0) { quotient.append(Int(q)) }
            }
            words.append(UInt32(remainder))
            decimal = quotient.isEmpty ? [0] : quotient
        }
        return words.isEmpty ? [0] : words
    }

    static func words(ofMagnitude m: UInt) -> [UInt32] {
        if m == 0 { return [0] }
        var words: [UInt32] = []
        var v = m
        while v > 0 { words.append(UInt32(v & 0xFFFF_FFFF)); v >>= 32 }
        return words
    }
}

/// `float(text)` as argparse calls it; nil where Python raises ValueError.
public func sampleReviewTimesFloat(_ raw: String) -> Double? {
    var ascii = ""
    for scalar in SampleReviewTimesText.strip(raw).unicodeScalars {
        if let d = SampleReviewTimesText.decimalValue(scalar) {
            ascii.append(Character(String(d)))
        } else if scalar.isASCII {
            ascii.unicodeScalars.append(scalar)
        } else {
            return nil
        }
    }
    let lower = ascii.lowercased()
    var body = lower
    var sign = 1.0
    if body.hasPrefix("+") || body.hasPrefix("-") {
        sign = body.hasPrefix("-") ? -1 : 1
        body.removeFirst()
    }
    if body == "inf" || body == "infinity" { return sign * .infinity }
    if body == "nan" { return sign < 0 ? -Double.nan : .nan }
    let digits = "[0-9](?:_?[0-9])*"
    let shape = Pattern("[+-]?(?:\(digits)(?:\\.(?:\(digits))?)?|\\.\(digits))(?:[eE][+-]?\(digits))?")
    guard shape.fullMatch(ascii) else { return nil }
    return Double(ascii.replacingOccurrences(of: "_", with: ""))
}

// MARK: text

enum SampleReviewTimesText {
    /// The value of a Unicode decimal digit (category Nd), as `int()` reads it.
    static func decimalValue(_ s: Unicode.Scalar) -> Int? {
        guard s.properties.generalCategory == .decimalNumber, let v = s.properties.numericValue else { return nil }
        return Int(v)
    }

    /// `str.strip()`.
    static func strip(_ text: String) -> String {
        let s = Array(text.unicodeScalars)
        var a = 0, b = s.count
        while a < b, Py.isSpace(s[a]) { a += 1 }
        while b > a, Py.isSpace(s[b - 1]) { b -= 1 }
        return String(String.UnicodeScalarView(s[a..<b]))
    }

    /// `text.split(sep)`, keeping empty parts, by code points.
    static func split(_ text: String, on sep: Unicode.Scalar) -> [String] {
        var parts: [String] = []
        var current = String.UnicodeScalarView()
        for s in text.unicodeScalars {
            if s == sep { parts.append(String(current)); current = String.UnicodeScalarView() } else { current.append(s) }
        }
        parts.append(String(current))
        return parts
    }

    static func hasPrefix(_ text: String, _ prefix: String) -> Bool {
        text.unicodeScalars.starts(with: prefix.unicodeScalars)
    }

    static func hasSuffix(_ text: String, _ suffix: String) -> Bool {
        text.unicodeScalars.reversed().starts(with: suffix.unicodeScalars.reversed())
    }

    /// Order of Python strings: by code points.
    static func less(_ a: String, _ b: String) -> Bool {
        a.unicodeScalars.lexicographicallyPrecedes(b.unicodeScalars)
    }

    /// `bytes.decode("utf-8", "ignore")`: every ill-formed subsequence is dropped.
    static func decodeIgnoring(_ data: Data) -> String {
        var out = String.UnicodeScalarView()
        var parser = Unicode.UTF8.ForwardParser()
        var bytes = data.makeIterator()
        while true {
            switch parser.parseScalar(from: &bytes) {
            case let .valid(encoded): out.append(Unicode.UTF8.decode(encoded))
            case .error: continue
            case .emptyInput: return String(out)
            }
        }
    }

    /// `repr(str)`.
    static func repr(_ text: String) -> String {
        let quote: Character = text.contains("'") && !text.contains("\"") ? "\"" : "'"
        var out = String(quote)
        for s in text.unicodeScalars {
            switch s {
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if Character(s) == quote {
                    out += "\\" + String(quote)
                } else if printable(s) {
                    out.unicodeScalars.append(s)
                } else if s.value < 0x100 {
                    out += String(format: "\\x%02x", s.value)
                } else if s.value < 0x10000 {
                    out += String(format: "\\u%04x", s.value)
                } else {
                    out += String(format: "\\U%08x", s.value)
                }
            }
        }
        return out + String(quote)
    }

    /// `str.isprintable()` for one code point.
    static func printable(_ s: Unicode.Scalar) -> Bool {
        if s == " " { return true }
        switch s.properties.generalCategory {
        case .control, .format, .surrogate, .privateUse, .unassigned, .lineSeparator, .paragraphSeparator, .spaceSeparator:
            return false
        default:
            return true
        }
    }
}

// MARK: datetime.strptime

/// A date of `datetime`, as the script uses it (always at midnight).
public struct SampleReviewTimesDate: Equatable, Sendable {
    public let year: Int, month: Int, day: Int

    /// `datetime(year, month, day)`; nil where it raises ValueError.
    public init?(year: Int, month: Int, day: Int) {
        guard (1...9999).contains(year), (1...12).contains(month),
              (1...SampleReviewTimesDate.daysIn(month, year)).contains(day) else { return nil }
        self.year = year; self.month = month; self.day = day
    }

    static func leap(_ y: Int) -> Bool { y % 4 == 0 && (y % 100 != 0 || y % 400 == 0) }

    static func daysIn(_ m: Int, _ y: Int) -> Int {
        [31, leap(y) ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][m - 1]
    }

    /// `date.toordinal()`.
    public var ordinal: Int {
        let y = year - 1
        var days = y * 365 + y / 4 - y / 100 + y / 400
        for m in 1..<month { days += SampleReviewTimesDate.daysIn(m, year) }
        return days + day
    }

    /// `(self - other).days`.
    public func days(since other: SampleReviewTimesDate) -> Int { ordinal - other.ordinal }

    /// `strftime("%Y-%m-%d")`.
    public var iso: String { String(format: "%04d-%02d-%02d", year, month, day) }

    static let months = ["january", "february", "march", "april", "may", "june", "july", "august", "september",
                         "october", "november", "december"]
    static let abbreviated = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]

    // The regular expressions CPython's _strptime builds for these formats (re.IGNORECASE), with \s spelled
    // as the characters Python's \s matches.
    static let space = "[\\t-\\r\\x{1C}-\\x{20}\\x{85}\\x{A0}\\x{1680}\\x{2000}-\\x{200A}\\x{2028}\\x{2029}\\x{202F}\\x{205F}\\x{3000}]+"
    static let dayRE = "(3[0-1]|[1-2]\\d|0[1-9]|[1-9]| [1-9])"
    static let monthNameRE = "(september|february|november|december|january|october|august|march|april|june|july|may)"
    static let monthAbbrRE = "(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)"
    static let yearRE = "(\\d\\d\\d\\d)"
    static let monthRE = "(1[0-2]|0[1-9]|[1-9])"

    /// The formats the script uses, with the order of the groups (Y, m, d, B, b).
    static let formats: [String: (NSRegularExpression, [Character])] = {
        func compile(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
        return [
            "%d %B %Y": (compile(dayRE + space + monthNameRE + space + yearRE), ["d", "B", "Y"]),
            "%B %d, %Y": (compile(monthNameRE + space + dayRE + "," + space + yearRE), ["B", "d", "Y"]),
            "%Y %b %d": (compile(yearRE + space + monthAbbrRE + space + dayRE), ["Y", "b", "d"]),
            "%Y-%m-%d": (compile(yearRE + "-" + monthRE + "-" + dayRE), ["Y", "m", "d"]),
        ]
    }()

    /// `datetime.strptime(text, format)` for the script's four formats; nil where it raises ValueError.
    public static func strptime(_ text: String, _ format: String) -> SampleReviewTimesDate? {
        guard let (regex, groups) = formats[format] else { preconditionFailure("format \(format) is not one of the script's") }
        let whole = NSRange(text.startIndex..., in: text)
        // `re.match` (anchored at the start, first match by the alternation order), then all of the text must be used.
        guard let m = regex.firstMatch(in: text, options: [.anchored], range: whole), m.range.length == whole.length else {
            return nil
        }
        var year = 0, month = 1, day = 1
        for (n, kind) in groups.enumerated() {
            guard let r = Range(m.range(at: n + 1), in: text) else { return nil }
            let value = String(text[r])
            switch kind {
            case "Y": year = number(value)
            case "m": month = number(value)
            case "d": day = number(value)
            case "B": guard let k = months.firstIndex(of: value.lowercased()) else { return nil }; month = k + 1
            case "b": guard let k = abbreviated.firstIndex(of: value.lowercased()) else { return nil }; month = k + 1
            default: return nil
            }
        }
        return SampleReviewTimesDate(year: year, month: month, day: day)
    }

    /// `int(group)` of a group of digits (any script), possibly with one leading space.
    static func number(_ s: String) -> Int {
        s.unicodeScalars.reduce(0) { acc, c in SampleReviewTimesText.decimalValue(c).map { acc * 10 + $0 } ?? acc }
    }
}

// MARK: time.sleep

/// The checks `time.sleep(seconds)` makes before sleeping; the error it raises, or nil.
func sampleReviewTimesSleepError(_ seconds: Double) -> String? {
    if seconds.isNaN { return "ValueError: Invalid value NaN (not a number)" }
    let ns = (seconds * 1e9).rounded(.up)
    if !(ns >= -9_223_372_036_854_775_808.0 && ns < 9_223_372_036_854_775_808.0) {
        return "OverflowError: timestamp out of range for platform time_t"
    }
    if seconds < 0 { return "ValueError: sleep length must be non-negative" }
    return nil
}
