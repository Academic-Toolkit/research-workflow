// Tests for the grant-documents skill of the research-grants plugin (capability grant-documents).
//
// The skill is prose that a model follows, so these tests check its text: each phrase a requirement
// names is present, and present in the step the requirement names. Each test carries a
// `spec-example:` marker naming the Example of docs/spectra/specs/grant-documents/spec.md it checks.

import Foundation
import Testing

// MARK: - Where the files are

/// plugins/research-grants, found from the location of this source file.
let pluginDirectory = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()  // GrantDocumentsTests
    .deletingLastPathComponent()  // Tests
    .deletingLastPathComponent()  // tests
    .deletingLastPathComponent()  // research-grants

let repositoryRoot = pluginDirectory.deletingLastPathComponent().deletingLastPathComponent()

func read(_ url: URL) throws -> String {
    try String(contentsOf: url, encoding: .utf8)
}

func skillText() throws -> String {
    try read(pluginDirectory.appendingPathComponent("skills/grant-documents/SKILL.md"))
}

func jsonObject(_ url: URL) throws -> [String: Any] {
    let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
    return try #require(object as? [String: Any], "\(url.lastPathComponent) is not a JSON object")
}

// MARK: - Parts of the skill file

/// The `key: value` lines between the two `---` lines that open the file.
func frontMatter(of text: String) throws -> [String: String] {
    let lines = text.components(separatedBy: "\n")
    try #require(lines.first == "---", "the skill file does not open with front matter")
    let end = try #require(lines.dropFirst().firstIndex(of: "---"), "the front matter is not closed")
    var fields: [String: String] = [:]
    for line in lines[1..<end] {
        guard let colon = line.firstIndex(of: ":") else { continue }
        let key = String(line[..<colon])
        guard key.allSatisfy({ $0.isLowercase || $0 == "-" || $0 == "_" }) else { continue }
        fields[key] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
    }
    return fields
}

/// The lines from the second-level heading that starts with `prefix` up to the next second-level heading.
/// A line inside a code fence is not a heading, whatever it starts with.
func block(startingWith prefix: String, in text: String) throws -> String {
    let lines = text.components(separatedBy: "\n")
    let start = try #require(
        lines.firstIndex(where: { $0.hasPrefix(prefix) }),
        "no second-level heading starts with \(prefix)")
    var end = lines.endIndex
    var insideFence = false
    for index in (start + 1)..<lines.endIndex {
        let line = lines[index]
        if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
            insideFence.toggle()
        } else if !insideFence && line.hasPrefix("## ") {
            end = index
            break
        }
    }
    return lines[start..<end].joined(separator: "\n")
}

func stepHeading(_ number: Int) -> String { "## Step \(number)：" }

enum Place: Sendable, CustomStringConvertible {
    case description
    case step(Int)
    case reportSection

    var description: String {
        switch self {
        case .description: "the description of the front matter"
        case .step(let number): "the block of step \(number)"
        case .reportSection: "the report section"
        }
    }

    func text(in skill: String) throws -> String {
        switch self {
        case .description:
            try #require(try frontMatter(of: skill)["description"], "the front matter has no description")
        case .step(let number):
            try block(startingWith: stepHeading(number), in: skill)
        case .reportSection:
            try block(startingWith: "## 報告類文件", in: skill)
        }
    }
}

/// One row of an Example table: a phrase and the part of the skill file that must hold it.
struct Check: Sendable, CustomTestStringConvertible {
    let phrase: String
    let place: Place

    init(_ phrase: String, in place: Place) {
        self.phrase = phrase
        self.place = place
    }

    var testDescription: String { "「\(phrase)」 in \(place)" }

    func run() throws {
        let text = try place.text(in: try skillText())
        #expect(text.contains(phrase), "\(place) does not contain 「\(phrase)」")
    }
}

// MARK: - Numbers that belong to one template

/// The four patterns of the Example "No template numbers", by name.
let templateNumberPatterns: [(name: String, pattern: String)] = [
    ("page limit", #"[0-9]+ ?頁"#),
    ("word limit", #"[0-9]+ ?字(?![型級元體])"#),
    ("length", #"[0-9]+(\.[0-9]+)? ?(cm|mm|公分)"#),
    ("point size", #"[0-9]+(\.[0-9]+)? ?pt(?![a-z])"#),
]

/// The names of the patterns that match the line.
func templateNumbers(in line: String) throws -> [String] {
    try templateNumberPatterns.compactMap { entry in
        line.contains(try Regex(entry.pattern)) ? entry.name : nil
    }
}

// MARK: - Tests

struct GrantDocumentsSkill {

    // spec-example: grant-documents / Front matter
    @Test func `The skill is named after its directory`() throws {
        let fields = try frontMatter(of: try skillText())
        #expect(fields["name"] == "grant-documents")
    }

    // spec-example: grant-documents / Front matter
    @Test(arguments: ["申請書", "計畫書", "進度報告", "結案報告", "成果報告", "範本"])
    func `The description names applications, the three reports and the template`(word: String) throws {
        try Check(word, in: .description).run()
    }

    // spec-example: grant-documents / Eight steps
    @Test func `The eight step headings come in order`() throws {
        let lines = try skillText().components(separatedBy: "\n")
        var previous = -1
        for number in 1...8 {
            let index = try #require(
                lines.firstIndex(where: { $0.hasPrefix(stepHeading(number)) }),
                "no heading for step \(number)")
            #expect(index > previous, "step \(number) comes before step \(number - 1)")
            previous = index
        }
    }

    // spec-example: grant-documents / Eight steps
    @Test(arguments: [
        Check("線上系統的送出", in: .step(8)),
        Check("簽名", in: .step(8)),
    ])
    func `Submission and signatures stay with the people concerned`(check: Check) throws {
        try check.run()
    }

    // spec-example: grant-documents / Finding the rules
    @Test(arguments: [
        Check("先找該補助單位的專屬 skill", in: .step(1)),
        Check("| 補助單位 | plugin | 入口 skill |", in: .step(1)),
        Check("在專案資料夾建一份規定檔", in: .step(1)),
        Check("範本明訂的事實以專屬 skill 的規定檔為準，做法以本 skill 為準", in: .step(1)),
    ])
    func `Step 1 says where the template rules come from`(check: Check) throws {
        try check.run()
    }

    // spec-example: grant-documents / Report section
    @Test(arguments: [
        Check("進度報告", in: .reportSection),
        Check("結案報告", in: .reportSection),
        Check("成果報告", in: .reportSection),
        Check("Step 3 只在報告有共同主持人各自填寫的部分時才做", in: .reportSection),
    ])
    func `Reports follow the same steps and collection is conditional`(check: Check) throws {
        try check.run()
    }

    // spec-example: grant-documents / Field fit
    @Test(arguments: [
        Check("這一格問什麼", in: .step(2)),
        Check("### 貼合每一格的要求", in: .step(5)),
        Check("每一格只回答那一格問的事", in: .step(5)),
        Check("過程不放進成果", in: .step(5)),
        Check("只量形狀，不抄內容", in: .step(5)),
        Check("逐格對照表格的要求", in: .step(7)),
        Check("多寫與沒答到都算不貼合", in: .step(7)),
    ])
    func `Every field answers only what the form asks`(check: Check) throws {
        try check.run()
    }

    // spec-example: grant-documents / Body rules
    @Test(arguments: [
        Check("成果一覽表", in: .step(4)),
        Check("致謝", in: .step(4)),
        Check("閱讀單位", in: .step(5)),
        Check("整組一致", in: .step(5)),
        Check("網頁類的成果一律附網址", in: .step(5)),
        Check("敘述性的段落首行縮排兩個字", in: .step(5)),
        Check("表格內的格子不縮排", in: .step(5)),
    ])
    func `Body-text rules are in the steps that apply them`(check: Check) throws {
        try check.run()
    }

    // spec-example: grant-documents / Fonts
    @Test(arguments: [
        Check("範本明訂的優先", in: .step(5)),
        Check("臺灣的機關表單", in: .step(5)),
        Check("標楷體", in: .step(5)),
        Check("Times New Roman", in: .step(5)),
        Check("表格原有的文字不改", in: .step(5)),
        Check("pdffonts", in: .step(5)),
        Check("填寫內容的字型", in: .step(7)),
        Check("表格原有文字的字型", in: .step(7)),
    ])
    func `Fonts follow the template and the form's own text is left alone`(check: Check) throws {
        try check.run()
    }

    // spec-example: grant-documents / Check table
    @Test(arguments: [
        Check("量到的值", in: .step(7)),
        Check("不寫「符合」兩個字就算", in: .step(7)),
    ])
    func `Each row of the check table carries a measured value`(check: Check) throws {
        try check.run()
    }

    // spec-example: grant-documents / No template numbers
    @Test func `No line of the skill states a number of one template`() throws {
        let lines = try skillText().components(separatedBy: "\n")
        for (offset, line) in lines.enumerated() {
            let found = try templateNumbers(in: line)
            #expect(found.isEmpty, "line \(offset + 1) states a \(found.joined(separator: ", ")): \(line)")
        }
    }

    // spec-example: grant-documents / No template numbers
    @Test(arguments: [
        ("正文不得超過 12 頁", "page limit"),
        ("摘要以 300 字為限", "word limit"),
        ("四邊邊界 2.5 cm", "length"),
        ("內文字級 12 pt", "point size"),
    ])
    func `The number patterns report invented template lines`(line: String, name: String) throws {
        #expect(try templateNumbers(in: line) == [name])
    }

    @Test(arguments: ["Step 5 字型第 3 項", "第 6 節", "三次以上", "首行縮排兩個字"])
    func `The number patterns leave references and the skill's own rules alone`(line: String) throws {
        #expect(try templateNumbers(in: line).isEmpty)
    }
}

struct SkillFileParts {

    @Test func `A heading inside a code fence does not end a block`() throws {
        let sample = """
            ## Step 1：first
            before the fence
            ```markdown
            ## not a heading
            ```
            after the fence
            ## Step 2：second
            """
        let found = try block(startingWith: "## Step 1：", in: sample)
        #expect(found.contains("after the fence"))
        #expect(!found.contains("## Step 2："))
    }
}

struct ResearchGrantsPlugin {

    // spec-example: grant-documents / Registration
    @Test func `The manifest and the marketplace entry agree`() throws {
        let manifest = try jsonObject(pluginDirectory.appendingPathComponent(".claude-plugin/plugin.json"))
        #expect(manifest["name"] as? String == "research-grants")
        let version = try #require(manifest["version"] as? String, "the manifest has no version")

        let marketplace = try jsonObject(repositoryRoot.appendingPathComponent(".claude-plugin/marketplace.json"))
        let plugins = try #require(marketplace["plugins"] as? [[String: Any]], "the marketplace lists no plugins")
        let entry = try #require(
            plugins.first(where: { $0["name"] as? String == "research-grants" }),
            "the marketplace has no entry named research-grants")
        #expect(entry["version"] as? String == version)
        #expect(entry["source"] as? String == "./plugins/research-grants")
    }

    // spec-example: grant-documents / Registration
    @Test func `The READMEs list the plugin and its skill`() throws {
        #expect(try read(repositoryRoot.appendingPathComponent("README.md")).contains("plugins/research-grants"))
        #expect(try read(pluginDirectory.appendingPathComponent("README.md")).contains("grant-documents"))
    }
}
