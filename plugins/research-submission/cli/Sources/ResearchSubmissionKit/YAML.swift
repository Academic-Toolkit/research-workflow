import Foundation
import Yams

/// YAML loaded the way PyYAML's `yaml.safe_load` loads it (#42): YAML 1.1 implicit types on plain scalars
/// (`yes`/`no`/`on`/`off` are booleans, a float needs a dot, a timestamp needs seconds), mapping order kept.
/// A timestamp becomes the string Python's `isoformat()` gives, as validate.py's `normalize_dates` does.
public enum YAMLLoader {
    static let boolPattern = Pattern("yes|Yes|YES|no|No|NO|true|True|TRUE|false|False|FALSE|on|On|ON|off|Off|OFF")
    static let nullPattern = Pattern("~|null|Null|NULL|")
    static let intPattern = Pattern(
        "[-+]?0b[0-1_]+|[-+]?0[0-7_]+|[-+]?(?:0|[1-9][0-9_]*)|[-+]?0x[0-9a-fA-F_]+|[-+]?[1-9][0-9_]*(?::[0-5]?[0-9])+")
    static let floatPattern = Pattern(
        "[-+]?(?:[0-9][0-9_]*)\\.[0-9_]*(?:[eE][-+][0-9]+)?|\\.[0-9][0-9_]*(?:[eE][-+][0-9]+)?"
            + "|[-+]?[0-9][0-9_]*(?::[0-5]?[0-9])+\\.[0-9_]*|[-+]?\\.(?:inf|Inf|INF)|\\.(?:nan|NaN|NAN)")
    static let datePattern = Pattern("([0-9]{4})-([0-9]{2})-([0-9]{2})")
    static let timestampPattern = Pattern(
        "([0-9]{4})-([0-9]{1,2})-([0-9]{1,2})(?:[Tt]|[ \\t]+)([0-9]{1,2}):([0-9]{2}):([0-9]{2})(?:\\.([0-9]*))?"
            + "(?:[ \\t]*(Z|([-+])([0-9]{1,2})(?::([0-9]{2}))?))?")

    /// Load a YAML file; a file that cannot be read or parsed stops with exit status 1.
    public static func load(path: String) throws -> JSONValue {
        guard let data = FileManager.default.contents(atPath: path), let text = String(data: data, encoding: .utf8) else {
            throw CommandStop(1, "\(path): cannot be read as UTF-8 text")
        }
        do {
            return try load(text)
        } catch let stop as CommandStop {
            throw stop
        } catch {
            throw CommandStop(1, "\(path): not YAML (\(error))")
        }
    }

    public static func load(_ text: String) throws -> JSONValue {
        guard let node = try Yams.compose(yaml: text, Resolver.basic) else { return .null }
        return convert(node)
    }

    static func convert(_ node: Node) -> JSONValue {
        switch node {
        case let .scalar(scalar):
            return scalar.style == .plain ? resolve(scalar.string) : .string(scalar.string)
        case let .sequence(sequence):
            return .array(sequence.map(convert))
        case let .mapping(mapping):
            var pairs: [(String, JSONValue)] = []
            for (key, value) in mapping {
                let k = keyString(convert(key))
                let v = convert(value)
                if let i = pairs.firstIndex(where: { $0.0 == k }) { pairs[i].1 = v } else { pairs.append((k, v)) }
            }
            return .object(pairs)
        case .alias:
            return .null
        }
    }

    /// A mapping key as Python's `str()` writes it.
    static func keyString(_ v: JSONValue) -> String {
        switch v {
        case let .string(s): return s
        case let .int(i): return String(i)
        case let .double(d): return Py.repr(d)
        case let .bool(b): return b ? "True" : "False"
        case .null: return "None"
        default: return v.dumps()
        }
    }

    /// PyYAML's implicit resolvers and constructors for a plain scalar.
    public static func resolve(_ s: String) -> JSONValue {
        if nullPattern.fullMatch(s) { return .null }
        if boolPattern.fullMatch(s) {
            return .bool(["yes", "true", "on"].contains(s.lowercased()))
        }
        if intPattern.fullMatch(s), let n = constructInt(s) { return .int(n) }
        if floatPattern.fullMatch(s), let d = constructFloat(s) { return .double(d) }
        if datePattern.fullMatch(s) { return .string(s) }
        if timestampPattern.fullMatch(s), let iso = isoTimestamp(s) { return .string(iso) }
        return .string(s)
    }

    static func constructInt(_ raw: String) -> Int? {
        var value = raw.replacingOccurrences(of: "_", with: "")
        var sign = 1
        if value.hasPrefix("-") { sign = -1; value.removeFirst() } else if value.hasPrefix("+") { value.removeFirst() }
        if value == "0" { return 0 }
        if value.hasPrefix("0b") { return Int(value.dropFirst(2), radix: 2).map { sign * $0 } }
        if value.hasPrefix("0x") { return Int(value.dropFirst(2), radix: 16).map { sign * $0 } }
        if value.hasPrefix("0") { return Int(value, radix: 8).map { sign * $0 } }
        if value.contains(":") {
            var base = 1, total = 0
            for part in value.split(separator: ":").reversed() {
                guard let d = Int(part) else { return nil }
                total += d * base
                base *= 60
            }
            return sign * total
        }
        return Int(value).map { sign * $0 }
    }

    static func constructFloat(_ raw: String) -> Double? {
        var value = raw.replacingOccurrences(of: "_", with: "").lowercased()
        var sign = 1.0
        if value.hasPrefix("-") { sign = -1; value.removeFirst() } else if value.hasPrefix("+") { value.removeFirst() }
        if value == ".inf" { return sign * .infinity }
        if value == ".nan" { return .nan }
        if value.contains(":") {
            var base = 1.0, total = 0.0
            for part in value.split(separator: ":").reversed() {
                guard let d = Double(part) else { return nil }
                total += d * base
                base *= 60
            }
            return sign * total
        }
        return Double(value).map { sign * $0 }
    }

    /// `datetime.isoformat()` of PyYAML's timestamp constructor (time zone kept as an offset).
    static func isoTimestamp(_ s: String) -> String? {
        guard let m = timestampPattern.firstMatch(s) else { return nil }
        let g = m.groups
        guard let y = g[0].flatMap({ Int($0) }), let mo = g[1].flatMap({ Int($0) }), let d = g[2].flatMap({ Int($0) }),
              let h = g[3].flatMap({ Int($0) }), let mi = g[4].flatMap({ Int($0) }), let se = g[5].flatMap({ Int($0) }) else {
            return nil
        }
        var out = String(format: "%04d-%02d-%02dT%02d:%02d:%02d", y, mo, d, h, mi, se)
        if let fraction = g[6], !fraction.isEmpty {
            let digits = String((fraction + "000000").prefix(6))
            if Int(digits) != 0 { out += "." + digits }
        }
        if let tz = g[7] {
            if tz == "Z" {
                out += "+00:00"
            } else if let sign = g[8], let th = g[9].flatMap({ Int($0) }) {
                let tm = g[10].flatMap { Int($0) } ?? 0
                if th == 0 && tm == 0 { out += "+00:00" } else { out += String(format: "%@%02d:%02d", sign, th, tm) }
            }
        }
        return out
    }
}
