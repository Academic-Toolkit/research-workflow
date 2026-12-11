import Foundation
import Testing

/// The Swift port of tests/test_skills_listed.py: every skill of the plugin is named after its directory, described,
/// and listed in the README; updating a record has one owner, update-venue.
struct SkillsListedTests {
    /// The plugin directory: this file is plugins/research-submission/cli/Tests/ResearchSubmissionKitTests/<file>.
    static let plugin = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let skills = plugin.appendingPathComponent("skills")
    static let readme = plugin.appendingPathComponent("README.md")

    static func read(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

    /// The front-matter fields (`re.match(r"---\n(.*?)\n---\n", text, re.S)`, keys matching `[a-z_-]+`).
    static func frontmatter(_ url: URL) throws -> [String: String] {
        let text = try read(url)
        guard text.hasPrefix("---\n") else { return [:] }
        let body = text.index(text.startIndex, offsetBy: 4)
        guard let close = text.range(of: "\n---\n", range: body..<text.endIndex) else { return [:] }
        let block = String(text[body..<close.lowerBound])
        var fields: [String: String] = [:]
        for line in block.split(separator: "\n", omittingEmptySubsequences: false) {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon]
            guard !key.isEmpty, key.allSatisfy({ ("a"..."z").contains($0) || $0 == "_" || $0 == "-" }) else { continue }
            fields[String(key)] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return fields
    }

    static func skillDirectories() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: skills.resolvingSymlinksInPath(), includingPropertiesForKeys: [.isDirectoryKey])
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static var skillNames: [String] { ((try? skillDirectories()) ?? []).map(\.lastPathComponent) }

    // MARK: SkillsAreListed

    @Test func `there are skills`() throws {
        #expect(try !Self.skillDirectories().isEmpty)
    }

    @Test(arguments: skillNames)
    func `each skill has its own name and a description`(skill: String) throws {
        let fields = try Self.frontmatter(Self.skills.appendingPathComponent("\(skill)/SKILL.md"))
        #expect(fields["name"] == skill)
        #expect(!(fields["description"] ?? "").isEmpty)
    }

    @Test(arguments: skillNames)
    func `the readme lists each skill`(skill: String) throws {
        #expect(try Self.read(Self.readme).contains("| `\(skill)` |"))
    }

    // MARK: UpdatingARecordHasOneOwner

    @Test func `update-venue exists`() {
        var isDirectory: ObjCBool = false
        let path = Self.skills.appendingPathComponent("update-venue/SKILL.md").path
        #expect(FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && !isDirectory.boolValue)
    }

    @Test(arguments: ["A", "B", "C", "D", "E"])
    func `update-venue states its kinds as a closed list`(kind: String) throws {
        let text = try Self.read(Self.skills.appendingPathComponent("update-venue/SKILL.md"))
        #expect(text.contains("封閉列舉"))
        #expect(text.components(separatedBy: "\n").contains { $0.hasPrefix("| \(kind) ") })
    }

    @Test func `add-venue leaves changed sources to update-venue`() throws {
        let description = try #require(try Self.frontmatter(Self.skills.appendingPathComponent("add-venue/SKILL.md"))["description"])
        #expect(!description.contains("CHANGED"))
        #expect(description.contains("update-venue"))
    }

    @Test func `submit-to sends a changed source to update-venue`() throws {
        let text = try Self.read(Self.skills.appendingPathComponent("submit-to/SKILL.md"))
        let row = try #require(text.components(separatedBy: "\n").first { $0.hasPrefix("| `CHANGED` |") })
        #expect(row.contains("update-venue"))
    }
}
