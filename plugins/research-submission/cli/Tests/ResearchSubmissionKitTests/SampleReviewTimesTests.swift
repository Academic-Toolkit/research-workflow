import Foundation
import Testing
@testable import ResearchSubmissionKit

/// Tests of `SampleReviewTimes` (the port of scripts/sample_review_times.py, #42). The script has no Python test
/// file; the expected outputs in Fixtures/sample-review-times were produced by the Python script itself (harness
/// with urlopen, subprocess.run, time.sleep, time.strftime and random.random replaced) on trimmed recorded responses.
struct SampleReviewTimesTests {
    static let root = Bundle.module.url(forResource: "Fixtures", withExtension: nil)!
        .appendingPathComponent("sample-review-times")

    // MARK: a recorded scenario

    final class Calls: @unchecked Sendable {
        var lines: [String] = []
        var safari = 0
        var url: String?
    }

    struct Scenario {
        let dir: URL
        let args: [String]
        let writesOut: Bool

        init(_ name: String) throws {
            dir = SampleReviewTimesTests.root.appendingPathComponent(name)
            let spec = try JSONSerialization.jsonObject(with: Data(contentsOf: dir.appendingPathComponent("args.json"))) as! [String: Any]
            args = spec["args"] as! [String]
            writesOut = spec["out"] as! Bool
        }

        func text(_ name: String) throws -> String {
            try String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)
        }

        func options(out: String? = nil) -> SampleReviewTimes.Options {
            var o = SampleReviewTimes.Options()
            var i = 0
            while i < args.count {
                let value = args[i + 1]
                switch args[i] {
                case "--issn": o.issn = value
                case "--preset": o.preset = value
                case "--year": o.year = value
                case "--from-date": o.fromDate = value
                case "--until-date": o.untilDate = value
                case "--n": o.n = value
                case "--seed": o.seed = value
                case "--journal-path": o.journalPath = value
                case "--delay": o.delay = value
                default: Issue.record("unknown option \(args[i])")
                }
                i += 2
            }
            o.out = out
            return o
        }

        /// The fakes of harness.py: recorded responses, a scripted safari-browser, logged sleeps, a fixed day.
        func environment(_ calls: Calls) throws -> SampleReviewTimes.Environment {
            let responses = try JSONSerialization.jsonObject(with: Data(contentsOf: dir.appendingPathComponent("responses.json"))) as! [String: Any]
            let safariFile = dir.appendingPathComponent("safari.json")
            let pages = (try? JSONSerialization.jsonObject(with: Data(contentsOf: safariFile))) as? [String: [String: Any]] ?? [:]
            let dir = self.dir
            struct NoResponse: Error {}
            nonisolated(unsafe) let r = responses, p = pages
            return SampleReviewTimes.Environment(
                fetch: { url in
                    calls.lines.append("GET " + url)
                    guard let name = r[url] as? String else { throw NoResponse() }
                    return try Data(contentsOf: dir.appendingPathComponent(name))
                },
                run: { argv, timeout in
                    calls.safari += 1
                    calls.lines.append("SAFARI " + JSONValue.array(argv.map { .string($0) }).dumps() + " timeout=\(Int(timeout))")
                    let a = Array(argv.dropFirst())
                    guard a[0] == "js" else { return (0, "", "") }
                    if a[1].hasPrefix("location.href=") {
                        calls.url = try JSONValue.parse(Data(a[1].dropFirst("location.href=".count).utf8)).stringValue
                        return (0, "\n", "")
                    }
                    let path = calls.url.map { SampleReviewTimes.landingPath($0) } ?? ""
                    let page = p[path] ?? ["text": "||"]
                    if a[1].hasPrefix("return document.readyState") {
                        if (page["ready"] as? Bool) == false { return (0, "loading|" + path + "\n", "") }
                        return (0, "complete|" + path + "\n", "")
                    }
                    #expect(a[1] == SampleReviewTimes.jsExtract)
                    return (0, " " + (page["text"] as? String ?? "||") + "\n", "")
                },
                sleep: { calls.lines.append(String(format: "SLEEP %.6f", $0)) },
                today: { "2026-12-12" },
                uniform: { 0.5 })
        }
    }

    @Test(arguments: ["frontiers", "plos", "europepmc", "mdpi-safari", "mdpi-refused", "eight-failures"])
    func `Each preset gives what the Python script gives on recorded responses`(_ name: String) throws {
        let scenario = try Scenario(name)
        let calls = Calls()
        let outPath = scenario.writesOut ? FileManager.default.temporaryDirectory
            .appendingPathComponent("srt-\(UUID().uuidString).json").path : nil
        let result = SampleReviewTimes.run(scenario.options(out: outPath), environment: try scenario.environment(calls))
        #expect(result.stdout == (try scenario.text("expected.stdout")))
        #expect(result.stderr == (try scenario.text("expected.stderr")))
        #expect(String(result.status) == (try scenario.text("expected.status")))
        // Not named *.log: the repository ignores those, and the files would never be committed.
        #expect(calls.lines.joined(separator: "\n") + "\n" == (try scenario.text("expected.calls")))
        if let outPath {
            #expect((try String(contentsOfFile: outPath, encoding: .utf8)) == (try scenario.text("expected.out.json")))
            try? FileManager.default.removeItem(atPath: outPath)
        }
    }

    // MARK: mdpi-safari refuses other hosts

    @Test func `mdpi-safari never hands a landing URL of another host to Safari`() throws {
        let scenario = try Scenario("mdpi-refused")
        let calls = Calls()
        let result = SampleReviewTimes.run(scenario.options(), environment: try scenario.environment(calls))
        #expect(calls.safari == 0)
        #expect(result.status == 1)
        #expect(result.stderr.contains("一篇也解析不出來"))
    }

    @Test(arguments: [
        "https://evil.com\\@www.mdpi.com/2071-1050/1/1", "http://www.mdpi.com/a", "https://www.mdpi.com:443/a",
        "https://user@www.mdpi.com/a", "https://www.mdpi.com/a?x=1", "https://www.mdpi.com/a#x", "https://www.mdpi.com/a\n",
        "https://www.mdpi.com.evil.com/a", "https://evil.com/www.mdpi.com/", "https://www.mdpi.com", "https://www.mdpi.com/a b",
        "https://www.mdpi.com/é", "HTTPS://www.mdpi.com/a", "https://WWW.mdpi.com/a",
    ])
    func `Landing URLs outside mdpi.com are refused`(_ url: String) {
        #expect(SampleReviewTimes.safeLanding(.string(url)) == nil)
    }

    @Test func `MDPI landing URLs of the allowed shape pass`() {
        for url in ["https://www.mdpi.com/2071-1050/17/1/101", "https://mdpi.com/", "https://www.mdpi.com/a._~/-Z9"] {
            #expect(SampleReviewTimes.safeLanding(.string(url)) == url)
        }
        #expect(SampleReviewTimes.safeLanding(nil) == nil)
        #expect(SampleReviewTimes.safeLanding(.int(1)) == nil)
    }

    // MARK: seeded draw, dates and statistics against Python

    nonisolated(unsafe) static let reference: [String: Any] = {
        let url = root.appendingPathComponent("python-reference.json")
        return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }()

    @Test func `random.Random(seed).shuffle gives Python's permutation`() throws {
        let cases = Self.reference["shuffles"] as! [[String: Any]]
        #expect(cases.count > 100)
        for c in cases {
            let seed = try #require(SampleReviewTimesInt(c["seed"] as! String))
            let n = c["n"] as! Int
            var x = Array(0..<n)
            var rng = SampleReviewTimesRandom(seedWords: seed.magnitudeWords)
            rng.shuffle(&x)
            #expect(Array(x.prefix(40)) == (c["head"] as! [Int]), "seed \(seed.text), n \(n)")
            let checksum = x.enumerated().reduce(0) { $0 + ($1.offset + 1) * $1.element }
            #expect(checksum == (c["checksum"] as! Int), "seed \(seed.text), n \(n)")
        }
    }

    @Test func `getrandbits gives Python's values`() throws {
        for c in Self.reference["bits"] as! [[String: Any]] {
            let seed = try #require(SampleReviewTimesInt(c["seed"] as! String))
            var rng = SampleReviewTimesRandom(seedWords: seed.magnitudeWords)
            let u32 = (0..<5).map { _ in Int(rng.getrandbits(32)) }
            #expect(u32 == (c["u32"] as! [Int]), "seed \(seed.text)")
            let k = [1, 5, 33, 63].map { rng.getrandbits($0) }
            let expected = (c["k"] as! [NSNumber]).map(\.uint64Value)
            #expect(k == expected, "seed \(seed.text)")
        }
    }

    @Test func `Seeds are read and split into words as Python does`() {
        #expect(SampleReviewTimesInt("0")?.magnitudeWords == [0])
        #expect(SampleReviewTimesInt("-7")?.magnitudeWords == [7])
        #expect(SampleReviewTimesInt("4294967296")?.magnitudeWords == [0, 1])
        #expect(SampleReviewTimesInt(" 1_0 ")?.text == "10")
        #expect(SampleReviewTimesInt("-0")?.text == "0")
        #expect(SampleReviewTimesInt("١٢")?.text == "12")
        for bad in ["", "1__0", "_1", "1_", "- 1", "1.0", "x"] {
            #expect(SampleReviewTimesInt(bad) == nil, "\(bad)")
        }
        var a = SampleReviewTimesRandom(seed: -42), b = SampleReviewTimesRandom(seedWords: [42])
        #expect(a.getrandbits(32) == b.getrandbits(32))
    }

    @Test func `strptime accepts and refuses what Python's datetime.strptime does`() {
        let cases = Self.reference["dates"] as! [[String: Any]]
        for c in cases {
            let text = c["text"] as! String, format = c["format"] as! String
            #expect(SampleReviewTimesDate.strptime(text, format)?.iso == c["iso"] as? String, "\(format): \(text)")
        }
    }

    @Test func `Days between dates count across leap years`() throws {
        let a = try #require(SampleReviewTimesDate(year: 2023, month: 12, day: 31))
        let b = try #require(SampleReviewTimesDate(year: 2024, month: 3, day: 1))
        #expect(b.days(since: a) == 61)
        #expect(a.days(since: b) == -61)
        #expect(SampleReviewTimesDate(year: 1, month: 1, day: 1)?.ordinal == 1)
        #expect(SampleReviewTimesDate(year: 2023, month: 2, day: 29) == nil)
    }

    @Test func `Median and quantiles print as Python prints them`() {
        for c in Self.reference["stats"] as! [[String: Any]] {
            let v = c["values"] as! [Int]
            let json = JSONValue.object([
                ("median", SampleReviewTimes.median(v)), ("q1", .double(SampleReviewTimes.quantile(v, 0.25))),
                ("q3", .double(SampleReviewTimes.quantile(v, 0.75))), ("p10", .double(SampleReviewTimes.quantile(v, 0.10))),
                ("p90", .double(SampleReviewTimes.quantile(v, 0.90))),
            ]).dumps()
            #expect(json == c["json"] as! String, "\(v)")
        }
    }

    // MARK: arguments

    static func noNetwork() -> SampleReviewTimes.Environment {
        SampleReviewTimes.Environment(
            fetch: { url in Issue.record("unexpected request \(url)"); throw CancellationError() },
            run: { argv, _ in Issue.record("unexpected safari-browser \(argv)"); throw CancellationError() },
            sleep: { _ in }, today: { "2026-12-12" }, uniform: { 0.5 })
    }

    static func options(_ pairs: [(WritableKeyPath<SampleReviewTimes.Options, String?>, String)]) -> SampleReviewTimes.Options {
        var o = SampleReviewTimes.Options()
        for (key, value) in pairs { o[keyPath: key] = value }
        return o
    }

    @Test func `Usage errors exit 2 with argparse's message`() {
        let cases: [([(WritableKeyPath<SampleReviewTimes.Options, String?>, String)], String)] = [
            ([], "the following arguments are required: --issn, --preset"),
            ([(\.issn, "1")], "the following arguments are required: --preset"),
            ([(\.issn, "1"), (\.preset, "bad")], "argument --preset: invalid choice: 'bad' (choose from frontiers, plos, europepmc, mdpi-safari)"),
            ([(\.issn, "1"), (\.preset, "plos"), (\.n, "x")], "argument --n: invalid int value: 'x'"),
            ([(\.issn, "1"), (\.preset, "plos"), (\.delay, "x")], "argument --delay: invalid float value: 'x'"),
            ([(\.issn, "1"), (\.preset, "plos"), (\.delay, "-inf")], "argument --delay: expected one argument"),
            ([(\.issn, "1"), (\.preset, "plos"), (\.year, "2025.0")], "argument --year: invalid int value: '2025.0'"),
        ]
        for (pairs, message) in cases {
            let result = SampleReviewTimes.run(Self.options(pairs), environment: Self.noNetwork())
            #expect(result.status == 2)
            #expect(result.stderr == "sample-review-times: error: \(message)\n")
            #expect(result.stdout.isEmpty)
        }
    }

    @Test func `A period is required; year 0 and an empty date count as absent`() {
        for pairs: [(WritableKeyPath<SampleReviewTimes.Options, String?>, String)] in [
            [], [(\.year, "0")], [(\.year, " -0_0 ")], [(\.fromDate, "2025-01-01")], [(\.fromDate, ""), (\.untilDate, "2025-12-31")],
        ] {
            let result = SampleReviewTimes.run(Self.options([(\.issn, "1"), (\.preset, "plos")] + pairs), environment: Self.noNetwork())
            #expect(result.status == 1)
            #expect(result.stderr == "✗ 要給 --year，或 --from-date 與 --until-date\n")
        }
    }

    @Test func `A negative or NaN delay fails each article as time.sleep does`() {
        #expect(sampleReviewTimesSleepError(-1) != nil)
        #expect(sampleReviewTimesSleepError(.nan) != nil)
        #expect(sampleReviewTimesSleepError(.infinity) != nil)
        #expect(sampleReviewTimesSleepError(1e10) != nil)
        #expect(sampleReviewTimesSleepError(0) == nil)
        #expect(sampleReviewTimesSleepError(-0.0) == nil)
        #expect(sampleReviewTimesFloat(" 0_5e-1 ") == 0.5)
        #expect(sampleReviewTimesFloat("1_.5") == nil)
    }

    @Test func `UTF-8 errors are dropped, not replaced`() {
        #expect(SampleReviewTimesText.decodeIgnoring(Data([0x61, 0xFF, 0xFE, 0x62, 0xE2, 0x82, 0x63])) == "abc")
        #expect(SampleReviewTimesText.decodeIgnoring(Data("é\u{FFFD}".utf8)) == "é\u{FFFD}")
    }

    @Test func `Python slices with a negative n drop from the end`() {
        #expect(sampleReviewTimesSlice([1, 2, 3, 4], 2) == [1, 2])
        #expect(sampleReviewTimesSlice([1, 2, 3, 4], -1) == [1, 2, 3])
        #expect(sampleReviewTimesSlice([1, 2, 3, 4], -9) == [])
        #expect(sampleReviewTimesSlice([1, 2, 3, 4], 9) == [1, 2, 3, 4])
    }

    // MARK: the real subprocess runner (as subprocess.run with capture_output, text and timeout)

    @Test func `The subprocess runner translates newlines and passes the status through`() throws {
        let (rc, out, err) = try SampleReviewTimesLive.run(["/usr/bin/printf", "a\\r\\nb\\rc"], 10)
        #expect(rc == 0)
        #expect(out == "a\nb\nc")
        #expect(err.isEmpty)
        #expect(try SampleReviewTimesLive.run(["/usr/bin/false"], 10).0 == 1)
    }

    @Test func `The subprocess runner throws for a missing program and past its timeout`() {
        #expect(throws: (any Error).self) { try SampleReviewTimesLive.run(["sample-review-times-no-such-program"], 10) }
        let start = Date()
        #expect(throws: (any Error).self) { try SampleReviewTimesLive.run(["/bin/sleep", "5"], 0.2) }
        #expect(Date().timeIntervalSince(start) < 4)
    }
}
