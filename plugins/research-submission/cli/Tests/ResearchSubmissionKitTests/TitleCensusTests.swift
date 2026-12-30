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

    static func works(_ range: Range<Int>, issn: String = "0000-0000") -> [JSONValue] {
        range.map { n in
            .object([("DOI", .string("10.9999/p\(n)")), ("ISSN", .array([.string(issn)])),
                     ("title", .array([.string("Title \(n)")]))])
        }
    }

    static func response(_ items: [JSONValue], total: Int, cursor: String = "AoE123") -> JSONValue {
        .object([("status", .string("ok")),
                 ("message", .object([("next-cursor", .string(cursor)), ("total-results", .int(total)), ("items", .array(items))]))])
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
        ("Statins reduce mortality after hip fracture", ["declarative"]),
        ("Early mobilisation does not reduce pain", ["declarative"]),
        ("Weight loss may prevent knee pain", ["declarative"]),
        ("Delayed surgery results in a longer hospital stay", ["declarative"]),
        ("Patients who are frail are at higher risk of falls", ["declarative"]),
        ("Strategies to prevent surgical site infection", []),
        ("Utilizing machine learning to accurately predict length of stay", []),
        ("Effect of a drug that reduces bleeding", []),
        ("The relationship between what is measured and pain", []),
        ("Impact of early walking on outcomes following lower limb surgery", []),
        ("Predictive value of grip strength for falls following a decrease in weight", []),
        ("Translation, adaptation and validation of a lower back pain scale", []),
        ("Clinical outcomes of braces versus casts in fractures presenting as lower leg pain", ["versus"]),
        ("Long-term results in children with hip dysplasia", []),
        ("Recent increases in the cost of implants", []),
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

    // spec-example: choose-title / a full last page that completes the journal
    @Test func `a full last page that completes the journal`() throws {
        let cache = try Self.temporaryDirectory()
        try Self.savePage(cache, "0000-0000", 1, Self.response(Self.works(0..<1000), total: 1000))
        let next = Self.run({ $0.issn = "0000-0000"; $0.nextURL = true }, cache: cache)
        #expect(try Self.report(next) == .object([("complete", .bool(true)), ("pages", .int(1)), ("total_results", .int(1000)),
                                                  ("url", .null), ("save_as", .null)]))
    }

    /// What the message says to fetch again.
    enum Again { case nothing, page, folder }

    static let notWhole: [(String, [JSONValue], Int32, [String], Again)] = [
        ("an empty list", [.array([])], 1, ["page-001.json"], .nothing),
        ("a file written by --entries",
         [.array([.object([("type", .string("periodical-article")), ("title", .string("Title 0")),
                           ("doi", .array([.string("10.9999/p0")]))])])], 1, ["page-001.json"], .nothing),
        ("no total-results", [.object([("message", .object([("items", .array(works(0..<1)))]))])], 1, ["total-results"], .nothing),
        ("an error body", [.object([("status", .string("failed")), ("message", .array([.object([("type", .string("x"))])]))])],
         1, ["page-001.json"], .nothing),
        ("no works for the ISSN", [response([], total: 0)], 1, ["no works"], .nothing),
        ("a short page before the last", [response(works(0..<1), total: 9999), response(works(1..<2), total: 9999)], 1,
         ["page-001.json: 1 items"], .page),
        ("another journal", [response(works(0..<20, issn: "1111-1111"), total: 5000)], 1, ["ISSN 0000-0000"], .nothing),
        ("a short first page", [response(works(0..<970), total: 4236)], 3,
         ["970 of the 4236", "page-001.json has 970 of its 1000"], .page),
        ("a short last page", [response(works(0..<1000), total: 1236), response(works(1000..<1229), total: 1236)], 3,
         ["1229 of the 1236", "page-002.json has 229 of its 236"], .page),
        ("page 1 saved again as page 2",
         [response(works(0..<1000), total: 2500), response(works(0..<1000), total: 2500),
          response(works(2000..<2500), total: 2500)], 3, ["1500 of the 2500"], .folder),
        ("an empty second page", [response(works(0..<1000), total: 2500), response([], total: 2500)], 3,
         ["1000 of the 2500", "page-002.json has 0 of its 1000"], .page),
        ("an empty second page that names no works", [response(works(0..<1000), total: 2500), response([], total: 0)], 3,
         ["1000 of the 2500", "page-002.json has 0 of its 1000"], .page),
    ]

    // spec-example: choose-title / saved pages that are not the whole journal
    @Test(arguments: notWhole.indices)
    func `saved pages that are not the whole journal`(index: Int) throws {
        let (label, pages, status, messages, again) = Self.notWhole[index]
        let cache = try Self.temporaryDirectory()
        for (n, page) in pages.enumerated() { try Self.savePage(cache, "0000-0000", n + 1, page) }
        for nextURL in [false, true] {
            let r = Self.run({ $0.issn = "0000-0000"; $0.json = true; $0.nextURL = nextURL }, cache: cache)
            #expect(r.status == status, "\(label): \(r.stderr)")
            #expect(r.stdout.isEmpty, "\(label)")
            for message in messages { #expect(r.stderr.contains(message), "\(label): \(r.stderr)") }
            #expect(r.stderr.contains("move only this file away") == (again == .page), "\(label): \(r.stderr)")
            #expect(r.stderr.contains("start from the first page") == (again != .nothing), "\(label): \(r.stderr)")
        }
        let partial = Self.run({ $0.issn = "0000-0000"; $0.json = true; $0.allowIncomplete = true }, cache: cache)
        if status == 3 {
            #expect(try Self.report(partial)["complete"] == .bool(false), "\(label)")
        } else {
            #expect(partial.status == 1, "\(label)")
        }
    }

    // spec-example: choose-title / a short page fetched again
    @Test(arguments: [false, true])
    func `a short page fetched again`(nextPageSaved: Bool) throws {
        let cache = try Self.temporaryDirectory()
        let folder = cache.appendingPathComponent("title-census/0000-0000")
        let last = Self.response(Self.works(2000..<2236), total: 2236, cursor: "AoE3")
        try Self.savePage(cache, "0000-0000", 1, Self.response(Self.works(0..<1000), total: 2236, cursor: "AoE1"))
        try Self.savePage(cache, "0000-0000", 2, Self.response(Self.works(1000..<1970), total: 2236, cursor: "AoE2"))
        if nextPageSaved { try Self.savePage(cache, "0000-0000", 3, last) }
        let stop = Self.run({ $0.issn = "0000-0000"; $0.nextURL = true }, cache: cache)
        #expect(stop.status == (nextPageSaved ? 1 : 3), "\(stop.stderr)")
        #expect(stop.stderr.contains("page-002.json"))
        #expect(stop.stderr.contains("move only this file away"))
        try FileManager.default.moveItem(at: folder.appendingPathComponent("page-002.json"),
                                         to: cache.appendingPathComponent("short.json"))
        let again = try Self.report(Self.run({ $0.issn = "0000-0000"; $0.nextURL = true }, cache: cache))
        #expect(again["url"]?.stringValue?.hasSuffix("cursor=AoE1") == true)
        #expect(again["save_as"]?.stringValue?.hasSuffix("page-002.json") == true)
        try Self.savePage(cache, "0000-0000", 2, Self.response(Self.works(1000..<2000), total: 2236, cursor: "AoE2"))
        if !nextPageSaved {
            let answer = try Self.report(Self.run({ $0.issn = "0000-0000"; $0.nextURL = true }, cache: cache))
            #expect(answer["url"]?.stringValue?.hasSuffix("cursor=AoE2") == true)
            #expect(answer["save_as"]?.stringValue?.hasSuffix("page-003.json") == true)
            try Self.savePage(cache, "0000-0000", 3, last)
        }
        let report = try Self.report(Self.run({ $0.issn = "0000-0000"; $0.json = true }, cache: cache))
        #expect(report["unique_dois"]?.intValue == 2236)
        #expect(report["complete"] == .bool(true))
    }

    // spec-example: choose-title / a page saved twice
    @Test func `a page saved twice`() throws {
        let cache = try Self.temporaryDirectory()
        for n in 1...2 { try Self.savePage(cache, "0000-0000", n, Self.response(Self.works(0..<1000), total: 2500)) }
        let answer = try Self.report(Self.run({ $0.issn = "0000-0000"; $0.nextURL = true }, cache: cache))
        #expect(answer["complete"] == .bool(false))
        #expect(answer["total_results"]?.intValue == 2500)
        #expect(answer["url"]?.stringValue?.contains("cursor=AoE123") == true)
        #expect(answer["save_as"]?.stringValue?.hasSuffix("page-003.json") == true)
    }

    // spec-example: choose-title / an incomplete set of saved pages
    @Test func `an incomplete set of saved pages`() throws {
        let cache = try Self.temporaryDirectory()
        try Self.savePage(cache, "0000-0000", 1, Self.response(Self.works(0..<1000), total: 1500))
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
        #expect(answer["total_results"]?.intValue == 1500)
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

    // spec-example: choose-title / a gap in the numbering
    @Test func `a gap in the numbering stops`() throws {
        let cache = try Self.temporaryDirectory()
        try Self.savePage(cache, "0000-0000", 1, Self.response(Self.works(0..<1000), total: 2012, cursor: "AoE1"))
        try Self.savePage(cache, "0000-0000", 3, Self.response(Self.works(2000..<2012), total: 2012, cursor: "AoE3"))
        let r = Self.run({ $0.issn = "0000-0000" }, cache: cache)
        #expect(r.status == 3)
        #expect(r.stderr.contains("page-002.json"))
        #expect(r.stderr.contains("cursor=AoE1 "))
        let answer = try Self.report(Self.run({ $0.issn = "0000-0000"; $0.nextURL = true }, cache: cache))
        #expect(answer["url"]?.stringValue?.hasSuffix("cursor=AoE1") == true)
        #expect(answer["save_as"]?.stringValue?.hasSuffix("page-002.json") == true)
        #expect(answer["missing"] == .array([.string("page-002.json")]))
        let partial = try Self.report(Self.run({ $0.issn = "0000-0000"; $0.allowIncomplete = true; $0.json = true }, cache: cache))
        #expect(partial["items"]?.intValue == 1012)
        #expect(partial["complete"] == .bool(false))
    }

    /// The folder cannot be read, so its pages must not be reported as absent. Root reads every folder.
    @Test(.enabled(if: NSUserName() != "root"))
    func `an unreadable folder of saved pages stops`() throws {
        let cache = try Self.temporaryDirectory()
        try Self.savePage(cache, "0000-0000", 1, Self.response(Self.works(0..<1), total: 1))
        let folder = cache.appendingPathComponent("title-census/0000-0000").path
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder) }
        let r = Self.run({ $0.issn = "0000-0000"; $0.nextURL = true }, cache: cache)
        #expect(r.status == 1)
        #expect(r.stdout.isEmpty)
        #expect(r.stderr.contains("title-census/0000-0000"))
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
        let text = Self.run { $0.akashic = path.path }
        #expect(text.stdout.contains("complete: unknown"))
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

    // spec-example: choose-title / a skipped DOI that ends in a closing bracket
    @Test func `a skipped DOI that ends in a closing bracket`() throws {
        let dois = ["10.1061/(ASCE)0733-9399(2003)129:1(1)", "10.1000/b2", "10.1000/c3", "10.1000/d4"]
        let items = dois.enumerated().map { n, doi in
            JSONValue.object([("DOI", .string(doi.lowercased())), ("title", .array([.string("Title \(n)")])),
                              ("published", .object([("date-parts", .array([.array([.int(2003)])]))])),
                              ("container-title", .array([.string("Journal of Examples")]))])
        }
        let dir = try Self.temporaryDirectory()
        let page = dir.appendingPathComponent("page.json")
        let skip = dir.appendingPathComponent("dry.txt")
        let out = dir.appendingPathComponent("entries.json")
        try Data(JSONValue.array(items).dumps().utf8).write(to: page)
        try Data("⚠ x 的 DOI \(dois[0]) 已在：y\n(see \(dois[1])).\n[\"\(dois[2])\",\n".utf8).write(to: skip)
        let r = Self.run { $0.files = [page.path]; $0.entries = out.path; $0.skipDOIs = skip.path }
        #expect(r.status == 0, "\(r.stderr)")
        let entries = try #require(try readJSONFile(out.path).arrayValue)
        #expect(entries.compactMap { $0["doi"]?.arrayValue?.first?.stringValue } == ["10.1000/d4"])
        #expect(r.stderr.contains("3 already in the store"))
    }

    // spec-example: choose-title / entries into the folder of the saved pages
    @Test func `entries into the folder of the saved pages`() throws {
        let cache = try Self.temporaryDirectory()
        try Self.savePage(cache, "0000-0000", 1, try readJSONFile(Self.fixture))
        let folder = cache.appendingPathComponent("title-census/0000-0000")
        let page = folder.appendingPathComponent("page-001.json")
        let before = try Data(contentsOf: page)
        let link = try Self.temporaryDirectory().appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder)
        let unsaved = link.deletingLastPathComponent().appendingPathComponent("unsaved.json").path
        try FileManager.default.createSymbolicLink(atPath: unsaved, withDestinationPath: "link/page-002.json")
        for out in [page.path, folder.path + "/all.json", link.path + "/page-001.json", unsaved,
                    link.path + "/../0000-0000/page-001.json"] {
            let fromCache = Self.run({ $0.issn = "0000-0000"; $0.entries = out }, cache: cache)
            let fromFile = Self.run({ $0.files = [Self.fixture]; $0.entries = out }, cache: cache)
            for r in [fromCache, fromFile] {
                #expect(r.status == 2, "\(out): \(r.stderr)")
                #expect(r.stderr.contains("--entries"))
            }
            #expect(try Data(contentsOf: page) == before)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["page-001.json"])
    }

    @Test func `entries from the store stop`() throws {
        let dir = try Self.temporaryDirectory()
        let path = dir.appendingPathComponent("query.json")
        try Data("[]".utf8).write(to: path)
        let r = Self.run { $0.akashic = path.path; $0.entries = dir.appendingPathComponent("e.json").path }
        #expect(r.status == 2)
    }
}
