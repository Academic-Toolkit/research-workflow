import Foundation

/// What a command produced: the text for stdout and stderr and the exit status.
public struct CommandResult: Equatable, Sendable {
    public var stdout: String
    public var stderr: String
    public var status: Int32

    public init(stdout: String = "", stderr: String = "", status: Int32 = 0) {
        self.stdout = stdout
        self.stderr = stderr
        self.status = status
    }
}

/// A stop with an exit status and a message, like a script's `sys.exit(status)` after printing to stderr.
public struct CommandStop: Error, Sendable {
    public let status: Int32
    public let message: String
    public init(_ status: Int32, _ message: String) {
        self.status = status
        self.message = message
    }
}

/// A regular expression with Python-like helpers on top of NSRegularExpression.
public struct Pattern: @unchecked Sendable {
    let regex: NSRegularExpression
    let whole: NSRegularExpression

    public init(_ pattern: String, ignoreCase: Bool = false) {
        // The patterns are constants of this package: a bad one is a programming error.
        let options: NSRegularExpression.Options = ignoreCase ? [.caseInsensitive] : []
        regex = try! NSRegularExpression(pattern: pattern, options: options)
        whole = try! NSRegularExpression(pattern: "\\A(?:" + pattern + ")\\z", options: options)
    }

    private func range(_ text: String) -> NSRange { NSRange(text.startIndex..., in: text) }

    /// `re.search`.
    public func search(_ text: String) -> Bool {
        regex.firstMatch(in: text, range: range(text)) != nil
    }

    /// `re.fullmatch`.
    public func fullMatch(_ text: String) -> Bool {
        whole.firstMatch(in: text, range: range(text)) != nil
    }

    /// The first match's range and groups, or nil.
    public func firstMatch(_ text: String) -> (range: Range<String.Index>, groups: [String?])? {
        guard let m = regex.firstMatch(in: text, range: range(text)), let r = Range(m.range, in: text) else { return nil }
        let groups = (1..<max(1, m.numberOfRanges)).map { i -> String? in
            Range(m.range(at: i), in: text).map { String(text[$0]) }
        }
        return (r, groups)
    }

    /// Start offsets (in characters of the string) of every match.
    public func matchRanges(_ text: String) -> [Range<String.Index>] {
        regex.matches(in: text, range: range(text)).compactMap { Range($0.range, in: text) }
    }

    /// `re.sub(pattern, replacement, text)` with a literal replacement.
    public func replace(_ text: String, with replacement: String) -> String {
        regex.stringByReplacingMatches(in: text, range: range(text),
                                       withTemplate: NSRegularExpression.escapedTemplate(for: replacement))
    }

    /// `re.split(pattern, text)` for a pattern without groups.
    public func split(_ text: String) -> [String] {
        var parts: [String] = []
        var start = text.startIndex
        for r in matchRanges(text) {
            parts.append(String(text[start..<r.lowerBound]))
            start = r.upperBound
        }
        parts.append(String(text[start...]))
        return parts
    }
}

/// Paths written the way Python's `pathlib.Path` writes them.
public enum PyPath {
    /// `str(Path(a) / b / ...)`: repeated and trailing slashes and `.` components removed.
    public static func join(_ parts: String...) -> String { join(parts) }

    public static func join(_ parts: [String]) -> String {
        var absolute = false
        var components: [String] = []
        for (n, part) in parts.enumerated() {
            if part.hasPrefix("/") { absolute = true; components = [] }
            if n == 0 && !part.hasPrefix("/") { absolute = false }
            for c in part.split(separator: "/", omittingEmptySubsequences: true) where c != "." {
                components.append(String(c))
            }
        }
        let body = components.joined(separator: "/")
        if absolute { return "/" + body }
        return body.isEmpty ? "." : body
    }

    /// `str(Path(p))`.
    public static func normalize(_ p: String) -> String { join([p]) }
}

/// `urllib.parse.quote_plus`.
public func quotePlus(_ text: String) -> String {
    var out = ""
    for byte in text.utf8 {
        switch byte {
        case UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"),
             UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "_"), UInt8(ascii: "."), UInt8(ascii: "-"), UInt8(ascii: "~"):
            out.append(Character(Unicode.Scalar(byte)))
        case UInt8(ascii: " "):
            out += "+"
        default:
            out += String(format: "%%%02X", byte)
        }
    }
    return out
}

/// `urllib.parse.urlencode` of ordered pairs.
public func urlencode(_ pairs: [(String, String)]) -> String {
    pairs.map { quotePlus($0.0) + "=" + quotePlus($0.1) }.joined(separator: "&")
}

/// Read a JSON file, stopping with exit status 1 and a message naming the file when it cannot be read or parsed.
public func readJSONFile(_ path: String) throws -> JSONValue {
    let data: Data
    do {
        data = try Data(contentsOf: URL(fileURLWithPath: path))
    } catch {
        throw CommandStop(1, "\(path): cannot be read (\((error as NSError).localizedDescription))")
    }
    do {
        return try JSONValue.parse(data)
    } catch let error as JSONError {
        throw CommandStop(1, "\(path): not JSON (\(error.description))")
    }
}

/// Python's round(value, 1), which rounds the exact binary value half to even, as C's printf does.
public func pyRound1(_ value: Double) -> Double {
    Double(String(format: "%.1f", value)) ?? value
}
