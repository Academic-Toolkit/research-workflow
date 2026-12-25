// Tests for the grant-documents skill of the research-grants plugin (capability grant-documents).
//
// The skill is prose that a model follows, so these tests check its text: each phrase a requirement
// names is present, and present in the part of the file the requirement names. Each test carries a
// `spec-example:` marker naming the Example of docs/spectra/specs/grant-documents/spec.md it checks.
//
// What these tests do not show: that a sentence means what the requirement means. A phrase can be
// present in a sentence that says the opposite. The review of meaning is done by readers.
//
// The helpers below are not a Markdown parser. Known limits: a code fence indented under a list item
// is not seen as a fence, and inline code written with two or more backticks is not tracked. The files
// checked here use neither.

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

/// A file of the repository that could not be read, named by its path inside the repository only.
struct UnreadableFile: Error, CustomStringConvertible {
    let path: String
    var description: String { "cannot read \(path)" }
}

func pathInRepository(_ url: URL) -> String {
    // Compared as written, without resolving symbolic links: a file that does not exist resolves
    // differently from the directory above it when the checkout sits behind a link.
    let root = repositoryRoot.path
    let full = url.path
    return full.hasPrefix(root + "/") ? String(full.dropFirst(root.count + 1)) : url.lastPathComponent
}

func read(_ url: URL) throws -> String {
    guard let text = try? String(contentsOf: url, encoding: .utf8) else {
        throw UnreadableFile(path: pathInRepository(url))
    }
    return text
}

/// The lines of a text, whichever line ending the working copy uses.
func splitLines(_ text: String) -> [String] {
    text.replacingOccurrences(of: "\r\n", with: "\n")
        .replacingOccurrences(of: "\r", with: "\n")
        .components(separatedBy: "\n")
}

func skillText() throws -> String {
    try read(pluginDirectory.appendingPathComponent("skills/grant-documents/SKILL.md"))
}

func jsonObject(_ url: URL) throws -> [String: Any] {
    guard let data = try? Data(contentsOf: url) else { throw UnreadableFile(path: pathInRepository(url)) }
    let object = try JSONSerialization.jsonObject(with: data)
    return try #require(object as? [String: Any], "\(url.lastPathComponent) is not a JSON object")
}

// MARK: - Parts of the skill file

enum FrontMatterError: Error, Equatable {
    case notOpened
    case notClosed
    case keyWrittenTwice(String)
}

/// The `key: value` lines between the two `---` lines that open the file. A key written twice is an error.
func frontMatter(of text: String) throws -> [String: String] {
    let lines = splitLines(text)
    // Thrown, not asserted on the lines: a failed assertion would print the text it was given.
    guard lines.first == "---" else { throw FrontMatterError.notOpened }
    guard let end = lines.dropFirst().firstIndex(of: "---") else { throw FrontMatterError.notClosed }
    var fields: [String: String] = [:]
    for line in lines[1..<end] {
        guard let colon = line.firstIndex(of: ":") else { continue }
        // `name :` and `"name":` are the same key as `name:`.
        let key = line[..<colon].trimmingCharacters(in: CharacterSet(charactersIn: " \t\"'"))
        guard !key.isEmpty, key.allSatisfy({ $0.isLowercase || $0.isNumber || $0 == "-" || $0 == "_" }) else { continue }
        guard fields[key] == nil else { throw FrontMatterError.keyWrittenTwice(key) }
        fields[key] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
    }
    return fields
}

/// The fence a line opens or closes: its character and its length, when the line starts, after spaces,
/// with three or more backticks or three or more tildes. "After spaces" means after at most three.
func fence(of line: String) -> (character: Character, length: Int, rest: Substring)? {
    // Four or more leading spaces make an indented code line, not a fence.
    let indent = line.prefix(while: { $0 == " " }).count
    guard indent <= 3 else { return nil }
    let trimmed = line.dropFirst(indent)
    guard let first = trimmed.first, first == "`" || first == "~" else { return nil }
    let run = trimmed.prefix(while: { $0 == first })
    guard run.count >= 3 else { return nil }
    return (first, run.count, trimmed.dropFirst(run.count))
}

/// The indexes of the lines that are not inside a code fence and are not a fence line themselves.
/// A fence closes only on a line of the same character, at least as long as the opening one, with nothing after it.
func indexesOutsideFences(of lines: [String]) -> [Int] {
    var outside: [Int] = []
    var open: (character: Character, length: Int)?
    for (index, line) in lines.enumerated() {
        if let current = open {
            if let found = fence(of: line), found.character == current.character, found.length >= current.length,
                found.rest.allSatisfy({ $0 == " " || $0 == "\t" })
            {
                open = nil
            }
        } else if let found = fence(of: line) {
            open = (found.character, found.length)
        } else {
            outside.append(index)
        }
    }
    return outside
}

/// The items of the list that follows the first line, outside code fences, that contains `marker`:
/// the lines up to the first line that is neither blank nor a list item. A code fence ends the list.
func listItems(after marker: String, in text: String) -> [String] {
    let lines = splitLines(text)
    let outside = Set(indexesOutsideFences(of: lines))
    guard let start = outside.sorted().first(where: { lines[$0].contains(marker) }) else { return [] }
    var items: [String] = []
    for index in lines.indices where index > start {
        guard outside.contains(index) else { break }
        let line = lines[index].trimmingCharacters(in: .whitespaces)
        if line.isEmpty { continue }
        let isItem = line.hasPrefix("- ") || line.prefix(while: \.isNumber).count > 0 && line.drop(while: \.isNumber).hasPrefix(".")
        if !isItem { break }
        items.append(line)
    }
    return items
}

/// A line without its inline code spans: what stands between two backticks is code, not Markdown.
func withoutInlineCode(_ line: String) -> String {
    var result = ""
    var insideCode = false
    for character in line {
        if character == "`" { insideCode.toggle() } else if !insideCode { result.append(character) }
    }
    return result
}

/// True when a line of `text` outside code fences holds a Markdown link to `target`, outside inline code.
/// The link text may itself be inline code, as in [`name`](target).
func hasLink(to target: String, in text: String) throws -> Bool {
    let lines = splitLines(text)
    let pattern = try Regex(#"\[[^\]]+\]\("# + NSRegularExpression.escapedPattern(for: target) + #"\)"#)
    return indexesOutsideFences(of: lines).contains(where: { index in
        // Keep link texts written as code, then drop every other inline code span.
        let line = lines[index].replacingOccurrences(of: "[`", with: "[").replacingOccurrences(of: "`](", with: "](")
        return withoutInlineCode(line).contains(pattern)
    })
}

/// The lines from the second-level heading that starts with `prefix` up to the next second-level heading.
/// Only a line outside code fences is a heading, at the start of the block and at its end.
func block(startingWith prefix: String, in text: String) throws -> String {
    let lines = splitLines(text)
    let outside = indexesOutsideFences(of: lines)
    let start = try #require(
        outside.first(where: { lines[$0].hasPrefix(prefix) }),
        "no second-level heading outside code fences starts with \(prefix)")
    let end = outside.first(where: { $0 > start && lines[$0].hasPrefix("## ") }) ?? lines.endIndex
    return lines[start..<end].joined(separator: "\n")
}

/// True when `phrase` is a whole line of `text`, outside code fences.
func isLine(_ phrase: String, of text: String) -> Bool {
    let lines = splitLines(text)
    return indexesOutsideFences(of: lines).contains(where: { lines[$0] == phrase })
}

func stepHeading(_ number: Int) -> String { "## Step \(number)：" }

/// What is wrong with the step headings of `text`: outside code fences, the lines that start with
/// `## Step ` must be exactly eight, numbered 1 to 8 in order. An empty list means nothing is wrong.
func stepHeadingProblems(in text: String) -> [String] {
    let lines = splitLines(text)
    let found = indexesOutsideFences(of: lines).map { lines[$0] }.filter { $0.hasPrefix("## Step ") }
    var problems: [String] = []
    if found.count != 8 { problems.append("\(found.count) step headings, not 8") }
    for (offset, heading) in found.enumerated() where !heading.hasPrefix(stepHeading(offset + 1)) {
        problems.append("heading \(offset + 1) of the steps does not start with \(stepHeading(offset + 1))")
    }
    return problems
}

enum Place: Sendable, CustomStringConvertible {
    case description
    case step(Int)
    case section(String)

    static let reportSection = Place.section("## 報告類文件")
    static let reviewSection = Place.section("## 請另一個模型審核")

    var description: String {
        switch self {
        case .description: "the description of the front matter"
        case .step(let number): "the block of step \(number)"
        case .section(let heading): "the section \(heading)"
        }
    }

    func text(in skill: String) throws -> String {
        switch self {
        case .description:
            try #require(try frontMatter(of: skill)["description"], "the front matter has no description")
        case .step(let number):
            try block(startingWith: stepHeading(number), in: skill)
        case .section(let heading):
            try block(startingWith: heading, in: skill)
        }
    }
}

/// One row of an Example table: a phrase and the part of the skill file that must hold it.
struct Check: Sendable, CustomTestStringConvertible {
    let phrase: String
    let place: Place
    /// The phrase must be a line of its own outside code fences (a heading), not just part of a line.
    let asLine: Bool

    init(_ phrase: String, in place: Place, asLine: Bool = false) {
        self.phrase = phrase
        self.place = place
        self.asLine = asLine
    }

    var testDescription: String { "「\(phrase)」 in \(place)" }

    func run() throws {
        let text = try place.text(in: try skillText())
        // The result is computed first, so that a failure prints the message and not the checked text.
        let found = asLine ? isLine(phrase, of: text) : text.contains(phrase)
        #expect(found, "\(place) does not hold 「\(phrase)」\(asLine ? " as a line outside code fences" : "")")
    }
}

// MARK: - Numbers that belong to one template

/// The four patterns of the Example "No template numbers", by name. Digits of either width.
let templateNumberPatterns: [(name: String, pattern: String)] = [
    ("page limit", #"[0-9０-９]+[ 　]?頁"#),
    ("word limit", #"[0-9０-９]+[ 　]?個?字(?![型級元體])"#),
    ("length", #"[0-9０-９]+([.．][0-9０-９]+)?[ 　]?(cm|mm|公分)"#),
    ("point size", #"[0-9０-９]+([.．][0-9０-９]+)?[ 　]?pt"#),
]

/// The names of the patterns that match the line.
func templateNumbers(in line: String) throws -> [String] {
    try templateNumberPatterns.compactMap { entry in
        line.contains(try Regex(entry.pattern)) ? entry.name : nil
    }
}

/// True for a version of three numbers separated by dots.
func isThreeNumbers(_ version: String) -> Bool {
    let parts = version.split(separator: ".", omittingEmptySubsequences: false)
    return parts.count == 3 && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }
}

// MARK: - Tests of the helpers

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

    @Test(arguments: ["```", "~~~"])
    func `A heading inside a code fence does not start a block`(fence: String) throws {
        let sample = """
            intro
            \(fence)
            ## Step 1：an example, not the step
            \(fence)
            ## Step 1：the step
            the real text
            ## Step 2：second
            """
        let found = try block(startingWith: "## Step 1：", in: sample)
        #expect(found.contains("the real text"))
        #expect(!found.contains("an example"))
    }

    @Test func `A phrase inside a code fence is not a line of the text`() {
        let sample = """
            ```
            ### 貼合每一格的要求
            ```
            see ### 貼合每一格的要求 above
            """
        #expect(!isLine("### 貼合每一格的要求", of: sample))
    }

    @Test func `A ninth step, a missing step and a step inside a fence are reported`() {
        let eight = (1...8).map { "## Step \($0)：x" }.joined(separator: "\n")
        #expect(stepHeadingProblems(in: eight).isEmpty)
        #expect(!stepHeadingProblems(in: eight + "\n## Step 9：extra").isEmpty)
        #expect(!stepHeadingProblems(in: eight.replacingOccurrences(of: "## Step 3：x\n", with: "")).isEmpty)
        let fenced = eight.replacingOccurrences(of: "## Step 3：x", with: "```\n## Step 3：x\n```")
        #expect(!stepHeadingProblems(in: fenced).isEmpty)
    }

    @Test func `A fence closes only on its own character and length`() {
        let sample = """
            ````markdown
            ```
            ## Step 9：inside the long fence
            ```
            ~~~
            ````
            ## Step 1：outside
            """
        let lines = splitLines(sample)
        #expect(indexesOutsideFences(of: lines).map { lines[$0] } == ["## Step 1：outside"])
    }

    @Test func `Either line ending gives the same lines`() {
        #expect(splitLines("a\r\nb\rc\nd") == ["a", "b", "c", "d"])
        #expect(isLine("### x", of: "intro\r\n### x\r\n"))
    }

    @Test func `The items of a list stop at the first line that is not an item`() {
        let sample = """
            不代做的事（只有這兩件）：

            1. 線上系統的送出。
            2. 簽名。

            可以代做的：

            - 寫信稿。
            """
        #expect(listItems(after: "不代做的事", in: sample) == ["1. 線上系統的送出。", "2. 簽名。"])
    }

    @Test func `Three backticks after four spaces do not open a fence`() {
        let lines = splitLines("    ```\n## Step 9：outside any fence\n")
        #expect(indexesOutsideFences(of: lines).map { lines[$0] }.contains("## Step 9：outside any fence"))
    }

    @Test func `A code fence ends a list`() {
        let sample = "不代做的事：\n\n1. 線上系統的送出。\n\n```\ncode\n```\n\n2. 簽名。\n"
        #expect(listItems(after: "不代做的事", in: sample) == ["1. 線上系統的送出。"])
    }

    @Test func `A key with a digit written twice is refused`() {
        #expect(throws: FrontMatterError.keyWrittenTwice("tag2")) { try frontMatter(of: "---\ntag2: a\ntag2: b\n---\n") }
    }

    @Test func `A link written inside inline code is not a link`() throws {
        #expect(try !hasLink(to: "plugins/research-grants", in: "write `[x](plugins/research-grants)` to link"))
    }

    @Test func `A link inside a code fence or without a link text is not a link`() throws {
        #expect(try hasLink(to: "plugins/research-grants", in: "| [`research-grants`](plugins/research-grants) | x |"))
        #expect(try !hasLink(to: "plugins/research-grants", in: "```\n[x](plugins/research-grants)\n```"))
        #expect(try !hasLink(to: "plugins/research-grants", in: "see ](plugins/research-grants)"))
    }

    @Test(arguments: ["---\nname: wrong\nname : grant-documents\n---\n", "---\n\"name\": wrong\nname: grant-documents\n---\n"])
    func `A key written with a space or in quotes is the same key`(text: String) {
        #expect(throws: FrontMatterError.keyWrittenTwice("name")) { try frontMatter(of: text) }
    }

    @Test func `A file that cannot be read is named by its path in the repository`() {
        let missing = pluginDirectory.appendingPathComponent("no-such-file.md")
        let error = #expect(throws: UnreadableFile.self) { try read(missing) }
        #expect(error?.path == "plugins/research-grants/no-such-file.md")
    }

    @Test func `Front matter that is not opened or not closed is refused`() {
        #expect(throws: FrontMatterError.notOpened) { try frontMatter(of: "name: x\n---\n") }
        #expect(throws: FrontMatterError.notClosed) { try frontMatter(of: "---\nname: x\n") }
    }

    @Test func `A front matter key written twice is refused`() {
        #expect(throws: FrontMatterError.keyWrittenTwice("name")) {
            try frontMatter(of: "---\nname: wrong\nname: grant-documents\n---\n")
        }
    }

    @Test(arguments: [("0.1.0", true), ("", false), ("1.2", false), ("1..0", false), ("v1.0.0", false)])
    func `A version is three numbers separated by dots`(version: String, expected: Bool) {
        #expect(isThreeNumbers(version) == expected)
    }

    @Test(arguments: [
        ("正文不得超過 12 頁", "page limit"),
        ("正文不得超過１２頁", "page limit"),
        ("摘要以 300 字為限", "word limit"),
        ("摘要限 300 個字", "word limit"),
        ("四邊邊界 2.5 cm", "length"),
        ("內文字級 12 pt", "point size"),
        ("內文至少 12 pts", "point size"),
        ("正文限１２　頁", "page limit"),
        ("內文１２　pt", "point size"),
    ])
    func `The number patterns report invented template lines`(line: String, name: String) throws {
        #expect(try templateNumbers(in: line) == [name])
    }

    @Test(arguments: ["Step 5 字型第 3 項", "第 6 節", "三次以上", "首行縮排兩個字"])
    func `The number patterns leave references and the skill's own rules alone`(line: String) throws {
        #expect(try templateNumbers(in: line).isEmpty)
    }
}

// MARK: - Tests of the skill file

struct GrantDocumentsSkill {

    // spec-example: grant-documents / Front matter
    @Test func `The skill is named after its directory`() throws {
        let fields = try frontMatter(of: try skillText())
        #expect(fields["name"] == "grant-documents")
    }

    // spec-example: grant-documents / Front matter
    @Test(arguments: ["申請書", "計畫書", "進度報告", "結案報告", "成果報告", "範本", "只在補助或研究計畫的文件上使用"])
    func `The description names the documents, the template and the limit of use`(word: String) throws {
        try Check(word, in: .description).run()
    }

    // spec-example: grant-documents / Eight steps
    @Test func `The step headings outside code fences are exactly eight, in order`() throws {
        #expect(stepHeadingProblems(in: try skillText()) == [])
    }

    // spec-example: grant-documents / Eight steps
    @Test(arguments: ["線上系統的送出", "簽名"])
    func `Step 8 lists submission and signatures under what is not done for the applicant`(phrase: String) throws {
        let step = try Place.step(8).text(in: try skillText())
        let items = listItems(after: "不代做的事", in: step)
        let found = items.contains(where: { $0.contains(phrase) })
        #expect(found, "no item of the list under 不代做的事 in step 8 holds 「\(phrase)」")
    }

    // spec-example: grant-documents / Finding the rules
    @Test(arguments: [
        Check("當年度的範本", in: .step(1)),
        Check("先找該補助單位的專屬 skill", in: .step(1)),
        Check("列給使用者選", in: .step(1)),
        Check("已經載入的不重複載入", in: .step(1)),
        Check("| 補助單位 | plugin | 入口 skill |", in: .step(1)),
        Check("在專案資料夾建一份規定檔", in: .step(1)),
        Check("或它沒有這個計畫的規定檔", in: .step(1)),
        Check("專屬 skill 提供的規定檔不改", in: .step(1)),
        Check("範本明訂的事實以專屬 skill 的規定檔為準，做法以本 skill 為準", in: .step(1)),
        Check("有差異的條目以補充規定檔為準", in: .step(1)),
        Check("逐字引用", in: .step(1)),
        Check("查證日期", in: .step(1)),
        Check("讀法", in: .step(1)),
        Check("不知道、要問的事", in: .step(1)),
    ])
    func `Step 1 says where the template rules come from and how they are written`(check: Check) throws {
        try check.run()
    }

    // spec-example: grant-documents / Report section
    @Test(arguments: [
        Check("## 報告類文件", in: .reportSection, asLine: true),
        Check("進度報告", in: .reportSection),
        Check("結案報告", in: .reportSection),
        Check("成果報告", in: .reportSection),
        Check("Step 3 只在報告有共同主持人各自填寫的部分時才做", in: .reportSection),
        Check("代列的項目", in: .reportSection),
        Check("依成果的種類查證", in: .reportSection),
        Check("基準值引自核定文件", in: .reportSection),
    ])
    func `Reports follow the same steps and collection is conditional`(check: Check) throws {
        try check.run()
    }

    // spec-example: grant-documents / Field fit
    @Test(arguments: [
        Check("這一格問什麼", in: .step(2)),
        Check("### 貼合每一格的要求", in: .step(5), asLine: true),
        Check("每一格只回答那一格問的事", in: .step(5)),
        Check("過程不放進成果", in: .step(5)),
        Check("兩者都答", in: .step(5)),
        Check("只量形狀，不抄內容", in: .step(5)),
        Check("範本明文的上限與必答的項目優先於範例", in: .step(5)),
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
        Check("改查那一種成果自己的憑據", in: .step(4)),
        Check("經費歸屬的憑據", in: .step(4)),
        Check("不以致謝篩選", in: .step(4)),
        Check("閱讀單位", in: .step(5)),
        Check("整組一致", in: .step(5)),
        Check("合成一大組", in: .step(5)),
        Check("網頁類的成果一律附網址", in: .step(5)),
        Check("存取權杖", in: .step(5)),
        Check("只寫名稱，並註明向誰索取", in: .step(5)),
        Check("敘述性的段落首行縮排兩個字", in: .step(5)),
        Check("表格內的格子不縮排", in: .step(5)),
        Check("範本明文另有規定時照範本", in: .step(5)),
        Check("照範例", in: .step(5)),
    ])
    func `Body-text rules are in the steps that apply them`(check: Check) throws {
        try check.run()
    }

    // spec-example: grant-documents / Fonts
    @Test(arguments: [
        Check("範本明訂的優先", in: .step(5)),
        Check("那一種照範本", in: .step(5)),
        Check("臺灣的機關表單", in: .step(5)),
        Check("不套這組預設", in: .step(5)),
        Check("標楷體", in: .step(5)),
        Check("Times New Roman", in: .step(5)),
        Check("表格原有的文字不改", in: .step(5)),
        Check("照他的決定", in: .step(5)),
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
        Check("每一段的字型設定", in: .step(7)),
        Check("實際套用的字級", in: .step(7)),
        Check("逐筆與來源比對", in: .step(7)),
        Check("上限值、實際值與差額", in: .step(7)),
        Check("Step 2 記下的依據", in: .step(7)),
        Check("寫了名稱與索取方式", in: .step(7)),
        Check("標成線上填的格子", in: .step(7)),
    ])
    func `Each row of the check table carries a measured value`(check: Check) throws {
        try check.run()
    }

    // spec-example: grant-documents / No template numbers
    @Test func `No line of the skill states a number of one template`() throws {
        let lines = splitLines(try skillText())
        for (offset, line) in lines.enumerated() {
            let found = try templateNumbers(in: line)
            // The message names the line and the kind of number, not the text of the line.
            #expect(found.isEmpty, "line \(offset + 1) of the skill file states a \(found.joined(separator: ", "))")
        }
    }

    // spec-example: grant-documents / Figures and budget
    @Test(arguments: [
        Check("圖放進文件之後的實際寬度", in: .step(5)),
        Check("寬與高兩個方向", in: .step(5)),
        Check("圖放在第一次提到它的段落之後", in: .step(5)),
        Check("數字只有一個來源", in: .step(5)),
        Check("上限由程式檢查", in: .step(5)),
        Check("超過時不輸出預算表", in: .step(5)),
        Check("總表不放進那一格", in: .step(5)),
    ])
    func `Figures are measured as placed and budgets are checked against limits`(check: Check) throws {
        try check.run()
    }

    // spec-example: grant-documents / Outside review
    @Test(arguments: [
        Check("先給使用者看過並得到同意再送", in: .reviewSection),
        Check("提示的全文", in: .reviewSection),
        Check("必改", in: .reviewSection),
        Check("可改可不改", in: .reviewSection),
        Check("輪數上限", in: .reviewSection),
        Check("重跑 Step 6 與 Step 7", in: .reviewSection),
    ])
    func `Review by another model needs the user's consent to what is sent`(check: Check) throws {
        try check.run()
    }

    // spec-example: grant-documents / Working files
    @Test func `Step 1 lists the working files that stay out of a shared remote`() throws {
        let step = try Place.step(1).text(in: try skillText())
        let line = splitLines(step).first(where: { $0.contains("不進 git remote") && $0.contains("章節對照表") })
        let list = try #require(line, "no line of step 1 lists the files that are not pushed")
        for name in ["章節對照表", "預算依據", "進度檔"] {
            let found = list.contains(name)
            #expect(found, "the list of files that are not pushed does not name \(name)")
        }
    }

    // spec-example: grant-documents / Collection and assembly
    @Test(arguments: [
        Check("只動版面，不改字", in: .step(3)),
        Check("一對一", in: .step(3)),
        Check("另存新版本號", in: .step(6)),
    ])
    func `Contributed text is kept verbatim and each assembly is a new version`(check: Check) throws {
        try check.run()
    }

    // spec-example: grant-documents / Outside review
    @Test func `The review section is done only when the user asks`() throws {
        let section = try Place.reviewSection.text(in: try skillText())
        let heading = try #require(splitLines(section).first)
        let onRequest = heading.contains("使用者要求時才做")
        #expect(onRequest, "the heading of the review section does not say it is done only on request")
    }
}

struct ResearchGrantsPlugin {

    // spec-example: grant-documents / Registration
    @Test func `The manifest and the marketplace entry agree`() throws {
        let manifest = try jsonObject(pluginDirectory.appendingPathComponent(".claude-plugin/plugin.json"))
        #expect(manifest["name"] as? String == "research-grants")
        let version = try #require(manifest["version"] as? String, "the manifest has no version")
        #expect(isThreeNumbers(version), "the version of the manifest is not three numbers separated by dots")

        let marketplace = try jsonObject(repositoryRoot.appendingPathComponent(".claude-plugin/marketplace.json"))
        let plugins = try #require(marketplace["plugins"] as? [[String: Any]], "the marketplace lists no plugins")
        let entry = try #require(
            plugins.first(where: { $0["name"] as? String == "research-grants" }),
            "the marketplace has no entry named research-grants")
        #expect(entry["version"] as? String == version)
        #expect(entry["source"] as? String == "./plugins/research-grants")
    }

    // spec-example: grant-documents / Registration
    @Test func `The READMEs link to the plugin and name its skill`() throws {
        let rootReadme = try read(repositoryRoot.appendingPathComponent("README.md"))
        let linked = try hasLink(to: "plugins/research-grants", in: rootReadme)
        #expect(linked, "the root README has no Markdown link to plugins/research-grants outside code fences")
        let named = try read(pluginDirectory.appendingPathComponent("README.md")).contains("grant-documents")
        #expect(named, "the README of the plugin does not name grant-documents")
    }
}
