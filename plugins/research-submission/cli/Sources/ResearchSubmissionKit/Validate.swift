import Foundation

/// Validate venue records (#42): the Swift port of `scripts/validate.py`. JSON Schema (`schema/venue.schema.json`)
/// plus the lint rules the schema cannot express: four errors (L1–L4) and three warnings (W1–W3).
public enum Validate {
    public struct Options: Sendable {
        /// The records to check; empty means every `.yaml` under `<root>/venues`.
        public var files: [String] = []
        /// The plugin folder holding `schema/` and `venues/` (the script's `ROOT`), symlinks resolved.
        public var root: String
        /// Today as `YYYY-MM-DD` in local time; nil means the clock.
        public var today: String?

        public init(files: [String] = [], root: String, today: String? = nil) {
            self.files = files
            self.root = root
            self.today = today
        }
    }

    // MARK: plugin root

    /// The plugin folder: `RESEARCH_SUBMISSION_ROOT` if set, else the nearest folder above the executable, then
    /// above the working directory, that holds `schema/venue.schema.json`. Symlinks resolved, as `Path.resolve()`.
    public static func locateRoot(environment: [String: String], executable: String?, cwd: String) -> String? {
        if let root = environment["RESEARCH_SUBMISSION_ROOT"], !root.isEmpty {
            return realPath(root.hasPrefix("/") ? root : cwd + "/" + root)
        }
        for start in [executable, cwd].compactMap({ $0 }) {
            var dir = realPath(start.hasPrefix("/") ? start : cwd + "/" + start)
            while true {
                if FileManager.default.fileExists(atPath: dir + "/schema/venue.schema.json") { return dir }
                let parent = (dir as NSString).deletingLastPathComponent
                if parent == dir || parent.isEmpty { break }
                dir = parent
            }
        }
        return nil
    }

    /// `Path.resolve()`: symlinks resolved, `/private` kept (unlike `resolvingSymlinksInPath`); for a path that
    /// does not exist, the part that exists is resolved.
    static func realPath(_ p: String) -> String {
        guard let r = realpath(p, nil) else {
            let parent = (p as NSString).deletingLastPathComponent
            if parent == p || parent.isEmpty { return p }
            return realPath(parent) + "/" + (p as NSString).lastPathComponent
        }
        defer { free(r) }
        return String(cString: r)
    }

    // MARK: contact addresses

    /// An address: local part (ASCII letters, digits, `._%+-`, not preceded by one of those or `@`), `@`, and a
    /// domain of two or more dot-separated labels whose last is at least two letters, not followed by a letter,
    /// digit or hyphen.
    static let address = ValidatePy.Regex(
        "(?<![A-Za-z0-9._%+@-])[A-Za-z0-9._%+-]+@(?:[A-Za-z0-9-]+\\.)+[A-Za-z]{2,}(?![A-Za-z0-9-])")
    public static let addressKey = "<address>"
    public static let joinedKey = "<key>"

    /// Whether a text holds an address (`ADDRESS.search`).
    public static func containsAddress(_ text: String) -> Bool { address.search(text) }

    /// The field paths of personal and of office addresses, in the order of the record. Only `identity`,
    /// `requirements.submission` and `cycle` are looked at; under a mapping with a string `name` (other than those
    /// three roots) every address is personal.
    public static func contactAddresses(_ rec: JSONValue) -> (personal: [String], office: [String]) {
        var personal: [String] = [], office: [String] = []

        func walk(_ node: JSONValue, _ path: String, _ inPerson: Bool, isRoot: Bool = false) {
            switch node {
            case let .object(pairs):
                var person = inPerson
                if !person, !isRoot, case .string? = node["name"] { person = true }
                for (k, v) in pairs {
                    var sub: String
                    if containsAddress(k) {
                        sub = "\(path).\(addressKey)"
                        if person { personal.append(sub) } else { office.append(sub) }
                    } else {
                        sub = "\(path).\(k)"
                        if containsAddress(sub) { sub = "\(path).\(joinedKey)" }
                    }
                    walk(v, sub, person)
                }
            case let .array(items):
                for (i, v) in items.enumerated() { walk(v, "\(path)[\(i)]", inPerson) }
            case let .string(s):
                if containsAddress(s) {
                    if inPerson { personal.append(path) } else { office.append(path) }
                }
            default:
                break
            }
        }

        if case let .object(pairs) = rec {
            for (key, value) in pairs {
                if key == "identity" {
                    walk(value, "identity", false, isRoot: true)
                } else if key == "requirements", value.isObject {
                    walk(value["submission"] ?? .null, "requirements.submission", false, isRoot: true)
                } else if key == "cycle" {
                    walk(value, "cycle", false, isRoot: true)
                }
            }
        }
        return (personal, office)
    }

    // MARK: lint

    static let str = ValidatePy.str

    /// L1–L4: invariants across fields that the schema cannot express. Throws where the script would raise.
    static func lint(_ rec: JSONValue) throws -> [String] {
        var errs: [String] = []
        let sources = try ValidatePy.iterate(try ValidatePy.get(rec, "sources", .array([]))!)

        // L1 — staleness counts from last_verified_at, so it cannot be earlier than fetched_at.
        for s in sources {
            let snap = try ValidatePy.get(s, "snapshot", .object([]))!
            let f = try ValidatePy.get(snap, "fetched_at"), v = try ValidatePy.get(snap, "last_verified_at")
            if ValidatePy.truthy(f), ValidatePy.truthy(v), ValidatePy.less(str(v!), str(f!)) {
                errs.append("[L1] source '\(str(try ValidatePy.item(s, "id")))': last_verified_at(\(str(v!))) 早於 fetched_at(\(str(f!)))")
            }
        }

        // L2 — the same hash on two sources is a fetch failure.
        var seen: [(JSONValue, JSONValue)] = []
        for s in sources {
            let snapValue = try ValidatePy.get(s, "snapshot")
            let snap = ValidatePy.truthy(snapValue) ? snapValue! : .object([])
            guard let h = try ValidatePy.get(snap, "extracted_sha256"), ValidatePy.truthy(h) else { continue }
            switch h {
            case .array, .object: throw ValidateCrash("TypeError: unhashable type: '\(ValidatePy.typeName(h))'")
            default: break
            }
            let index = seen.firstIndex { hashEqual($0.0, h) }
            if let index {
                let id = str(try ValidatePy.item(s, "id"))
                guard case let .string(hs) = h else {
                    throw ValidateCrash("TypeError: '\(ValidatePy.typeName(h))' object is not subscriptable")
                }
                let head = String(String.UnicodeScalarView(hs.unicodeScalars.prefix(16)))
                errs.append("[L2] source '\(id)' 與 '\(str(seen[index].1))' 的 extracted_sha256 相同 "
                    + "(\(head)…) — 幾乎必然是抓到 bot 挑戰頁或空殼，不是巧合")
                seen[index].1 = try ValidatePy.item(s, "id")
            } else {
                seen.append((h, try ValidatePy.item(s, "id")))
            }
        }

        // L3 — http_viable=false with method: http contradicts itself.
        for s in sources {
            let fetch = try ValidatePy.get(s, "fetch", .object([]))!
            if try ValidatePy.get(fetch, "http_viable") == .bool(false), try ValidatePy.get(fetch, "method") == .string("http") {
                errs.append("[L3] source '\(str(try ValidatePy.item(s, "id")))': http_viable=false 但 method=http")
            }
        }

        // L4 — an authoritative source without a validity assertion makes the freshness check lie quietly.
        for s in sources {
            guard try ValidatePy.get(s, "role") == .string("authoritative") else { continue }
            let fetch = try ValidatePy.get(s, "fetch", .object([]))!
            guard case let .object(pairs) = fetch else {
                throw ValidateCrash("TypeError: argument of type '\(ValidatePy.typeName(fetch))' is not iterable")
            }
            if !pairs.contains(where: { $0.0 == "validity" }) {
                errs.append("[L4] source '\(str(try ValidatePy.item(s, "id")))' 是 authoritative 但缺 fetch.validity — "
                    + "沒有斷言就無法分辨『內容沒變』與『抓到空殼』")
            }
        }
        return errs
    }

    /// Equality of two dict keys in Python: strings with strings, numbers and booleans by value.
    static func hashEqual(_ a: JSONValue, _ b: JSONValue) -> Bool {
        switch (a, b) {
        case let (.string(x), .string(y)): return x == y
        case (.string, _), (_, .string): return false
        default:
            func n(_ v: JSONValue) -> Double? {
                switch v {
                case let .bool(b): return b ? 1 : 0
                case let .int(i): return Double(i)
                case let .double(d): return d
                default: return nil
                }
            }
            guard let x = n(a), let y = n(b) else { return a == b }
            return x == y
        }
    }

    /// W1–W3: states the user must know of that are not errors in the record.
    static func lintWarnings(_ rec: JSONValue, todayISO: String, todayOrdinal: Int) throws -> [String] {
        var warns: [String] = []
        if try ValidatePy.get(rec, "kind") == .string("conference") {
            var cyc = try ValidatePy.get(rec, "cycle") ?? .null
            if !cyc.isObject { cyc = .object([]) }
            if let exp = cyc["expires_at"], ValidatePy.truthy(exp), ValidatePy.less(str(exp), todayISO) {
                warns.append("[W1] cycle.expires_at(\(str(exp))) 已過期（status: \(str(cyc["status"] ?? .null))）— "
                    + "日期/地點/報名資訊不得沿用至下一屆")
            }
        }

        // W2 — a snapshot not verified for over a year.
        for s in try ValidatePy.iterate(try ValidatePy.get(rec, "sources", .array([]))!) {
            let snapValue = try ValidatePy.get(s, "snapshot")
            let snap = ValidatePy.truthy(snapValue) ? snapValue! : .object([])
            guard let v = try ValidatePy.get(snap, "last_verified_at"), ValidatePy.truthy(v) else { continue }
            let age = todayOrdinal - (try ValidatePy.fromISOFormat(str(v)))
            if age > 365 {
                warns.append("[W2] source '\(str(try ValidatePy.item(s, "id")))' 已 \(age) 天未驗證（last_verified_at \(str(v))）")
            }
        }

        // W3 — personal and office addresses in one record. Only field paths are printed, never an address.
        let (personal, office) = contactAddresses(rec)
        if !personal.isEmpty && !office.isEmpty {
            warns.append("[W3] 同時記了個人信箱與公務信箱；有公務信箱時只記公務信箱。個人信箱的位置：\(personal.joined(separator: "、"))")
        }
        return warns
    }

    /// The warnings of a record with today's date (`lint_warnings`).
    public static func warnings(_ rec: JSONValue, today: String? = nil) throws -> [String] {
        let (iso, ord) = try todayDate(today)
        do { return try lintWarnings(rec, todayISO: iso, todayOrdinal: ord) } catch let c as ValidateCrash {
            throw CommandStop(1, c.message)
        }
    }

    static func todayDate(_ given: String?) throws -> (String, Int) {
        let iso: String
        if let given {
            iso = given
        } else {
            let c = Calendar(identifier: .gregorian).dateComponents(in: .current, from: Date())
            iso = String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
        }
        do { return (iso, try ValidatePy.fromISOFormat(iso)) } catch {
            throw CommandStop(2, "not a date: \(iso)")
        }
    }

    // MARK: files

    /// `sorted(glob.glob(f"{root}/venues/**/*.yaml", recursive=True))`.
    static func venueFiles(root: String) -> [String] {
        var found: [String] = []
        func walk(_ dir: String) {
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return }
            for name in names where !name.hasPrefix(".") {
                let path = dir + "/" + name
                var isDir: ObjCBool = false
                guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir) else { continue }
                if isDir.boolValue { walk(path) } else if name.hasSuffix(".yaml") { found.append(path) }
            }
        }
        walk(root + "/venues")
        return found.sorted(by: ValidatePy.less)
    }

    /// `Path(f).relative_to(ROOT) if str(f).startswith(str(ROOT)) else f`.
    static func displayPath(_ f: String, root: String) throws -> String {
        guard f.hasPrefix(root) else { return f }
        func parts(_ p: String) -> [String] {
            p.split(separator: "/", omittingEmptySubsequences: true).map(String.init).filter { $0 != "." }
        }
        let fp = parts(f), rp = parts(root)
        guard f.hasPrefix("/") == root.hasPrefix("/"), fp.count >= rp.count, Array(fp.prefix(rp.count)) == rp else {
            throw ValidateCrash("ValueError: \(ValidatePy.reprString(PyPath.normalize(f))) is not in the subpath of \(ValidatePy.reprString(PyPath.normalize(root)))")
        }
        let rest = fp.dropFirst(rp.count)
        return rest.isEmpty ? "." : rest.joined(separator: "/")
    }

    // MARK: run

    public static func run(_ o: Options) -> CommandResult {
        var out = ""
        do {
            let schemaPath = o.root + "/schema/venue.schema.json"
            let validator = try ValidateSchema(try readJSONFile(schemaPath))
            let (todayISO, todayOrdinal) = try todayDate(o.today)
            let files = o.files.isEmpty ? venueFiles(root: o.root) : o.files
            if files.isEmpty {
                return CommandResult(stdout: "找不到任何 venue 檔案\n", status: 1)
            }
            var totalErr = 0, totalWarn = 0
            for f in files {
                var isDir: ObjCBool = false
                if !FileManager.default.fileExists(atPath: f, isDirectory: &isDir) {
                    throw ValidateCrash("FileNotFoundError: [Errno 2] No such file or directory: \(ValidatePy.reprString(f))")
                } else if isDir.boolValue {
                    throw ValidateCrash("IsADirectoryError: [Errno 21] Is a directory: \(ValidatePy.reprString(f))")
                }
                let rec = try YAMLLoader.load(path: f)
                let rel = try displayPath(f, root: o.root)
                let schemaErrs = validator.errors(rec)
                let lintErrs = try lint(rec)
                let warns = try lintWarnings(rec, todayISO: todayISO, todayOrdinal: todayOrdinal)

                out += "  \(schemaErrs.isEmpty && lintErrs.isEmpty ? "✓" : "✗") \(rel)\n"
                for e in schemaErrs {
                    let loc = e.path.isEmpty ? "(root)" : e.path.map(\.description).joined(separator: "/")
                    out += "      [schema] \(loc): \(e.message)\n"
                }
                for e in lintErrs { out += "      \(e)\n" }
                for w in warns { out += "      ⚠ \(w)\n" }
                totalErr += schemaErrs.count + lintErrs.count
                totalWarn += warns.count
            }
            out += "\n\(files.count) 個檔案，\(totalErr) 個錯誤，\(totalWarn) 個警告\n"
            return CommandResult(stdout: out, status: totalErr > 0 ? 1 : 0)
        } catch let crash as ValidateCrash {
            return CommandResult(stdout: out, stderr: crash.message + "\n", status: 1)
        } catch let stop as CommandStop {
            return CommandResult(stdout: out, stderr: stop.message + "\n", status: stop.status)
        } catch {
            return CommandResult(stdout: out, stderr: "\(error)\n", status: 1)
        }
    }
}
