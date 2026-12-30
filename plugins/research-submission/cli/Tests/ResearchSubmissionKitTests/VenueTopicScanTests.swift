import Foundation
import Testing
@testable import ResearchSubmissionKit

/// venue-topic-scan on recorded OpenAlex responses (Fixtures/venue-topic-scan). The recordings were made once
/// (sources and two works queries for Biometrika, ISSN 1464-3510) and trimmed; the other responses in the
/// manifest are synthesized from them. `expected/` holds what scripts/venue_topic_scan.py printed on the same
/// replay. There is no Python test file for this script, so there are no spec-example markers to carry over.
struct VenueTopicScanTests {
    static let fixtures = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/venue-topic-scan")

    /// A strict replay of manifest.json: an unknown URL is a network failure, never an empty answer.
    final class Replay: @unchecked Sendable {
        let manifest: JSONValue
        var requests: [String] = []
        var sleeps: [Double] = []
        var served: [String: Int] = [:]

        init() throws {
            manifest = try JSONValue.parse(Data(contentsOf: fixtures.appendingPathComponent("manifest.json")))
        }

        func fetch(_ url: String) throws -> Data {
            requests.append(url)
            guard let seq = manifest[url]?.arrayValue else {
                throw VenueTopicScan.FetchError.network("replay: no recorded answer for \(url)")
            }
            let k = served[url, default: 0]
            served[url] = k + 1
            let answer = seq[min(k, seq.count - 1)]
            if let code = answer["http"]?.intValue {
                throw VenueTopicScan.FetchError.http(code, VenueTopicScan.reasonPhrase(code))
            }
            if let reason = answer["neterr"]?.stringValue { throw VenueTopicScan.FetchError.network(reason) }
            return try Data(contentsOf: fixtures.appendingPathComponent(answer["file"]!.stringValue!))
        }

        func run(_ o: VenueTopicScan.Options, environment: [String: String] = [:]) -> CommandResult {
            var o = o
            o.today = "2026-12-12"
            if o.root == nil { o.root = fixtures.path }
            return VenueTopicScan.run(o, environment: environment, fetch: fetch, sleep: { self.sleeps.append($0) })
        }
    }

    static func options(venue: String? = nil, issn: String? = "1464-3510", terms: [String], pairs: [String] = [],
                        loose: Bool = false, since: Int? = nil, until: Int? = nil, examples: Int = 8,
                        json: Bool = false) -> VenueTopicScan.Options {
        var o = VenueTopicScan.Options()
        o.venue = venue
        o.issn = venue == nil ? issn : nil
        o.terms = terms
        o.pairs = pairs
        o.loose = loose
        o.since = since
        o.until = until
        o.examples = examples
        o.json = json
        return o
    }

    static func expected(_ name: String) throws -> CommandResult {
        func read(_ ext: String) throws -> String {
            try String(contentsOf: fixtures.appendingPathComponent("expected/\(name).\(ext)"), encoding: .utf8)
        }
        let status = Int32(try read("status").trimmingCharacters(in: .whitespacesAndNewlines))!
        return CommandResult(stdout: try read("out"), stderr: try read("err"), status: status)
    }

    static func worksURL(_ filter: String, cursor: String = "*") -> String {
        "https://api.openalex.org/works?" + urlencode([("filter", filter), ("per_page", "200"),
                                                       ("sort", "publication_year:desc"), ("cursor", cursor)])
    }

    static let sourcesURL = "https://api.openalex.org/sources?filter=issn%3A1464-3510&per_page=5"

    // MARK: same output as the Python script (expected/)

    @Test(arguments: [
        ("venue_text", VenueTopicScanTests.options(venue: "biometrika-trust/biometrika", terms: ["finite mixture", "identifiability"],
                               pairs: ["estimat\\w*", "model", "estimat\\w*"])),
        ("venue_json", VenueTopicScanTests.options(venue: "biometrika-trust/biometrika", terms: ["finite mixture", "identifiability"],
                               pairs: ["estimat\\w*"], json: true)),
        ("two_issn", VenueTopicScanTests.options(venue: "test/two-issn", terms: ["zzz"])),
        ("loose_text", VenueTopicScanTests.options(terms: ["finite mixture"], loose: true)),
        ("loose_json", VenueTopicScanTests.options(terms: ["finite mixture"], loose: true, json: true)),
        ("years_text", VenueTopicScanTests.options(terms: ["identifiability"], since: 2000, until: 2015, examples: 2)),
        ("years_json", VenueTopicScanTests.options(terms: ["identifiability"], since: 2000, until: 2015, examples: -9, json: true)),
        ("until_text", VenueTopicScanTests.options(terms: ["identifiability"], until: 1999, examples: 0)),
        ("empty_text", VenueTopicScanTests.options(terms: ["zzz"])),
        ("empty_json", VenueTopicScanTests.options(terms: ["zzz"], json: true)),
        ("odd_text", VenueTopicScanTests.options(terms: ["odd"], pairs: ["estimat"])),
        ("odd_json", VenueTopicScanTests.options(terms: ["odd"], pairs: ["estimat"], json: true)),
        ("paged_json", VenueTopicScanTests.options(terms: ["paged"], json: true)),
    ])
    func `Output matches the Python script`(name: String, options: VenueTopicScan.Options) throws {
        let result = try Replay().run(options)
        #expect(result == (try Self.expected(name)))
    }

    @Test func `A cap on records leaves the decade count partial and says so`() throws {
        var o = Self.options(terms: ["paged"])
        o.maxRecords = 6
        let replay = try Replay()
        let result = replay.run(o)
        #expect(result == (try Self.expected("capped_text")))
        #expect(result.stdout.contains("（只算抓到的最近 8 筆）"))
        // Two pages of four: the loop stops once 8 ≥ 6, overshooting the cap as the script does.
        #expect(replay.requests == [Self.sourcesURL,
                                    Self.worksURL("primary_location.source.issn:1464-3510,title.search:paged"),
                                    Self.worksURL("primary_location.source.issn:1464-3510,title.search:paged", cursor: "c2")])
    }

    // MARK: requests

    @Test func `A multi-word term is a phrase unless loose`() throws {
        let phrase = try Replay()
        _ = phrase.run(Self.options(terms: ["finite mixture"]))
        #expect(phrase.requests.last == Self.worksURL("primary_location.source.issn:1464-3510,title.search:\"finite mixture\""))
        let loose = try Replay()
        _ = loose.run(Self.options(terms: ["finite mixture"], loose: true))
        #expect(loose.requests.last == Self.worksURL("primary_location.source.issn:1464-3510,title.search:finite mixture"))
    }

    @Test func `Year bounds go into the filter, and zero counts as absent`() throws {
        let both = try Replay()
        _ = both.run(Self.options(terms: ["identifiability"], since: 2000, until: 2015))
        #expect(both.requests.last == Self.worksURL(
            "primary_location.source.issn:1464-3510,title.search:identifiability,publication_year:2000-2015"))
        let zero = try Replay()
        let result = zero.run(Self.options(terms: ["identifiability"], since: 0, json: true))
        #expect(zero.requests.last == Self.worksURL("primary_location.source.issn:1464-3510,title.search:identifiability"))
        #expect(result.stdout.contains("\"since\": 0,"))
    }

    @Test func `OPENALEX_MAILTO is appended to every request`() throws {
        let replay = try Replay()
        let result = replay.run(Self.options(terms: ["identifiability"]), environment: ["OPENALEX_MAILTO": "someone@example.org"])
        #expect(result.status == 0)
        #expect(replay.requests.allSatisfy { $0.hasSuffix("&mailto=someone%40example.org") })
    }

    @Test func `A busy server is retried after 2 and 4 seconds`() throws {
        let replay = try Replay()
        let result = replay.run(Self.options(terms: ["flaky"]))
        #expect(result.status == 0)
        #expect(replay.sleeps == [2, 4])
        #expect(result.stdout.contains("■ 標題含「flaky」：1 篇"))
    }

    // MARK: failures

    @Test(arguments: [
        ("down", "✗ OpenAlex 查詢失敗：HTTP Error 503: Service Unavailable\n", [2.0, 4, 8]),
        ("gone", "✗ OpenAlex 查詢失敗：HTTP Error 404: Not Found\n", []),
        ("neterr", "✗ OpenAlex 查詢失敗：<urlopen error boom>\n", []),
        ("nocount", "✗ OpenAlex 查詢失敗：OpenAlex 回應缺少 meta.count（term 'nocount'）——無法得知總篇數，不當成 0\n", []),
    ])
    func `A failed query stops with status 1 and never reports zero`(term: String, stderr: String, sleeps: [Double]) throws {
        let replay = try Replay()
        let result = replay.run(Self.options(terms: [term]))
        #expect(result == CommandResult(stdout: "", stderr: stderr, status: 1))
        #expect(replay.sleeps == sleeps)
    }

    @Test func `A body that is not JSON stops with status 1`() throws {
        let result = try Replay().run(Self.options(terms: ["notjson"]))
        #expect(result.status == 1)
        #expect(result.stdout.isEmpty)
        #expect(result.stderr.hasPrefix("✗ OpenAlex 查詢失敗：OpenAlex 回應不是 JSON"))
    }

    @Test func `An unrecorded URL is a failure, not an empty answer`() throws {
        let result = try Replay().run(Self.options(terms: ["unrecorded"]))
        #expect(result.status == 1)
        #expect(result.stderr.contains("<urlopen error replay: no recorded answer"))
    }

    @Test func `An ISSN OpenAlex does not know is not zero papers`() throws {
        let result = try Replay().run(Self.options(issn: "0000-0000", terms: ["x"]))
        #expect(result == CommandResult(
            stderr: "✗ OpenAlex 找不到 ISSN 0000-0000 對應的期刊——不是「零篇」，是查不到期刊。檢查 ISSN 或改用另一個。\n", status: 1))
        let failed = try Replay().run(Self.options(issn: "1111-1111", terms: ["x"]))
        #expect(failed == CommandResult(stderr: "✗ OpenAlex 查詢失敗：HTTP Error 404: Not Found\n", status: 1))
    }

    @Test(arguments: [
        (VenueTopicScanTests.options(issn: "1464-351x", terms: ["x"]), "✗ ISSN 形狀不對：'1464-351x'\n"),
        (VenueTopicScanTests.options(issn: "it's", terms: ["x"]), "✗ ISSN 形狀不對：\"it's\"\n"),
        (VenueTopicScanTests.options(terms: ["a,b"]), "✗ term 不可含逗號、雙引號或 |：'a,b'（會弄壞 OpenAlex 的 filter）\n"),
        (VenueTopicScanTests.options(terms: ["say \"hi\""]), "✗ term 不可含逗號、雙引號或 |：'say \"hi\"'（會弄壞 OpenAlex 的 filter）\n"),
        (VenueTopicScanTests.options(terms: ["x|y"]), "✗ term 不可含逗號、雙引號或 |：'x|y'（會弄壞 OpenAlex 的 filter）\n"),
        (VenueTopicScanTests.options(terms: ["x"], pairs: ["\\q"]), "✗ --pair 不是合法的正則表達式：'\\\\q'（bad escape \\q at position 0）\n"),
        (VenueTopicScanTests.options(terms: ["x"], pairs: ["a\\\\b[c"]),
         "✗ --pair 不是合法的正則表達式：'a\\\\\\\\b[c'（unterminated character set at position 4）\n"),
        (VenueTopicScanTests.options(venue: "test/no-issn", terms: ["x"]),
         "test/no-issn 的記錄裡沒有可用的 ISSN（external_ids.openalex / identity.issn）；改用 --issn\n"),
    ])
    func `Bad input stops before any request`(options: VenueTopicScan.Options, stderr: String) throws {
        let replay = try Replay()
        #expect(replay.run(options) == CommandResult(stderr: stderr, status: 1))
        #expect(replay.requests.isEmpty)
    }

    @Test func `A missing venue record names the path`() throws {
        let result = try Replay().run(Self.options(venue: "no/such-venue", terms: ["x"]))
        let path = Self.fixtures.appendingPathComponent("venues/no/such-venue.yaml").path
        #expect(result == CommandResult(stderr: "找不到 venue 記錄 \(path)（先用 add-venue 收錄，或改用 --issn）\n", status: 1))
    }

    @Test func `An invalid pair stops with status 1`() throws {
        let result = try Replay().run(Self.options(terms: ["x"], pairs: ["(x"]))
        #expect(result.status == 1)
        #expect(result.stderr.hasPrefix("✗ --pair 不是合法的正則表達式：'(x'（"))
    }

    // MARK: Python's regex syntax on ICU

    @Test(arguments: [
        ("estimat\\w*", "Re-Estimation of things", true),
        ("model$", "a model\n", true),
        ("model$", "a model\r", false),
        ("line.", "line\u{2028}", true),
        ("ion\\Z", "estimation\n", false),
        ("(?P<w>ab)(?P=w)", "xababx", true),
        ("x{y}", "x{y}", true),
        ("a{}", "a{}", true),
        ("a{,2}b", "aab", true),
        ("[[:alpha:]]", ":]", true),
        ("[[:alpha:]]", "x", false),
        ("[a&&b]", "&", true),
        ("[]a]", "]", true),
        ("x\\sy", "x\u{1C}y", true),
        ("\\101", "A", true),
        ("[\\b]", "\u{08}", true),
        ("\\v", "\u{0B}", true),
        ("\\N{LATIN SMALL LETTER E WITH ACUTE}{2}", "éé", true),
    ])
    func `A Python pattern means the same on ICU`(pattern: String, text: String, matches: Bool) throws {
        #expect(try VenueTopicScanRegex(python: pattern, ignoreCase: true).search(text) == matches)
    }

    @Test(arguments: ["\\q", "(?<n>x)", "[abc", "\\p{L}"])
    func `A pattern Python rejects is rejected`(pattern: String) {
        #expect(throws: VenueTopicScanRegex.Invalid.self) { try VenueTopicScanRegex(python: pattern, ignoreCase: false) }
    }

    @Test func `The plugin folder comes from the environment, else from above the executable`() throws {
        #expect(VenueTopicScanRoot.find(environment: ["RESEARCH_SUBMISSION_ROOT": "/tmp/x/./plugin/"], executable: nil)
            == "/tmp/x/plugin")
        let top = FileManager.default.temporaryDirectory.appendingPathComponent("vts-root-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: top) }
        let bin = top.appendingPathComponent("cli/.build/release")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: top.appendingPathComponent("venues"), withIntermediateDirectories: true)
        let found = VenueTopicScanRoot.find(environment: [:], executable: bin.appendingPathComponent("research-submission").path)
        // Paths, not URLs: Foundation on Linux keeps the trailing slash of a folder's URL.
        #expect(URL(fileURLWithPath: found).resolvingSymlinksInPath().path == top.resolvingSymlinksInPath().path)
    }

    @Test(arguments: [("abc", "'abc'"), ("it's", "\"it's\""), ("a'b\"c", "'a\\'b\"c'"), ("a\\b", "'a\\\\b'"),
                      ("tab\there", "'tab\\there'"), ("\u{200B}x\u{7F}", "'\\u200bx\\x7f'"), ("é", "'é'")])
    func `Strings print as Python's repr`(text: String, repr: String) {
        #expect(VenueTopicScanPy.repr(text) == repr)
    }
}
