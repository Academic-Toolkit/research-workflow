import Foundation

/// How a journal writes its titles (capability choose-title, #42): the Swift port of `scripts/title_census.py`.
/// It makes no network request; pages are fetched through safari-browser and saved, and this reads them.
public enum TitleCensus {
    public static let rows = 1000
    static let api = "https://api.crossref.org"
    static let issnPattern = Pattern("[0-9]{4}-[0-9]{3}[0-9Xx]")
    static let cursorPattern = Pattern("[A-Za-z0-9+/=_%-]{1,500}")
    static let pagePattern = Pattern("page-([0-9]{3,})\\.json")

    // MARK: rules

    static let apos = "['’]"
    /// Closed list: seven exclusion categories. No other title is excluded.
    static let exclusions: [(String, Pattern)] = [
        ("correction", Pattern(
            "^(correction$|correction to\\b|correction:|correction notice\\b|erratum\\b|corrigendum\\b"
                + "|publisher correction\\b|author correction\\b)", ignoreCase: true)),
        ("retraction", Pattern("^(retraction|retracted|notice of retraction|expression of concern)\\b", ignoreCase: true)),
        ("letter", Pattern(
            "letter to the editor"
                + "|^(letter to|comment on|commentary on|reply to|response to the letter|response to the comment"
                + "|response to letter|response to comment)\\b"
                + "|^authors?\(apos)s?\\s+(reply|response)\\b", ignoreCase: true)),
        ("announcement", Pattern("^(announcements?$|issue information$|call for papers\\b)", ignoreCase: true)),
        ("editorial", Pattern("^editorial\\b", ignoreCase: true)),
        ("in-memoriam", Pattern("^(in memoriam|obituary)\\b", ignoreCase: true)),
    ]
    /// Closed list: six forms, each tested independently.
    public static let forms = ["colon", "design-suffix", "question", "declarative", "topic-colon", "versus"]
    static let designSuffix = Pattern(
        ":\\s*an?\\s+[^:]*\\b(study|analysis|trial|review|meta-analysis|series|cohort|survey|report)\\s*$", ignoreCase: true)
    static let verbWords = "is|are|was|were|does|do|did|improves?|reduces?|increases?|decreases?|predicts?|shortens?|lowers?|"
        + "outperforms?|prevents?|leads? to|results? in"
    static let verb = Pattern("(?<![A-Za-z0-9-])(\(verbWords))(?![A-Za-z0-9-])", ignoreCase: true)
    static let versus = Pattern("\\b(versus|vs)\\b\\.?", ignoreCase: true)
    static let partSplit = Pattern(":|\\s[–—-]\\s")
    static let tag = Pattern("</?[A-Za-z][^<>]*>")

    /// Remove tags, unescape entities and collapse whitespace.
    public static func clean(_ title: String) -> String {
        let text = Py.htmlUnescape(tag.replace(title, with: ""))
        return Py.collapseSpace(text.replacingOccurrences(of: "\u{200B}", with: ""))
    }

    /// The exclusion category of a title, or nil for a research title.
    public static func exclusionCategory(_ title: String) -> String? {
        let text = clean(title)
        if text.isEmpty { return "untitled" }
        return exclusions.first(where: { $0.1.search(text) })?.0
    }

    static func declarativePart(_ part: String) -> Bool {
        let stripped = trimPySpace(part)
        return verb.matchRanges(stripped).contains { $0.lowerBound > stripped.startIndex }
    }

    static func trimPySpace(_ s: String) -> String {
        let scalars = Array(s.unicodeScalars)
        var a = 0, b = scalars.count
        while a < b, Py.isSpace(scalars[a]) { a += 1 }
        while b > a, Py.isSpace(scalars[b - 1]) { b -= 1 }
        return String(String.UnicodeScalarView(scalars[a..<b]))
    }

    /// The forms of a research title, in the order of `forms`.
    public static func forms(of title: String) -> [String] {
        let text = clean(title)
        var found: [String] = []
        if text.contains(":") { found.append("colon") }
        let suffix = designSuffix.firstMatch(text)
        if suffix != nil { found.append("design-suffix") }
        let question = text.contains("?")
        if question { found.append("question") }
        let body = suffix.map { String(text[..<$0.range.lowerBound]) } ?? text
        if !question, partSplit.split(body).contains(where: declarativePart) { found.append("declarative") }
        if text.contains(":") {
            let head = String(text[..<text.firstIndex(of: ":")!])
            if Py.split(head).count <= 4, !versus.search(head) { found.append("topic-colon") }
        }
        if versus.search(text) { found.append("versus") }
        return found
    }

    // MARK: items

    /// One item of a census: a Crossref item, or a row of `akashic query`.
    public struct Item: Sendable {
        public let raw: JSONValue
        public let title: String
        public let date: [Int]
        public let key: String
        public let doi: String?
    }

    static func item(crossref raw: JSONValue) -> Item {
        var title = ""
        switch raw["title"] {
        case let .array(values)?: title = values.lazy.compactMap(\.stringValue).first.map(clean) ?? ""
        case let .string(s)?: title = clean(s)
        default: break
        }
        var date = [0]
        for key in ["published", "published-print", "published-online", "issued"] {
            guard let value = raw[key], value.isObject, let parts = value["date-parts"]?.arrayValue,
                  let first = parts.first?.arrayValue else { continue }
            var numbers: [Int] = []
            for p in first {
                guard let n = p.intValue else { break }
                numbers.append(n)
            }
            if !numbers.isEmpty { date = numbers; break }
        }
        let doi = raw["DOI"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
        return Item(raw: raw, title: title, date: date, key: raw["key"]?.stringValue ?? "", doi: doi)
    }

    static func itemKey(_ item: Item) -> String {
        if let doi = item.doi { return "doi:" + doi.lowercased() }
        return item.key.isEmpty ? "" : "key:" + item.key
    }

    /// Items of a Crossref works response (whole page or bare list); every item must be an object.
    static func itemsOf(_ data: JSONValue, source: String) throws -> [JSONValue] {
        var items: [JSONValue]?
        if case let .array(list) = data {
            items = list
        } else if data.isObject {
            let message = data["message"] ?? data
            items = message["items"]?.arrayValue
        }
        guard let items else { throw CommandStop(1, "\(source): not a Crossref works response") }
        for (n, item) in items.enumerated() where !item.isObject {
            throw CommandStop(1, "\(source): item \(n + 1) is not a JSON object")
        }
        return items
    }

    static func loadItems(_ paths: [String]) throws -> [Item] {
        try paths.flatMap { path in try itemsOf(try readJSONFile(path), source: path).map(item(crossref:)) }
    }

    static func loadAkashic(_ path: String) throws -> [Item] {
        guard case let .array(rows) = try readJSONFile(path) else {
            throw CommandStop(1, "\(path): not the JSON list of akashic query")
        }
        return try rows.enumerated().map { n, row in
            guard row.isObject else { throw CommandStop(1, "\(path): item \(n + 1) is not a JSON object") }
            let year = row["year"]?.intValue
            return Item(raw: row, title: clean(row["title"]?.stringValue ?? ""), date: year.map { [$0] } ?? [0],
                        key: row["citekey"]?.stringValue ?? "", doi: nil)
        }
    }

    static func distinct(_ items: [Item]) -> [Item] {
        var seen = Set<String>(), unique: [Item] = []
        for item in items {
            let key = itemKey(item)
            if !key.isEmpty, seen.contains(key) { continue }
            if !key.isEmpty { seen.insert(key) }
            unique.append(item)
        }
        return unique
    }

    static func lexicographicLess(_ a: [Int], _ b: [Int]) -> Bool {
        for (x, y) in zip(a, b) where x != y { return x < y }
        return a.count < b.count
    }

    // MARK: report

    public static func census(_ items: [Item], like: [String] = [], examples: Int = 10, complete: Bool? = nil) -> JSONValue {
        let unique = distinct(items)
        let dois = Set(unique.compactMap { $0.doi?.lowercased() })
        var excluded: [(String, JSONValue)] = []
        var research: [Item] = []
        for item in unique {
            if let category = exclusionCategory(item.title) {
                if let k = excluded.firstIndex(where: { $0.0 == category }), case let .int(n) = excluded[k].1 {
                    excluded[k].1 = .int(n + 1)
                } else {
                    excluded.append((category, .int(1)))
                }
            } else {
                research.append(item)
            }
        }
        let titles = research.map(\.title)
        let formsOf = titles.map { forms(of: $0) }
        var formReport: [(String, JSONValue)] = []
        for form in forms {
            let hits = zip(titles, formsOf).filter { $0.1.contains(form) }.map(\.0)
            let share = titles.isEmpty ? 0.0 : pyRound1(100 * Double(hits.count) / Double(titles.count))
            formReport.append((form, .object([("count", .int(hits.count)), ("share", .double(share)),
                                              ("examples", .array(hits.prefix(3).map { .string($0) }))])))
        }
        let counts = titles.map { Py.split($0).count }.sorted()
        let words: JSONValue
        switch counts.count {
        case 0: words = .object([("median", .null), ("q1", .null), ("q3", .null)])
        case 1: words = .object([("median", .int(counts[0])), ("q1", .int(counts[0])), ("q3", .int(counts[0]))])
        default:
            let q = Py.quartiles(counts)
            words = .object([("median", .double(q.median)), ("q1", .double(q.q1)), ("q3", .double(q.q3))])
        }
        var report: [(String, JSONValue)] = [
            ("items", .int(items.count)),
            ("distinct", .int(unique.count)),
            ("unique_dois", .int(dois.count)),
            ("research", .int(research.count)),
            ("excluded", .object(excluded)),
            ("complete", complete.map { .bool($0) } ?? .null),
            ("words", words),
            ("forms", .object(formReport)),
        ]
        if !like.isEmpty {
            let lowered = like.map { $0.lowercased() }
            let hits = research.enumerated()
                .filter { _, item in lowered.allSatisfy { item.title.lowercased().contains($0) } }
                .sorted { a, b in
                    if a.element.date != b.element.date { return lexicographicLess(b.element.date, a.element.date) }
                    return a.offset < b.offset
                }
                .map(\.element)
            report.append(("like", .object([("words", .array(like.map { .string($0) })), ("found", .int(hits.count)),
                                            ("titles", .array(hits.prefix(examples).map { .string($0.title) }))])))
        }
        return .object(report)
    }

    static func pyStr(_ v: JSONValue?) -> String {
        switch v {
        case let .int(n)?: return String(n)
        case let .double(d)?: return Py.repr(d)
        default: return "None"
        }
    }

    public static func textReport(_ report: JSONValue) -> String {
        func int(_ k: String) -> Int { report[k]?.intValue ?? 0 }
        var lines = ["items read: \(int("items"))  distinct: \(int("distinct"))  distinct DOIs: \(int("unique_dois"))"
            + "  research titles: \(int("research"))"]
        if case let .bool(complete)? = report["complete"] {
            lines.append("complete: " + (complete ? "yes" : "NO — the census is partial"))
        }
        if let excluded = report["excluded"]?.objectValue, !excluded.isEmpty {
            let sorted = excluded.sorted { Array($0.0.unicodeScalars.map(\.value)).lexicographicallyPrecedes($1.0.unicodeScalars.map(\.value)) }
            lines.append("excluded: " + sorted.map { "\($0.0) \($0.1.intValue ?? 0)" }.joined(separator: ", "))
        }
        let w = report["words"]
        lines.append("words per title: median \(pyStr(w?["median"])) (quartiles \(pyStr(w?["q1"]))–\(pyStr(w?["q3"])))")
        lines.append("forms (a title may have several; shares of all research titles):")
        for (form, entry) in report["forms"]?.objectValue ?? [] {
            let count = entry["count"]?.intValue ?? 0
            let share: Double = { if case let .double(d)? = entry["share"] { return d }; return 0 }()
            lines.append("  " + form.padding(toLength: max(14, form.count), withPad: " ", startingAt: 0)
                + " " + String(format: "%6d", count) + "  " + String(format: "%5.1f", share) + "%")
            for example in entry["examples"]?.arrayValue ?? [] {
                lines.append("      e.g. " + (example.stringValue ?? ""))
            }
        }
        if let like = report["like"] {
            let words = (like["words"]?.arrayValue ?? []).compactMap(\.stringValue).joined(separator: ", ")
            lines.append("titles containing \(words): \(like["found"]?.intValue ?? 0) (newest first)")
            lines += (like["titles"]?.arrayValue ?? []).map { "  - " + ($0.stringValue ?? "") }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: saved pages

    public static func cacheRoot(environment: [String: String]) -> String {
        if let root = environment["RESEARCH_SUBMISSION_CACHE"], !root.isEmpty { return PyPath.normalize(root) }
        return PyPath.join(NSHomeDirectory(), ".cache", "research-submission")
    }

    static func checkISSN(_ issn: String) throws -> String {
        guard issnPattern.fullMatch(issn) else {
            throw CommandStop(2, "ISSN '\(issn.debugDescription)' does not have the form 0000-0000 (digits, last may be X)")
        }
        return issn.uppercased()
    }

    public static func pageURL(issn: String, cursor: String) -> String {
        "\(api)/journals/\(issn)/works?" + urlencode([("filter", "type:journal-article"), ("rows", String(rows)), ("cursor", cursor)])
    }

    struct State {
        var folder: String
        var pages: Int
        var items: [Item] = []
        var complete = false
        var missing: [Int]
        var cursor = "*"
        var nextNumber: Int
    }

    static func savedPages(issn: String, root: String) throws -> State {
        let folder = PyPath.join(root, "title-census", issn)
        var numbered: [Int: String] = [:]
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: folder, isDirectory: &isDirectory), isDirectory.boolValue {
            for name in (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [] {
                if pagePattern.fullMatch(name), let m = pagePattern.firstMatch(name), let digits = m.groups[0], let n = Int(digits) {
                    numbered[n] = PyPath.join(folder, name)
                }
            }
        }
        let count = numbered.keys.max() ?? 0
        let missing = count == 0 ? [] : (1...count).filter { numbered[$0] == nil }
        var state = State(folder: folder, pages: numbered.count, missing: missing, nextNumber: count + 1)
        if let first = missing.first {
            state.nextNumber = first
            return state
        }
        guard count > 0 else { return state }
        for n in 1...count {
            let path = numbered[n]!
            let data = try readJSONFile(path)
            let items = try itemsOf(data, source: path)
            state.items += items.map(item(crossref:))
            if n == count {
                let cursor = data.isObject ? data["message"]?["next-cursor"] : nil
                if items.count < rows {
                    state.complete = true
                } else if let c = cursor?.stringValue, cursorPattern.fullMatch(c) {
                    state.cursor = c
                } else {
                    let shown: String
                    switch cursor {
                    case let .string(s)?: shown = "'\(s)'"
                    case nil: shown = "None"
                    case let value?: shown = value.dumps()
                    }
                    throw CommandStop(1, "\(path): next-cursor \(shown) does not have the expected shape")
                }
            }
        }
        return state
    }

    static func nextAnswer(issn: String, _ state: State) -> JSONValue {
        if state.complete {
            return .object([("complete", .bool(true)), ("pages", .int(state.pages)), ("url", .null), ("save_as", .null)])
        }
        let path = PyPath.join(state.folder, String(format: "page-%03d.json", state.nextNumber))
        let url: JSONValue = state.missing.isEmpty ? .string(pageURL(issn: issn, cursor: state.cursor)) : .null
        return .object([("complete", .bool(false)), ("pages", .int(state.pages)), ("url", url), ("save_as", .string(path)),
                        ("missing", .array(state.missing.map { .string(String(format: "page-%03d.json", $0)) }))])
    }

    // MARK: entries

    static func entry(of item: Item) -> (JSONValue?, String?) {
        let raw = item.raw
        var journal: String?
        switch raw["container-title"] {
        case let .array(values)?:
            journal = values.lazy.compactMap(\.stringValue).first { !trimPySpace($0).isEmpty }
        case let .string(s)?: journal = s
        default: journal = nil
        }
        guard let doi = item.doi else { return (nil, "no DOI") }
        if item.title.isEmpty { return (nil, "no title") }
        if item.date == [0] { return (nil, "no year") }
        guard let journal, !trimPySpace(journal).isEmpty else { return (nil, "no journal name") }
        var authors: [JSONValue] = []
        if case let .array(list)? = raw["author"] {
            for a in list where a.isObject {
                let parts = ["given", "family"].compactMap { a[$0]?.stringValue }.filter { !trimPySpace($0).isEmpty }
                var name = parts.joined(separator: " ")
                if name.isEmpty { name = a["name"]?.stringValue ?? "" }
                name = Py.collapseSpace(name)
                if !name.isEmpty { authors.append(.string(name)) }
            }
        }
        var fields: [(String, JSONValue)] = [("journaltitle", .string(clean(journal)))]
        for (src, dst) in [("volume", "volume"), ("issue", "number"), ("page", "pages"), ("article-number", "eid")] {
            var value: String?
            switch raw[src] {
            case let .string(s)?: value = s
            case let .int(n)?: value = String(n)
            case let .bool(b)?: value = b ? "True" : "False"
            default: value = nil
            }
            guard let v = value.map(trimPySpace), !v.isEmpty else { continue }
            fields.append((dst, .string(dst == "pages" ? v.replacingOccurrences(of: "-", with: "--") : v)))
        }
        let date = item.date.prefix(3).enumerated().map { i, p in i == 0 ? String(p) : String(format: "%02d", p) }
            .joined(separator: "-")
        return (.object([("type", .string("periodical-article")), ("title", .string(item.title)), ("date", .string(date)),
                         ("authors", .array(authors)), ("doi", .array([.string(doi)])), ("fields", .object(fields))]), nil)
    }

    /// Every DOI-shaped string (`10.` + 4–9 digits + `/` + non-space) in a text, as Python's regex finds them.
    public static func dois(in text: String) -> Set<String> {
        let s = Array(text.unicodeScalars)
        var found = Set<String>()
        var i = 0
        let trailing = Set(".,;:)]}>'\"」".unicodeScalars)
        while i + 3 <= s.count {
            guard s[i] == "1", s[i + 1] == "0", s[i + 2] == "." else { i += 1; continue }
            var k = i + 3
            while k < s.count, ("0"..."9").contains(s[k]) { k += 1 }
            let digits = k - (i + 3)
            guard (4...9).contains(digits), k < s.count, s[k] == "/", k + 1 < s.count, !Py.isSpace(s[k + 1]) else {
                i += 1
                continue
            }
            var end = k + 1
            while end < s.count, !Py.isSpace(s[end]) { end += 1 }
            var stop = end
            while stop > i, trailing.contains(s[stop - 1]) { stop -= 1 }
            found.insert(String(String.UnicodeScalarView(s[i..<stop])).lowercased())
            i = end
        }
        return found
    }

    static func writeEntries(_ items: [Item], out: String, skipFile: String?) throws -> String {
        var skip = Set<String>()
        if let skipFile {
            guard let data = FileManager.default.contents(atPath: skipFile), let text = String(data: data, encoding: .utf8) else {
                throw CommandStop(1, "\(skipFile): cannot be read as UTF-8 text")
            }
            skip = dois(in: text)
        }
        var entries: [JSONValue] = []
        var left: [String: Int] = [:]
        for item in distinct(items) {
            if let doi = item.doi, skip.contains(doi.lowercased()) {
                left["already in the store", default: 0] += 1
                continue
            }
            let (entry, reason) = entry(of: item)
            if let entry { entries.append(entry) } else if let reason { left[reason, default: 0] += 1 }
        }
        let text = JSONValue.array(entries).dumps(indent: 1) + "\n"
        do {
            try text.write(toFile: out, atomically: false, encoding: .utf8)
        } catch {
            throw CommandStop(1, "\(out): cannot be written (\((error as NSError).localizedDescription))")
        }
        let reasons = left.keys.sorted { $0.unicodeScalars.map(\.value).lexicographicallyPrecedes($1.unicodeScalars.map(\.value)) }
            .map { "\(left[$0]!) \($0)" }.joined(separator: ", ")
        return "wrote \(entries.count) entries to \(PyPath.normalize(out)); left out: \(reasons.isEmpty ? "none" : reasons)"
    }

    // MARK: command

    public struct Options: Sendable {
        public var issn: String?
        public var files: [String] = []
        public var akashic: String?
        public var nextURL = false
        public var allowIncomplete = false
        public var like: [String] = []
        public var examples = 10
        public var entries: String?
        public var skipDOIs: String?
        public var json = false
        public init() {}
    }

    /// Run the command; stdout and stderr are returned, not printed.
    public static func run(_ o: Options, environment: [String: String] = ProcessInfo.processInfo.environment) -> CommandResult {
        var result = CommandResult()
        do {
            let sources = [o.issn != nil, !o.files.isEmpty, o.akashic != nil].filter { $0 }.count
            guard sources == 1 else {
                throw CommandStop(2, "give exactly one of --issn, --from-file and --from-akashic")
            }
            guard o.examples >= 0 else { throw CommandStop(2, "--examples must be 0 or more") }
            var complete: Bool?
            let items: [Item]
            if let raw = o.issn {
                let issn = try checkISSN(raw)
                let state = try savedPages(issn: issn, root: cacheRoot(environment: environment))
                if o.nextURL {
                    result.stdout = nextAnswer(issn: issn, state).dumps() + "\n"
                    return result
                }
                if !state.complete, !o.allowIncomplete {
                    let answer = nextAnswer(issn: issn, state)
                    if !state.missing.isEmpty {
                        let names = state.missing.map { String(format: "page-%03d.json", $0) }.joined(separator: ", ")
                        throw CommandStop(3, "pages missing in \(state.folder): \(names); fetch them again, or move the folder "
                            + "away and start from the first page")
                    }
                    let what = state.pages == 0 ? "no saved page" : "the census is incomplete (\(state.pages) pages)"
                    throw CommandStop(3, "\(what): fetch \(answer["url"]?.stringValue ?? "") through safari-browser and save it as "
                        + "\(answer["save_as"]?.stringValue ?? ""), or pass --allow-incomplete")
                }
                items = state.items
                complete = state.complete
            } else if let path = o.akashic {
                if o.entries != nil {
                    throw CommandStop(2, "--entries needs Crossref pages (--issn or --from-file), not --from-akashic")
                }
                items = try loadAkashic(path)
            } else {
                if o.nextURL { throw CommandStop(2, "--next-url goes with --issn") }
                items = try loadItems(o.files)
            }
            if let out = o.entries {
                result.stderr = try writeEntries(items, out: out, skipFile: o.skipDOIs) + "\n"
            }
            let report = census(items, like: o.like, examples: o.examples, complete: complete)
            result.stdout = (o.json ? report.dumps(indent: 1) : textReport(report)) + "\n"
        } catch let stop as CommandStop {
            result.stderr += "title-census: \(stop.message)\n"
            result.status = stop.status
        } catch {
            result.stderr += "title-census: \(error)\n"
            result.status = 1
        }
        return result
    }
}
