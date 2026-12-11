import Foundation
import Testing
@testable import ResearchSubmissionKit

/// Tests of the verify port (#42). scripts/verify.py has no Python test file, so there are no spec-example
/// markers to carry over; the expected outputs in Fixtures/verify were produced by the Python script.
struct VerifyTests {
    static let fixtures = Bundle.module.url(forResource: "Fixtures", withExtension: nil)!.appendingPathComponent("verify")

    static let htmlCases = ["entities", "entity_tail", "script_style", "comments", "unclosed", "hexref", "cdata", "br",
                            "nested", "decl", "endtags", "starttags", "starttags2", "lt_alone", "slash_tag", "ws",
                            "uppercase", "latin1", "badutf8", "cp1252"]

    @Test(arguments: htmlCases)
    func `Extracted text matches Python's extract_text`(name: String) throws {
        let dir = Self.fixtures.appendingPathComponent("html")
        let body = try Data(contentsOf: dir.appendingPathComponent(name + ".html"))
        let expected = try String(contentsOf: dir.appendingPathComponent(name + ".expected"), encoding: .utf8)
        #expect(VerifyExtractor.extractText(VerifyExtractor.decodeUTF8(body)) == expected)
    }

    @Test func `Script, style and head are skipped and whitespace collapses`() {
        let text = VerifyExtractor.extractText("<head><title>T</title></head><p>a\n  b</p><script>x</script><p>c &amp; d</p>")
        #expect(text == "a b c & d")
    }

    @Test func `Input left at the end of one feed is dropped`() {
        // An unterminated start tag stops goahead(0); the script never calls close().
        #expect(VerifyExtractor.extractText("<p>kept</p><a href") == "kept")
        #expect(VerifyExtractor.extractText("<p>x &amp") == "")
    }

    @Test func `Invalid UTF-8 becomes one replacement character per maximal subpart`() {
        let data = Data([0x61, 0xE2, 0x82, 0x62, 0xED, 0xA0, 0x80, 0x63, 0xF0, 0x9F, 0x98])
        #expect(VerifyExtractor.decodeUTF8(data) == "a\u{FFFD}b\u{FFFD}\u{FFFD}\u{FFFD}c\u{FFFD}")
    }

    static func syntheticRun(_ arguments: [String]) throws -> CommandResult {
        let page = try Data(contentsOf: fixtures.appendingPathComponent("page.html"))
        return Verify.run(Verify.Options(arguments: arguments, root: fixtures.path)) { url in
            if url == "https://x.test/page" { return page }
            throw Verify.FetchError(name: "HTTPError", message: "HTTP Error 403: Forbidden")
        }
    }

    @Test func `Every status is reported as the script reports it`() throws {
        let result = try Self.syntheticRun(["--write"])
        let expected = try String(contentsOf: Self.fixtures.appendingPathComponent("alpha_write.expected"), encoding: .utf8)
        #expect(result.stdout == expected)
        #expect(result.status == 1)
    }

    @Test func `A target that matches no record exits 1`() throws {
        let result = try Self.syntheticRun(["no-such-venue"])
        #expect(result.stdout == "找不到符合的 venue\n")
        #expect(result.status == 1)
    }

    @Test func `Write changes no file`() throws {
        let path = Self.fixtures.appendingPathComponent("venues/syn/alpha.yaml")
        let before = try Data(contentsOf: path)
        _ = try Self.syntheticRun(["--write", "syn/alpha"])
        #expect(try Data(contentsOf: path) == before)
    }

    @Test func `A record whose http_failure_mode is null crashes like the script`() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("verify-crash-\(UUID().uuidString)")
        let venues = dir.appendingPathComponent("venues")
        try? FileManager.default.createDirectory(at: venues, withIntermediateDirectories: true)
        try? "id: c\nsources:\n  - id: a\n    fetch: {method: browser, http_failure_mode: null}\n"
            .write(to: venues.appendingPathComponent("c.yaml"), atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: dir) }
        let result = Verify.run(Verify.Options(root: dir.path)) { _ in Data() }
        #expect(result.stdout == "\nc\n")
        #expect(result.stderr.hasSuffix("TypeError: 'NoneType' object is not subscriptable\n"))
        #expect(result.status == 1)
    }
}
