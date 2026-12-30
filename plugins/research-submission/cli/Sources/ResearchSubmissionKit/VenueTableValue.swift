import Foundation
import Yams

/// A value as venue_table.py sees it after `yaml.safe_load` or `json.loads` (#42): the Python object types the
/// script branches on, with dates kept apart from strings and mapping keys of any type, so that every
/// `isinstance`, `str()` and comparison of the script can be reproduced.
public indirect enum VenueTableValue: Sendable {
    case none
    case bool(Bool)
    case int(Int)
    case float(Double)
    case str(String)
    /// `datetime.date`; components year, month, day.
    case date(Int, Int, Int)
    /// `datetime.datetime`; components and the time-zone offset in seconds (nil: naive).
    case datetime(Int, Int, Int, Int, Int, Int, Int, Int?)
    case list([VenueTableValue])
    case dict([(VenueTableValue, VenueTableValue)])

    public static func dictionary(_ pairs: [(String, VenueTableValue)]) -> VenueTableValue {
        .dict(pairs.map { (.str($0.0), $0.1) })
    }
}

/// An exception the Python script would raise (TypeError, KeyError, AttributeError, IndexError, ValueError).
public struct VenueTableRaise: Error, CustomStringConvertible, Sendable {
    public let kind: String
    public let message: String
    public init(_ kind: String, _ message: String) {
        self.kind = kind
        self.message = message
    }
    public var description: String { "\(kind): \(message)" }
}

// MARK: literals (for tests written like the Python ones)

extension VenueTableValue: ExpressibleByStringLiteral, ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral,
    ExpressibleByBooleanLiteral, ExpressibleByNilLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {
    public init(stringLiteral value: String) { self = .str(value) }
    public init(integerLiteral value: Int) { self = .int(value) }
    public init(floatLiteral value: Double) { self = .float(value) }
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(nilLiteral: ()) { self = .none }
    public init(arrayLiteral elements: VenueTableValue...) { self = .list(elements) }
    public init(dictionaryLiteral elements: (String, VenueTableValue)...) {
        self = .dict(elements.map { (.str($0.0), $0.1) })
    }
}

// MARK: Python semantics

extension VenueTableValue {
    var isNone: Bool { if case .none = self { return true }; return false }
    var isDict: Bool { if case .dict = self { return true }; return false }
    var isList: Bool { if case .list = self { return true }; return false }
    var isBool: Bool { if case .bool = self { return true }; return false }
    var string: String? { if case let .str(s) = self { return s }; return nil }
    var pairs: [(VenueTableValue, VenueTableValue)]? { if case let .dict(p) = self { return p }; return nil }

    /// `isinstance(v, (int, float, str)) and not isinstance(v, bool)`.
    var isScalarNumberOrText: Bool {
        switch self {
        case .int, .float, .str: return true
        default: return false
        }
    }

    /// `isinstance(v, (int, float)) and not isinstance(v, bool)`.
    var isPrice: Bool {
        switch self {
        case .int, .float: return true
        default: return false
        }
    }

    var hashable: Bool {
        switch self {
        case .list, .dict: return false
        default: return true
        }
    }

    /// Python truthiness.
    var truthy: Bool {
        switch self {
        case .none: return false
        case let .bool(b): return b
        case let .int(i): return i != 0
        case let .float(d): return d != 0
        case let .str(s): return !s.unicodeScalars.isEmpty
        case .date, .datetime: return true
        case let .list(l): return !l.isEmpty
        case let .dict(d): return !d.isEmpty
        }
    }

    /// The numeric value of bool, int and float, for Python's cross-type `==` and `>`.
    var numeric: Double? {
        switch self {
        case let .bool(b): return b ? 1 : 0
        case let .int(i): return Double(i)
        case let .float(d): return d
        default: return nil
        }
    }

    /// Python `==`.
    static func pyEquals(_ a: VenueTableValue, _ b: VenueTableValue) -> Bool {
        switch (a, b) {
        case (.none, .none): return true
        case let (.str(x), .str(y)): return VenueTableText.same(x, y)
        case let (.int(x), .int(y)): return x == y
        case let (.date(a1, a2, a3), .date(b1, b2, b3)): return a1 == b1 && a2 == b2 && a3 == b3
        case let (.datetime(a1, a2, a3, a4, a5, a6, a7, a8), .datetime(b1, b2, b3, b4, b5, b6, b7, b8)):
            return [a1, a2, a3, a4, a5, a6, a7] == [b1, b2, b3, b4, b5, b6, b7] && a8 == b8
        case let (.list(x), .list(y)): return x.count == y.count && zip(x, y).allSatisfy { pyEquals($0, $1) }
        case let (.dict(x), .dict(y)):
            return x.count == y.count && x.allSatisfy { k, v in
                y.contains { pyEquals($0.0, k) && pyEquals($0.1, v) }
            }
        default:
            if let x = a.numeric, let y = b.numeric { return x == y }
            return false
        }
    }

    func equals(_ s: String) -> Bool { VenueTableValue.pyEquals(self, .str(s)) }

    /// `key in d` for a dict.
    func has(_ key: String) -> Bool {
        pairs?.contains { VenueTableValue.pyEquals($0.0, .str(key)) } ?? false
    }

    /// `d.get(key)` on a value known to be a dict (None otherwise, as the script's `get` helper).
    subscript(key: String) -> VenueTableValue {
        pairs?.first { VenueTableValue.pyEquals($0.0, .str(key)) }?.1 ?? .none
    }

    /// The method call `v.get(key, default)`: AttributeError when v is not a dict.
    func method(get key: String, _ fallback: VenueTableValue = .none) throws -> VenueTableValue {
        guard let pairs else { throw VenueTableRaise("AttributeError", "'\(typeName)' object has no attribute 'get'") }
        return pairs.first { VenueTableValue.pyEquals($0.0, .str(key)) }?.1 ?? fallback
    }

    /// `v[key]` with a string key.
    func item(_ key: String) throws -> VenueTableValue {
        switch self {
        case let .dict(pairs):
            guard let v = pairs.first(where: { VenueTableValue.pyEquals($0.0, .str(key)) })?.1 else {
                throw VenueTableRaise("KeyError", VenueTableRepr.repr(.str(key)))
            }
            return v
        case .list, .str: throw VenueTableRaise("TypeError", "\(typeName) indices must be integers or slices, not str")
        default: throw VenueTableRaise("TypeError", "'\(typeName)' object is not subscriptable")
        }
    }

    /// `v[index]` with a non-negative integer index.
    func item(_ index: Int) throws -> VenueTableValue {
        switch self {
        case let .list(l):
            guard index < l.count else { throw VenueTableRaise("IndexError", "list index out of range") }
            return l[index]
        case let .str(s):
            let scalars = Array(s.unicodeScalars)
            guard index < scalars.count else { throw VenueTableRaise("IndexError", "string index out of range") }
            return .str(String(scalars[index]))
        case let .dict(pairs):
            guard let v = pairs.first(where: { VenueTableValue.pyEquals($0.0, .int(index)) })?.1 else {
                throw VenueTableRaise("KeyError", String(index))
            }
            return v
        default: throw VenueTableRaise("TypeError", "'\(typeName)' object is not subscriptable")
        }
    }

    /// `needle in v` with a string needle.
    func contains(_ needle: String) throws -> Bool {
        switch self {
        case .dict: return has(needle)
        case let .list(l): return l.contains { $0.equals(needle) }
        case let .str(s): return VenueTableText.contains(s, needle)
        default: throw VenueTableRaise("TypeError", "argument of type '\(typeName)' is not iterable")
        }
    }

    /// `for x in v`.
    func iterate() throws -> [VenueTableValue] {
        switch self {
        case let .list(l): return l
        case let .str(s): return s.unicodeScalars.map { .str(String($0)) }
        case let .dict(p): return p.map(\.0)
        default: throw VenueTableRaise("TypeError", "'\(typeName)' object is not iterable")
        }
    }

    var typeName: String {
        switch self {
        case .none: return "NoneType"
        case .bool: return "bool"
        case .int: return "int"
        case .float: return "float"
        case .str: return "str"
        case .date: return "datetime.date"
        case .datetime: return "datetime.datetime"
        case .list: return "list"
        case .dict: return "dict"
        }
    }
}

// MARK: text on Unicode scalars (Python str semantics, not Swift Characters)

enum VenueTableText {
    static func same(_ a: String, _ b: String) -> Bool { a.unicodeScalars.elementsEqual(b.unicodeScalars) }

    static func find(_ h: [Unicode.Scalar], _ n: [Unicode.Scalar], from start: Int = 0) -> Int? {
        if n.isEmpty { return start <= h.count ? start : nil }
        guard h.count >= n.count else { return nil }
        var i = start
        while i + n.count <= h.count {
            if h[i] == n[0], Array(h[i..<i + n.count]) == n { return i }
            i += 1
        }
        return nil
    }

    static func contains(_ h: String, _ n: String) -> Bool {
        find(Array(h.unicodeScalars), Array(n.unicodeScalars)) != nil
    }

    static func hasPrefix(_ s: String, _ p: String) -> Bool { s.unicodeScalars.starts(with: p.unicodeScalars) }

    static func hasSuffix(_ s: String, _ p: String) -> Bool {
        let a = Array(s.unicodeScalars), b = Array(p.unicodeScalars)
        return a.count >= b.count && Array(a[(a.count - b.count)...]) == b
    }

    static func replace(_ s: String, _ old: String, _ new: String) -> String {
        let h = Array(s.unicodeScalars), n = Array(old.unicodeScalars)
        var out = String.UnicodeScalarView()
        var i = 0
        while let k = find(h, n, from: i) {
            out.append(contentsOf: h[i..<k])
            out.append(contentsOf: new.unicodeScalars)
            i = k + n.count
        }
        out.append(contentsOf: h[i...])
        return String(out)
    }

    /// `s.split(sep)[0]`.
    static func beforeFirst(_ s: String, _ sep: String) -> String {
        let h = Array(s.unicodeScalars)
        guard let k = find(h, Array(sep.unicodeScalars)) else { return s }
        return String(String.UnicodeScalarView(h[..<k]))
    }

    /// `s.strip()`.
    static func strip(_ s: String) -> String {
        let h = Array(s.unicodeScalars)
        var a = 0, b = h.count
        while a < b, Py.isSpace(h[a]) { a += 1 }
        while b > a, Py.isSpace(h[b - 1]) { b -= 1 }
        return String(String.UnicodeScalarView(h[a..<b]))
    }

    /// `s.lstrip()`.
    static func lstrip(_ s: String) -> String {
        let h = Array(s.unicodeScalars)
        var a = 0
        while a < h.count, Py.isSpace(h[a]) { a += 1 }
        return String(String.UnicodeScalarView(h[a...]))
    }

    /// `s[:n]`.
    static func prefix(_ s: String, _ n: Int) -> String {
        String(String.UnicodeScalarView(s.unicodeScalars.prefix(n)))
    }

    /// `s.splitlines()`.
    static func splitlines(_ s: String) -> [String] {
        let breaks: Set<UInt32> = [0x0A, 0x0B, 0x0C, 0x0D, 0x1C, 0x1D, 0x1E, 0x85, 0x2028, 0x2029]
        var lines: [String] = []
        var current = String.UnicodeScalarView()
        let h = Array(s.unicodeScalars)
        var i = 0
        while i < h.count {
            let c = h[i]
            if breaks.contains(c.value) {
                lines.append(String(current))
                current = String.UnicodeScalarView()
                if c == "\r", i + 1 < h.count, h[i + 1] == "\n" { i += 1 }
            } else {
                current.append(c)
            }
            i += 1
        }
        if !current.isEmpty { lines.append(String(current)) }
        return lines
    }

    /// Sort as Python sorts strings: by code point.
    static func less(_ a: String, _ b: String) -> Bool {
        a.unicodeScalars.map(\.value).lexicographicallyPrecedes(b.unicodeScalars.map(\.value))
    }
}

// MARK: str(), repr() and format()

enum VenueTableRepr {
    /// `str(v)`.
    static func str(_ v: VenueTableValue) -> String {
        switch v {
        case let .str(s): return s
        case let .date(y, m, d): return String(format: "%04d-%02d-%02d", y, m, d)
        case let .datetime(y, mo, d, h, mi, s, us, tz):
            var out = String(format: "%04d-%02d-%02d %02d:%02d:%02d", y, mo, d, h, mi, s)
            if us != 0 { out += String(format: ".%06d", us) }
            if let tz { out += offset(tz) }
            return out
        default: return repr(v)
        }
    }

    static func offset(_ seconds: Int) -> String {
        let sign = seconds < 0 ? "-" : "+"
        let a = abs(seconds)
        var out = String(format: "%@%02d:%02d", sign, a / 3600, (a % 3600) / 60)
        if a % 60 != 0 { out += String(format: ":%02d", a % 60) }
        return out
    }

    /// `repr(float)` (Python's: nan, inf).
    static func float(_ d: Double) -> String {
        if d.isNaN { return "nan" }
        if d.isInfinite { return d < 0 ? "-inf" : "inf" }
        return Py.repr(d)
    }

    /// `repr(v)`.
    static func repr(_ v: VenueTableValue) -> String {
        switch v {
        case .none: return "None"
        case let .bool(b): return b ? "True" : "False"
        case let .int(i): return String(i)
        case let .float(d): return float(d)
        case let .str(s): return reprString(s)
        case let .date(y, m, d): return "datetime.date(\(y), \(m), \(d))"
        case let .datetime(y, mo, d, h, mi, s, us, tz):
            var out = "datetime.datetime(\(y), \(mo), \(d), \(h), \(mi)"
            if us != 0 { out += ", \(s), \(us)" } else if s != 0 { out += ", \(s)" }
            if let tz {
                if tz == 0 {
                    out += ", tzinfo=datetime.timezone.utc"
                } else {
                    let days = tz < 0 ? -1 : 0
                    let secs = tz - days * 86400
                    let delta = days == 0 ? "seconds=\(secs)" : "days=-1, seconds=\(secs)"
                    out += ", tzinfo=datetime.timezone(datetime.timedelta(\(delta)))"
                }
            }
            return out + ")"
        case let .list(l): return "[" + l.map(repr).joined(separator: ", ") + "]"
        case let .dict(p): return "{" + p.map { repr($0.0) + ": " + repr($0.1) }.joined(separator: ", ") + "}"
        }
    }

    static func reprString(_ s: String) -> String {
        let scalars = s.unicodeScalars
        let quote: Unicode.Scalar = scalars.contains("'") && !scalars.contains("\"") ? "\"" : "'"
        var out = String(quote)
        for c in scalars {
            if c == quote || c == "\\" {
                out += "\\" + String(c)
            } else if c == "\t" {
                out += "\\t"
            } else if c == "\n" {
                out += "\\n"
            } else if c == "\r" {
                out += "\\r"
            } else if c.value < 0x20 || c.value == 0x7F {
                out += String(format: "\\x%02x", c.value)
            } else if c.value < 0x7F || printable(c) {
                out.unicodeScalars.append(c)
            } else if c.value <= 0xFF {
                out += String(format: "\\x%02x", c.value)
            } else if c.value <= 0xFFFF {
                out += String(format: "\\u%04x", c.value)
            } else {
                out += String(format: "\\U%08x", c.value)
            }
        }
        return out + String(quote)
    }

    /// `str.isprintable` for one character.
    static func printable(_ c: Unicode.Scalar) -> Bool {
        if c == " " { return true }
        switch c.properties.generalCategory {
        case .control, .format, .surrogate, .privateUse, .unassigned, .lineSeparator, .paragraphSeparator,
             .spaceSeparator:
            return false
        default:
            return true
        }
    }

    /// Digits of an integer with commas every three.
    static func group(_ digits: String) -> String {
        var sign = ""
        var body = digits
        if body.hasPrefix("-") { sign = "-"; body.removeFirst() }
        var out: [Character] = []
        for (n, ch) in body.reversed().enumerated() {
            if n > 0, n % 3 == 0 { out.append(",") }
            out.append(ch)
        }
        return sign + String(out.reversed())
    }

    /// `fmt_int(n)`: `f"{n:,}"` for a whole number, `str(n)` otherwise.
    static func fmtInt(_ v: VenueTableValue) -> String {
        switch v {
        case let .bool(b): return b ? "1" : "0"
        case let .int(i): return group(String(i))
        case let .float(d):
            guard d.isFinite, d == d.rounded() else { return str(v) }
            let r = float(d)
            if r.contains("e") { return r }
            let parts = r.split(separator: ".", maxSplits: 1)
            return group(String(parts[0])) + (parts.count > 1 ? "." + parts[1] : "")
        default: return str(v)
        }
    }

    /// `format(v, "g")`.
    static func formatG(_ v: VenueTableValue) throws -> String {
        func g(_ d: Double) -> String {
            if d.isNaN { return "nan" }
            if d.isInfinite { return d < 0 ? "-inf" : "inf" }
            return String(format: "%g", d)
        }
        switch v {
        case let .bool(b): return b ? "1" : "0"
        case let .int(i): return g(Double(i))
        case let .float(d): return g(d)
        case .date, .datetime: return "g"     // date.__format__ is strftime
        case .str: throw VenueTableRaise("ValueError", "Unknown format code 'g' for object of type 'str'")
        default: throw VenueTableRaise("TypeError", "unsupported format string passed to \(v.typeName).__format__")
        }
    }
}

// MARK: loading

enum VenueTableLoad {
    /// A YAML file as `yaml.safe_load` gives it: as YAMLLoader, but dates and timestamps stay dates and mapping
    /// keys keep their type.
    static func yaml(_ text: String) throws -> VenueTableValue {
        guard let node = try Yams.compose(yaml: text, Resolver.basic) else { return .none }
        return try convert(node)
    }

    static func convert(_ node: Node) throws -> VenueTableValue {
        switch node {
        case let .scalar(scalar):
            guard scalar.style == .plain else { return .str(scalar.string) }
            return try resolve(scalar.string)
        case let .sequence(sequence):
            return .list(try sequence.map(convert))
        case let .mapping(mapping):
            var pairs: [(VenueTableValue, VenueTableValue)] = []
            for (key, value) in mapping {
                let k = try convert(key)
                guard k.hashable else {
                    throw VenueTableRaise("yaml.constructor.ConstructorError", "found unhashable key")
                }
                let v = try convert(value)
                if let i = pairs.firstIndex(where: { VenueTableValue.pyEquals($0.0, k) }) {
                    pairs[i].1 = v
                } else {
                    pairs.append((k, v))
                }
            }
            return .dict(pairs)
        case .alias:
            return .none
        }
    }

    static func resolve(_ s: String) throws -> VenueTableValue {
        switch YAMLLoader.resolve(s) {
        case .null: return .none
        case let .bool(b): return .bool(b)
        case let .int(i): return .int(i)
        case let .double(d): return .float(d)
        default: break
        }
        if let m = YAMLLoader.datePattern.firstMatch(s), YAMLLoader.datePattern.fullMatch(s) {
            let y = Int(m.groups[0]!)!, mo = Int(m.groups[1]!)!, d = Int(m.groups[2]!)!
            try checkDate(y, mo, d)
            return .date(y, mo, d)
        }
        if YAMLLoader.timestampPattern.fullMatch(s), let m = YAMLLoader.timestampPattern.firstMatch(s) {
            let g = m.groups
            let n = { (i: Int) in g[i].flatMap { Int($0) } ?? 0 }
            try checkDate(n(0), n(1), n(2))
            var us = 0
            if let f = g[6], !f.isEmpty { us = Int(String((f + "000000").prefix(6))) ?? 0 }
            var tz: Int?
            if let sign = g[8] {
                let off = n(9) * 3600 + n(10) * 60
                tz = sign == "-" ? -off : off
            } else if g[7] != nil {
                tz = 0
            }
            return .datetime(n(0), n(1), n(2), n(3), n(4), n(5), us, tz)
        }
        return .str(s)
    }

    static func checkDate(_ y: Int, _ m: Int, _ d: Int) throws {
        let leap = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
        let days = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        guard (1...9999).contains(y) else { throw VenueTableRaise("ValueError", "year \(y) is out of range") }
        guard (1...12).contains(m) else { throw VenueTableRaise("ValueError", "month must be in 1..12") }
        guard d >= 1, d <= days[m - 1] else { throw VenueTableRaise("ValueError", "day is out of range for month") }
    }

    static func json(_ v: JSONValue) -> VenueTableValue {
        switch v {
        case .null: return .none
        case let .bool(b): return .bool(b)
        case let .int(i): return .int(i)
        case let .double(d): return .float(d)
        case let .string(s): return .str(s)
        case let .array(a): return .list(a.map(json))
        case let .object(p): return .dict(p.map { (.str($0.0), json($0.1)) })
        }
    }

    /// `json.dumps` input: TypeError for dates, as Python's encoder.
    static func toJSON(_ v: VenueTableValue) throws -> JSONValue {
        switch v {
        case .none: return .null
        case let .bool(b): return .bool(b)
        case let .int(i): return .int(i)
        case let .float(d): return .double(d)
        case let .str(s): return .string(s)
        case .date, .datetime:
            throw VenueTableRaise("TypeError", "Object of type \(v.typeName.split(separator: ".").last!) is not JSON serializable")
        case let .list(l): return .array(try l.map(toJSON))
        case let .dict(p):
            return .object(try p.map { k, value in
                let key: String
                switch k {
                case let .str(s): key = s
                case let .int(i): key = String(i)
                case let .float(d): key = d.isNaN ? "NaN" : d.isInfinite ? (d < 0 ? "-Infinity" : "Infinity") : Py.repr(d)
                case let .bool(b): key = b ? "true" : "false"
                case .none: key = "null"
                default: throw VenueTableRaise("TypeError", "keys must be str, int, float, bool or None, not \(k.typeName)")
                }
                return (key, try toJSON(value))
            })
        }
    }
}
