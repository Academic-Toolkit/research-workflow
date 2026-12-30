#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Refetch each venue record's primary sources and compare the hash of their extracted text with the stored
/// snapshot (capability live verification, #42): the Swift port of `scripts/verify.py`.
///
/// As in the script, `--write` changes no file: it only prints that `last_verified_at` was updated
/// (the script edits its in-memory copy and never writes it back).
public enum Verify {
    public static let extractor = "stdlib-htmlparser/1"
    public static let userAgent = "research-submission/0.1 (+https://github.com/Academic-Toolkit/research-workflow)"

    /// A failed fetch, named as the script names the exception: `f"{type(e).__name__}: {e}"`.
    public struct FetchError: Error, Sendable {
        public let name: String
        public let message: String
        public init(name: String, message: String) {
            self.name = name
            self.message = message
        }
    }

    /// The arguments as the script reads `sys.argv[1:]`: `--write` anywhere, every argument not starting with
    /// `--` is a target (a substring of the record's path), other `--` arguments are ignored.
    public struct Options: Sendable {
        public var arguments: [String] = []
        /// The plugin root holding `venues/` (the script's ROOT).
        public var root: String
        public init(arguments: [String] = [], root: String) {
            self.arguments = arguments
            self.root = root
        }
    }

    /// An uncaught Python exception: the script would print a traceback and exit 1.
    struct Crash: Error {
        let line: String
    }

    // MARK: root

    /// The plugin root: `RESEARCH_SUBMISSION_ROOT`, else the nearest folder above the executable that holds
    /// `venues/` and `schema/`, else the current directory. Symlinks are resolved, as `Path.resolve()` does.
    public static func pluginRoot(environment: [String: String], executable: String) -> String {
        if let root = environment["RESEARCH_SUBMISSION_ROOT"], !root.isEmpty { return realPath(root) }
        var dir = URL(fileURLWithPath: realPath(executable)).deletingLastPathComponent()
        let fm = FileManager.default
        while dir.path != "/" {
            if fm.fileExists(atPath: dir.appendingPathComponent("venues").path),
               fm.fileExists(atPath: dir.appendingPathComponent("schema").path) {
                return dir.path
            }
            dir = dir.deletingLastPathComponent()
        }
        return realPath(fm.currentDirectoryPath)
    }

    static func realPath(_ p: String) -> String {
        guard let r = realpath(p, nil) else { return PyPath.normalize(p) }
        defer { free(r) }
        return String(cString: r)
    }

    // MARK: fetching

    /// `fetch_http(url)`: GET with the script's User-Agent and a 20 s timeout, body decoded as UTF-8 with
    /// replacement whatever the charset (done by the caller). HTTP errors are named as urllib names them.
    public static func fetchHTTP(_ url: String) throws -> Data {
        guard let u = URL(string: url), let scheme = u.scheme, !scheme.isEmpty else {
            throw FetchError(name: "ValueError", message: "unknown url type: \(pyStrRepr(url))")
        }
        var request = URLRequest(url: u, timeoutInterval: 20)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let semaphore = DispatchSemaphore(value: 0)
        let box = VerifyResultBox()
        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            if let error {
                let ns = error as NSError
                if ns.code == NSURLErrorTimedOut {
                    box.result = .failure(FetchError(name: "TimeoutError", message: "The read operation timed out"))
                } else {
                    box.result = .failure(FetchError(name: "URLError", message: "<urlopen error \(ns.localizedDescription)>"))
                }
            } else if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
                let reason = HTTPURLResponse.localizedString(forStatusCode: http.statusCode).capitalized
                box.result = .failure(FetchError(name: "HTTPError", message: "HTTP Error \(http.statusCode): \(reason)"))
            } else {
                box.result = .success(data ?? Data())
            }
            semaphore.signal()
        }
        task.resume()
        semaphore.wait()
        return try box.result.get()
    }

    // MARK: check_source

    struct Check {
        let status: String
        let detail: String
        let hash: String?
    }

    static func checkSource(_ src: JSONValue, fetch: (String) throws -> Data) throws -> Check {
        let fetchSpec = try get(src, "fetch") ?? .object([])
        let method = try get(fetchSpec, "method") ?? .string("http")
        if method != .string("http") {
            let mode = try get(fetchSpec, "http_failure_mode") ?? .string("")
            guard case let .string(m) = mode else {
                throw Crash(line: "TypeError: '\(typeName(mode))' object is not subscriptable")
            }
            let head = String(String.UnicodeScalarView(Array(m.unicodeScalars).prefix(60)))
            return Check(status: "NEEDS_AGENT", detail: "method=\(pyStr(method)) — 需 agent/瀏覽器擷取（\(head)）", hash: nil)
        }

        let html: String
        do {
            guard let url = try get(src, "url") else { throw FetchError(name: "KeyError", message: "'url'") }
            guard case let .string(u) = url else {
                throw FetchError(name: "AttributeError", message: "'\(typeName(url))' object has no attribute 'timeout'")
            }
            html = VerifyExtractor.decodeUTF8(try fetch(u))
        } catch let e as FetchError {
            return Check(status: "FETCH_FAILED", detail: "\(e.name): \(e.message)", hash: nil)
        } catch let crash as Crash {
            return Check(status: "FETCH_FAILED", detail: crash.line, hash: nil)
        } catch {
            return Check(status: "FETCH_FAILED", detail: "Exception: \(error)", hash: nil)
        }

        let text = VerifyExtractor.extractText(html)
        let length = text.unicodeScalars.count
        let validity = try get(fetchSpec, "validity")
        let v: JSONValue = (validity.map(truthy) ?? false) ? validity! : .object([])

        if let need = try get(v, "must_contain"), truthy(need) {
            guard case let .string(needle) = need else {
                throw Crash(line: "TypeError: 'in <string>' requires string as left operand, not \(typeName(need))")
            }
            if !containsScalars(text, needle) {
                return Check(status: "INVALID", detail: "缺少必含字串 \(pyStrRepr(needle)) — 疑似 404/挑戰頁，不入庫", hash: nil)
            }
        }

        if let lo = try get(v, "min_extracted_chars"), truthy(lo) {
            let below: Bool
            switch lo {
            case let .int(x): below = length < x
            case let .double(x): below = Double(length) < x
            case let .bool(x): below = length < (x ? 1 : 0)
            default: throw Crash(line: "TypeError: '<' not supported between instances of 'int' and '\(typeName(lo))'")
            }
            if below { return Check(status: "INVALID", detail: "抽取長度 \(length) < 下限 \(pyStr(lo))", hash: nil) }
        }

        let h = SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
        let snapshot = try get(src, "snapshot")
        let snap: JSONValue = (snapshot.map(truthy) ?? false) ? snapshot! : .object([])
        let stored = try get(snap, "extracted_sha256")
        let storedEx = try get(snap, "extractor")

        if !(stored.map(truthy) ?? false) {
            return Check(status: "BASELINE", detail: "首次建立基準（\(length) chars）", hash: h)
        }
        if let ex = storedEx, truthy(ex), ex != .string(extractor) {
            return Check(status: "EXTRACTOR_MISMATCH",
                         detail: "記錄用 \(pyStr(ex))，現行 \(extractor) — hash 不可比，需重建基準", hash: h)
        }
        if stored == .string(h) { return Check(status: "UNCHANGED", detail: "\(length) chars", hash: h) }
        return Check(status: "CHANGED", detail: "來源已變動 — 須重新擷取內容並人工覆核", hash: h)
    }

    // MARK: main

    static let icons = ["UNCHANGED": "✓", "BASELINE": "+", "NEEDS_AGENT": "→", "CHANGED": "!", "INVALID": "✗",
                        "FETCH_FAILED": "✗", "EXTRACTOR_MISMATCH": "!"]

    public static func run(_ options: Options, fetch: (String) throws -> Data = fetchHTTP) -> CommandResult {
        var out = ""
        let write = options.arguments.contains("--write")
        let targets = options.arguments.filter { !$0.hasPrefix("--") }
        var files = venueFiles(root: options.root)
        if !targets.isEmpty { files = files.filter { f in targets.contains { containsScalars(f, $0) } } }
        if files.isEmpty { return CommandResult(stdout: "找不到符合的 venue\n", status: 1) }

        var status: Int32 = 0
        do {
            for f in files {
                let rec: JSONValue
                do { rec = try YAMLLoader.load(path: f) } catch let stop as CommandStop {
                    throw Crash(line: "yaml.YAMLError: \(stop.message)")
                }
                guard let id = try get(rec, "id") else { throw Crash(line: "KeyError: 'id'") }
                out += "\n\(pyStr(id))\n"
                let sources = try get(rec, "sources") ?? .array([])
                guard case let .array(list) = sources else {
                    throw Crash(line: "TypeError: '\(typeName(sources))' object is not iterable")
                }
                for src in list {
                    let check = try checkSource(src, fetch: fetch)
                    guard let srcID = try get(src, "id") else { throw Crash(line: "KeyError: 'id'") }
                    let icon = icons[check.status] ?? "?"
                    out += "  \(icon) \(pad(check.status, 18)) \(pad(pyStr(srcID), 16)) \(check.detail)\n"
                    if ["CHANGED", "INVALID", "FETCH_FAILED"].contains(check.status) { status = 1 }
                    if write, check.status == "UNCHANGED" || check.status == "BASELINE", check.hash != nil {
                        // src.setdefault("snapshot", {})["last_verified_at"] = today — in memory only
                        if let snap = try get(src, "snapshot"), !snap.isObject {
                            throw Crash(line: "TypeError: '\(typeName(snap))' object does not support item assignment")
                        }
                    }
                }
                if write { out += "  (--write: 已更新 last_verified_at；hash 基準請人工覆核後再提交)\n" }
            }
        } catch let crash as Crash {
            return CommandResult(stdout: out, stderr: "Traceback (most recent call last):\n  File \"verify.py\"\n\(crash.line)\n",
                                 status: 1)
        } catch {
            return CommandResult(stdout: out, stderr: "\(error)\n", status: 1)
        }
        return CommandResult(stdout: out, status: status)
    }

    /// `sorted((ROOT / "venues").rglob("*.yaml"))`: every entry named *.yaml (case-sensitive) under venues/,
    /// not descending into symlinked folders, ordered as pathlib orders paths (component by component).
    static func venueFiles(root: String) -> [String] {
        let venues = PyPath.join(root, "venues")
        var found: [String] = []
        func walk(_ dir: String) {
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return }
            for name in names {
                let path = dir + "/" + name
                if name.hasSuffix(".yaml"), name.count > 0 { found.append(path) }
                var isDir: ObjCBool = false
                let attrs = try? FileManager.default.attributesOfItem(atPath: path)
                if attrs?[.type] as? FileAttributeType == .typeDirectory,
                   FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
                    walk(path)
                }
            }
        }
        walk(venues)
        return found.sorted { a, b in
            let pa = a.split(separator: "/", omittingEmptySubsequences: true).map { Array($0.unicodeScalars) }
            let pb = b.split(separator: "/", omittingEmptySubsequences: true).map { Array($0.unicodeScalars) }
            for (x, y) in zip(pa, pb) where x != y { return x.lexicographicallyPrecedes(y) { $0.value < $1.value } }
            return pa.count < pb.count
        }
    }

    // MARK: Python helpers

    /// `obj.get(key)` on a dict; on anything else the script would crash with AttributeError.
    static func get(_ obj: JSONValue, _ key: String) throws -> JSONValue? {
        guard obj.isObject else { throw Crash(line: "AttributeError: '\(typeName(obj))' object has no attribute 'get'") }
        return obj[key]
    }

    static func truthy(_ v: JSONValue) -> Bool {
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

    /// `str(value)`.
    static func pyStr(_ v: JSONValue) -> String {
        switch v {
        case let .string(s): return s
        default: return pyRepr(v)
        }
    }

    static func pyRepr(_ v: JSONValue) -> String {
        switch v {
        case .null: return "None"
        case let .bool(b): return b ? "True" : "False"
        case let .int(i): return String(i)
        case let .double(d):
            if d.isNaN { return "nan" }
            if d.isInfinite { return d < 0 ? "-inf" : "inf" }
            return Py.repr(d)
        case let .string(s): return pyStrRepr(s)
        case let .array(a): return "[" + a.map(pyRepr).joined(separator: ", ") + "]"
        case let .object(o): return "{" + o.map { pyStrRepr($0.0) + ": " + pyRepr($0.1) }.joined(separator: ", ") + "}"
        }
    }

    /// `repr(str)`.
    static func pyStrRepr(_ s: String) -> String {
        let quote: Unicode.Scalar = s.unicodeScalars.contains("'") && !s.unicodeScalars.contains("\"") ? "\"" : "'"
        var out = String(quote)
        for c in s.unicodeScalars {
            switch c {
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if c == quote {
                    out += "\\" + String(c)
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
        return out + String(quote)
    }

    static func isPrintable(_ c: Unicode.Scalar) -> Bool {
        if c == " " { return true }
        switch c.properties.generalCategory {
        case .control, .format, .surrogate, .privateUse, .unassigned, .lineSeparator, .paragraphSeparator, .spaceSeparator:
            return false
        default:
            return true
        }
    }

    /// `needle in haystack` on code points.
    static func containsScalars(_ haystack: String, _ needle: String) -> Bool {
        let h = Array(haystack.unicodeScalars), n = Array(needle.unicodeScalars)
        if n.isEmpty { return true }
        if n.count > h.count { return false }
        var i = 0
        while i + n.count <= h.count {
            if h[i] == n[0], Array(h[i..<(i + n.count)]) == n { return true }
            i += 1
        }
        return false
    }

    /// `f"{s:<width}"`.
    static func pad(_ s: String, _ width: Int) -> String {
        let count = s.unicodeScalars.count
        return count >= width ? s : s + String(repeating: " ", count: width - count)
    }
}

final class VerifyResultBox: @unchecked Sendable {
    var result: Result<Data, Error> = .failure(Verify.FetchError(name: "URLError", message: "<urlopen error no response>"))
}
