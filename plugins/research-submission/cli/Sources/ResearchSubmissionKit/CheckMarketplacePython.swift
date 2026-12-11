import Foundation

/// The Python behaviour `scripts/check_marketplace.py` relies on, reproduced so its messages stay identical:
/// `Path.read_text(encoding="utf-8")` (strict UTF-8, universal newlines, `OSError` text), `json.loads` (the C
/// scanner's acceptance rules, error messages and nesting limit) and `str()` / `repr()` / `==` of the loaded values.
enum CheckMarketplacePython {
    /// An exception whose `str()` is `message`.
    struct Failure: Error, Equatable {
        let message: String
    }

    // MARK: Path.read_text(encoding="utf-8")

    /// Read a file as `Path(path).read_text(encoding="utf-8")` does.
    static func readText(_ path: String) throws -> [Unicode.Scalar] {
        let bytes = try readBytes(path)
        return translateNewlines(try decodeUTF8(bytes))
    }

    /// The bytes of a file, failing with Python's `OSError` text (`[Errno n] strerror: 'path'`).
    static func readBytes(_ path: String) throws -> [UInt8] {
        func failure(_ code: Int32) -> Failure {
            Failure(message: "[Errno \(code)] \(String(cString: strerror(code))): \(repr(path))")
        }
        if path.unicodeScalars.contains("\0") {
            throw Failure(message: "embedded null byte")
        }
        let fd = open(path, O_RDONLY | O_CLOEXEC)
        if fd < 0 { throw failure(errno) }
        defer { close(fd) }
        var info = stat()
        if fstat(fd, &info) != 0 { throw failure(errno) }
        if info.st_mode & S_IFMT == S_IFDIR { throw failure(EISDIR) }
        var bytes: [UInt8] = []
        var chunk = [UInt8](repeating: 0, count: 65536)
        while true {
            let count = chunk.withUnsafeMutableBytes { read(fd, $0.baseAddress, $0.count) }
            if count < 0 {
                if errno == EINTR { continue }
                throw failure(errno)
            }
            if count == 0 { break }
            bytes.append(contentsOf: chunk[0..<count])
        }
        return bytes
    }

    /// `bytes.decode("utf-8")` (strict), failing with CPython's `UnicodeDecodeError` text.
    static func decodeUTF8(_ bytes: [UInt8]) throws -> [Unicode.Scalar] {
        func failure(_ start: Int, _ end: Int, _ reason: String) -> Failure {
            if end - start == 1 {
                return Failure(message: "'utf-8' codec can't decode byte 0x\(String(format: "%02x", bytes[start])) "
                    + "in position \(start): \(reason)")
            }
            return Failure(message: "'utf-8' codec can't decode bytes in position \(start)-\(end - 1): \(reason)")
        }
        var out: [Unicode.Scalar] = []
        out.reserveCapacity(bytes.count)
        var i = 0
        let n = bytes.count
        while i < n {
            let b = bytes[i]
            if b < 0x80 {
                out.append(Unicode.Scalar(b))
                i += 1
                continue
            }
            var need = 0
            var low: UInt8 = 0x80, high: UInt8 = 0xBF
            switch b {
            case 0xC2...0xDF: need = 1
            case 0xE0: need = 2; low = 0xA0
            case 0xED: need = 2; high = 0x9F
            case 0xE1...0xEC, 0xEE...0xEF: need = 2
            case 0xF0: need = 3; low = 0x90
            case 0xF4: need = 3; high = 0x8F
            case 0xF1...0xF3: need = 3
            default: throw failure(i, i + 1, "invalid start byte")
            }
            var value = UInt32(b) & (need == 1 ? 0x1F : need == 2 ? 0x0F : 0x07)
            for k in 1...need {
                if i + k >= n { throw failure(i, n, "unexpected end of data") }
                let c = bytes[i + k]
                let (l, h): (UInt8, UInt8) = k == 1 ? (low, high) : (0x80, 0xBF)
                if c < l || c > h { throw failure(i, i + k, "invalid continuation byte") }
                value = (value << 6) | UInt32(c & 0x3F)
            }
            out.append(Unicode.Scalar(value)!)
            i += need + 1
        }
        return out
    }

    /// Text mode's universal newlines: `\r\n` and `\r` become `\n`.
    static func translateNewlines(_ text: [Unicode.Scalar]) -> [Unicode.Scalar] {
        guard text.contains("\r") else { return text }
        var out: [Unicode.Scalar] = []
        out.reserveCapacity(text.count)
        var i = 0
        while i < text.count {
            if text[i] == "\r" {
                out.append("\n")
                i += (i + 1 < text.count && text[i + 1] == "\n") ? 2 : 1
            } else {
                out.append(text[i])
                i += 1
            }
        }
        return out
    }

    // MARK: Path.is_file()

    /// `Path(path).is_file()`: follows symbolic links; false when the path cannot be examined.
    static func isFile(_ path: String) -> Bool {
        if path.unicodeScalars.contains("\0") { return false }
        var info = stat()
        guard stat(path, &info) == 0 else { return false }
        return info.st_mode & S_IFMT == S_IFREG
    }

    // MARK: json.loads

    /// The nesting depth at which `json.loads` raises `RecursionError` when the script calls it: measured with
    /// CPython 3.13.5 running `check_marketplace.py` (a document nested 9998 deep loads, 9999 deep fails).
    static let jsonDepthLimit = 9999

    /// `json.loads(text)`, failing with the text of `JSONDecodeError` or `RecursionError`.
    static func loads(_ s: [Unicode.Scalar]) throws -> JSONValue {
        var decoder = Decoder(s: s)
        return try decoder.document()
    }

    private struct Decoder {
        let s: [Unicode.Scalar]
        var n: Int { s.count }

        private enum Container {
            case array([JSONValue])
            case object([(String, JSONValue)], key: String)
        }

        func error(_ message: String, _ pos: Int) -> Failure {
            var line = 1
            var lastNewline = -1
            for k in 0..<min(pos, n) where s[k] == "\n" {
                line += 1
                lastNewline = k
            }
            return Failure(message: "\(message): line \(line) column \(pos - lastNewline) (char \(pos))")
        }

        func ws(_ idx: Int) -> Int {
            var i = idx
            while i < n, s[i] == " " || s[i] == "\t" || s[i] == "\n" || s[i] == "\r" { i += 1 }
            return i
        }

        func at(_ i: Int, _ c: Unicode.Scalar) -> Bool { i < n && s[i] == c }

        func matches(_ i: Int, _ word: String) -> Bool {
            let w = Array(word.unicodeScalars)
            guard i + w.count <= n else { return false }
            for (k, c) in w.enumerated() where s[i + k] != c { return false }
            return true
        }

        mutating func document() throws -> JSONValue {
            if at(0, "\u{FEFF}") { throw error("Unexpected UTF-8 BOM (decode using utf-8-sig)", 0) }
            let (value, end) = try value(at: ws(0))
            let i = ws(end)
            if i != n { throw error("Extra data", i) }
            return value
        }

        /// One value starting at `start` (the C scanner's `scan_once`), without recursion.
        mutating func value(at start: Int) throws -> (JSONValue, Int) {
            var stack: [Container] = []
            var idx = start
            parsing: while true {
                var value: JSONValue
                guard idx < n else { throw error("Expecting value", idx) }
                switch s[idx] {
                case "{":
                    if stack.count + 1 >= jsonDepthLimit {
                        throw Failure(message: "maximum recursion depth exceeded while decoding a JSON object from a unicode string")
                    }
                    idx = ws(idx + 1)
                    if at(idx, "}") {
                        value = .object([])
                        idx += 1
                    } else {
                        let key = try readKey(&idx)
                        stack.append(.object([], key: key))
                        continue parsing
                    }
                case "[":
                    if stack.count + 1 >= jsonDepthLimit {
                        throw Failure(message: "maximum recursion depth exceeded while decoding a JSON array from a unicode string")
                    }
                    idx = ws(idx + 1)
                    if at(idx, "]") {
                        value = .array([])
                        idx += 1
                    } else {
                        stack.append(.array([]))
                        continue parsing
                    }
                case "\"":
                    let (text, end) = try string(from: idx + 1)
                    value = .string(text)
                    idx = end
                default:
                    (value, idx) = try scalar(at: idx)
                }
                // Attach the value to the open containers, closing those that end here.
                while true {
                    guard let top = stack.popLast() else { return (value, idx) }
                    switch top {
                    case var .array(items):
                        items.append(value)
                        idx = ws(idx)
                        if at(idx, "]") {
                            idx += 1
                            value = .array(items)
                            continue
                        }
                        guard at(idx, ",") else { throw error("Expecting ',' delimiter", idx) }
                        let comma = idx
                        idx = ws(idx + 1)
                        if at(idx, "]") { throw error("Illegal trailing comma before end of array", comma) }
                        stack.append(.array(items))
                        continue parsing
                    case .object(var pairs, let key):
                        if let k = pairs.firstIndex(where: { $0.0 == key }) { pairs[k].1 = value } else { pairs.append((key, value)) }
                        idx = ws(idx)
                        if at(idx, "}") {
                            idx += 1
                            value = .object(pairs)
                            continue
                        }
                        guard at(idx, ",") else { throw error("Expecting ',' delimiter", idx) }
                        let comma = idx
                        idx = ws(idx + 1)
                        if at(idx, "}") { throw error("Illegal trailing comma before end of object", comma) }
                        let next = try readKey(&idx)
                        stack.append(.object(pairs, key: next))
                        continue parsing
                    }
                }
            }
        }

        /// A key, its ':' and the whitespace after it.
        func readKey(_ idx: inout Int) throws -> String {
            guard at(idx, "\"") else { throw error("Expecting property name enclosed in double quotes", idx) }
            let (key, end) = try string(from: idx + 1)
            idx = ws(end)
            guard at(idx, ":") else { throw error("Expecting ':' delimiter", idx) }
            idx = ws(idx + 1)
            return key
        }

        /// A literal or a number at `idx` (never a container or a string).
        func scalar(at idx: Int) throws -> (JSONValue, Int) {
            switch s[idx] {
            case "n" where matches(idx, "null"): return (.null, idx + 4)
            case "t" where matches(idx, "true"): return (.bool(true), idx + 4)
            case "f" where matches(idx, "false"): return (.bool(false), idx + 5)
            case "N" where matches(idx, "NaN"): return (.double(.nan), idx + 3)
            case "I" where matches(idx, "Infinity"): return (.double(.infinity), idx + 8)
            case "-" where matches(idx, "-Infinity"): return (.double(-.infinity), idx + 9)
            default: return try number(at: idx)
            }
        }

        func isDigit(_ i: Int) -> Bool { i < n && ("0"..."9").contains(s[i]) }

        func number(at start: Int) throws -> (JSONValue, Int) {
            var idx = start
            if at(idx, "-") {
                idx += 1
                if idx >= n { throw error("Expecting value", start) }
            }
            if idx < n, ("1"..."9").contains(s[idx]) {
                idx += 1
                while isDigit(idx) { idx += 1 }
            } else if at(idx, "0") {
                idx += 1
            } else {
                throw error("Expecting value", start)
            }
            var isFloat = false
            if idx < n - 1, s[idx] == ".", isDigit(idx + 1) {
                isFloat = true
                idx += 2
                while isDigit(idx) { idx += 1 }
            }
            if idx < n - 1, s[idx] == "e" || s[idx] == "E" {
                let eStart = idx
                idx += 1
                if idx < n - 1, s[idx] == "-" || s[idx] == "+" { idx += 1 }
                while isDigit(idx) { idx += 1 }
                if isDigit(idx - 1) { isFloat = true } else { idx = eStart }
            }
            let text = String(String.UnicodeScalarView(s[start..<idx]))
            if !isFloat, let i = Int(text) { return (.int(i), idx) }
            // An integer outside Int's range becomes a float here; Python keeps it exact (reported in #42).
            return (.double(Double(text) ?? .nan), idx)
        }

        /// The string whose opening quote is just before `start` (the C scanner's `scanstring`, strict).
        func string(from start: Int) throws -> (String, Int) {
            let begin = start - 1
            var out = String.UnicodeScalarView()
            var end = start
            while true {
                var next = end
                while next < n, s[next] != "\"", s[next] != "\\" {
                    if s[next].value <= 0x1F { throw error("Invalid control character at", next) }
                    next += 1
                }
                if next >= n { throw error("Unterminated string starting at", begin) }
                out.append(contentsOf: s[end..<next])
                if s[next] == "\"" { return (String(out), next + 1) }
                next += 1
                if next >= n { throw error("Unterminated string starting at", begin) }
                let escape = s[next]
                if escape != "u" {
                    switch escape {
                    case "\"": out.append("\"")
                    case "\\": out.append("\\")
                    case "/": out.append("/")
                    case "b": out.append("\u{08}")
                    case "f": out.append("\u{0C}")
                    case "n": out.append("\n")
                    case "r": out.append("\r")
                    case "t": out.append("\t")
                    default: throw error("Invalid \\escape", next - 1)
                    }
                    end = next + 1
                    continue
                }
                next += 1
                end = next + 4
                if end >= n { throw error("Invalid \\uXXXX escape", next - 1) }
                guard var code = hex(next) else { throw error("Invalid \\uXXXX escape", end - 5) }
                if (0xD800...0xDBFF).contains(code), end + 6 < n, s[end] == "\\", s[end + 1] == "u" {
                    guard let low = hex(end + 2) else { throw error("Invalid \\uXXXX escape", end + 1) }
                    if (0xDC00...0xDFFF).contains(low) {
                        code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
                        end += 6
                    }
                }
                // A lone surrogate cannot be held in a Swift String; Python keeps it (reported in #42).
                out.append(Unicode.Scalar(code) ?? "\u{FFFD}")
            }
        }

        func hex(_ i: Int) -> UInt32? {
            var v: UInt32 = 0
            for k in i..<i + 4 {
                guard let d = hexDigit(s[k]) else { return nil }
                v = v << 4 | d
            }
            return v
        }

        func hexDigit(_ c: Unicode.Scalar) -> UInt32? {
            switch c {
            case "0"..."9": return c.value - 0x30
            case "a"..."f": return c.value - 0x61 + 10
            case "A"..."F": return c.value - 0x41 + 10
            default: return nil
            }
        }
    }

    // MARK: str(), repr(), ==

    /// `str(value)` of a loaded JSON value, as an f-string prints it.
    static func str(_ value: JSONValue) -> String {
        if case let .string(s) = value { return s }
        return repr(value)
    }

    /// `repr(value)` of a loaded JSON value.
    static func repr(_ value: JSONValue) -> String {
        switch value {
        case .null: return "None"
        case let .bool(b): return b ? "True" : "False"
        case let .int(i): return String(i)
        case let .double(d): return floatRepr(d)
        case let .string(s): return repr(s)
        case let .array(items): return "[" + items.map(repr).joined(separator: ", ") + "]"
        case let .object(pairs): return "{" + pairs.map { repr($0.0) + ": " + repr($0.1) }.joined(separator: ", ") + "}"
        }
    }

    /// `repr(float)`.
    static func floatRepr(_ d: Double) -> String {
        if d.isNaN { return "nan" }
        if d.isInfinite { return d < 0 ? "-inf" : "inf" }
        return Py.repr(d)
    }

    /// `repr(str)`.
    static func repr(_ s: String) -> String {
        let quote: Character = s.unicodeScalars.contains("'") && !s.unicodeScalars.contains("\"") ? "\"" : "'"
        var out = String(quote)
        for c in s.unicodeScalars {
            switch c {
            case "\\": out += "\\\\"
            case "\t": out += "\\t"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            default:
                if Character(c) == quote {
                    out += "\\" + String(quote)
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
        out.append(quote)
        return out
    }

    /// `str.isprintable()` of one character.
    static func isPrintable(_ c: Unicode.Scalar) -> Bool {
        if c == " " { return true }
        switch c.properties.generalCategory {
        case .control, .format, .surrogate, .privateUse, .unassigned, .lineSeparator, .paragraphSeparator, .spaceSeparator:
            return false
        default:
            return true
        }
    }

    /// Python's `a == b` of two loaded JSON values (numbers compare by value across int, float and bool).
    static func equal(_ a: JSONValue, _ b: JSONValue) -> Bool {
        switch (a, b) {
        case (.null, .null): return true
        case let (.string(x), .string(y)): return x == y
        case let (.array(x), .array(y)): return x.count == y.count && zip(x, y).allSatisfy { equal($0, $1) }
        case let (.object(x), .object(y)):
            guard x.count == y.count else { return false }
            return x.allSatisfy { pair in y.first(where: { $0.0 == pair.0 }).map { equal(pair.1, $0.1) } ?? false }
        default:
            guard let x = number(a), let y = number(b) else { return false }
            switch (x, y) {
            case let (.int(i), .int(j)): return i == j
            case let (.int(i), .double(d)), let (.double(d), .int(i)): return Double(exactly: i) == d || (d.rounded() == d && Int(exactly: d) == i)
            case let (.double(d), .double(e)): return d == e
            default: return false
            }
        }
    }

    private static func number(_ v: JSONValue) -> JSONValue? {
        switch v {
        case let .bool(b): return .int(b ? 1 : 0)
        case .int, .double: return v
        default: return nil
        }
    }
}
