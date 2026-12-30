import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// What a journal actually published on a topic (capability choose-venue, #42): the Swift port of
/// `scripts/venue_topic_scan.py`. It scans OpenAlex titles; the fetch and the pause between retries are
/// injectable, so tests and the parity harness replay recorded responses.
public enum VenueTopicScan {
    public static let api = "https://api.openalex.org"
    public static let maxRecords = 1000
    static let userAgent = "research-submission/venue_topic_scan"

    /// Fetch a URL's body; a failure is a `FetchError`.
    public typealias Fetch = (String) throws -> Data

    /// The failures `urllib` reports, with the text Python prints for them.
    public enum FetchError: Error, CustomStringConvertible, Equatable {
        /// An HTTP status of 400 or more (`urllib.error.HTTPError`).
        case http(Int, String)
        /// A failure before a response (`urllib.error.URLError`).
        case network(String)
        /// A timeout while reading (`TimeoutError`).
        case timeout(String)

        public var description: String {
            switch self {
            case let .http(code, reason): return "HTTP Error \(code): \(reason)"
            case let .network(reason): return "<urlopen error \(reason)>"
            case let .timeout(message): return message
            }
        }
    }

    /// The reason phrases of `http.HTTPStatus` (URLSession does not give the server's).
    public static func reasonPhrase(_ code: Int) -> String {
        let phrases = [400: "Bad Request", 401: "Unauthorized", 403: "Forbidden", 404: "Not Found",
                       405: "Method Not Allowed", 408: "Request Timeout", 409: "Conflict", 410: "Gone",
                       413: "Request Entity Too Large", 414: "Request-URI Too Long", 429: "Too Many Requests",
                       500: "Internal Server Error", 501: "Not Implemented", 502: "Bad Gateway",
                       503: "Service Unavailable", 504: "Gateway Timeout"]
        return phrases[code] ?? HTTPURLResponse.localizedString(forStatusCode: code)
    }

    final class Box: @unchecked Sendable {
        var result: Result<Data, FetchError> = .failure(.network("no response"))
    }

    /// The live fetch: one GET with the script's User-Agent and a 30-second timeout.
    public static func liveFetch(_ url: String) throws -> Data {
        guard let u = URL(string: url) else { throw FetchError.network("unknown url type: \(url)") }
        var request = URLRequest(url: u, timeoutInterval: 30)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let box = Box()
        let done = DispatchSemaphore(value: 0)
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error as NSError? {
                box.result = .failure(error.code == NSURLErrorTimedOut ? .network("timed out") : .network(error.localizedDescription))
            } else if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
                box.result = .failure(.http(http.statusCode, reasonPhrase(http.statusCode)))
            } else {
                box.result = .success(data ?? Data())
            }
            done.signal()
        }.resume()
        done.wait()
        return try box.result.get()
    }

    public struct Options: Sendable {
        public var venue: String?
        public var issn: String?
        public var terms: [String] = []
        public var pairs: [String] = []
        public var loose = false
        public var since: Int?
        public var until: Int?
        public var examples = 8
        public var json = false
        /// The plugin folder (holding `venues/`); nil finds it (see `VenueTopicScanRoot`).
        public var root: String?
        /// The query date printed as `queried`; nil is today's local date.
        public var today: String?
        /// The cap on records fetched per term (the script's MAX_RECORDS).
        public var maxRecords = VenueTopicScan.maxRecords
        public init() {}
    }

    struct Stop: Error { let status: Int32; let message: String }
    struct QueryFailure: Error { let message: String }

    static func localToday() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    /// `re.match(r"^[0-9]{4}-[0-9]{3}[0-9X]$", s)`: `$` also matches before one final newline.
    static func isISSN(_ s: String) -> Bool {
        var body = Array(s.unicodeScalars)
        if body.last == "\n" { body.removeLast() }
        guard body.count == 9, body[4] == "-" else { return false }
        for (n, c) in body.enumerated() where n != 4 {
            let digit = ("0"..."9").contains(c)
            if !(digit || (n == 8 && c == "X")) { return false }
        }
        return true
    }

    // MARK: venue record

    static func issnFromVenue(_ venueId: String, root: String) throws -> ([String], JSONValue) {
        let path = PyPath.join(root, "venues", venueId + ".yaml")
        guard FileManager.default.fileExists(atPath: path) else {
            throw Stop(status: 1, message: "找不到 venue 記錄 \(path)（先用 add-venue 收錄，或改用 --issn）")
        }
        let rec: JSONValue
        do { rec = try YAMLLoader.load(path: path) } catch let stop as CommandStop {
            throw Stop(status: stop.status, message: stop.message)
        }
        guard rec.isObject else { throw Stop(status: 1, message: "\(path): the record is not a mapping") }
        let ident = VenueTopicScanPy.truthy(rec["identity"]) ? rec["identity"]! : .object([])
        var cands: [String] = []
        let ext = VenueTopicScanPy.truthy(ident["external_ids"]) ? ident["external_ids"]! : .object([])
        if let oa = ext["openalex"]?.stringValue, oa.hasPrefix("issn:") {
            cands.append(String(oa.dropFirst(5)))
        }
        if let issn = ident["issn"], issn.isObject {
            for k in ["print", "electronic"] {
                if let v = issn[k]?.stringValue { cands.append(v) }
            }
        }
        cands = cands.filter(isISSN)
        if cands.isEmpty {
            throw Stop(status: 1, message: "\(venueId) 的記錄裡沒有可用的 ISSN（external_ids.openalex / identity.issn）；改用 --issn")
        }
        var seen = Set<String>()
        let unique = cands.filter { seen.insert($0).inserted }
        return (unique, ident["name"] ?? .string(venueId))
    }

    // MARK: OpenAlex

    struct Client {
        let fetch: Fetch
        let sleep: (Double) -> Void
        let mailto: String?

        func get(_ path: String, _ params: [(String, String)]) throws -> JSONValue {
            var params = params
            if let mailto, !mailto.isEmpty { params.append(("mailto", mailto)) }
            let url = "\(VenueTopicScan.api)/\(path)?" + urlencode(params)
            for attempt in 0..<4 {
                do {
                    let data = try fetch(url)
                    let value: JSONValue
                    do { value = try JSONValue.parse(data) } catch {
                        throw QueryFailure(message: "OpenAlex 回應不是 JSON（\(error)）")
                    }
                    guard value.isObject else { throw QueryFailure(message: "OpenAlex 回應不是 JSON 物件") }
                    return value
                } catch FetchError.http(let code, _) where [429, 500, 502, 503, 504].contains(code) && attempt < 3 {
                    sleep(Double((1 << attempt) * 2))
                }
            }
            fatalError("unreachable: the fourth attempt returns or throws")
        }
    }

    static func resolveSource(_ cands: [String], client: Client) throws -> (String, [JSONValue]) {
        for issn in cands {
            let d = try client.get("sources", [("filter", "issn:\(issn)"), ("per_page", "5")])
            if let srcs = d["results"]?.arrayValue, !srcs.isEmpty {
                return (issn, srcs.map { s in
                    VenueTopicScanPy.truthy(s["display_name"]) ? s["display_name"]! : .string("?")
                })
            }
        }
        throw Stop(status: 1, message: "✗ OpenAlex 找不到 ISSN \(cands.joined(separator: "、")) 對應的期刊——不是「零篇」，是查不到期刊。檢查 ISSN 或改用另一個。")
    }

    static func scan(issn: String, term: String, since: Int?, until: Int?, loose: Bool, cap: Int,
                     client: Client) throws -> (JSONValue, [JSONValue]) {
        let q = (loose || !term.unicodeScalars.contains(" ")) ? term : "\"\(term)\""
        var flt = ["primary_location.source.issn:\(issn)", "title.search:\(q)"]
        let s = since.flatMap { $0 == 0 ? nil : $0 }, u = until.flatMap { $0 == 0 ? nil : $0 }
        if s != nil || u != nil {
            flt.append("publication_year:\(s.map(String.init) ?? "")-\(u.map(String.init) ?? "")")
        }
        var cursor: String? = "*"
        var works: [JSONValue] = []
        var total: JSONValue?
        while let c = cursor, !c.isEmpty, works.count < cap {
            let d = try client.get("works", [("filter", flt.joined(separator: ",")), ("per_page", "200"),
                                             ("sort", "publication_year:desc"), ("cursor", c)])
            if total == nil {
                let count = d["meta"]?["count"]
                guard let n = count?.intValue else {
                    throw QueryFailure(message: "OpenAlex 回應缺少 meta.count（term \(VenueTopicScanPy.repr(term))）——無法得知總篇數，不當成 0")
                }
                total = .int(n)
            }
            let results = d["results"]?.arrayValue ?? []
            works += results
            switch d["meta"]?["next_cursor"] {
            case let .string(next)?: cursor = next
            case let .int(n)? where n != 0: cursor = String(n)
            default: cursor = nil
            }
            if results.isEmpty { break }
        }
        return (total ?? .int(0), works)
    }

    static func summarize(term: String, total: JSONValue, works: [JSONValue], pairs: [(String, VenueTopicScanRegex)],
                          examples n: Int) -> JSONValue {
        var decades: [Int: Int] = [:]
        for w in works {
            let year = VenueTopicScanPy.truthy(w["publication_year"]) ? (w["publication_year"]?.intValue ?? 0) : 0
            decades[VenueTopicScanPy.floorDiv(year, 10) * 10, default: 0] += 1
        }
        let byDecade: [(String, JSONValue)] = decades.keys.sorted().filter { $0 != 0 }.map { ("\($0)s", .int(decades[$0]!)) }
        let totalCount = total.intValue ?? 0
        var pairReport: [(String, JSONValue)] = []
        for (p, rx) in pairs {
            let hits = works.filter { rx.search($0["title"]?.stringValue ?? "") }.count
            pairReport.append((p, .object([("with", .int(hits)), ("of", .int(works.count))])))
        }
        let chosen = n >= 0 ? Array(works.prefix(n)) : Array(works.dropLast(-n))
        let exampleList: [JSONValue] = chosen.map { w in
            let authors = (w["authorships"]?.arrayValue ?? []).prefix(3).map { a -> JSONValue in
                let name = a["author"]?["display_name"]
                return VenueTopicScanPy.truthy(name) ? name! : .string("?")
            }
            return .object([("year", w["publication_year"] ?? .null), ("title", w["title"] ?? .null),
                            ("authors", .array(authors)), ("doi", w["doi"] ?? .null)])
        }
        return .object([("term", .string(term)), ("count", total), ("retrieved", .int(works.count)),
                        ("by_decade", .object(byDecade)), ("by_decade_truncated", .bool(works.count < totalCount)),
                        ("pairs", .object(pairReport)), ("examples", .array(exampleList))])
    }

    // MARK: command

    /// Run the command; stdout and stderr are returned, not printed.
    public static func run(_ o: Options, environment: [String: String] = ProcessInfo.processInfo.environment,
                           fetch: @escaping Fetch = liveFetch, sleep: @escaping (Double) -> Void = { Thread.sleep(forTimeInterval: $0) })
        -> CommandResult {
        var result = CommandResult()
        do {
            for t in o.terms where t.unicodeScalars.contains(where: { $0 == "," || $0 == "\"" || $0 == "|" }) {
                throw Stop(status: 1, message: "✗ term 不可含逗號、雙引號或 |：\(VenueTopicScanPy.repr(t))（會弄壞 OpenAlex 的 filter）")
            }
            // A repeated --pair is one key of Python's dict: keep the first.
            var pairs: [(String, VenueTopicScanRegex)] = []
            for p in o.pairs {
                do { _ = try VenueTopicScanRegex(python: p, ignoreCase: false) } catch {
                    throw Stop(status: 1, message: "✗ --pair 不是合法的正則表達式：\(VenueTopicScanPy.repr(p))（\(error)）")
                }
                if !pairs.contains(where: { $0.0 == p }) {
                    pairs.append((p, try VenueTopicScanRegex(python: p, ignoreCase: true)))
                }
            }
            let cands: [String], name: JSONValue
            if let venue = o.venue {
                (cands, name) = try issnFromVenue(venue, root: o.root ?? VenueTopicScanRoot.find(environment: environment))
            } else {
                let issn = o.issn ?? ""
                guard isISSN(issn) else { throw Stop(status: 1, message: "✗ ISSN 形狀不對：\(VenueTopicScanPy.repr(issn))") }
                (cands, name) = ([issn], .string(issn))
            }
            let client = Client(fetch: fetch, sleep: sleep, mailto: environment["OPENALEX_MAILTO"])
            let issn: String, oaNames: [JSONValue]
            var results: [JSONValue] = []
            do {
                (issn, oaNames) = try resolveSource(cands, client: client)
                for term in o.terms {
                    let (total, works) = try scan(issn: issn, term: term, since: o.since, until: o.until, loose: o.loose,
                                                  cap: o.maxRecords, client: client)
                    results.append(summarize(term: term, total: total, works: works, pairs: pairs, examples: o.examples))
                }
            } catch let e as FetchError {
                throw Stop(status: 1, message: "✗ OpenAlex 查詢失敗：\(e)")
            } catch let e as QueryFailure {
                throw Stop(status: 1, message: "✗ OpenAlex 查詢失敗：\(e.message)")
            }
            let queried = o.today ?? localToday()
            let mode = o.loose ? "各字都出現即算" : "以片語比對"
            let report: JSONValue = .object([
                ("venue", name), ("issn", .string(issn)), ("openalex_source", .array(oaNames)), ("queried", .string(queried)),
                ("since", o.since.map { .int($0) } ?? .null), ("until", o.until.map { .int($0) } ?? .null),
                ("phrase", .bool(!o.loose)), ("results", .array(results)),
                ("caveats", .array(["只掃標題", "同義詞需自行另下 term", "只算 primary_location 是本刊的論文；OpenAlex 期刊歸屬偶有錯置",
                                    "多字詞" + mode].map { .string($0) })),
            ])
            if o.json {
                result.stdout = report.dumps(indent: 2) + "\n"
                return result
            }
            result.stdout = textReport(report, name: name, issn: issn, oaNames: oaNames, o: o, queried: queried)
        } catch let stop as Stop {
            result.stderr = stop.message + "\n"
            result.status = stop.status
        } catch let stop as CommandStop {
            result.stderr = stop.message + "\n"
            result.status = stop.status
        } catch {
            result.stderr = "\(error)\n"
            result.status = 1
        }
        return result
    }

    static func textReport(_ report: JSONValue, name: JSONValue, issn: String, oaNames: [JSONValue], o: Options,
                           queried: String) -> String {
        let s = o.since.flatMap { $0 == 0 ? nil : $0 }, u = o.until.flatMap { $0 == 0 ? nil : $0 }
        let span = (s != nil || u != nil) ? "\(s.map(String.init) ?? "…")–\(u.map(String.init) ?? "…")" : "全部年份"
        let mode = o.loose ? "寬鬆計法（多字詞各字出現即算）" : "片語計法"
        var out = "\(VenueTopicScanPy.str(name))（ISSN \(issn)；OpenAlex：\(oaNames.map(VenueTopicScanPy.str).joined(separator: "、"))；"
            + "\(span)；\(mode)；查詢日 \(queried)）\n"
        for r in report["results"]?.arrayValue ?? [] {
            let term = r["term"]?.stringValue ?? ""
            let each = o.loose && term.unicodeScalars.contains(" ") ? "（各字）" : ""
            out += "\n■ 標題含「\(term)」\(each)：\(VenueTopicScanPy.str(r["count"])) 篇\n"
            if let decades = r["by_decade"]?.objectValue, !decades.isEmpty {
                let note = r["by_decade_truncated"] == .bool(true) ? "（只算抓到的最近 \(VenueTopicScanPy.str(r["retrieved"])) 筆）" : ""
                out += "  依年代：" + decades.map { "\($0.0) \(VenueTopicScanPy.str($0.1))" }.joined(separator: "、") + note + "\n"
            }
            for (p, c) in r["pairs"]?.objectValue ?? [] {
                out += "  其中標題也符合 /\(p)/：\(VenueTopicScanPy.str(c["with"]))/\(VenueTopicScanPy.str(c["of"]))\n"
            }
            for e in r["examples"]?.arrayValue ?? [] {
                let authors = (e["authors"]?.arrayValue ?? []).map(VenueTopicScanPy.str).joined(separator: ", ")
                out += "  \(VenueTopicScanPy.str(e["year"])) | \(VenueTopicScanPy.str(e["title"])) | \(authors)\n"
            }
        }
        out += "\n限制：只掃標題；\(mode)，與另一種計法的數字不可混用；同義詞要另下 term；"
            + "只算 primary_location 是本刊的論文，OpenAlex 的期刊歸屬偶有錯置。\n"
        return out
    }
}

