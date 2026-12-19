import Foundation
import Testing
@testable import ResearchSubmissionKit

/// The Swift port of tests/test_validate_contacts.py (capability venue-contacts, #42): the contact-address rule of
/// `validate`. Every address in this file is invented and sits under example.org.
struct ValidateTests {
    /// A record written as JSON text, keeping its key order.
    static func j(_ text: String) -> JSONValue {
        try! JSONValue.parse(Data(text.utf8))
    }

    static func w3(_ rec: JSONValue) throws -> [String] {
        try Validate.warnings(rec, today: "2026-12-12").filter { $0.hasPrefix("[W3]") }
    }

    static func found(_ personal: [String], _ office: [String]) -> [[String]] { [personal, office] }

    static func contacts(_ rec: JSONValue) -> [[String]] {
        let (p, o) = Validate.contactAddresses(rec)
        return [p, o]
    }

    /// The plugin folder (schema/, venues/, skills/): above this file in the package, or RESEARCH_SUBMISSION_ROOT.
    static func pluginRoot() throws -> String {
        try #require(Validate.locateRoot(environment: ProcessInfo.processInfo.environment, executable: #filePath,
                                         cwd: FileManager.default.currentDirectoryPath))
    }

    static func corpus() throws -> [String] { Validate.venueFiles(root: try pluginRoot()) }

    // MARK: classification

    // spec-example: venue-contacts / classification by position
    @Test(arguments: [
        (#"{"identity": {"editor": {"name": "A. Editor", "email": "a.editor@example.org"}}}"#, ["identity.editor.email"], []),
        (#"{"identity": {"editor": {"name": "A. Editor", "note": "write to a.editor@example.org"}}}"#, ["identity.editor.note"], []),
        (#"{"identity": {"editors": [{"name": "A. Editor"}, {"name": "B. Editor", "email": "b.editor@example.org"}]}}"#,
         ["identity.editors[1].email"], []),
        (#"{"identity": {"editors": {"board": {"name": "A. Editor", "contact": {"email": "a.editor@example.org"}}}}}"#,
         ["identity.editors.board.contact.email"], []),
        (#"{"identity": {"editorial_office": {"email": "office@example.org"}}}"#, [], ["identity.editorial_office.email"]),
        (#"{"identity": {"editors": {"desk": {"role": "Reproducibility editors", "email": "repro@example.org"}}}}"#,
         [], ["identity.editors.desk.email"]),
        (#"{"identity": {"name": "Journal of Examples", "contact": "office@example.org"}}"#, [], ["identity.contact"]),
        (#"{"requirements": {"submission": {"contact": "office@example.org"}}}"#, [], ["requirements.submission.contact"]),
        (#"{"cycle": {"portal": {"email": "meeting2026@example.org"}}}"#, [], ["cycle.portal.email"]),
        (#"{"warnings": ["report fakes to abuse@example.org"]}"#, [], []),
        (#"{"identity": {"editor": {"name": "A. Editor", "twitter": "@aeditor"}}}"#, [], []),
    ] as [(String, [String], [String])])
    func `classification by position`(record: String, personal: [String], office: [String]) {
        #expect(Self.contacts(Self.j(record)) == Self.found(personal, office))
    }

    // spec-example: venue-contacts / named persons in every section of the scope
    @Test(arguments: [
        (#"{"cycle": {"chairs": [{"name": "C. Chair", "email": "c.chair@example.org"}]}}"#, ["cycle.chairs[0].email"], []),
        (#"{"requirements": {"submission": {"helper": {"name": "H. Helper", "email": "h.helper@example.org"}}}}"#,
         ["requirements.submission.helper.email"], []),
        (#"{"identity": {"owner": {"name": "Example Trust", "email": "trust@example.org"}}}"#, ["identity.owner.email"], []),
        // a limit of the position rule, tracked in issue 22
        (#"{"identity": {"editor": {"name": {"en": "A. Editor"}, "email": "a.editor@example.org"}}}"#, [], ["identity.editor.email"]),
        (#"{"cycle": {"name": "Meeting 2026", "portal": {"email": "meeting2026@example.org"}}}"#, [], ["cycle.portal.email"]),
        (#"{"requirements": {"submission": {"name": "Online system", "contact": "office@example.org"}}}"#,
         [], ["requirements.submission.contact"]),
    ] as [(String, [String], [String])])
    func `named persons in every section of the scope`(record: String, personal: [String], office: [String]) {
        #expect(Self.contacts(Self.j(record)) == Self.found(personal, office))
    }

    // spec-example: venue-contacts / what counts as an address
    @Test(arguments: [
        ("a.editor@example.org", true),
        ("write to <a.editor@example.org>.", true),
        ("主編信箱a.editor@example.org。", true),
        ("https://social.example/@aeditor/intro.html", false),
        ("@aeditor", false),
        ("帳號@aeditor，網站 example.org", false),
        ("a.editor@localhost", false),
        ("a.editor@example.org2", false),
        ("https://example.org/people/a.editor@example.org", true),
        ("@aeditor@social.example", false),
        ("https://social.example/@aeditor@other.example", false),
    ])
    func `what counts as an address`(text: String, expected: Bool) {
        let rec = JSONValue.object([("identity", .object([("contact", .string(text))]))])
        #expect(Self.contacts(rec) == Self.found([], expected ? ["identity.contact"] : []))
    }

    // spec-example: venue-contacts / an address used as a key
    @Test func `an address used as a key`() {
        let rec = Self.j(#"""
            {"identity": {"editor": {"name": "A. Editor", "contacts": {"a.editor@example.org": "primary"}},
                          "desk": {"office@example.org": {"hours": "9-5"}}}}
            """#)
        #expect(Self.contacts(rec) == Self.found(["identity.editor.contacts.<address>"], ["identity.desk.<address>"]))
    }

    // spec-example: venue-contacts / keys that would join into an address
    @Test func `keys that would join into an address`() {
        let rec = Self.j(#"""
            {"identity": {"editor": {"name": "A. Editor", "a.editor@example": {"org": "see a.editor@example.org"}}}}
            """#)
        let (personal, office) = Validate.contactAddresses(rec)
        #expect(personal == ["identity.editor.a.editor@example.<key>"])
        #expect(office.isEmpty)
        for path in personal + office {
            #expect(!Validate.containsAddress(path))
        }
    }

    // spec-example: venue-contacts / a section written as a string or a list
    @Test func `a section written as a string or a list`() {
        #expect(Self.contacts(Self.j(#"{"requirements": {"submission": "write to office@example.org"}}"#))
            == Self.found([], ["requirements.submission"]))
        #expect(Self.contacts(Self.j(#"{"cycle": ["meeting2026@example.org"]}"#)) == Self.found([], ["cycle[0]"]))
        #expect(Self.contacts(Self.j(#"{"identity": null, "requirements": null, "cycle": null}"#)) == Self.found([], []))
        #expect(Self.contacts(.null) == Self.found([], []))
    }

    // MARK: warning W3

    // spec-example: venue-contacts / one warning naming the personal paths
    @Test func `one warning naming the personal paths`() throws {
        let rec = Self.j(#"""
            {"identity": {"editor": {"name": "A. Editor", "email": "a.editor@example.org",
                                     "note": "also a.editor@example.org"},
                          "editorial_office": {"email": "office@example.org"}}}
            """#)
        let found = try Self.w3(rec)
        try #require(found.count == 1)
        let text = found[0]
        let email = try #require(text.range(of: "identity.editor.email"))
        let note = try #require(text.range(of: "identity.editor.note"))
        #expect(email.lowerBound < note.lowerBound)
        #expect(!text.contains("a.editor@example.org"))
        #expect(!text.contains("office@example.org"))
        #expect(!text.contains("@"))
    }

    // spec-example: venue-contacts / personal paths follow the order of the record
    @Test func `personal paths follow the order of the record`() throws {
        let rec = Self.j(#"""
            {"cycle": {"chairs": [{"name": "C. Chair", "email": "c.chair@example.org"}]},
             "requirements": {"submission": {"contact": "office@example.org"}},
             "identity": {"editor": {"name": "A. Editor", "email": "a.editor@example.org"}}}
            """#)
        let found = try Self.w3(rec)
        try #require(found.count == 1)
        let chair = try #require(found[0].range(of: "cycle.chairs[0].email"))
        let editor = try #require(found[0].range(of: "identity.editor.email"))
        #expect(chair.lowerBound < editor.lowerBound)
    }

    // spec-example: venue-contacts / one kind only gives no warning
    @Test(arguments: [
        #"{"identity": {"editor": {"name": "A. Editor", "email": "a.editor@example.org"}}}"#,
        #"{"identity": {"editorial_office": {"email": "office@example.org"}}, "requirements": {"submission": {"contact": "office@example.org"}}}"#,
        #"{"identity": {"name": "Journal of Examples"}}"#,
        #"{"identity": {"editor": {"name": "A. Editor", "email": "a.editor@example.org"}}, "warnings": ["write to office@example.org"]}"#,
    ])
    func `one kind only gives no warning`(record: String) throws {
        #expect(try Self.w3(Self.j(record)).isEmpty)
    }

    // spec-example: venue-contacts / warning text when a key is an address
    @Test func `warning text when a key is an address`() throws {
        let rec = Self.j(#"""
            {"identity": {"editor": {"name": "A. Editor", "contacts": {"a.editor@example.org": "primary"}},
                          "editorial_office": {"email": "office@example.org"}}}
            """#)
        let found = try Self.w3(rec)
        try #require(found.count == 1)
        #expect(found[0].contains("identity.editor.contacts.<address>"))
        #expect(!found[0].contains("@"))
    }

    // spec-example: venue-contacts / a conference record whose cycle is a list
    @Test func `a conference record whose cycle is a list`() throws {
        let rec = Self.j(#"""
            {"kind": "conference", "identity": {"chair": {"name": "C. Chair", "email": "c.chair@example.org"}},
             "cycle": ["meeting2026@example.org"]}
            """#)
        #expect(try Self.w3(rec).count == 1)
    }

    // spec-example: venue-contacts / validator run exits zero with W3
    @Test func `validator run exits zero with W3`() throws {
        // The Python test builds this record from venues/ams/bulletin-of-the-ams.yaml and writes it to a temporary
        // file; the fixture is that record, with last_verified_at fixed so that W2 cannot fire on a fixed today.
        let record = try #require(Bundle.module.url(forResource: "w3_record", withExtension: "yaml",
                                                    subdirectory: "Fixtures/validate")).path
        let result = Validate.run(Validate.Options(files: [record], root: try Self.pluginRoot(), today: "2026-12-12"))
        #expect(result.status == 0, "\(result.stdout.suffix(400))")
        #expect(result.stdout.split(separator: "\n").filter { $0.contains("[W3]") }.count == 1)
        #expect(result.stdout.contains("0 個錯誤，1 個警告"))
    }

    // MARK: guidance

    // spec-example: venue-contacts / skill text on contact addresses
    @Test func `skill text on contact addresses`() throws {
        let text = try String(contentsOfFile: try Self.pluginRoot() + "/skills/add-venue/SKILL.md", encoding: .utf8)
        #expect(text.split(separator: "\n", omittingEmptySubsequences: false).contains { $0.hasPrefix("| W3 |") })
        for phrase in ["公務信箱", "個人信箱", "看信箱屬於誰，不看網域", "即使官網把它列為聯絡方式",
                       "不寫在具名人物底下", "備註與警告", "機構的信箱", "PERSONAL_ADDRESS_EXCEPTIONS",
                       "unittest discover", "#21"] {
            #expect(text.contains(phrase), "\(phrase)")
        }
        #expect(!text.contains("公務信箱寫在 `identity.editorial_office.email`"))
    }

    // MARK: corpus

    // spec-example: venue-contacts / bundled records have no W3
    @Test func `bundled records have no W3`() throws {
        let files = try Self.corpus()
        #expect(!files.isEmpty)
        for f in files {
            #expect(try Self.w3(try YAMLLoader.load(path: f)).isEmpty, "\(f)")
        }
    }

    /// Records that use the exception of the recording rule: record id -> the source that names the address as the
    /// submission contact. Empty when this test was written.
    static let personalAddressExceptions: [String: String] = [:]

    // spec-example: venue-contacts / bundled records hold no personal address
    @Test func `bundled records hold no personal address`() throws {
        let files = try Self.corpus()
        #expect(!files.isEmpty)
        let venues = try Self.pluginRoot() + "/venues/"
        for f in files {
            let rid = String(f.dropFirst(venues.count).dropLast(5))
            if Self.personalAddressExceptions[rid] != nil { continue }
            #expect(Validate.contactAddresses(try YAMLLoader.load(path: f)).personal.isEmpty, "\(rid)")
        }
    }

    // MARK: port checks (not in the Python file)

    @Test func `the schema uses only supported keywords`() throws {
        _ = try ValidateSchema(try readJSONFile(try Self.pluginRoot() + "/schema/venue.schema.json"))
    }

    @Test func `the plugin folder is found above the executable without the variable`() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("validate-root-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: base) }
        let plugin = base.appendingPathComponent("plugin")
        try FileManager.default.createDirectory(at: plugin.appendingPathComponent("schema"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: plugin.appendingPathComponent("cli/.build/debug"), withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: plugin.appendingPathComponent("schema/venue.schema.json"))
        let exe = plugin.appendingPathComponent("cli/.build/debug/research-submission").path
        let expected = Validate.realPath(plugin.path)
        #expect(Validate.locateRoot(environment: [:], executable: exe, cwd: "/") == expected)
        #expect(Validate.locateRoot(environment: [:], executable: nil, cwd: plugin.appendingPathComponent("cli").path) == expected)
        #expect(Validate.locateRoot(environment: ["RESEARCH_SUBMISSION_ROOT": base.path], executable: exe, cwd: "/")
            == Validate.realPath(base.path))
        #expect(Validate.locateRoot(environment: [:], executable: base.path, cwd: "/") == nil)
    }

    @Test func `an unsupported keyword is refused`() {
        #expect(throws: CommandStop.self) {
            _ = try ValidateSchema(Self.j(#"{"properties": {"a": {"maxLength": 3}}}"#))
        }
        #expect(throws: CommandStop.self) {
            _ = try ValidateSchema(Self.j(#"{"properties": {"a": {"format": "email"}}}"#))
        }
    }

    @Test(arguments: [
        ("it's", #""it's""#), ("a\"b'c", #"'a"b\'c'"#), ("x\ty\u{01}", #"'x\ty\x01'"#), ("\u{2028}é", "'\\u2028é'"),
    ])
    func `strings are written as Python repr writes them`(text: String, expected: String) {
        #expect(ValidatePy.reprString(text) == expected)
    }
}
