import Foundation
import Testing
@testable import ResearchSubmissionKit

/// The Swift port of tests/test_marketplace_dependencies.py (capability marketplace-dependencies, #42).
/// The fragments use the invented marketplaces `m` and `other`.
struct CheckMarketplaceTests {
    /// The plugin directory: this file is plugins/research-submission/cli/Tests/ResearchSubmissionKitTests/<file>.
    static let plugin = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let repo = plugin.deletingLastPathComponent().deletingLastPathComponent()
    static let readmeRoot = repo.appendingPathComponent("README.md")
    static let readmePlugin = plugin.appendingPathComponent("README.md")

    static let register = "/plugin marketplace add ManuscriptTools/manuscript-tools"
    static let install = "/plugin install research-submission@research-workflow"
    /// A version range in any of its forms: an operator followed by a number, or a number that ends in `.x`.
    static let versionRange = Pattern("(?:[\\^~<>]=?|=)\\s*v?\\d|\\d\\.x")

    // MARK: helpers

    static func obj(_ pairs: (String, JSONValue)...) -> JSONValue { .object(pairs) }
    static func strings(_ items: String...) -> JSONValue { .array(items.map { .string($0) }) }
    static let other = obj(("name", .string("x")), ("marketplace", .string("other")))

    /// Hosting marketplace `m` with one plugin entry `a` that declares `deps`.
    static func market(_ deps: JSONValue?, allow: JSONValue? = nil, version: String? = nil) -> JSONValue {
        var entry: [(String, JSONValue)] = [("name", .string("a")), ("source", .string("./plugins/a"))]
        if let deps { entry.append(("dependencies", deps)) }
        if let version { entry.append(("version", .string(version))) }
        var mk: [(String, JSONValue)] = [("name", .string("m")), ("plugins", .array([.object(entry)]))]
        if let allow { mk.append((CheckMarketplace.allowlistKey, allow)) }
        return .object(mk)
    }

    static func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("check-marketplace-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    static func marketplaceFile(_ root: URL) -> URL { root.appendingPathComponent(".claude-plugin/marketplace.json") }

    static func writeRoot(_ root: URL, _ mk: JSONValue, manifest: JSONValue? = nil) throws {
        try write(mk.dumps(), to: marketplaceFile(root))
        try write((manifest ?? obj(("name", .string("a")))).dumps(),
                  to: root.appendingPathComponent("plugins/a/.claude-plugin/plugin.json"))
    }

    /// Build a root in a fresh directory, run the checker on it, and remove the directory.
    static func runOn(_ build: (URL) throws -> Void) throws -> CommandResult {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        try build(root)
        return CheckMarketplace.run(root: root.path)
    }

    static func lines(_ text: String) -> [String] {
        text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    static func read(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

    // MARK: AllowlistRule

    // spec-example: marketplace-dependencies / allowlist rule
    @Test(arguments: [
        (other, nil, 1, "other"),
        (other, strings("other"), 0, ""),
        (other, strings("unrelated"), 1, "other"),
        (obj(("name", .string("x")), ("marketplace", .string("m"))), nil, 0, ""),
        (obj(("name", .string("x"))), nil, 0, ""),
    ] as [(JSONValue, JSONValue?, Int, String)])
    func `allowlist rule`(dep: JSONValue, allow: JSONValue?, count: Int, names: String) {
        let found = CheckMarketplace.violations(Self.market(.array([dep]), allow: allow), [])
        #expect(found.count == count, "\(found)")
        if count > 0 {
            #expect(found[0].contains(names))
            #expect(found[0].hasPrefix("a:"))
            #expect(found[0].contains("x"))
        }
    }

    // spec-example: marketplace-dependencies / string and object forms
    @Test(arguments: [
        (.string("x@other"), nil, 1, "other"),
        (other, nil, 1, "other"),
        (.string("x@other"), strings("other"), 0, ""),
        (.string("x"), nil, 0, ""),
        (.string("x@m"), nil, 0, ""),
    ] as [(JSONValue, JSONValue?, Int, String)])
    func `string and object forms`(dep: JSONValue, allow: JSONValue?, count: Int, names: String) {
        let found = CheckMarketplace.violations(Self.market(.array([dep]), allow: allow), [])
        #expect(found.count == count, "\(found)")
        if count > 0 {
            #expect(found[0].contains(names))
            #expect(found[0].hasPrefix("a:"))
        }
    }

    // MARK: AllowlistType

    // spec-example: marketplace-dependencies / allowlist type
    @Test(arguments: [
        (.string("other"), 2),
        (.array([.string("other"), .int(1)]), 2),
        (.array([]), 1),
        (strings("other"), 0),
    ] as [(JSONValue, Int)])
    func `allowlist type`(allow: JSONValue, count: Int) {
        let found = CheckMarketplace.violations(Self.market(.array([Self.other]), allow: allow), [])
        #expect(found.count == count, "\(found)")
        if count == 2 {
            #expect(found.filter { $0.hasPrefix("marketplace.json:") && $0.contains(CheckMarketplace.allowlistKey) }.count == 1)
            #expect(found.filter { $0.hasPrefix("a:") && $0.contains("other") }.count == 1)
        }
        if count == 1 {
            #expect(found[0].hasPrefix("a:") && found[0].contains("other"), "\(found)")
        }
    }

    // MARK: DeclarationSite

    // spec-example: marketplace-dependencies / declaration site
    @Test(arguments: [
        (strings("x@other"), 1),
        (.array([other]), 1),
        (strings("x"), 0),
        (.array([obj(("name", .string("x")), ("version", .string("^1.0")))]), 0),
        (nil, 0),
    ] as [(JSONValue?, Int)])
    func `declaration site`(deps: JSONValue?, count: Int) {
        var manifest: [(String, JSONValue)] = [("name", .string("a"))]
        if let deps { manifest.append(("dependencies", deps)) }
        let found = CheckMarketplace.violations(Self.market(nil, allow: Self.strings("other")), [("a", .object(manifest))])
        #expect(found.count == count, "\(found)")
        if count > 0 {
            #expect(found[0].hasPrefix("a:"))
            #expect(found[0].contains("marketplace entry"))
        }
    }

    // MARK: VersionAgreement

    // spec-example: marketplace-dependencies / version agreement
    @Test(arguments: [
        ("0.10.0", "0.10.0", 0),
        ("0.10.0", "0.9.0", 1),
        (nil, "0.9.0", 0),
    ] as [(String?, String, Int)])
    func `version agreement`(manifestVersion: String?, entryVersion: String, count: Int) {
        var manifest: [(String, JSONValue)] = [("name", .string("a"))]
        if let manifestVersion { manifest.append(("version", .string(manifestVersion))) }
        let found = CheckMarketplace.violations(Self.market(nil, version: entryVersion), [("a", .object(manifest))])
        #expect(found.count == count, "\(found)")
        if count > 0 {
            #expect(found[0].contains("0.10.0"))
            #expect(found[0].contains("0.9.0"))
        }
    }

    // MARK: ExitStatus

    // spec-example: marketplace-dependencies / exit status
    @Test(arguments: [
        (market(.array([other])), 1, true),
        (market(.array([other]), allow: strings("other")), 0, false),
        (market(nil), 0, false),
    ] as [(JSONValue, Int32, Bool)])
    func `exit status`(mk: JSONValue, status: Int32, prints: Bool) throws {
        let result = try Self.runOn { try Self.writeRoot($0, mk) }
        let printed = Self.lines(result.stdout)
        #expect(result.status == status, "\(result.stdout)\(result.stderr)")
        if prints {
            #expect(printed.count == 1, "\(printed)")
            #expect(printed.first?.contains("other") == true)
        } else {
            #expect(printed.isEmpty)
        }
    }

    static let unreadable: [(String, @Sendable (URL) throws -> Void)] = [
        ("no marketplace.json", { _ in }),
        ("not JSON", { root in
            try writeRoot(root, market(nil))
            try write("{not json", to: marketplaceFile(root))
        }),
        ("plugins holds a string", { root in
            try writeRoot(root, obj(("name", .string("m")), ("plugins", strings("a"))))
        }),
        ("plugin.json dependencies is a string", { root in
            try writeRoot(root, market(nil), manifest: obj(("name", .string("a")), ("dependencies", .string("x@other"))))
        }),
        ("entry name is a list", { root in
            try writeRoot(root, obj(("name", .string("m")),
                                    ("plugins", .array([obj(("name", strings("a")), ("source", .string("./plugins/a")))]))))
        }),
        ("nested too deep", { root in
            try writeRoot(root, market(nil))
            try write(String(repeating: "[", count: 100_000) + String(repeating: "]", count: 100_000), to: marketplaceFile(root))
        }),
    ]

    // spec-example: marketplace-dependencies / exit status
    @Test(arguments: unreadable.indices)
    func `unreadable input exits 2`(index: Int) throws {
        let (label, build) = Self.unreadable[index]
        let result = try Self.runOn(build)
        #expect(result.status == 2, "\(label): \(result.stdout)\(result.stderr)")
        #expect(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(label)")
        #expect(!result.stderr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(label)")
        #expect(!result.stderr.contains("Traceback"), "\(label)")
    }

    // spec-example: marketplace-dependencies / exit status
    @Test func `missing plugin json is skipped`() throws {
        let result = try Self.runOn { root in
            let entry = Self.obj(("name", .string("a")), ("source", .string("./plugins/missing")), ("version", .string("1.0.0")))
            try Self.write(Self.obj(("name", .string("m")), ("plugins", .array([entry]))).dumps(), to: Self.marketplaceFile(root))
        }
        #expect(result.status == 0, "\(result.stdout)\(result.stderr)")
        #expect(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    // MARK: BundledMarketplace

    // spec-example: marketplace-dependencies / bundled marketplace declaration
    @Test func `bundled marketplace declaration`() throws {
        let mk = try JSONValue.parse(Data(contentsOf: Self.marketplaceFile(Self.repo)))
        let allow = mk[CheckMarketplace.allowlistKey]?.arrayValue ?? []
        #expect(allow.contains(.string("manuscript-tools")))
        let entry = try #require(mk["plugins"]?.arrayValue?.first { $0["name"] == .string("research-submission") })
        let listed = entry["dependencies"]?.arrayValue ?? []
        #expect(listed.count == 2, "\(listed)")
        #expect(listed.allSatisfy { $0.objectValue != nil }, "\(listed)")
        #expect(Set(listed.compactMap { $0["name"]?.stringValue }) == ["flow", "propositions"])
        for dep in listed {
            #expect(dep["marketplace"] == .string("manuscript-tools"), "\(dep)")
            #expect(dep["version"] == nil, "a range in a marketplace entry has no effect (issue 49): \(dep)")
        }
        let manifest = try JSONValue.parse(Data(contentsOf: Self.plugin.appendingPathComponent(".claude-plugin/plugin.json")))
        #expect(manifest["dependencies"] == nil)
        let result = CheckMarketplace.run(root: Self.repo.path)
        #expect(result.status == 0, "\(result.stdout)\(result.stderr)")
    }

    // MARK: InstallSection

    // spec-example: marketplace-dependencies / install section
    @Test(arguments: [readmeRoot, readmePlugin])
    func `install section`(path: URL) throws {
        let text = try Self.read(path)
        #expect(text.contains(Self.register))
        let sentences = text.components(separatedBy: "\n").flatMap { $0.components(separatedBy: "。") }
            .filter { $0.contains("v2.1.319") }
        #expect(!sentences.isEmpty, "no sentence names v2.1.319")
        #expect(sentences.allSatisfy { $0.contains("更新") }, "\(sentences)")
    }

    // spec-example: marketplace-dependencies / install section
    @Test func `install section registers before installing`() throws {
        let text = try Self.read(Self.readmeRoot)
        let install = try #require(text.range(of: Self.install))
        let register = try #require(text.range(of: Self.register))
        #expect(register.lowerBound < install.lowerBound)
    }

    // MARK: PreinstalledNote

    // spec-example: marketplace-dependencies / pre-installed dependencies note
    @Test(arguments: [readmeRoot, readmePlugin])
    func `preinstalled note`(path: URL) throws {
        let label = "**已經自己裝了 flow 或 propositions**"
        let text = try Self.read(path)
        let paragraph = text.components(separatedBy: "\n\n").first { $0.hasPrefix(label) }
        let found = try #require(paragraph, "no paragraph begins with the label")
        for sentence in ["在同一個 scope 的依賴，安裝 `research-submission` 時直接沿用，不會另外再裝一份",
                         "還沒裝的依賴，裝的是 `manuscript-tools` 目前的版本。",
                         "`research-submission` 沒有限制依賴的版本，這兩個 plugin 可以照常更新。"] {
            #expect(found.contains(sentence), "\(sentence)")
        }
        #expect(!Self.versionRange.search(found), "\(found)")
        #expect(!text.contains("超出範圍"))
    }

    // MARK: NoVersionRangeNote

    // spec-example: marketplace-dependencies / no version range note
    @Test func `no version range note`() throws {
        let lines = try Self.read(Self.readmeRoot).components(separatedBy: "\n").map { line in
            line.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
        }
        let heading = try #require(lines.firstIndex(of: "### 維護：依賴的版本"), "no heading")
        #expect(!lines.contains("### 維護：依賴的版本範圍"))
        let section = lines[(heading + 1)...].prefix(while: { !$0.hasPrefix("#") })
        let text = section.joined(separator: "\n")
        for item in ["`research-submission` 沒有設 `flow` 與 `propositions` 的版本範圍：還沒裝的，裝的是 `manuscript-tools` "
                        + "目前的版本；已經裝好的，沿用原本的版本。這是刻意的", "#49", "2.1.353"] {
            #expect(text.contains(item), "\(item)")
        }
        for start in ["- 範圍寫在 `.claude-plugin/marketplace.json` 的條目裡沒有作用",
                      "- 範圍寫在 `plugin.json` 才有作用，但也會限制使用者自己裝的 `flow` 與 `propositions`",
                      "1. 用出問題的那一版依賴，在隔離的設定目錄",
                      "2. 同時升 `.claude-plugin/marketplace.json` 條目與 `plugins/research-submission/.claude-plugin/plugin.json` 的版本",
                      "3. 跑 `python3 plugins/research-submission/scripts/check_marketplace.py` 與 "
                        + "`python3 -m unittest discover -s plugins/research-submission/tests`",
                      "4. 在發版說明請使用者一起更新 `flow` 與 `propositions`：更新 `research-submission` 不會連帶更新已經裝好的依賴"] {
            #expect(section.contains { $0.hasPrefix(start) }, "no line begins with: \(start)")
        }
        #expect(!text.contains("放寬"))
    }

    // MARK: CheckerInvocation

    // spec-example: marketplace-dependencies / checker invocation
    @Test func `checker invocation`() throws {
        let text = try Self.read(Self.readmePlugin)
        #expect(text.contains("python3 plugins/research-submission/scripts/check_marketplace.py"))
        #expect(!text.contains("${CLAUDE_PLUGIN_ROOT}/scripts/check_marketplace.py"))
    }

    // MARK: Swift-only: messages kept identical to the Python script (parity, #42)

    @Test(arguments: [
        ("{not json", "Expecting property name enclosed in double quotes: line 1 column 2 (char 1)"),
        ("{\"a\":1,}", "Illegal trailing comma before end of object: line 1 column 7 (char 6)"),
        ("\n\n  {\"a\":\n x}", "Expecting value: line 4 column 2 (char 11)"),
        ("[1]x", "Extra data: line 1 column 4 (char 3)"),
        ("\"a\\u12\"", "Invalid \\uXXXX escape: line 1 column 4 (char 3)"),
    ])
    func `json error text`(text: String, message: String) {
        #expect(throws: CheckMarketplacePython.Failure(message: message)) {
            try CheckMarketplacePython.loads(Array(text.unicodeScalars))
        }
    }

    /// Run `body` on a thread with a 64 MB stack: a JSONValue nested thousands deep is freed recursively, which
    /// overflows the stack of a test thread (the command runs on the main thread, whose 8 MB suffice).
    static func onLargeStack(_ body: @escaping @Sendable () -> Void) {
        let done = DispatchSemaphore(value: 0)
        let thread = Thread {
            body()
            done.signal()
        }
        thread.stackSize = 64 << 20
        thread.start()
        done.wait()
    }

    @Test func `json nesting limit`() throws {
        let ok = String(repeating: "[", count: 9998) + String(repeating: "]", count: 9998)
        Self.onLargeStack {
            #expect(throws: Never.self) { try CheckMarketplacePython.loads(Array(ok.unicodeScalars)) }
        }
        let deep = "[" + ok + "]"
        #expect(throws: CheckMarketplacePython.Failure(
            message: "maximum recursion depth exceeded while decoding a JSON array from a unicode string")) {
            try CheckMarketplacePython.loads(Array(deep.unicodeScalars))
        }
    }

    @Test(arguments: [
        ([0xFF], "'utf-8' codec can't decode byte 0xff in position 0: invalid start byte"),
        ([0x61, 0xE4, 0xB8, 0x41], "'utf-8' codec can't decode bytes in position 1-2: invalid continuation byte"),
        ([0x61, 0x62, 0xE4], "'utf-8' codec can't decode byte 0xe4 in position 2: unexpected end of data"),
    ] as [([UInt8], String)])
    func `utf8 error text`(bytes: [UInt8], message: String) {
        #expect(throws: CheckMarketplacePython.Failure(message: message)) {
            try CheckMarketplacePython.decodeUTF8(bytes)
        }
    }

    @Test func `values print as Python prints them`() {
        let value = Self.obj(("k", .array([.int(1), .null, .bool(true), .double(1.0), .string("it's")])))
        #expect(CheckMarketplacePython.str(value) == "{'k': [1, None, True, 1.0, \"it's\"]}")
        #expect(CheckMarketplacePython.equal(.int(1), .double(1.0)))
        #expect(CheckMarketplacePython.equal(.bool(true), .int(1)))
        #expect(!CheckMarketplacePython.equal(.int(1), .string("1")))
    }

    @Test func `missing file message`() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let result = CheckMarketplace.run(root: root.path)
        let path = root.appendingPathComponent(".claude-plugin/marketplace.json").path
        #expect(result.stderr == "cannot read the marketplace under \(root.path): [Errno 2] No such file or directory: '\(path)'\n")
        #expect(result.status == 2)
    }

    @Test func `default root is the git top level`() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let inner = root.appendingPathComponent("a/b")
        try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent(".git"), withIntermediateDirectories: true)
        #expect(CheckMarketplace.defaultRoot(from: inner.path) == root.standardizedFileURL.path)
    }
}
