import Foundation

/// Estimate submission-to-acceptance times from the Received / Accepted / Published dates of published articles,
/// for journals that publish no official figure: the Swift port of `scripts/sample_review_times.py` (#42).
///
/// This is an own sample, not an official statistic: only articles that were published, sampled by publication
/// date. Network requests, safari-browser, sleeping and the clock go through `Environment`, so they can be replaced.
public enum SampleReviewTimes {
    public static let presets = ["frontiers", "plos", "europepmc", "mdpi-safari"]
    public static let userAgent = "Mozilla/5.0 (research-notes)"
    static let epmc = "https://www.ebi.ac.uk/europepmc/webservices/rest"
    static let lock = ["--url", "https://www.mdpi.com/"]

    struct CurlPreset {
        let url: String
        let received: Pattern
        let accepted: Pattern
        let published: Pattern?
        let format: String
    }

    /// Python's `\w` (letters, numbers and `_`); ICU's `\w` also takes marks.
    static let word = "[\\p{L}\\p{N}_]"

    static let curlPresets: [String: CurlPreset] = [
        "frontiers": CurlPreset(
            url: "https://www.frontiersin.org/{journal_path}/articles/{doi}/full",
            received: Pattern("<p class=\"h5\">Received</p><p>(\\d{1,2} \(word)+ \\d{4})</p>"),
            accepted: Pattern("<p class=\"h5\">Accepted</p><p>(\\d{1,2} \(word)+ \\d{4})</p>"),
            published: Pattern("<p class=\"h5\">Published</p><p>(\\d{1,2} \(word)+ \\d{4})</p>"),
            format: "%d %B %Y"),
        "plos": CurlPreset(
            url: "https://journals.plos.org/plosone/article?id={doi}",
            received: Pattern("Received: </strong>([A-Za-z]+ \\d{1,2}, \\d{4})"),
            accepted: Pattern("Accepted: </strong>([A-Za-z]+ \\d{1,2}, \\d{4})"),
            published: nil,
            format: "%B %d, %Y"),
    ]

    static let epmcHistory = Pattern("(?s)Received (\\d{4} \(word){3} \\d{1,2}).*?Accepted (\\d{4} \(word){3} \\d{1,2})")

    /// The page script that reads the three dates on an MDPI article page (the script's JS_EXTRACT, verbatim).
    public static let jsExtract = #"var t=document.body.innerText;function g(k){var m=t.match(new RegExp(k+':\\s*\\n(\\d{1,2} \\w+ \\d{4})'));"#
        + #"return m?m[1]:''};return g('Received')+'|'+g('Accepted')+'|'+g('Published')"#

    static let caveats = ["自行抽樣估計，不是官方統計", "只含最後被刊出的稿件，看不到被拒稿",
                          "樣本是某段期間刊出的文章，不是某段期間投稿的稿件", "Received 是否等於首次投稿日需看出版社說明"]

    // MARK: environment

    /// What the command does to the world, replaceable in tests.
    public struct Environment: Sendable {
        /// `urlopen(Request(url, headers=UA), timeout=60).read()`: the body, or an error for a failed request.
        public var fetch: @Sendable (String) throws -> Data
        /// `subprocess.run(argv, capture_output=True, text=True, timeout=...)`: status, stdout, stderr (decoded,
        /// newlines translated). Throws where Python raises (program missing, timeout, undecodable output).
        public var run: @Sendable ([String], Double) throws -> (Int32, String, String)
        /// Sleep for a number of seconds already checked as `time.sleep` checks them.
        public var sleep: @Sendable (Double) -> Void
        /// `time.strftime("%Y-%m-%d")`.
        public var today: @Sendable () -> String
        /// `random.random()` (unseeded; it only spaces out the Safari page loads).
        public var uniform: @Sendable () -> Double
        /// Where stderr lines go as they happen; nil keeps them in the result.
        public var progress: (@Sendable (String) -> Void)?

        public init(fetch: @escaping @Sendable (String) throws -> Data,
                    run: @escaping @Sendable ([String], Double) throws -> (Int32, String, String),
                    sleep: @escaping @Sendable (Double) -> Void,
                    today: @escaping @Sendable () -> String,
                    uniform: @escaping @Sendable () -> Double,
                    progress: (@Sendable (String) -> Void)? = nil) {
            self.fetch = fetch
            self.run = run
            self.sleep = sleep
            self.today = today
            self.uniform = uniform
            self.progress = progress
        }

        /// The real network, safari-browser, clock and sleep.
        public static var live: Environment {
            Environment(fetch: SampleReviewTimesLive.fetch, run: SampleReviewTimesLive.run,
                        sleep: { Thread.sleep(forTimeInterval: $0) }, today: SampleReviewTimesLive.today,
                        uniform: { Double.random(in: 0..<1) })
        }
    }

    // MARK: options

    /// The command line, as strings: the values are read and checked as argparse does.
    public struct Options: Sendable {
        public var issn: String?
        public var preset: String?
        public var year: String?
        public var fromDate: String?
        public var untilDate: String?
        public var n: String?
        public var seed: String?
        public var journalPath: String?
        public var delay: String?
        public var out: String?
        /// Values of an option given more than once, before the last (which is in its field): argparse checks every
        /// one of them as it reads it, then keeps the last. Pairs of option name without `--` and value.
        public var earlier: [(option: String, value: String)] = []
        public init() {}
    }

    struct Parsed {
        var issn: String
        var preset: String
        var year: SampleReviewTimesInt?
        var fromDate: String?
        var untilDate: String?
        var n: Int
        var seed: SampleReviewTimesInt
        var journalPath: String?
        var delay: Double
        var out: String?
    }

    /// A usage error: argparse's message, exit status 2.
    struct Usage: Error { let message: String }

    static let negativeNumber = Pattern("^-\\d+$|^-\\d*\\.\\d+$")

    /// argparse takes a value that starts with `-` only when it looks like a negative number or has a space.
    static func value(_ v: String?, _ name: String) throws -> String? {
        guard let v else { return nil }
        if SampleReviewTimesText.hasPrefix(v, "-"), v.unicodeScalars.count > 1, !negativeNumber.search(v), !v.contains(" ") {
            throw Usage(message: "argument --\(name): expected one argument")
        }
        return v
    }

    static func parse(_ o: Options) throws -> Parsed {
        for (option, raw) in o.earlier {
            var single = Options()
            switch option {
            case "issn": single.issn = raw
            case "preset": single.preset = raw
            case "year": single.year = raw
            case "from-date": single.fromDate = raw
            case "until-date": single.untilDate = raw
            case "n": single.n = raw
            case "seed": single.seed = raw
            case "journal-path": single.journalPath = raw
            case "delay": single.delay = raw
            case "out": single.out = raw
            default: continue
            }
            single.issn = single.issn ?? "x"
            single.preset = single.preset ?? presets[0]
            _ = try parse(single)
        }
        let issn = try value(o.issn, "issn")
        let preset = try value(o.preset, "preset")
        if let preset, !presets.contains(preset) {
            throw Usage(message: "argument --preset: invalid choice: \(SampleReviewTimesText.repr(preset)) "
                + "(choose from \(presets.joined(separator: ", ")))")
        }
        func int(_ raw: String?, _ name: String) throws -> SampleReviewTimesInt? {
            guard let raw = try value(raw, name) else { return nil }
            guard let v = SampleReviewTimesInt(raw) else {
                throw Usage(message: "argument --\(name): invalid int value: \(SampleReviewTimesText.repr(raw))")
            }
            return v
        }
        let year = try int(o.year, "year")
        let fromDate = try value(o.fromDate, "from-date")
        let untilDate = try value(o.untilDate, "until-date")
        let n = try int(o.n, "n")
        let seed = try int(o.seed, "seed")
        let journalPath = try value(o.journalPath, "journal-path")
        var delay = 1.2
        if let raw = try value(o.delay, "delay") {
            guard let d = sampleReviewTimesFloat(raw) else {
                throw Usage(message: "argument --delay: invalid float value: \(SampleReviewTimesText.repr(raw))")
            }
            delay = d
        }
        let out = try value(o.out, "out")
        let missing = [("--issn", issn), ("--preset", preset)].filter { $0.1 == nil }.map(\.0)
        guard let issn, let preset else {
            throw Usage(message: "the following arguments are required: " + missing.joined(separator: ", "))
        }
        return Parsed(issn: issn, preset: preset, year: year, fromDate: fromDate, untilDate: untilDate,
                      n: n?.clamped ?? 200, seed: seed ?? SampleReviewTimesInt("20261013")!, journalPath: journalPath,
                      delay: delay, out: out)
    }

    // MARK: run

    /// An exception the script does not catch: a traceback and exit status 1.
    struct Crash: Error { let message: String }

    /// Run the command; stdout and stderr are returned, not printed (stderr lines go to `progress` when it is set).
    public static func run(_ o: Options, environment env: Environment = .live) -> CommandResult {
        let job = Job(env: env)
        do {
            let a: Parsed
            do {
                a = try parse(o)
            } catch let usage as Usage {
                job.result.stderr += "sample-review-times: error: \(usage.message)\n"
                job.result.status = 2
                return job.result
            }
            job.result.stdout = try job.main(a)
        } catch let stop as CommandStop {
            job.say(stop.message)
            job.result.status = stop.status
        } catch let crash as Crash {
            job.say(crash.message)
            job.result.status = 1
        } catch {
            job.say("\(error)")
            job.result.status = 1
        }
        return job.result
    }

    /// One article read: the script's row.
    struct Row {
        let id: JSONValue
        let subToAcc: Int
        let accToPub: Int
        let received: String

        var json: JSONValue {
            .object([("id", id), ("sub_to_acc", .int(subToAcc)), ("acc_to_pub", .int(accToPub)), ("received", .string(received))])
        }
    }

    /// One Crossref sample item.
    struct CrossrefItem {
        let doi: JSONValue
        let pub: SampleReviewTimesDate
        let landing: JSONValue?
    }

    /// A failure inside the per-article `try` (any `Exception`).
    struct ArticleFailure: Error {}

    final class Job: @unchecked Sendable {
        let env: Environment
        var result = CommandResult()
        init(env: Environment) { self.env = env }

        func say(_ line: String) {
            if let progress = env.progress { progress(line) } else { result.stderr += line + "\n" }
        }

        /// `time.sleep(seconds)`; throws what time.sleep raises.
        func sleep(_ seconds: Double) throws {
            if let error = sampleReviewTimesSleepError(seconds) { throw Crash(message: error) }
            env.sleep(seconds)
        }

        /// The script's `get`: three tries, sleeping 5 and 10 and 15 seconds after a failure; nil when all fail.
        func get(_ url: String) throws -> String? {
            for a in 0..<3 {
                do {
                    return SampleReviewTimesText.decodeIgnoring(try env.fetch(url))
                } catch {
                    try sleep(Double(5 * (a + 1)))
                }
            }
            return nil
        }

        func main(_ a: Parsed) throws -> String {
            let year = a.year.flatMap { $0.isZero ? nil : $0.text }
            let d0 = nonEmpty(a.fromDate) ?? year.map { "\($0)-01-01" }
            let d1 = nonEmpty(a.untilDate) ?? year.map { "\($0)-12-31" }
            guard let d0, let d1 else { throw CommandStop(1, "✗ 要給 --year，或 --from-date 與 --until-date") }

            var rows: [Row] = []
            var failed: [JSONValue] = []
            var totalPool: Int?
            if a.preset == "europepmc" {
                let (sample, pool) = try epmcSample(issn: a.issn, d0: d0, d1: d1, n: a.n, seedWords: a.seed.magnitudeWords)
                totalPool = pool
                say("pool \(pool), sampled \(sample.count)")
                for (k, x) in sample.enumerated().map({ ($0.offset + 1, $0.element) }) {
                    let pmcid = x["pmcid"]!
                    let h = try get("\(epmc)/\(sampleReviewTimesStr(pmcid))/fullTextXML")
                    try sleep(0.4)
                    if let row = epmcRow(x, pmcid: pmcid, page: h) { rows.append(row) } else { failed.append(pmcid) }
                    if k % 50 == 0 { say(String(k)) }
                }
            } else {
                let sample = try crossrefSample(issn: a.issn, d0: d0, d1: d1, n: a.n)
                say("sampled \(sample.count)")
                var opened = false
                var consecutiveFail = 0
                for (k, x) in sample.enumerated().map({ ($0.offset + 1, $0.element) }) {
                    do {
                        rows.append(try article(x, a, opened: &opened))
                        consecutiveFail = 0
                    } catch {
                        // the script's `except Exception`: every error inside counts the article as failed
                        failed.append(x.doi)
                        consecutiveFail += 1
                        if consecutiveFail >= 8 {
                            say("✗ 連續 8 篇失敗，中止（檢查頁面格式或是否被擋）")
                            break
                        }
                    }
                    if k % 25 == 0 { say(String(k)) }
                }
                if a.preset == "mdpi-safari", opened {
                    _ = try sf(["close"] + lock)
                }
            }

            guard !rows.isEmpty else {
                throw CommandStop(1, "✗ 一篇也解析不出來：檢查網址或日期樣式、出版社是否擋掉 curl（回 403 就改用 safari-browser）")
            }
            return try report(a, d0: d0, d1: d1, rows: rows, failed: failed, totalPool: totalPool)
        }

        func nonEmpty(_ s: String?) -> String? { s.flatMap { $0.isEmpty ? nil : $0 } }

        // MARK: one article

        func article(_ x: CrossrefItem, _ a: Parsed, opened: inout Bool) throws -> Row {
            let r: SampleReviewTimesDate, acc: SampleReviewTimesDate, p: SampleReviewTimesDate
            if a.preset == "mdpi-safari" {
                guard let landing = SampleReviewTimes.safeLanding(x.landing) else { throw ArticleFailure() }
                if !opened {
                    do { _ = try sf(["open", landing, "--new-window"]) } catch { throw ArticleFailure() }
                    opened = true
                    try sleep(4)
                }
                guard let t = try safariDates(landing) else { throw ArticleFailure() }
                (r, acc, p) = (t[0], t[1], t[2])
                try sleep(SampleReviewTimes.humanDelay(env.uniform()))
            } else {
                let preset = curlPresets[a.preset]!
                guard case let .string(doi) = x.doi else { throw ArticleFailure() }
                let url = preset.url.replacingOccurrences(of: "{journal_path}", with: a.journalPath ?? "", options: .literal)
                    .replacingOccurrences(of: "{doi}", with: doi, options: .literal)
                let h = try get(url)
                do { try sleep(a.delay) } catch { throw ArticleFailure() }
                guard let h,
                      let rText = preset.received.firstMatch(h)?.groups[0],
                      let rDate = SampleReviewTimesDate.strptime(rText, preset.format),
                      let aText = preset.accepted.firstMatch(h)?.groups[0],
                      let aDate = SampleReviewTimesDate.strptime(aText, preset.format) else { throw ArticleFailure() }
                r = rDate
                acc = aDate
                if let published = preset.published {
                    guard let pText = published.firstMatch(h)?.groups[0],
                          let pDate = SampleReviewTimesDate.strptime(pText, preset.format) else { throw ArticleFailure() }
                    p = pDate
                } else {
                    p = x.pub
                }
            }
            return Row(id: x.doi, subToAcc: acc.days(since: r), accToPub: p.days(since: acc), received: r.iso)
        }

        func epmcRow(_ x: JSONValue, pmcid: JSONValue, page h: String?) -> Row? {
            guard let h, let m = epmcHistory.firstMatch(h), let rText = m.groups[0], let aText = m.groups[1],
                  let r = SampleReviewTimesDate.strptime(rText, "%Y %b %d"),
                  let acc = SampleReviewTimesDate.strptime(aText, "%Y %b %d"),
                  case let .string(published)? = x["firstPublicationDate"],
                  let p = SampleReviewTimesDate.strptime(published, "%Y-%m-%d") else { return nil }
            return Row(id: pmcid, subToAcc: acc.days(since: r), accToPub: p.days(since: acc), received: r.iso)
        }

        // MARK: Safari

        /// `sf(*args)`: run safari-browser; stdout and stderr stripped.
        func sf(_ args: [String], timeout: Double = 60) throws -> (Int32, String, String) {
            let (rc, out, err) = try env.run(["safari-browser"] + args, timeout)
            return (rc, SampleReviewTimesText.strip(out), SampleReviewTimesText.strip(err))
        }

        /// Load the page in the window opened for MDPI and read its three dates; nil when they cannot be read.
        /// Throws ArticleFailure where the script raises inside its `try`.
        func safariDates(_ url: String) throws -> [SampleReviewTimesDate]? {
            do {
                _ = try sf(["js", "location.href=" + JSONValue.string(url).dumps()] + lock)
                let path = SampleReviewTimes.landingPath(url)
                var ready = false
                for _ in 0..<25 {
                    try sleep(1)
                    let (rc, out, _) = try sf(["js", "return document.readyState+'|'+location.pathname"] + lock)
                    if rc == 0, SampleReviewTimesText.hasPrefix(out, "complete"), SampleReviewTimesText.hasSuffix(out, path) {
                        ready = true
                        break
                    }
                }
                guard ready else { return nil }
                let (rc, out, _) = try sf(["js", jsExtract] + lock)
                let parts = rc == 0 ? SampleReviewTimesText.split(out, on: "|") : []
                guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty }) else { return nil }
                return try parts.map {
                    guard let d = SampleReviewTimesDate.strptime($0, "%d %B %Y") else { throw ArticleFailure() }
                    return d
                }
            } catch is ArticleFailure {
                throw ArticleFailure()
            } catch {
                throw ArticleFailure()
            }
        }

        // MARK: sampling

        func crossrefSample(issn: String, d0: String, d1: String, n: Int) throws -> [CrossrefItem] {
            var items: [JSONValue] = []
            let requests = Swift.max(1, n >= 0 ? n / 100 + (n % 100 != 0 ? 1 : 0) : -((-n) / 100))
            for _ in 0..<requests {
                let q = urlencode([("filter", "from-pub-date:\(d0),until-pub-date:\(d1),type:journal-article"),
                                   ("sample", "100"), ("select", "DOI,issued,resource")])
                if let j = try get("https://api.crossref.org/journals/\(issn)/works?\(q)"), !j.isEmpty {
                    let parsed = try loads(j)
                    items += try iterate(try item(try item(parsed, "message"), "items"))
                }
                try sleep(2)
            }
            var seen = Set<String>()
            var out: [CrossrefItem] = []
            for i in items {
                let doi = try item(i, "DOI")
                let key = try hashKey(doi)
                if seen.contains(key) { continue }
                seen.insert(key)
                let parts = try item(try item(try item(i, "issued"), "date-parts"), 0)
                guard case var .array(dp) = parts else {
                    throw Crash(message: "TypeError: can only concatenate \(sampleReviewTimesType(parts)) (not \"list\") to \(sampleReviewTimesType(parts))")
                }
                dp += [.int(1), .int(1)]
                let ymd = try dp.prefix(3).map { v -> Int in
                    switch v {
                    case let .int(i): return i
                    case let .bool(b): return b ? 1 : 0
                    default: throw Crash(message: "TypeError: '\(sampleReviewTimesType(v))' object cannot be interpreted as an integer")
                    }
                }
                guard ymd.count == 3 else { throw Crash(message: "IndexError: list index out of range") }
                guard let pub = SampleReviewTimesDate(year: ymd[0], month: ymd[1], day: ymd[2]) else {
                    throw Crash(message: "ValueError: \(sampleReviewTimesDatetimeError(ymd))")
                }
                var landing: JSONValue?
                var resource: JSONValue = .object([])
                if let r = i["resource"], sampleReviewTimesTruthy(r) { resource = r }
                guard resource.isObject else {
                    throw Crash(message: "AttributeError: '\(sampleReviewTimesType(resource))' object has no attribute 'get'")
                }
                let primary = resource["primary"] ?? .object([])
                guard primary.isObject else {
                    throw Crash(message: "AttributeError: '\(sampleReviewTimesType(primary))' object has no attribute 'get'")
                }
                landing = primary["URL"]
                if landing == .null { landing = nil }
                out.append(CrossrefItem(doi: doi, pub: pub, landing: landing))
            }
            return sampleReviewTimesSlice(out, n)
        }

        func epmcSample(issn: String, d0: String, d1: String, n: Int, seedWords: [UInt32]) throws -> ([JSONValue], Int) {
            let q = "ISSN:\"\(issn)\" AND FIRST_PDATE:[\(d0) TO \(d1)] AND OPEN_ACCESS:y AND HAS_FT:y"
            var cursor: JSONValue = .string("*")
            var all: [JSONValue] = []
            while true {
                let u = "\(epmc)/search?" + urlencode([("query", q), ("format", "json"), ("pageSize", "1000"),
                                                       ("resultType", "lite"), ("cursorMark", sampleReviewTimesStr(cursor))])
                guard let body = try get(u) else {
                    throw Crash(message: "TypeError: the JSON object must be str, bytes or bytearray, not NoneType")
                }
                let r = try loads(body)
                let res = try iterate(try item(try item(r, "resultList"), "result"))
                for x in res {
                    guard x.isObject else { throw Crash(message: "AttributeError: '\(sampleReviewTimesType(x))' object has no attribute 'get'") }
                    if let id = x["pmcid"], sampleReviewTimesTruthy(id) { all.append(x) }
                }
                let next = r["nextCursorMark"]
                guard !res.isEmpty, let next, sampleReviewTimesTruthy(next), !sampleReviewTimesEqual(next, cursor) else { break }
                cursor = next
            }
            var rng = SampleReviewTimesRandom(seedWords: seedWords)
            rng.shuffle(&all)
            return (sampleReviewTimesSlice(all, n), all.count)
        }

        // MARK: report

        func report(_ a: Parsed, d0: String, d1: String, rows: [Row], failed: [JSONValue], totalPool: Int?) throws -> String {
            let s = rows.map(\.subToAcc)
            let ap = rows.map(\.accToPub)
            let received = rows.map(\.received)
            let seedSentinel = "\u{1}seed\u{1}"
            var seed: JSONValue = .null
            if a.preset == "europepmc" {
                if let v = Int(a.seed.text) { seed = .int(v) } else { seed = .string(seedSentinel) }
            }
            let out: [(String, JSONValue)] = [
                ("issn", .string(a.issn)), ("preset", .string(a.preset)), ("published_from", .string(d0)),
                ("published_until", .string(d1)), ("queried", .string(env.today())),
                ("n_sampled", .int(rows.count + failed.count)), ("n_parsed", .int(rows.count)), ("n_failed", .int(failed.count)),
                ("pool_size", totalPool.map { .int($0) } ?? .null), ("seed", seed),
                ("received_range", .array([.string(received.min(by: SampleReviewTimesText.less)!),
                                           .string(received.max(by: SampleReviewTimesText.less)!)])),
                ("sub_to_acceptance_days", .object([
                    ("median", SampleReviewTimes.median(s)), ("q1", .double(SampleReviewTimes.quantile(s, 0.25))),
                    ("q3", .double(SampleReviewTimes.quantile(s, 0.75))), ("p10", .double(SampleReviewTimes.quantile(s, 0.10))),
                    ("p90", .double(SampleReviewTimes.quantile(s, 0.90))), ("min", .int(s.min()!)), ("max", .int(s.max()!)),
                ])),
                ("acceptance_to_publication_days", .object([
                    ("median", SampleReviewTimes.median(ap)), ("q1", .double(SampleReviewTimes.quantile(ap, 0.25))),
                    ("q3", .double(SampleReviewTimes.quantile(ap, 0.75))),
                ])),
                ("caveats", .array(caveats.map { .string($0) })),
            ]
            func text(_ v: JSONValue, indent: Int) -> String {
                v.dumps(indent: indent).replacingOccurrences(of: JSONValue.string(seedSentinel).dumps(), with: a.seed.text)
            }
            if !failed.isEmpty { say("⚠ \(failed.count) 篇解析失敗（見輸出檔 failed）") }
            if let path = a.out {
                let full = JSONValue.object(out + [("rows", .array(rows.map(\.json))), ("failed", .array(failed))])
                try SampleReviewTimes.write(text(full, indent: 1), to: path)
            }
            return text(.object(out), indent: 1) + "\n"
        }

        // MARK: Python value helpers

        func loads(_ text: String) throws -> JSONValue {
            do { return try JSONValue.parse(Data(text.utf8)) } catch {
                throw Crash(message: "JSONDecodeError: \(error)")
            }
        }

        /// `value[key]` as Python indexes a parsed JSON value; a crash where Python raises.
        func item(_ value: JSONValue, _ key: String) throws -> JSONValue {
            guard value.isObject else {
                throw Crash(message: "TypeError: \(sampleReviewTimesType(value) == "list" ? "list indices must be integers or slices, not str" : "'\(sampleReviewTimesType(value))' object is not subscriptable")")
            }
            guard let v = value[key] else { throw Crash(message: "KeyError: '\(key)'") }
            return v
        }

        func item(_ value: JSONValue, _ index: Int) throws -> JSONValue {
            guard case let .array(list) = value else {
                throw Crash(message: value.isObject ? "KeyError: \(index)" : "TypeError: '\(sampleReviewTimesType(value))' object is not subscriptable")
            }
            guard index < list.count else { throw Crash(message: "IndexError: list index out of range") }
            return list[index]
        }

        /// `list += value` / `for x in value`: the elements Python iterates over.
        func iterate(_ value: JSONValue) throws -> [JSONValue] {
            switch value {
            case let .array(list): return list
            case let .object(pairs): return pairs.map { .string($0.0) }
            case let .string(s): return s.unicodeScalars.map { .string(String($0)) }
            default: throw Crash(message: "TypeError: '\(sampleReviewTimesType(value))' object is not iterable")
            }
        }

        func hashKey(_ v: JSONValue) throws -> String {
            switch v {
            case .array, .object: throw Crash(message: "TypeError: unhashable type: '\(sampleReviewTimesType(v))'")
            case let .string(s): return "s" + s
            case let .bool(b): return "n" + (b ? "1" : "0")
            case let .int(i): return "n" + String(i)
            case let .double(d): return d == d.rounded() && abs(d) < 1e18 ? "n" + String(Int(d)) : "d" + Py.repr(d)
            case .null: return "None"
            }
        }
    }

    // MARK: pure helpers

    /// `statistics.median` of ints: an int for an odd count, a float for an even one.
    public static func median(_ values: [Int]) -> JSONValue {
        let v = values.sorted()
        let n = v.count
        if n % 2 == 1 { return .int(v[n / 2]) }
        return .double(Double(v[n / 2 - 1] + v[n / 2]) / 2)
    }

    /// The script's own `quantile(v, p)`: linear interpolation between order statistics; always a float.
    public static func quantile(_ values: [Int], _ p: Double) -> Double {
        let v = values.sorted()
        let k = Double(v.count - 1) * p
        let f = Int(k)
        let c = Swift.min(f + 1, v.count - 1)
        return Double(v[f]) + Double(v[c] - v[f]) * (k - Double(f))
    }

    /// `safe_landing`: the URL when it is `https://` + `mdpi.com` or `www.mdpi.com` + `/` + only the characters
    /// `A-Za-z0-9._~/-`; nil for anything else (the script raises ValueError and counts the article as failed).
    public static func safeLanding(_ url: JSONValue?) -> String? {
        guard case let .string(s)? = url else { return nil }
        let rest: Substring
        if s.hasPrefix("https://www.mdpi.com/") {
            rest = s.dropFirst("https://www.mdpi.com/".count)
        } else if s.hasPrefix("https://mdpi.com/") {
            rest = s.dropFirst("https://mdpi.com/".count)
        } else {
            return nil
        }
        guard s.unicodeScalars.allSatisfy(\.isASCII) else { return nil }
        let allowed = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._~/-".unicodeScalars)
        return rest.unicodeScalars.allSatisfy(allowed.contains) ? s : nil
    }

    /// `urlparse(url).path` of a URL that passed `safeLanding`.
    static func landingPath(_ url: String) -> String {
        let afterScheme = url.dropFirst("https://".count)
        return afterScheme.firstIndex(of: "/").map { String(afterScheme[$0...]) } ?? ""
    }

    /// The pause between two MDPI pages: `min(15, max(2.0, 3 + tan(pi * (random() - 0.5)) * 0.8))`.
    public static func humanDelay(_ u: Double) -> Double {
        Swift.min(15, Swift.max(2.0, 3 + tan(Double.pi * (u - 0.5)) * 0.8))
    }

    /// `open(path, "w")` and write, as the script does for `--out` (no newline at the end).
    static func write(_ text: String, to path: String) throws {
        guard let file = fopen(path, "w") else {
            let code = errno
            let kind: String
            switch code {
            case ENOENT: kind = "FileNotFoundError"
            case EACCES, EPERM: kind = "PermissionError"
            case EISDIR: kind = "IsADirectoryError"
            case ENOTDIR: kind = "NotADirectoryError"
            default: kind = "OSError"
            }
            throw Crash(message: "\(kind): [Errno \(code)] \(String(cString: strerror(code))): \(SampleReviewTimesText.repr(path))")
        }
        defer { fclose(file) }
        let bytes = Array(text.utf8)
        guard fwrite(bytes, 1, bytes.count, file) == bytes.count else {
            throw Crash(message: "OSError: [Errno \(errno)] \(String(cString: strerror(errno)))")
        }
    }
}

// MARK: Python semantics of parsed JSON values

func sampleReviewTimesSlice<T>(_ list: [T], _ n: Int) -> [T] {
    if n >= 0 { return Array(list.prefix(n)) }
    return Array(list.prefix(Swift.max(0, list.count + n)))
}

func sampleReviewTimesTruthy(_ v: JSONValue) -> Bool {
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

func sampleReviewTimesType(_ v: JSONValue) -> String {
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

/// `str(value)` of a parsed JSON scalar (lists and dicts are written as JSON).
func sampleReviewTimesStr(_ v: JSONValue) -> String {
    switch v {
    case .null: return "None"
    case let .bool(b): return b ? "True" : "False"
    case let .int(i): return String(i)
    case let .double(d): return Py.repr(d)
    case let .string(s): return s
    case .array, .object: return v.dumps()
    }
}

func sampleReviewTimesEqual(_ a: JSONValue, _ b: JSONValue) -> Bool {
    func number(_ v: JSONValue) -> Double? {
        switch v {
        case let .int(i): return Double(i)
        case let .double(d): return d
        case let .bool(b): return b ? 1 : 0
        default: return nil
        }
    }
    if let x = number(a), let y = number(b) { return x == y }
    return a == b
}

/// The message of `datetime(y, m, d)` for values it refuses.
func sampleReviewTimesDatetimeError(_ ymd: [Int]) -> String {
    if !(1...9999).contains(ymd[0]) { return "year \(ymd[0]) is out of range" }
    if !(1...12).contains(ymd[1]) { return "month must be in 1..12" }
    return "day \(ymd[2]) must be in range 1..\(SampleReviewTimesDate.daysIn(ymd[1], ymd[0])) for month \(ymd[1]) in year \(ymd[0])"
}
