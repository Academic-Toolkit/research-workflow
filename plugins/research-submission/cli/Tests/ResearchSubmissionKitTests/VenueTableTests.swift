#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Foundation
import Testing
@testable import ResearchSubmissionKit

/// The Swift port of tests/test_venue_table.py (capability venue-table, #42).
///
/// The baseline fixture `Fixtures/venue-table/venue_table_baseline.tsv` holds the rows the script printed on the
/// default branch before the venue-table change (columns: id, publisher, index, if, q, accept, first, sub_accept,
/// apc, review, length, sha256 of the record file). A row is compared only while its record file still has that
/// SHA-256, so a later update to a record does not fail the suite.
///
/// The tests that read the corpus, the skills or run validate.py find the plugin from this file's path; set
/// `RESEARCH_SUBMISSION_ROOT` when the package is built outside the plugin.
struct VenueTableTests {
    typealias V = VenueTableValue

    static let plugin: String = {
        let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()   // Tests/ResearchSubmissionKitTests
        let root = here.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().path
        if FileManager.default.fileExists(atPath: root + "/venues") { return root }
        return ProcessInfo.processInfo.environment["RESEARCH_SUBMISSION_ROOT"] ?? root
    }()
    static let baseline = Bundle.module.url(forResource: "venue_table_baseline", withExtension: "tsv",
                                            subdirectory: "Fixtures/venue-table")!.path
    static let columns = ["id", "publisher", "index", "if", "q", "accept", "first", "sub_accept", "apc", "review", "length"]
    static let pythonWithValidator: Bool = {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = ["python3", "-c", "import yaml, jsonschema"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }()

    // MARK: helpers

    /// A minimal in-memory record; only the fields a test names are present.
    static func record(kind: String = "journal", identity: V = [:], requirements: V = [:]) -> V {
        var ident: [(V, V)] = [("name", "Test Venue"), ("publisher", "Test Press")]
        for (k, v) in identity.pairs ?? [] {
            if let i = ident.firstIndex(where: { V.pyEquals($0.0, k) }) { ident[i].1 = v } else { ident.append((k, v)) }
        }
        let req: V = requirements.truthy ? requirements : [:]
        return ["id": "test/venue", "kind": .str(kind), "identity": .dict(ident), "requirements": req]
    }

    /// The printed cells of the row built from `record(...)`, and the notes it added.
    static func build(kind: String = "journal", identity: V = [:], requirements: V = [:])
        throws -> (cells: [String: String], notes: [(V, String, String)]) {
        var builder = VenueTable.Builder()
        let row = try builder.row(record(kind: kind, identity: identity, requirements: requirements))
        return (VenueTable.text(row), builder.notes)
    }

    static func cell(_ col: String, kind: String = "journal", identity: V = [:], requirements: V = [:]) throws -> String {
        try build(kind: kind, identity: identity, requirements: requirements).cells[col]!
    }

    static func temporaryRoot() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("venue-table-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url.appendingPathComponent("venues/test"), withIntermediateDirectories: true)
        return url
    }

    /// Write one record file under a temporary plugin root and run the command on it.
    static func runOnRecord(_ yaml: String, format: String = "json") throws -> CommandResult {
        let root = try temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try yaml.write(to: root.appendingPathComponent("venues/test/venue.yaml"), atomically: true, encoding: .utf8)
        var o = VenueTable.Options()
        o.root = root.path
        o.format = format
        o.ids = ["test/venue"]
        return VenueTable.run(o)
    }

    static func lines(_ path: String) throws -> [String] {
        try String(contentsOfFile: path, encoding: .utf8).components(separatedBy: "\n")
    }

    /// A record as JSON text for validate.py (JSON is YAML); dates as validate.py normalizes them (`isoformat()`).
    static func jsonText(_ v: V) throws -> String {
        func plain(_ v: V) -> V {
            switch v {
            case .date: return .str(VenueTableRepr.str(v))
            case .datetime: return .str(VenueTableText.replace(VenueTableRepr.str(v), " ", "T"))
            case let .list(l): return .list(l.map(plain))
            case let .dict(p): return .dict(p.map { ($0.0, plain($0.1)) })
            default: return v
            }
        }
        return try VenueTableLoad.toJSON(plain(v)).dumps(indent: 1)
    }

    static func setting(_ v: V, _ section: String, _ key: String, _ value: V?) -> V {
        var top = v.pairs!
        let i = top.firstIndex { $0.0.equals(section) }!
        var inner = top[i].1.pairs!
        inner.removeAll { $0.0.equals(key) && value == nil }
        if let value {
            if let k = inner.firstIndex(where: { $0.0.equals(key) }) { inner[k].1 = value } else { inner.append((.str(key), value)) }
        }
        top[i].1 = .dict(inner)
        return .dict(top)
    }

    /// Run scripts/validate.py on one record; its exit status.
    static func validate(_ rec: V) throws -> Int32 {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("venue-table-validate-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("record.yaml")
        try jsonText(rec).write(to: file, atomically: true, encoding: .utf8)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = ["python3", plugin + "/scripts/validate.py", file.path]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        return p.terminationStatus
    }

    static func psychometrika() throws -> V {
        try VenueTable.load("psychometric-society/psychometrika", root: plugin)
    }

    // MARK: status mappings

    // spec-example: venue-table / review type status mapping
    @Test func `review type status mapping`() throws {
        #expect(try Self.cell("review", requirements: ["review": ["type": ["status": "not_published", "checked": "2026-11-15"]]])
            == "未公布")
    }

    // spec-example: venue-table / publisher status mapping
    @Test func `publisher status mapping`() throws {
        let p = try Self.cell("publisher", kind: "conference", identity: ["publisher": [
            "status": "not_published", "checked": "2026-11-15", "note": "electronic proceedings"]])
        #expect(p == "未公布")
        #expect(!p.contains("status"))
    }

    // MARK: fees block

    // spec-example: venue-table / fees block status mapping
    @Test func `fees block status mapping`() throws {
        #expect(try Self.cell("apc", kind: "conference", requirements: ["fees": ["status": "not_found", "checked": "2026-11-15"]])
            == "未取得")
    }

    // spec-example: venue-table / apc amount with applies_when
    @Test func `apc amount with applies_when`() throws {
        #expect(try Self.cell("apc", requirements: ["fees": ["apc": [
            "amount": 3000, "currency": "USD", "applies_when": "author chooses open access"]]]) == "USD 3,000（選付）")
    }

    // MARK: stderr

    // spec-example: venue-table / indexing list warns on stderr
    @Test func `indexing list warns on stderr`() throws {
        let r = try Self.runOnRecord("id: test/venue\nkind: journal\nidentity:\n  name: T\n  publisher: P\n"
            + "  indexing: [Scopus, PubMed]\nrequirements: {}\n")
        #expect(r.status == 0, "\(r.stderr)")
        let warned = r.stderr.split(separator: "\n").filter { $0.contains("test/venue") && $0.contains("「收錄」") }
        #expect(warned.count == 1)
    }

    // spec-example: venue-table / conference columns write no warning
    @Test func `conference columns write no warning`() throws {
        let r = try Self.runOnRecord("id: test/venue\nkind: conference\nidentity:\n  name: T\n  publisher: P\nrequirements: {}\n")
        #expect(r.status == 0, "\(r.stderr)")
        for label in ["「收錄」", "「IF」", "「分區」", "「首次決定（中位）」", "「投稿→接受（中位）」"] {
            #expect(!r.stderr.contains(label), "\(label)")
        }
    }

    // MARK: unrecognised shapes

    // spec-example: venue-table / scalar and list values in metric fields
    @Test(arguments: [
        (["identity": ["metrics": ["quartiles": "Q1"]]], "q"),
        (["identity": ["metrics": ["quartiles": ["Q1"]]]], "q"),
        (["identity": ["metrics": ["impact_factor": [1]]]], "if"),
        (["identity": ["metrics": ["acceptance_rate": [1]]]], "accept"),
        (["identity": ["metrics": ["x"]]], "if"),
        (["requirements": ["x"]], "length"),
    ] as [(V, String)])
    func `scalar and list values in metric fields`(kw: V, col: String) throws {
        #expect(try Self.cell(col, identity: kw["identity"], requirements: kw["requirements"]) == "?")
    }

    // spec-example: venue-table / indexing as a list
    @Test func `indexing as a list`() throws {
        #expect(try Self.cell("index", identity: ["indexing": ["Scopus", "PubMed"]]) == "?")
    }

    // spec-example: venue-table / review type of an unknown mapping
    @Test func `review type of an unknown mapping`() throws {
        #expect(try Self.cell("review", requirements: ["review": ["type": ["kind": "custom"]]]) == "?")
    }

    // MARK: additional shapes

    // spec-example: venue-table / web of science flags
    @Test(arguments: [(true, false, "SCIE"), (true, true, "SCIE＋SSCI"), (false, false, "兩者皆無")])
    func `web of science flags`(scie: Bool, ssci: Bool, expected: String) throws {
        let ind: V = ["web_of_science": ["scie": .bool(scie), "ssci": .bool(ssci)]]
        #expect(try Self.cell("index", identity: ["indexing": ind]) == expected)
    }

    // spec-example: venue-table / single quartile mapping
    @Test func `single quartile mapping`() throws {
        #expect(try Self.cell("q", identity: ["metrics": ["quartiles": [
            "system": "SJR", "category": "Software", "value": "Q1", "year": 2025]]]) == "Q1（SJR）")
    }

    // spec-example: venue-table / apc from currency rates
    @Test func `apc from currency rates`() throws {
        #expect(try Self.cell("apc", requirements: ["fees": ["apc": [
            "applies_when": "author chooses open access",
            "currency_rates": [["currency": "GBP", "value": 2390], ["currency": "USD", "value": 3390]]]]])
            == "USD 3,390（選付）")
    }

    // spec-example: venue-table / apc from list price tiers
    @Test func `apc from list price tiers`() throws {
        #expect(try Self.cell("apc", requirements: ["fees": ["apc": [
            "mandatory": true, "list_price_usd": ["member": 1300, "non_member": 1800]]]]) == "USD 1,800（必付）")
    }

    // spec-example: venue-table / length limit not published
    @Test func `length limit not published`() throws {
        #expect(try Self.cell("length", requirements: ["length_limit": ["status": "not_published", "checked": "2026-11-15"]])
            == "未公布")
    }

    // spec-example: venue-table / review model codes
    @Test(arguments: [
        (["model": "double_anonymous"], "雙匿名"),
        (["model_by_track": ["research": "double-anonymous"]], "雙匿名"),
        (["type": "single_blind"], "單盲"),
    ] as [(V, String)])
    func `review model codes`(review: V, expected: String) throws {
        #expect(try Self.cell("review", requirements: ["review": review]) == expected)
    }

    // MARK: fix round 1

    // spec-example: venue-table / status mapping at the newer positions
    @Test func `status mapping at the newer positions`() throws {
        #expect(try Self.cell("index", identity: ["indexing": ["web_of_science": ["status": "not_found"]]]) == "未取得")
        #expect(try Self.cell("review", requirements: ["review": ["status": "not_published"]]) == "未公布")
        #expect(try Self.cell("review", requirements: ["review": [
            "type": ["status": "not_published"], "model": "double_anonymous"]]) == "雙匿名")
    }

    // spec-example: venue-table / shapes that raised before the fix round
    @Test(arguments: [
        (["identity": ["metrics": ["quartiles": ["system": "JCR", "quartile": ["status": "not_found"]]]]], "q", "未取得"),
        (["identity": ["metrics": ["quartiles": ["system": "SJR", "value": 1]]]], "q", "未取得"),
        (["identity": ["metrics": ["quartiles": [["system": "JCR", "quartile": ["status": "not_found"]]]]]], "q", "?"),
        (["identity": ["metrics": ["jcr_category_rank": ["ranks": "Q1"]]]], "q", "?"),
        (["requirements": ["review": ["type": ""]]], "review", "?"),
        (["identity": ["metrics": ["time_to_first_decision": [30]]]], "first", "?"),
        (["identity": ["metrics": ["impact_factor": ["value": ["x": 1]]]]], "if", "?"),
        (["identity": ["metrics": ["acceptance_rate": ["value": [1]]]]], "accept", "?"),
        (["requirements": ["length": ["value": [1], "unit": "words"]]], "length", "?"),
        (["requirements": ["fees": ["apc": ["amount": [2000], "currency": "USD", "mandatory": true]]]], "apc", "?"),
    ] as [(V, String, String)])
    func `shapes that raised before the fix round`(kw: V, col: String, expected: String) throws {
        #expect(try Self.cell(col, identity: kw["identity"], requirements: kw["requirements"]) == expected)
    }

    // spec-example: venue-table / quartiles format never raises
    @Test func `quartiles format never raises`() throws {
        let r = try Self.runOnRecord("id: test/venue\nkind: journal\nidentity:\n  name: T\n  publisher: P\n"
            + "  metrics:\n    quartiles: [Q1]\nrequirements: {}\n", format: "quartiles")
        #expect(r.status == 0, "\(r.stderr)")
        let lines = r.stdout.split(separator: "\n", omittingEmptySubsequences: false).dropLast()
        #expect(lines.count == 1)
        #expect(lines.first?.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) == ["test/venue", ""])
    }

    // spec-example: venue-table / web of science decides the indexing cell
    @Test(arguments: [
        (["web_of_science": ["scie": "false", "ssci": false]], "?"),
        (["web_of_science": ["scie": ["status": "not_found"], "ssci": false]], "?"),
        (["web_of_science": ["scie": true]], "?"),
        (["web_of_science": ["scie": false, "ssci": false], "clarivate_wos": ["in_ssci": ["value": true]]], "兩者皆無"),
        (["web_of_science": ["scie": true, "ssci": false, "esci": true]], "SCIE"),
    ] as [(V, String)])
    func `web of science decides the indexing cell`(indexing: V, expected: String) throws {
        #expect(try Self.cell("index", identity: ["indexing": indexing]) == expected)
    }

    // spec-example: venue-table / single quartile mapping in the quartiles format
    @Test func `single quartile mapping in the quartiles format`() throws {
        let detail = try VenueTable.quartileDetail(["quartiles": [
            "system": "SJR", "category": "Software", "value": "Q1", "year": 2025]])
        #expect(detail == ["Software Q1（SJR 2025）"])
    }

    // spec-example: venue-table / apc kind precedence
    @Test(arguments: [
        (["amount": 2000, "currency": "USD", "status": "mandatory", "applies_when": "on acceptance"], nil, "USD 2,000（必付）"),
        (["amount": 2000, "currency": "USD", "applies_when": "on acceptance"], true, "USD 2,000（必付）"),
        (["amount": 2000, "currency": "USD", "mandatory": false], true, "USD 2,000（選付）"),
        (["amount": ["status": "not_published"], "mandatory": true, "applies_when": "on acceptance"], nil, "未公布"),
        (["amount": ["status": "not_published"], "applies_when": "on acceptance"], nil, "未公布（選付）"),
        (["amount": ["status": "not_published"], "status": "mandatory", "applies_when": "on acceptance"], nil, "未公布"),
        (["amount": ["status": "not_published"], "mandatory": false], true, "未公布（選付）"),
    ] as [(V, Bool?, String)])
    func `apc kind precedence`(apc: V, openAccess: Bool?, expected: String) throws {
        let ident: V = openAccess.map { ["open_access": .bool($0)] } ?? [:]
        #expect(try Self.cell("apc", identity: ident, requirements: ["fees": ["apc": apc]]) == expected)
    }

    // spec-example: venue-table / length key that holds a mapping wins
    @Test func `length key that holds a mapping wins`() throws {
        #expect(try Self.cell("length", requirements: ["length": "see guidelines", "length_limit": ["status": "not_published"]])
            == "未公布")
    }

    // spec-example: venue-table / review model in other positions
    @Test func `review model in other positions`() throws {
        #expect(try Self.cell("review", requirements: ["review": ["type": ["value": "single_blind"]]]) == "單盲")
        #expect(try Self.cell("review", requirements: ["review": ["type": "", "model": "double_anonymous"]]) == "雙匿名")
        #expect(try Self.cell("review", requirements: ["review": ["type": "not_published", "model": "double_anonymous"]]) == "雙匿名")
        #expect(try Self.cell("review", requirements: ["review": ["type": "not_published"]]) == "未公布")
    }

    // spec-example: venue-table / publisher short names
    @Test(arguments: [
        ("Association for Computing Machinery", "ACM"),
        ("ACM Digital Library（2026 proceedings）", "ACM"),
        (["name": "Elsevier B.V."], "Elsevier"),
        (["name": "ACM Press"], "ACM"),
        (["value": "Elsevier"], "Elsevier"),
        ("IEEE and ACM", "ACM"),
        ("Springer on behalf of ACM SIGLOG", "Springer Nature"),
        ("Elsevier, on behalf of ACM", "Elsevier"),
        ("Acme Books", "Acme Books"),
        (["name": "Unknown House", "note": "formerly Wiley"], "?"),
        (["name": "Unknown House"], "?"),
        (["Unknown House"], "?"),
    ] as [(V, String)])
    func `publisher short names`(publisher: V, expected: String) throws {
        #expect(try Self.cell("publisher", identity: ["publisher": publisher]) == expected)
    }

    // MARK: fix round 2

    // spec-example: venue-table / indexing block status mapping
    @Test func `indexing block status mapping`() throws {
        #expect(try Self.cell("index", identity: ["indexing": ["status": "not_found", "checked": "2026-11-15"]]) == "未取得")
    }

    // spec-example: venue-table / values that are not numbers or text
    @Test(arguments: [
        (["requirements": ["fees": ["apc": ["amount": false, "currency": "USD"]]]], "apc"),
        (["requirements": ["fees": ["apc": ["currency_rates": [["currency": "USD", "value": false]]]]]], "apc"),
        (["requirements": ["fees": ["apc": ["mandatory": true, "list_price_usd": ["non_member": false]]]]], "apc"),
        (["requirements": ["fees": ["apc": ["amount": 2000, "currency": ["USD"], "mandatory": true]]]], "apc"),
        (["requirements": ["fees": ["apc": ["all_other_articles": ["amount": [1]], "mandatory": true]]]], "apc"),
        (["requirements": ["length": ["value": 10, "unit": ["pages"]]]], "length"),
        (["requirements": ["length": ["value": 10, "unit": 5]]], "length"),
        (["requirements": ["length": ["value": 10, "unit": true]]], "length"),
        (["identity": ["name": ["A", "B"]]], "name"),
    ] as [(V, String)])
    func `values that are not numbers or text`(kw: V, col: String) throws {
        #expect(try Self.cell(col, identity: kw["identity"], requirements: kw["requirements"]) == "?")
    }

    // spec-example: venue-table / failed column leaves no footnote
    @Test func `failed column leaves no footnote`() throws {
        let r = try Self.build(identity: ["metrics": ["time_submission_to_acceptance": ["status": "not_published"],
                                                      "estimates": ["sub_to_acceptance": ["value": "fast", "n": 10]]]])
        #expect(r.cells["sub_accept"] == "?")
        #expect(r.notes.isEmpty)
    }

    // spec-example: venue-table / apc kind for amounts from the new price keys
    @Test(arguments: [
        (["applies_when": "author chooses open access", "currency_rates": [["currency": "USD", "value": 3390]]],
         "USD 3,390（選付）"),
        (["list_price_usd": ["member": 1300, "non_member": 1800]], "USD 1,800（?）"),
        (["mandatory": true, "list_price_usd": ["member": 1300, "non_member": 1800]], "USD 1,800（必付）"),
        (["amount": ["status": "not_published"], "status": "optional"], "未公布（選付）"),
    ] as [(V, String)])
    func `apc kind for amounts from the new price keys`(apc: V, expected: String) throws {
        #expect(try Self.cell("apc", identity: ["open_access": "hybrid"], requirements: ["fees": ["apc": apc]]) == expected)
    }

    // spec-example: venue-table / quartile list with one unreadable entry
    @Test func `quartile list with one unreadable entry`() throws {
        let q: V = [["system": "JCR", "category": "A", "quartile": ["status": "not_found"]],
                    ["system": "SJR", "category": "B", "quartile": "Q1", "year": 2025]]
        #expect(try Self.cell("q", identity: ["metrics": ["quartiles": q]]) == "Q1（SJR）")
        #expect(try VenueTable.quartileDetail(["quartiles": q]) == ["B Q1（SJR 2025）"])
    }

    // spec-example: venue-table / quartile list edge cases
    @Test(arguments: [
        ([], "未取得"),
        (["Q1", ["system": "SJR", "category": "B", "quartile": "Q1"]], "Q1（SJR）"),
        (["Q1"], "?"),
    ] as [(V, String)])
    func `quartile list edge cases`(q: V, expected: String) throws {
        #expect(try Self.cell("q", identity: ["metrics": ["quartiles": q]]) == expected)
    }

    // spec-example: venue-table / empty metrics indexing on a conference
    @Test func `empty metrics indexing on a conference`() throws {
        #expect(try Self.cell("index", kind: "conference", identity: ["metrics": ["indexing": [:]]]) == "?")
    }

    // spec-example: venue-table / prescribed column shapes validate
    @Test(.enabled(if: pythonWithValidator, "needs python3 with yaml and jsonschema for scripts/validate.py"), arguments: [
        ("identity", "indexing", ["web_of_science": ["scie": true, "ssci": false, "esci": false]]),
        ("requirements", "fees", ["apc": ["amount": 3000, "currency": "USD", "mandatory": false]]),
        ("requirements", "fees", ["apc": ["currency_rates": [["currency": "USD", "value": 3390]],
                                          "applies_when": "author chooses open access"]]),
        ("requirements", "fees", ["apc": ["list_price_usd": ["member": 1300, "non_member": 1800], "mandatory": true]]),
        ("requirements", "fees", ["apc": ["status": "not_published", "checked": "2026-11-15"]]),
        ("requirements", "review", ["type": "double_anonymized"]),
        ("requirements", "review", ["type": ["status": "not_published", "checked": "2026-11-15"]]),
        ("requirements", "review", ["model_by_track": ["research": "double_anonymized"]]),
        ("identity", "publisher", ["status": "not_published", "checked": "2026-11-15"]),
        ("requirements", "fees", ["apc": ["amount": ["status": "not_published", "checked": "2026-11-15"],
                                          "applies_when": "author chooses open access"]]),
        ("requirements", "fees", ["apc": ["list_price_usd": ["member": 1300, "non_member": 1800], "mandatory": true,
                                          "as_of": "2026-11-15", "src": "open_access", "note": "tiers by membership"]]),
    ] as [(String, String, V)])
    func `prescribed column shapes validate`(section: String, key: String, value: V) throws {
        let rec = Self.setting(try Self.psychometrika(), section, key, value)
        #expect(try Self.validate(rec) == 0)
    }

    // spec-example: venue-table / metrics indexing is still read
    @Test func `metrics indexing is still read`() throws {
        #expect(try Self.cell("index", identity: ["indexing": [:], "metrics": [
            "indexing": ["web_of_science": ["scie": true, "ssci": false]]]]) == "SCIE")
    }

    // spec-example: venue-table / prescribed length shape validates
    @Test(.enabled(if: pythonWithValidator, "needs python3 with yaml and jsonschema for scripts/validate.py"))
    func `prescribed length shape validates`() throws {
        let unknown: V = ["status": "not_published", "checked": "2026-11-15"]
        var results: [Int32] = []
        for key in ["length_limit", "length"] {
            let rec = Self.setting(Self.setting(try Self.psychometrika(), "requirements", "length", nil), "requirements", key, unknown)
            results.append(try Self.validate(rec))
        }
        #expect(results == [0, 1])
    }

    // spec-example: venue-table / skill text names the validating shape
    @Test func `skill text names the validating shape`() throws {
        let row = try Self.lines(Self.plugin + "/skills/add-venue/SKILL.md").filter { $0.hasPrefix("| 篇幅 |") }
        #expect(row.count == 1)
        #expect(row.first?.contains("requirements.length_limit: {status: not_published, checked}") == true)
        #expect(row.first?.contains("requirements.length: {status: not_published, checked}") == false)
    }

    // MARK: fix round 3

    // spec-example: venue-table / empty indexing of another type
    @Test(arguments: [
        ([], ["indexing": ["web_of_science": ["scie": true, "ssci": false]]], "SCIE"),
        ("", ["indexing": ["web_of_science": ["scie": true, "ssci": false]]], "SCIE"),
        ([], [:], "?"),
    ] as [(V, V, String)])
    func `empty indexing of another type`(indexing: V, metrics: V, expected: String) throws {
        #expect(try Self.cell("index", identity: ["indexing": indexing, "metrics": metrics]) == expected)
    }

    // spec-example: venue-table / price keys that yield no price
    @Test(arguments: [
        (["list_price_usd": ["member": "1300"], "all_other_articles": ["amount": 2000, "currency": "USD"], "mandatory": true],
         "USD 2,000（必付）"),
        (["currency_rates": [["currency": "USD", "value": "x"]], "a_type": ["amount": 1500, "currency": "USD"], "mandatory": false],
         "USD 1,500（選付）"),
        (["currency_rates": [["currency": "USD", "value": "x"]]], "?"),
        (["currency_rates": [["currency": "USD", "value": 3390], ["currency": "USD", "value": 3000]], "mandatory": false],
         "USD 3,390（選付）"),
    ] as [(V, String)])
    func `price keys that yield no price`(apc: V, expected: String) throws {
        #expect(try Self.cell("apc", requirements: ["fees": ["apc": apc]]) == expected)
    }

    // spec-example: venue-table / every value of list price tiers is read as a tier
    @Test func `every value of list price tiers is read as a tier`() throws {
        let apc: V = ["mandatory": true, "list_price_usd": ["member": 1300, "non_member": 1800, "year": 2026]]
        #expect(try Self.cell("apc", requirements: ["fees": ["apc": apc]]) == "USD 2,026（必付）")
    }

    // spec-example: venue-table / skill text on price tiers and unpublished amounts
    @Test func `skill text on price tiers and unpublished amounts`() throws {
        let row = try Self.lines(Self.plugin + "/skills/add-venue/SKILL.md").filter { $0.hasPrefix("| APC |") }
        #expect(row.count == 1)
        for phrase in ["只放價格級別", "第一筆 USD", "金額沒公布時"] {
            #expect(row.first?.contains(phrase) == true, "\(phrase)")
        }
    }

    // MARK: conference records

    static let gaps: V = ["metrics": ["acceptance_rate": ["status": "not_published"]]]

    // spec-example: venue-table / conference journal-only columns
    @Test func `conference journal-only columns`() throws {
        let r = try Self.build(kind: "conference", identity: Self.gaps).cells
        for col in ["index", "if", "q", "first", "sub_accept"] {
            #expect(r[col] == "不適用", "\(col)")
        }
        #expect(r["apc"] == "?")
    }

    // spec-example: venue-table / conference metric edge cases
    @Test(arguments: [
        (["x"], "if", "?"), (["x"], "first", "?"),
        (["time_to_first_decision": nil], "first", "不適用"),
        (["impact_factor": nil, "quartiles": nil], "q", "不適用"),
    ] as [(V, String, String)])
    func `conference metric edge cases`(metrics: V, col: String, expected: String) throws {
        #expect(try Self.cell(col, kind: "conference", identity: ["metrics": metrics]) == expected)
        #expect(try Self.cell("index", kind: "conference", identity: ["indexing": [:]]) == "?")
    }

    // spec-example: venue-table / conference apc is read like a journal
    @Test(arguments: [
        ([:], "?"),
        (["fees": ["registration": ["amount": 500, "currency": "USD"]]], "?"),
        (["fees": ["apc": ["status": "not_published"]]], "未公布"),
    ] as [(V, String)])
    func `conference apc is read like a journal`(requirements: V, expected: String) throws {
        #expect(try Self.cell("apc", kind: "conference", requirements: requirements) == expected)
    }

    // spec-example: venue-table / journal with the same gaps
    @Test func `journal with the same gaps`() throws {
        let r = try Self.build(kind: "journal", identity: Self.gaps).cells
        for col in ["index", "if", "q"] {
            #expect(r[col] == "?", "\(col)")
        }
    }

    // MARK: baseline

    /// Compare baseline rows with the command's rows: (compared, skipped, mismatches). A row is skipped when its
    /// record file no longer has the SHA-256 stored with the row.
    static func compareBaseline(_ rows: [[String]]) throws -> (Int, Int, [[String]]) {
        var compared = 0, skipped = 0
        var mismatches: [[String]] = []
        for old in rows {
            let path = plugin + "/venues/\(old[0]).yaml"
            guard let data = FileManager.default.contents(atPath: path),
                  SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == old[11] else {
                skipped += 1
                continue
            }
            compared += 1
            var builder = VenueTable.Builder()
            let new = VenueTable.text(try builder.row(try VenueTable.load(old[0], root: plugin)))
            for (name, before) in zip(columns.dropFirst(), old[1...10]) where before != "?" && before != "double_anonymous" {
                if new[name] != before { mismatches.append([old[0], name, before, new[name] ?? ""]) }
            }
        }
        return (compared, skipped, mismatches)
    }

    static func baselineRows() throws -> [[String]] {
        try lines(baseline).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { $0.components(separatedBy: "\t") }
    }

    // spec-example: venue-table / baseline rows are unchanged
    @Test func `baseline rows are unchanged`() throws {
        let rows = try Self.baselineRows()
        #expect(rows.count == 23)
        let (compared, skipped, mismatches) = try Self.compareBaseline(rows)
        #expect(mismatches.isEmpty, "\(mismatches)")
        #expect(compared + skipped == 23)
        #expect(compared > 0)
    }

    // spec-example: venue-table / changed record is not compared
    @Test func `changed record is not compared`() throws {
        var row = try Self.baselineRows()[0]
        row[1] = "a publisher the record never had"   // would be a mismatch if it were compared
        row[11] = String(repeating: "0", count: 64)    // the record file does not have this hash
        let (compared, skipped, mismatches) = try Self.compareBaseline([row])
        #expect(compared == 0 && skipped == 1 && mismatches.isEmpty)
    }

    // spec-example: venue-table / record that raised now builds
    @Test func `record that raised now builds`() throws {
        let rec = try VenueTable.load("jnspg/jns-spine", root: Self.plugin)
        try #require(rec["identity"]["indexing"].isList,
                     "precondition changed: the record no longer has the shape that raised")
        var o = VenueTable.Options()
        o.format = "json"
        o.ids = ["jnspg/jns-spine"]
        let r = VenueTable.run(o, environment: ["RESEARCH_SUBMISSION_ROOT": Self.plugin])
        #expect(r.status == 0, "\(r.stderr)")
        #expect(r.stdout.components(separatedBy: "\"id\"").count - 1 == 1)
    }
}
