import Foundation

/// Python behaviours venue-topic-scan needs that the shared helpers do not have (#42).
enum VenueTopicScanPy {
    /// `repr(str)`: quote choice, backslash escapes, and `\x`/`\u`/`\U` for characters that are not printable.
    static func repr(_ s: String) -> String {
        let quote: Character = (s.contains("'") && !s.contains("\"")) ? "\"" : "'"
        var out = String(quote)
        for scalar in s.unicodeScalars {
            switch scalar {
            case "\\": out += "\\\\"
            case "\t": out += "\\t"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            default:
                if Character(scalar) == quote {
                    out += "\\" + String(quote)
                } else if isPrintable(scalar) {
                    out.unicodeScalars.append(scalar)
                } else if scalar.value < 0x100 {
                    out += String(format: "\\x%02x", scalar.value)
                } else if scalar.value < 0x10000 {
                    out += String(format: "\\u%04x", scalar.value)
                } else {
                    out += String(format: "\\U%08x", scalar.value)
                }
            }
        }
        out.append(quote)
        return out
    }

    /// `str.isprintable` for one character.
    static func isPrintable(_ scalar: Unicode.Scalar) -> Bool {
        if scalar == " " { return true }
        switch scalar.properties.generalCategory {
        case .control, .format, .surrogate, .privateUse, .unassigned, .lineSeparator, .paragraphSeparator, .spaceSeparator:
            return false
        default:
            return true
        }
    }

    /// Python's truth value of a JSON value.
    static func truthy(_ v: JSONValue?) -> Bool {
        switch v {
        case nil, .null?: return false
        case let .bool(b)?: return b
        case let .int(n)?: return n != 0
        case let .double(d)?: return d != 0
        case let .string(s)?: return !s.isEmpty
        case let .array(a)?: return !a.isEmpty
        case let .object(o)?: return !o.isEmpty
        }
    }

    /// `str(value)` of a JSON value as Python holds it.
    static func str(_ v: JSONValue?) -> String {
        switch v {
        case nil, .null?: return "None"
        case let .bool(b)?: return b ? "True" : "False"
        case let .int(n)?: return String(n)
        case let .double(d)?: return d.isFinite ? Py.repr(d) : (d.isNaN ? "nan" : (d < 0 ? "-inf" : "inf"))
        case let .string(s)?: return s
        case let .array(items)?: return "[" + items.map(reprValue).joined(separator: ", ") + "]"
        case let .object(pairs)?: return "{" + pairs.map { repr($0.0) + ": " + reprValue($0.1) }.joined(separator: ", ") + "}"
        }
    }

    static func reprValue(_ v: JSONValue) -> String {
        if case let .string(s) = v { return repr(s) }
        return str(v)
    }

    /// Python's `a // b` for b > 0.
    static func floorDiv(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        return (a % b != 0 && a < 0) ? q - 1 : q
    }
}

/// Where the plugin is (the folder that holds `venues/`); Python finds it from the script's own path.
/// Order: `RESEARCH_SUBMISSION_ROOT`, then the first folder above the executable that holds `venues/`,
/// then the current directory.
enum VenueTopicScanRoot {
    static func find(environment: [String: String], executable: String? = Bundle.main.executablePath) -> String {
        if let root = environment["RESEARCH_SUBMISSION_ROOT"], !root.isEmpty {
            return PyPath.normalize(URL(fileURLWithPath: root).standardizedFileURL.path)
        }
        if let executable {
            var dir = URL(fileURLWithPath: executable).resolvingSymlinksInPath().deletingLastPathComponent()
            while dir.path != "/" {
                var isDirectory: ObjCBool = false
                if FileManager.default.fileExists(atPath: dir.appendingPathComponent("venues").path, isDirectory: &isDirectory),
                   isDirectory.boolValue {
                    return dir.path
                }
                dir = dir.deletingLastPathComponent()
            }
        }
        return FileManager.default.currentDirectoryPath
    }
}
