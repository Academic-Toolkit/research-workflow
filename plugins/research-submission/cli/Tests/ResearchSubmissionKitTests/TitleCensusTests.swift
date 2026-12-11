import Foundation
import Testing
@testable import ResearchSubmissionKit

/// The Swift port of tests/test_title_census.py (capability choose-title, #42). Offline.
struct TitleCensusTests {
    static let fixture = Bundle.module.url(forResource: "crossref_titles_page", withExtension: "json",
                                           subdirectory: "Fixtures")!.path

    static func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("title-census-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func savePage(_ cache: URL, _ issn: String, _ number: Int, _ data: JSONValue) throws {
        let folder = cache.appendingPathComponent("title-census/\(issn)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(data.dumps().utf8).write(to: folder.appendingPathComponent(String(format: "page-%03d.json", number)))
    }

    static func run(_ build: (inout TitleCensus.Options) -> Void, cache: URL? = nil) -> CommandResult {
        var o = TitleCensus.Options()
        build(&o)
        var env: [String: String] = [:]
        if let cache { env["RESEARCH_SUBMISSION_CACHE"] = cache.path }
        return TitleCensus.run(o, environment: env)
    }

    static func report(_ r: CommandResult) throws -> JSONValue {
        try JSONValue.parse(Data(r.stdout.utf8))
    }

    // spec-example: choose-title / exclusion categories
    @Test(arguments: [
        ("Correction to: Spinal fusion outcomes", "correction"),
        ("Publisher Correction: Spinal fusion outcomes", "correction"),
        ("Retraction Note: A cohort study", "retraction"),
        ("Notice of retraction: A cohort study", "retraction"),
        ("Letter to the editor concerning \"Disc height after fusion\"", "letter"),
        ("Answer to the letter to the editor of A. Author concerning \"X\"", "letter"),
        ("Authors’ reply", "letter"),
        ("Announcements", "announcement"),
        ("Issue Information", "announcement"),
        ("In memoriam: a surgeon", "in-memoriam"),
        ("", "untitled"),
        ("Lumbar fusion versus decompression: a retrospective cohort study", nil),
        ("Correction of adolescent idiopathic scoliosis with posterior instrumentation", nil),
        ("Letter fluency in older adults after spinal surgery", nil),
        ("Response to teriparatide in osteoporotic fractures", nil),
    ] as [(String, String?)])
    func `exclusion categories`(title: String, expected: String?) {
        #expect(TitleCensus.exclusionCategory(title) == expected)
    }

    // spec-example: choose-title / forms of research titles
    @Test(arguments: [
        ("Lumbar fusion versus decompression: a retrospective cohort study", ["colon", "design-suffix", "versus"]),
        ("Early surgery is associated with a shorter hospital stay", ["declarative"]),
        ("Does age predict fusion?", ["question"]),
        ("Does age predict fusion? A cohort study", ["question"]),
        ("Scoliosis: bracing is associated with less curve progression", ["colon", "declarative", "topic-colon"]),
        ("Sagittal alignment after fusion in older adults", []),
        ("Lower back pain in adolescents", []),
        ("Increase in incidence of spinal infection", []),
        ("Do-not-resuscitate orders after spinal surgery", []),
        ("Age &lt;65 years versus &gt;65 years in fusion", ["versus"]),
    ] as [(String, [String])])
    func `forms of research titles`(title: String, expected: [String]) {
        #expect(Set(TitleCensus.forms(of: title)) == Set(expected))
    }

    @Test func `markup is removed as tags and entities are unescaped`() {
        #expect(TitleCensus.clean("Age &lt;65 years versus &gt;65 years") == "Age <65 years versus >65 years")
        #expect(TitleCensus.clean("Age <65 years versus >65 years") == "Age <65 years versus >65 years")
        #expect(TitleCensus.clean("<i>In vivo</i> fusion") == "In vivo fusion")
    }

    // spec-example: choose-title / report from the fixture page
    @Test func `report from the fixture page`() throws {
        let r = Self.run { $0.files = [Self.fixture]; $0.json = true }
        #expect(r.status == 0, "\(r.stderr)")
        let report = try Self.report(r)
        #expect(report["items"]?.intValue == 12)
        #expect(report["distinct"]?.intValue == 11)
        #expect(report["unique_dois"]?.intValue == 11)
        #expect(report["research"]?.intValue == 8)
        #expect(report["excluded"] == .object([("correction", .int(1)), ("letter", .int(1)), ("announcement", .int(1))]))
        #expect(report["complete"] == .null)
        #expect(report["forms"]?["colon"]?["count"]?.intValue == 3)
        #expect(report["forms"]?["colon"]?["share"] == .double(37.5))
        #expect((report["forms"]?["colon"]?["examples"]?.arrayValue?.count ?? 99) <= 3)
        #expect(report["words"]?.objectValue?.map(\.0) == ["median", "q1", "q3"])
    }

    // spec-example: choose-title / a malformed item
    @Test func `a malformed item`() throws {
        let dir = try Self.temporaryDirectory()
        let bad = dir.appendingPathComponent("bad.json")
        try Data(#"{"message": {"items": ["not an object"]}}"#.utf8).write(to: bad)
        let r = Self.run { $0.files = [bad.path] }
        #expect(r.status == 1)
        #expect(r.stderr.contains("bad.json"))
        #expect(!r.stderr.contains("Traceback"))
    }

    // spec-example: choose-title / like filter
    @Test func `like filter`() throws {
        let r = Self.run { $0.files = [Self.fixture]; $0.json = true; $0.like = ["fusion"] }
        #expect(r.status == 0, "\(r.stderr)")
        let like = try #require(try Self.report(r)["like"])
        #expect(like["found"]?.intValue == 2)
        #expect(like["titles"] == .array([.string("Cage subsidence after fusion: a multicenter analysis"),
                                          .string("Lumbar fusion versus decompression: a retrospective cohort study")]))
    }

    @Test func `no network API is used`() throws {
        let source = try String(contentsOfFile: #filePath.replacingOccurrences(
            of: "Tests/ResearchSubmissionKitTests/TitleCensusTests.swift",
            with: "Sources/ResearchSubmissionKit/TitleCensus.swift"), encoding: .utf8)
        for name in ["URLSession", "URLRequest", "Process(", "NWConnection"] {
            #expect(!source.contains(name), "\(name)")
        }
    }

    // spec-example: choose-title / a complete set of saved pages
    @Test func `a complete set of saved pages`() throws {
        let cache = try Self.temporaryDirectory()
        try Self.savePage(cache, "0000-0000", 1, try readJSONFile(Self.fixture))
        let r = Self.run({ $0.issn = "0000-0000"; $0.json = true }, cache: cache)
        #expect(r.status == 0, "\(r.stderr)")
        let report = try Self.report(r)
        #expect(report["items"]?.intValue == 12)
        #expect(report["complete"] == .bool(true))
    }

    // spec-example: choose-title / an incomplete set of saved pages
    @Test func `an incomplete set of saved pages`() throws {
        let cache = try Self.temporaryDirectory()
        let items = (0..<1000).map { n in
            JSONValue.object([("DOI", .string("10.9999/p\(n)")), ("title", .array([.string("Title \(n)")]))])
        }
        try Self.savePage(cache, "0000-0000", 1, .object([("message", .object([("next-cursor", .string("AoE123")),
                                                                               ("items", .array(items))]))]))
        let stop = Self.run({ $0.issn = "0000-0000" }, cache: cache)
        #expect(stop.status == 3)
        #expect(stop.stderr.contains("cursor=AoE123"))
        let partial = Self.run({ $0.issn = "0000-0000"; $0.allowIncomplete = true; $0.json = true }, cache: cache)
        #expect(partial.status == 0, "\(partial.stderr)")
        #expect(try Self.report(partial)["complete"] == .bool(false))
        let next = Self.run({ $0.issn = "0000-0000"; $0.nextURL = true }, cache: cache)
        #expect(next.status == 0, "\(next.stderr)")
        let answer = try Self.report(next)
        #expect(answer["complete"] == .bool(false))
        #expect(answer["pages"]?.intValue == 1)
        let url = try #require(answer["url"]?.stringValue)
        #expect(url.contains("cursor=AoE123"))
        #expect(!url.contains("select"))
        #expect(answer["save_as"]?.stringValue?.hasSuffix("page-002.json") == true)
        let names = try FileManager.default.contentsOfDirectory(atPath: cache.appendingPathComponent("title-census/0000-0000").path)
        #expect(names == ["page-001.json"])
    }

    // spec-example: choose-title / no saved page yet
    @Test func `no saved page yet`() throws {
        let cache = try Self.temporaryDirectory()
        let r = Self.run({ $0.issn = "0000-0000"; $0.nextURL = true }, cache: cache)
        #expect(r.status == 0, "\(r.stderr)")
        let answer = try Self.report(r)
        let url = try #require(answer["url"]?.stringValue)
        #expect(url.contains("cursor=%2A"))
        #expect(url.contains("rows=1000"))
        #expect(answer["save_as"]?.stringValue?.hasSuffix("page-001.json") == true)
    }

    @Test func `a gap in the numbering stops`() throws {
        let cache = try Self.temporaryDirectory()
        let page = try readJSONFile(Self.fixture)
        let many = Array(repeating: page["message"]?["items"]?.arrayValue ?? [], count: 100).flatMap { $0 }
        try Self.savePage(cache, "0000-0000", 1, .object([("message", .object([("next-cursor", .string("AoE")),
                                                                               ("items", .array(many))]))]))
        try Self.savePage(cache, "0000-0000", 3, page)
        let r = Self.run({ $0.issn = "0000-0000" }, cache: cache)
        #expect(r.status == 3)
        #expect(r.stderr.contains("page-002.json"))
    }

    // spec-example: choose-title / malformed ISSN
    @Test(arguments: ["12345", "0006-3444\n"])
    func `malformed ISSN`(issn: String) throws {
        let cache = try Self.temporaryDirectory()
        let r = Self.run({ $0.issn = issn }, cache: cache)
        #expect(r.status == 2)
        #expect(r.stderr.contains("ISSN"))
        let files = FileManager.default.enumerator(atPath: cache.path)?.allObjects as? [String] ?? []
        #expect(!files.contains { $0.hasSuffix(".json") })
    }

    // spec-example: choose-title / an akashic query file
    @Test func `an akashic query file`() throws {
        let dir = try Self.temporaryDirectory()
        let path = dir.appendingPathComponent("query.json")
        try Data(#"""
        [{"citekey": "a2025one", "title": "Lumbar fusion versus decompression: a cohort study", "year": 2025},
         {"citekey": "b2026two", "title": "Early surgery is associated with a shorter stay", "year": 2026},
         {"citekey": "c2026err", "title": "Erratum", "year": 2026}]
        """#.utf8).write(to: path)
        let r = Self.run { $0.akashic = path.path; $0.json = true }
        #expect(r.status == 0, "\(r.stderr)")
        let report = try Self.report(r)
        #expect(report["items"]?.intValue == 3)
        #expect(report["research"]?.intValue == 2)
        #expect(report["excluded"] == .object([("correction", .int(1))]))
        #expect(report["complete"] == .null)
    }

    // spec-example: choose-title / entries with a skip file
    @Test func `entries with a skip file`() throws {
        let dir = try Self.temporaryDirectory()
        let skip = dir.appendingPathComponent("dry.txt")
        try Data("⚠ x 的 DOI 10.9999/A1 已在：y\n".utf8).write(to: skip)
        let out = dir.appendingPathComponent("entries.json")
        let r = Self.run { $0.files = [Self.fixture]; $0.entries = out.path; $0.skipDOIs = skip.path }
        #expect(r.status == 0, "\(r.stderr)")
        let entries = try #require(try readJSONFile(out.path).arrayValue)
        #expect(entries.count == 10)
        var byDOI: [String: JSONValue] = [:]
        for e in entries { byDOI[e["doi"]?.arrayValue?.first?.stringValue?.lowercased() ?? ""] = e }
        #expect(byDOI["10.9999/a1"] == nil)
        for e in entries {
            #expect(e["type"] == .string("periodical-article"))
            #expect(e["doi"]?.arrayValue?.count == 1)
            #expect(e["fields"]?["journaltitle"] == .string("Journal of Examples"))
        }
        #expect(byDOI["10.9999/a7"]?["authors"] == .array([.string("Example Study Group")]))
        #expect(byDOI["10.9999/a8"]?["fields"]?["eid"] == .string("e42"))
        #expect(r.stderr.contains("1 already in the store"))
    }

    @Test func `entries from the store stop`() throws {
        let dir = try Self.temporaryDirectory()
        let path = dir.appendingPathComponent("query.json")
        try Data("[]".utf8).write(to: path)
        let r = Self.run { $0.akashic = path.path; $0.entries = dir.appendingPathComponent("e.json").path }
        #expect(r.status == 2)
    }
}
