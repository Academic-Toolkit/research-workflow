import Foundation
import Testing
#if canImport(FoundationXML)
import FoundationXML
#endif
@testable import ManuscriptKit

let testFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let plugin = testFolder.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let sample = testFolder.appendingPathComponent("Fixtures/sample")
let template = plugin.appendingPathComponent("skills/manuscript-create/template")

func temporary() throws -> URL {
    let u = FileManager.default.temporaryDirectory.appendingPathComponent("rm-test-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u
}
func text(_ parts: [Inline]) -> String { parts.map { switch $0 { case .text(let t, let i): i ? "<\(t)>" : t; case .missing(let t): "{\(t)}"; case .cite(let c): "(\(c.items.map(\.key).joined(separator: "+")))" } }.joined() }
func inline(_ s: String) throws -> [Inline] { try InlineParser.parse(s, place: "t") }

/// A copy of the sample with one section replaced, and the APA layout files of the plugin.
func copySample(body: String? = nil) throws -> URL {
    let to = try temporary().appendingPathComponent("m")
    try FileManager.default.copyItem(at: sample, to: to)
    for f in ["apa.tex", "styles.xml"] { try FileManager.default.copyItem(at: template.appendingPathComponent("layout/\(f)"), to: to.appendingPathComponent("layout/\(f)")) }
    if let b = body { try Data(b.utf8).write(to: to.appendingPathComponent("sections/body.md")) }
    return to
}

@Suite struct InlineMarkup {
    @Test func italicsAndCitations() throws {
        #expect(text(try inline("a *M* = 2 [@chen2007, p. 3; @lee1999] and @kim2001 b")) == "a <M> = 2 (chen2007+lee1999) and (kim2001) b")
        guard case .cite(let c) = try inline("[@chen2007, p. 3; @lee1999]")[0] else { Issue.record("not a citation"); return }
        #expect(c == Citation(.parenthetical, [.init(key: "chen2007", locator: "p. 3"), .init(key: "lee1999")]))
    }
    @Test func aStarCanBePrinted() throws { #expect(text(try inline(#"1.30\*, *p* < .05"#)) == "1.30*, <p> < .05") }
    // spec-example: manuscript-create / Unknown markup
    @Test(arguments: ["a *b", "**b**", "[see @a2000]", "mail a@b", "[@a2000", #"\n"#]) func badMarkupStops(_ s: String) { #expect(throws: ManuscriptError.self) { try inline(s) } }
    @Test func aQuoteInsideItalicsOpens() { #expect(InlineParser.curlQuotes("*\"Hot\" cognition* and \"*b*\"") == "*“Hot” cognition* and “*b*”") }
    // spec-example: manuscript-create / Unknown markup
    @Test(arguments: ["[cite:a review]", "[Cite: x]", "[cite ]", "see [a](https://x.org)", "_x_ here", "__x__", "$x^2$", "$\\alpha$", "a <b>bold</b> word", "<br/>", "a&nbsp;b", "`code`", "~~x~~", "1--2", "<<x>>", "====", "A. <!-- one --> B.",
                     "Note[^1]", "[text][ref]", "x^2^", "H~2~O", "==marked==", "<https://x.org/a>", "<B>bold</B>", "$2x+1$", "<video src=\"a\">", "<section>", "<!DOCTYPE html>"])
    func markupOfOtherLanguagesStops(_ s: String) { #expect(throws: ManuscriptError.self) { try InlineParser.rejectUnknown(s, place: "t") } }
    @Test(arguments: ["[cite: a review]", "nap_study #2", "R&D; then", "$5 and $6 (M = 4)", "$L = 5 and $H = 20", "values <LOD> were", "https://x.org/a--b__c", #"\$x\$ and \_y\_ and a\--b"#, "p < .05 and q > 2", "https://x.org/a_b_c", "a – b — c", "x ~ y", "β_1 is fine", "R^2 and S^2", "~5 to ~10", "US$5–$10", "[@a2000][cite: a review]"])
    func ordinaryTextPasses(_ s: String) { #expect(throws: Never.self) { try InlineParser.rejectUnknown(s, place: "t") } }
    @Test func quotesCurl() { #expect(InlineParser.curlQuotes("the \"best\" child's (\"x\")") == "the “best” child’s (“x”)") }
}

@Suite struct Source {
    // spec-example: manuscript-create / Values and labels
    // spec-example: manuscript-create / Three cases
    @Test func theSampleReads() throws {
        let m = try SourceParser(folder: sample).parse()
        #expect(m.citedKeys.sorted() == ["chen2007", "rcore2026", "rosseel2012", "satorra2001", "satorra2010"])
        #expect(m.openItems.map(\.kind) == [.blank, .todo, .outline, .outline])
        #expect(m.openItems[0].who == "B. Sample")
        #expect(m.openItems.allSatisfy { $0.place.range(of: #"^sections/\w+\.md:\d+$"#, options: .regularExpression) != nil })
        let printed = m.blocks.compactMap { if case .open(_, let p) = $0 { return text(p) } else { return nil } }
        #expect(printed == ["[B. Sample to write: How the participants were recruited.]", "[A. Example to do: Add the ethics approval.]",
                            "[Outline: Whether the size of the effect depends on age.]", "[Outline: What a longer nap would add.]"])
        #expect(m.missingSources == ["a review of sleep and memory"])
        #expect(m.blocks.contains { if case .paragraph(let p) = $0 { return text(p).hasPrefix("The sample comprised 120 adults (60 in the nap group)") } else { return false } })
        #expect(m.blocks.contains { if case .paragraph(let p) = $0 { return text(p).hasPrefix("Table 1 gives the means") && text(p).contains("as Figure 1 shows") } else { return false } })
        #expect(m.blocks.contains { if case .table(let t) = $0 { return t.label == "Table S1" && t.supplement } else { return false } })
    }
    // spec-example: manuscript-create / Values and labels
    @Test func numbersFromTheAnalysisAreNotListedAsTyped() throws {
        let typed = try SourceParser(folder: sample).parse().typedNumbers.map(\.text)
        #expect(typed.contains(".023")); #expect(!typed.contains("120")); #expect(!typed.contains { $0.contains("2007") })
    }
    // spec-example: manuscript-create / Values and labels
    // spec-example: manuscript-create / Unknown markup
    @Test(arguments: [
        ("{{Nope}} adults.", "sections/body.md:1", "Nope"), ("{{ref:nope}}", "sections/body.md:1", "nope"), ("a\n\n- item", "sections/body.md:3", "條列"), ("Results\n=====", "sections/body.md:2", "底線標題"), ("a) item", "sections/body.md:1", "條列"), ("Term\n: definition", "sections/body.md:2", "條列"),
        ("::: tabel recall", "sections/body.md:1", "tabel"), ("::: blank\nx\n:::", "sections/body.md:1", "是誰的"), ("::: outline\nx", "sections/body.md:1", "結束"),
        ("#### Four", "sections/body.md:1", "三層"), ("a\n\n::: noindent\nx\n# Head\n:::", "sections/body.md:5", "區塊"), ("::: noindent First sentence\nx\n:::", "sections/body.md:1", "下一行"),
        ("::: title My Title", "sections/body.md:1", "下一行"), ("<!-- a --> Lost. <!-- b -->", "sections/body.md:1", "註解"), ("a _b_ c", "sections/body.md:1", "底線"), ("::: table recall\n\n::: table recall", "sections/body.md:3", "兩次"),
    ]) func errorsNameTheFileAndTheLine(_ body: String, _ place: String, _ word: String) throws {
        let folder = try copySample(body: body)
        let e = #expect(throws: ManuscriptError.self) { try SourceParser(folder: folder).parse() }
        #expect(e?.description.contains(place) == true && e?.description.contains(word) == true, "\(e?.description ?? "")")
    }
    @Test func aYearOrASignCanStartALine() throws {
        let m = try SourceParser(folder: copySample(body: "It began in\n2019. That year\n> 90% came.")).parse()
        #expect(m.blocks.contains { if case .paragraph(let p) = $0 { return text(p) == "It began in 2019. That year > 90% came." } else { return false } })
    }
    @Test func starsThatPairUpAroundNumbersStop() throws { let f = try copySample(body: "It was 1.30* or 0.80* lower."); #expect(throws: ManuscriptError.self) { try SourceParser(folder: f).parse() } }
    @Test func aLineThatStartsWithANumberSignIsText() throws {
        let m = try SourceParser(folder: copySample(body: "We chose\n#2 and number 7.")).parse()
        #expect(m.blocks.contains { if case .paragraph(let p) = $0 { return text(p) == "We chose #2 and number 7." } else { return false } })
    }
    /// A significance star comes from the analysis as part of a value.
    // spec-example: manuscript-create / Cases that stop
    @Test func valuesArePrintedAsTheyStand() throws {
        let f = try copySample(body: "{{A}} for boys and {{B}} for girls, {{C}}.")
        let csv = f.appendingPathComponent("values/values.csv")
        try Data("name,value\nN,120\nNNap,60\nAgeM,1\nAgeSD,1\nA,1.30*\nB,0.80**\nC,\"[a@b] {x}\"\n".utf8).write(to: csv)
        let m = try SourceParser(folder: f).parse()
        #expect(m.blocks.contains { if case .paragraph(let p) = $0 { return text(p) == "1.30* for boys and 0.80** for girls, [a@b] {x}." } else { return false } })
        try Data("name,value\nN,120\nA,*p* = .04\n".utf8).write(to: csv)
        #expect(throws: ManuscriptError.self) { try SourceParser(folder: f).parse() }
    }
    // spec-example: manuscript-create / Cases that stop
    @Test(arguments: [("manuscript.json", "Napping and recall", String(repeating: "long ", count: 11), "50"), ("figures/means.json", "\"alt\": \"", "\"alt\": \" \", \"x\": \"", "alt"), ("figures/means.json", "means.png", "means.pdf", "PNG"), ("manuscript.json", "sections/body.md", "sections/../../body.md", "資料夾裡"), ("manuscript.json", "sections/body.md", "/etc/hosts", "資料夾裡")])
    func whatCannotBeSetStops(_ file: String, _ a: String, _ b: String, _ word: String) throws {
        let f = try copySample(), u = f.appendingPathComponent(file), s = try String(contentsOf: u, encoding: .utf8); try #require(s.contains(a))
        try Data(s.replacingOccurrences(of: a, with: b).utf8).write(to: u)
        let e = #expect(throws: ManuscriptError.self) { try SourceParser(folder: f).parse() }; #expect(e?.description.contains(word) == true, "\(e?.description ?? "")")
    }
    @Test func numbersInTitlesHeadingsAndNotesAreListedToo() throws {
        let f = try copySample(body: "# Study 2\n\n{{ref:recall}} and {{ref:means}}.\n\n::: table recall\n\n::: figure means"), c = f.appendingPathComponent("manuscript.json")
        try Data(String(contentsOf: c, encoding: .utf8).replacingOccurrences(of: "\"title\": \"", with: "\"title\": \"In 77 Adults: ").replacingOccurrences(of: "\"runningHead\": \"", with: "\"runningHead\": \" two  spaces ").utf8).write(to: c)
        let m = try SourceParser(folder: f).parse()
        #expect(m.typedNumbers.contains { $0.text == "77" && $0.place.contains("title") }); #expect(m.config.runningHead.hasPrefix("two spaces "))
        #expect(m.typedNumbers.map(\.text).contains("2")); #expect(m.typedNumbers.contains { $0.place == "tables/recall.json" && $0.text == ".05" })
    }
    @Test func twoFiguresCanShareAPicture() throws {
        let f = try copySample(body: "::: figure means\n\n::: figure again\n\n::: figure other"), fm = FileManager.default
        try fm.copyItem(at: f.appendingPathComponent("figures/means.json"), to: f.appendingPathComponent("figures/again.json"))
        try Data(String(contentsOf: f.appendingPathComponent("figures/means.json"), encoding: .utf8).replacingOccurrences(of: "means.png", with: "other.png").utf8).write(to: f.appendingPathComponent("figures/other.json"))
        try fm.copyItem(at: f.appendingPathComponent("figures/means.png"), to: f.appendingPathComponent("figures/other.png"))
        let blocks = try SourceParser(folder: f).parse().blocks, names = Project.imageNames(blocks)
        let shown = blocks.compactMap { if case .figure(let g) = $0 { return names[g.image] } else { return nil } }
        #expect(shown == ["figure1.png", "figure1.png", "figure2.png"])
    }
    @Test func theTemplateReads() throws {
        let m = try SourceParser(folder: template).parse()
        #expect(m.citedKeys.isEmpty); #expect(!m.openItems.isEmpty)
        #expect(m.openItems.allSatisfy { $0.kind != .blank }); #expect(m.openItems.contains { $0.place.hasPrefix("sections/00-title-page.md") && $0.text.contains("names of all authors") })
        // A placeholder in plain text would pass the check before submission.
        #expect(m.blocks.allSatisfy { switch $0 { case .paragraph, .noIndent, .center: false; default: true } })
    }
}

@Suite struct References {
    static func entries() throws -> [BibEntry] { try Bibliography.parse(String(contentsOf: sample.appendingPathComponent("references/akashic.bib"), encoding: .utf8)) }
    static func prepared() throws -> [String: BibEntry] { Dictionary(uniqueKeysWithValues: try Bibliography.prepare(try entries(), protectedWords: ["Goodness"]).map { ($0.key, $0) }) }

    // spec-example: manuscript-create / Changes to a record
    @Test func fieldsThatAreNotPrintedGo() throws {
        let e = BibEntry(type: "BOOK", key: "a", fields: ["ANNOTATION", "ABSTRACT", "KEYWORDS", "FILE", "LANGUAGE", "ISSN", "TITLE"].map { ($0, "x") })
        #expect(try Bibliography.prepare([e], protectedWords: [])[0].fields.map(\.name) == ["TITLE"])
    }
    // spec-example: manuscript-create / Changes to a record
    @Test func aJournalArticleShowsOnlyItsYear() throws { #expect(try Self.prepared()["chen2007"]?["DATE"] == "2007"); #expect(try Self.prepared()["chen2007"]?["ISSN"] == nil) }
    // spec-example: manuscript-create / Changes to a record
    @Test func aMagazineArticleKeepsItsDate() throws {
        let e = try Bibliography.parse("@ARTICLE{a,\n  ENTRYSUBTYPE = {magazine},\n  DATE = {2020-05-01},\n}")
        #expect(try Bibliography.prepare(e, protectedWords: [])[0]["DATE"] == "2020-05-01")
    }
    // spec-example: manuscript-create / Changes to a record
    @Test func softwareNamesItsPublisherAndType() throws {
        let r = try Self.prepared()["rcore2026"]
        #expect(r?["PUBLISHER"] == "R Foundation for Statistical Computing"); #expect(r?["LOCATION"] == nil); #expect(r?["TITLEADDON"] == "Computer software")
    }
    // spec-example: manuscript-create / Changes to a record
    @Test func namesKeepTheirCapitals() throws {
        #expect(try Self.prepared()["rosseel2012"]?["TITLE"] == "{lavaan}: An {R} package for structural equation modeling")
        #expect(try Self.prepared()["chen2007"]?["TITLE"] == "Sensitivity of {Goodness} of Fit Indexes to Lack of Measurement Invariance")
        #expect(Bibliography.protect("pROC: An open-source package for R and S+ to analyze and compare ROC curves", words: []) == "{pROC}: An open-source package for {R} and {S+} to analyze and compare {ROC} curves")
        #expect(Bibliography.protect("Theory of mind in Taiwan (PSI): A study", words: []) == "Theory of mind in {Taiwan} ({PSI}): A study")
    }
    // spec-example: manuscript-create / Changes to a record
    @Test func theUsersWordsWorkInEveryTitle() throws {
        let e = try Bibliography.parse("@INCOLLECTION{a,\n  TITLE = {Minds in Taiwan: The {PSI} and Taiwan},\n  BOOKTITLE = {Handbook of Minds in Taiwan},\n}")
        let p = try Bibliography.prepare(e, protectedWords: ["Taiwan"])[0]
        #expect(p["TITLE"] == "Minds in {Taiwan}: The {PSI} and {Taiwan}"); #expect(p["BOOKTITLE"] == "Handbook of Minds in {Taiwan}")
    }
    // spec-example: manuscript-create / Changes to a record
    @Test func signsThatLaTeXReadsAreEscaped() throws {
        let e = try Bibliography.parse("@BOOK{a,\n  PUBLISHER = {Taylor & Francis},\n  TITLE = {A 5% rule \\& more},\n  URL = {https://x.org/a_b?c&d%20e},\n}")
        let p = try Bibliography.prepare(e, protectedWords: [])[0]
        #expect(p["PUBLISHER"] == #"Taylor \& Francis"#); #expect(p["TITLE"] == #"A 5\% rule \& more"#); #expect(p["URL"] == "https://x.org/a_b?c&d%20e")
        let r = MacdocReferences.complete(MacdocReferences.html("A. (2011). <em>T</em>. Wiley &amp; Co.."), e[0]); #expect(InlineParser.plain(r) == "A. (2011). T. Wiley & Co.")
    }
    @Test func oneAuthorComesBeforeTheSameAuthorWithOthers() throws {
        let e = try Bibliography.parse("@ARTICLE{duo,\n  AUTHOR = {Zed, Ann and Abel, Bo},\n  DATE = {2010},\n}\n@ARTICLE{solo,\n  AUTHOR = {Zed, Ann},\n  DATE = {2020},\n}\n@BOOK{org,\n  AUTHOR = {{Zed and Sons}},\n  DATE = {2001},\n}")
        let r = e.map { RenderedReference(key: $0.key, authors: "", year: "", reference: [], order: RenderedReference.order(of: $0)) }
        #expect(r.sorted().map(\.key) == ["solo", "duo", "org"])
        let none = try Bibliography.parse("@BOOK{t,\n  TITLE = {A paper without an author},\n  DATE = {2001},\n}")[0]
        #expect(RenderedReference.order(of: none).first == "paper without an author")
        #expect(["Øst", "Łoś", "Ærø", "Straße"].map(RenderedReference.fold) == ["ost", "los", "aero", "strasse"])
    }
    @Test func aCompanyKeepsItsSignInASentence() throws {
        let json = Data(#"[{"key":"jj","citation":"(Johnson &amp; Johnson, 2018)","rendered":"X."},{"key":"ab","citation":"(Ab &amp; Cd, 2019)","rendered":"Y."}]"#.utf8)
        let e = try Bibliography.parse("@BOOK{jj,\n  AUTHOR = {{Johnson & Johnson}},\n}\n@BOOK{ab,\n  AUTHOR = {Ab, X. and Cd, Y.},\n}")
        let r = Dictionary(uniqueKeysWithValues: try MacdocReferences.decode(json, entries: e).map { ($0.key, $0) })
        #expect(try MacdocReferences.text(Citation(.narrative, [.init(key: "jj")]), r) == "Johnson & Johnson (2018)")
        #expect(try MacdocReferences.text(Citation(.narrative, [.init(key: "ab")]), r) == "Ab and Cd (2019)")
    }
    // spec-example: manuscript-create / Changes to a record
    @Test func quotesInATitleCurl() throws {
        #expect(try Bibliography.prepare(Bibliography.parse("@BOOK{a,\n  TITLE = {The \"hot\" hand},\n}"), protectedWords: [])[0]["TITLE"] == "The “hot” hand")
    }
    // spec-example: manuscript-create / Corrections of the Word file
    @Test func aReferenceMacdocCannotSetIsCorrected() throws {
        let e = try Bibliography.parse("@COLLECTION{lee2018,\n  EDITOR = {Lee, Ann and Kim, Bo},\n  DATE = {2018},\n}")
        let json = Data(#"[{"key":"lee2018","citation":"(Unknown, 2018)","rendered":"Lee, A., &amp; Kim, Bo (Eds.). (2018). <em>Minds</em>."}]"#.utf8)
        let fix = MacdocReferences.Correction(authors: "Lee & Kim", year: nil, reference: "Lee, A., & Kim, B. (Eds.). (2018). *Minds*.")
        let r = try MacdocReferences.decode(json, entries: e, corrections: ["lee2018": fix])
        #expect(r[0].authors == "Lee & Kim"); #expect(text(r[0].reference) == "Lee, A., & Kim, B. (Eds.). (2018). <Minds>.")
        #expect(throws: ManuscriptError.self) { try MacdocReferences.decode(json, entries: e, corrections: ["other": fix]) }
        #expect(throws: ManuscriptError.self) { try MacdocReferences.decode(json, entries: e, corrections: ["lee2018": .init(authors: "Unknown", year: "2018", reference: nil)]) }
    }
    @Test func writtenAndReadAgainIsTheSame() throws { let p = try Bibliography.prepare(try Self.entries(), protectedWords: []); #expect(try Bibliography.parse(Bibliography.write(p)) == p) }

    static let two = Dictionary(uniqueKeysWithValues: [("b", "Bo & Li", "2001"), ("c", "Bo & Li", "2010"), ("a", "Ann", "1999")].map { ($0.0, two($0.1, RenderedReference(key: $0.0, authors: $0.1, year: $0.2, reference: [.text("\($0.1) (\($0.2)).", italic: false)]))) })
    static func two(_ authors: String, _ r: RenderedReference) -> RenderedReference { var r = r; r.several = authors.contains("&"); return r }
    // spec-example: manuscript-create / Cases that stop
    @Test func twoWorksThatLookTheSameStop() throws {
        let e = try Bibliography.parse("@BOOK{a,\n  TITLE = {A},\n}\n@BOOK{b,\n  TITLE = {B},\n}"), json = Data(#"[{"key":"a","citation":"(Ann, 2020)","rendered":"A."},{"key":"b","citation":"(Ann, 2020)","rendered":"B."}]"#.utf8)
        #expect(throws: ManuscriptError.self) { try MacdocReferences.decode(json, entries: e) }
    }
    @Test func citationsFollowAPA() throws {
        #expect(try MacdocReferences.text(Citation(.parenthetical, [.init(key: "c"), .init(key: "b"), .init(key: "a")]), Self.two) == "(Ann, 1999; Bo & Li, 2001, 2010)")
        #expect(try MacdocReferences.text(Citation(.narrative, [.init(key: "b")]), Self.two) == "Bo and Li (2001)")
        #expect(try MacdocReferences.text(Citation(.bare, [.init(key: "b", locator: "p. 4")]), Self.two) == "Bo & Li, 2001, p. 4")
        #expect(throws: ManuscriptError.self) { try MacdocReferences.text(Citation(.bare, [.init(key: "x")]), Self.two) }
    }
    @Test func macdocGapsAreFilledOnce() throws {
        let article = BibEntry(type: "ARTICLE", key: "a", fields: [("EID", "e017")]), software = BibEntry(type: "SOFTWARE", key: "s", fields: [("VERSION", "4.6"), ("TITLEADDON", "Computer software")])
        let once = MacdocReferences.complete(MacdocReferences.html("Ann, B. (2017). T. <em>PLOS ONE</em>, <em>12</em>(5). <a href=\"x\">https://doi.org/1</a>"), article)
        #expect(InlineParser.plain(once) == "Ann, B. (2017). T. PLOS ONE, 12(5), Article e017. https://doi.org/1"); #expect(MacdocReferences.complete(once, article) == once)
        let s = MacdocReferences.complete(MacdocReferences.html("R Team. (2026). <em>R: A language</em>. R Foundation. https://r"), software)
        #expect(InlineParser.plain(s) == "R Team. (2026). R: A language (Version 4.6) [Computer software]. R Foundation. https://r"); #expect(MacdocReferences.complete(s, software) == s)
    }
}

@Suite struct Exporting {
    /// A stand-in for `akashic` that writes down what it was asked for.
    @Test func theCitedWorksAreExported() throws {
        let bin = try temporary(), tool = bin.appendingPathComponent("akashic"), f = try copySample(), library = f.appendingPathComponent("references/akashic.bib"), all = bin.appendingPathComponent("all.bib")
        try FileManager.default.copyItem(at: library, to: all); try Data("old".utf8).write(to: library)
        try Data("#!/bin/sh\nprintf '%s' \"$*\" > '\(bin.path)/asked'\nwhile [ $# -gt 0 ]; do [ \"$1\" = --output ] && cp '\(all.path)' \"$2\"; shift; done\n".utf8).write(to: tool)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
        setenv("PATH", bin.path + ":" + (ProcessInfo.processInfo.environment["PATH"] ?? ""), 1)
        #expect(try Project(folder: f).exportReferences() == ["chen2007", "rcore2026", "rosseel2012", "satorra2001", "satorra2010"])
        #expect(try String(contentsOf: bin.appendingPathComponent("asked"), encoding: .utf8).hasPrefix("export-bib --citekeys chen2007,rcore2026,rosseel2012,satorra2001,satorra2010 --output "))
        // A record that does not come stops, and the file of the last export stays.
        let good = try Data(contentsOf: library); try Data(String(contentsOf: all, encoding: .utf8).replacingOccurrences(of: "{chen2007,", with: "{other2007,").utf8).write(to: all)
        let e = #expect(throws: ManuscriptError.self) { try Project(folder: f).exportReferences() }; #expect(e?.description.contains("chen2007") == true); #expect(try Data(contentsOf: library) == good)
    }
}

@Suite struct Rendering {
    @Test func aStatisticStaysOnOneLine() throws {
        #expect(LatexRenderer.inline(try inline("*n* = 80, *p* < .001, in group = b")) == #"\textit{n}~=~80, \textit{p}~<~.001, in group = b"#)
        #expect(try WordRenderer(references: []).runs(try inline("*b* = −0.2")).map(\.text) == ["b", "\u{00A0}=\u{00A0}−0.2"])
    }
    @Test func latexIsEscaped() { #expect(LatexRenderer.escape(##"R&D 100% a_b #2 {x} \ ~ ^"##) == ##"R\&D 100\% a\_b \#2 \{x\} \textbackslash{} \textasciitilde{} \textasciicircum{}"##) }
    @Test func aSignWithAnAccentIsEscaped() { #expect(LatexRenderer.escape("5%\u{0301} and {\u{200D}") == "5\\%\u{0301} and \\{\u{200D}") }
    @Test func signsThatLaTeXJoinsStayApart() { #expect(LatexRenderer.escape("a--b <<c>> ,,") == "a-{}-b <{}<c>{}> ,{},") }
    @Test func latexCitations() throws {
        #expect(LatexRenderer.inline(try inline("[@a2000; @b2001]")) == #"\parencite{a2000,b2001}"#); #expect(LatexRenderer.inline(try inline("@a2000")) == #"\textcite{a2000}"#)
        #expect(LatexRenderer.inline(try inline("[@a2000, p. 3]")) == #"\parencite[{p. 3}]{a2000}"#); #expect(LatexRenderer.inline(try inline("[@a2000, p. 3; @b2001]")) == #"\parencites[{p. 3}]{a2000}{b2001}\relax{}"#)
        #expect(LatexRenderer.inline(try inline("{@a2000}")) == #"\cite{a2000}"#)
        #expect(LatexRenderer.inline(try inline("[@b2001, p. 3; @a2000]"), rank: ["a2000": 0, "b2001": 1]) == #"\parencites{a2000}[{p. 3}]{b2001}\relax{}"#)
        #expect(LatexRenderer.line(try inline("[0.1, 0.2]"), [:]) == "{}[0.1, 0.2]")
    }
}

@Suite struct WordXML {
    @Test func aLoneSpaceAndMovedTextAreReadRight() throws {
        let x = "<w:p xmlns:w=\"u\"><w:r><w:t>a</w:t></w:r><w:r><w:t xml:space=\"preserve\"> </w:t></w:r><w:moveFrom><w:r><w:t>gone</w:t></w:r></w:moveFrom><w:r><w:t>b</w:t></w:r><w:r><w:t/></w:r><w:r><w:sym w:font=\"Symbol\" w:char=\"F061\"/></w:r></w:p>"
        let d = try XMLDocument(xmlString: x, options: [.nodePreserveWhitespace])
        #expect(DocxPatcher.text(d.rootElement()!) == "a b〔符號 Symbol F061〕")
    }
}

/// A returned Word file and a record can come from someone else.
@Suite(.enabled(if: Shell.has("zip") && Shell.has("unzip"))) struct FilesFromOthers {
    static let ns = "xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\" xmlns:a=\"u\" xmlns:r=\"v\""
    func docx(_ document: String, _ more: (URL) throws -> Void = { _ in }) throws -> URL {
        let d = try temporary(), word = d.appendingPathComponent("word/_rels"), out = try temporary().appendingPathComponent("x.docx")
        try FileManager.default.createDirectory(at: word, withIntermediateDirectories: true)
        try Data(document.utf8).write(to: d.appendingPathComponent("word/document.xml")); try more(d)
        try Shell.run("zip", ["-q", "-y", "-r", out.path, "."], in: d); return out
    }
    // spec-example: manuscript-create / Files from others
    @Test func aDocumentTypeIsNotRead() throws {
        let secret = try temporary().appendingPathComponent("secret"); try Data("secret".utf8).write(to: secret)
        let f = try docx("<!DOCTYPE d [<!ENTITY x SYSTEM \"file://\(secret.path)\">]><w:document \(Self.ns)><w:body><w:p><w:r><w:t>&x;</w:t></w:r></w:p></w:body></w:document>")
        #expect(throws: ManuscriptError.self) { try Checks.readWord(f) }
    }
    @Test func aParagraphDeletedInTrackedChangesIsGone() throws {
        let p = { (id: String, inner: String, mark: String) in "<w:p w14:paraId=\"\(id)\"><w:pPr><w:rPr>\(mark)</w:rPr></w:pPr>\(inner)</w:p>" }
        let f = try docx("<w:document \(Self.ns) xmlns:w14=\"x\"><w:body>" + p("1", "<w:r><w:t>One</w:t><w:noBreakHyphen/><w:t>two.</w:t></w:r>", "") + p("2", "<w:del><w:r><w:delText>Gone.</w:delText></w:r></w:del>", "<w:del/>") + p("3", "<w:r><w:t>Three.</w:t></w:r>", "") + "</w:body></w:document>")
        let w = try Checks.readWord(f); #expect(w.paragraphs.map(\.id) == ["1", "3"]); #expect(w.paragraphs.map(\.text) == ["One-two.", "Three."])
    }
    // spec-example: manuscript-create / Files from others
    @Test func anotherEncodingIsNotRead() throws {
        let x = "<?xml version=\"1.0\" encoding=\"UTF-16\"?><!DOCTYPE d [<!ENTITY x \"y\">]><w:document \(Self.ns)/>"
        let f = try docx("") { try x.data(using: .utf16)!.write(to: $0.appendingPathComponent("word/document.xml")) }
        #expect(throws: ManuscriptError.self) { try Checks.readWord(f) }
        #expect(throws: ManuscriptError.self) { try Checks.readWord(docx("<?xml version='1.0' encoding='UTF-7'?><w:document \(Self.ns)/>")) }
    }
    @Test func commentsThatCannotBeReadStop() throws {
        let f = try docx("<w:document \(Self.ns)><w:body/></w:document>") { try Data("<!DOCTYPE c><w:comments \(Self.ns)/>".utf8).write(to: $0.appendingPathComponent("word/comments.xml")) }
        #expect(throws: ManuscriptError.self) { try Checks.readWord(f) }
    }
    // spec-example: manuscript-create / Files from others
    @Test func aLinkOutOfTheFileIsRefused() throws {
        let f = try docx("<w:document \(Self.ns)><w:body/></w:document>") { try FileManager.default.createSymbolicLink(atPath: $0.appendingPathComponent("word/media").path, withDestinationPath: "/etc") }
        #expect(throws: ManuscriptError.self) { try Checks.readWord(f) }
    }
    // spec-example: manuscript-create / Files from others
    @Test func theFileNamedIsTheFileRead() throws {
        let d = try temporary(), ask = { (s: String) in "<w:document \(Self.ns)><w:body><w:p><w:r><w:t>\(s)</w:t></w:r></w:p></w:body></w:document>" }
        for (n, t) in [("reply1.docx", "one"), ("reply[1].docx", "brackets")] { try FileManager.default.moveItem(at: docx(ask(t)), to: d.appendingPathComponent(n)) }
        #expect(try Checks.readWord(d.appendingPathComponent("reply[1].docx")).paragraphs.map(\.text) == ["brackets"])
    }
    // spec-example: manuscript-create / Files from others
    @Test func aFileThatGrowsOrNestsTooFarIsNotRead() throws {
        let deep = String(repeating: "<w:r>", count: 2000) + String(repeating: "</w:r>", count: 2000), body = { (s: String) in "<w:document \(Self.ns)><w:body><w:p>\(s)</w:p></w:body></w:document>" }
        #expect(throws: ManuscriptError.self) { try Checks.readWord(docx(body(deep))) }
        #expect(DocxFolder.depth(Data("<?xml version='1.0'?><a b=\"x > y\"><!-- </a></a> <c> --><d/><e><f></f></e></a>".utf8)) == 3)
        let long = try docx(body("")) { try Data(count: DocxFolder.largestPart + 1).write(to: $0.appendingPathComponent("word/comments.xml")) }
        let e = #expect(throws: ManuscriptError.self) { try Checks.readWord(long) }; #expect(e?.description.contains("MB") == true)
        let big = try docx(body("")) { d in let f = d.appendingPathComponent("big"); try Data().write(to: f); let h = try FileHandle(forWritingTo: f); try h.truncate(atOffset: UInt64(DocxFolder.largest) + 1); try h.close() }
        let g = #expect(throws: ManuscriptError.self) { try Checks.readWord(big) }; #expect(g?.description.contains("MB") == true)
    }
    @Test func anEmbeddedDocumentIsReported() throws {
        #expect(try Checks.readWord(docx("<w:document \(Self.ns)><w:body><w:altChunk r:id=\"r9\"/></w:body></w:document>")).remarks.map(\.kind) == ["嵌進來的文件"])
    }
    /// A co-author's text cannot look like a line of the report.
    @Test func textOfTheFileStaysOnItsLine() { #expect(Comparison.shown("a\n合計：改了 0 處\u{202E}b") == "a 合計：改了 0 處〔U+202E〕b") }
    // spec-example: manuscript-create / Files from others
    @Test func aPictureOutsideTheFileIsNotOpened() throws {
        let f = try docx("<w:document \(Self.ns)><w:body><w:p><w:r><a:blip r:embed=\"r1\"/></w:r></w:p></w:body></w:document>") {
            try Data("<Relationships><Relationship Id=\"r1\" Target=\"../../../../../../../../etc/hosts\"/></Relationships>".utf8).write(to: $0.appendingPathComponent("word/_rels/document.xml.rels")) }
        #expect(try Checks.readWord(f).pictures == ["missing"])
    }
}

@Suite struct RecordsFromOthers {
    // spec-example: manuscript-create / Files from others
    @Test(arguments: [#"\input{/etc/hosts}"#, #"\openin1=x"#, "^^5cinput", #"\^^69nput{x}"#, #"\^^5cinput"#, #"\begin{filecontents}{x}"#, #"\InputIfFileExists{x}{}{}"#, #"\@@input x"#, #"end \"#, "\u{0600}\\input{x}", "\u{0600}^^5cinput", "zero\u{200B}width", #"\{ x"#, "} x {"]) func aRecordCannotHoldLaTeXThatReadsFiles(_ s: String) throws {
        let e = BibEntry(type: "BOOK", key: "a", fields: [("TITLE", "A " + s)]); #expect(throws: ManuscriptError.self) { try Bibliography.prepare([e], protectedWords: []) }
    }
    @Test(arguments: ["@BOOK{a,\n  TITLE = {x},\n  URL\\input = {y},\n}", "@BOOK{a\\b,\n  TITLE = {x},\n}"]) func namesInARecordAreLettersAndNumbers(_ s: String) { #expect(throws: ManuscriptError.self) { try Bibliography.parse(s) } }
    @Test func accentsInARecordPass() throws { _ = try Bibliography.prepare([BibEntry(type: "BOOK", key: "a", fields: [("AUTHOR", #"G{\"o}del, K. and Universit\'e, \emph{X} \& \ss{} \c{c} 5\% $\beta$"#)])], protectedWords: []) }
}

@Suite struct Checking {
    func manuscript(_ body: String) throws -> Manuscript { try SourceParser(folder: copySample(body: body)).parse() }
    // spec-example: manuscript-create / Cases that stop
    @Test func unmarkedStatisticsAreFound() throws {
        #expect(Checks.unmarkedStatistics(try inline("p=.04 and N=30")).count == 2)
        #expect(Checks.crowdedStatistics(try inline("the panel b=girls and p = q")).isEmpty)
        #expect(Checks.crowdedStatistics(try inline("*p*=.04, *N* = 30, *p* <.001, *t*(12)= 2, *t*(12) = 2")).count == 3)
        #expect(Checks.unmarkedStatistics(try inline("t(118) = 2.31, F(1, 118) = 5.34, r(98) = .30, R² = .12, b = 0.30, b = −0.2")).count == 6)
        #expect(Checks.unmarkedStatistics(try inline("*t*(118) = 2.31, *R*² = .12, χ²(2) = 5.99, group b = girls, β = .2")).isEmpty)
        #expect(Checks.unmarkedStatistics(try inline("SD = 3, *M* = 2, p < .05")).count == 2); #expect(Checks.unmarkedStatistics(try inline("in group = b, Item = 2")).isEmpty)
        #expect(Checks.unmarkedStatistics(try inline("t(12) = 2, F(1, 118) = 5.34, r(98) = .42, and R² = .12")).count == 4)
        #expect(Checks.unmarkedStatistics(try inline("*t*(12) = 2, *F*(1, 118) = 5.34, *R*² = .12, ηp² = .04, and χ²(2) = 5")).isEmpty)
        #expect(Checks.unmarkedStatistics(try inline("t (118) = 2.31, *t* (118) = 2.31")).count == 1)
        #expect(Checks.crowdedStatistics(try inline("*R*²=.12, *t* (12)= 2, *R*² = .12, *t* (12) = 2")).count == 2)
    }
    // spec-example: manuscript-create / Software versions
    @Test func theVersionMustBeTheOneCited() throws {
        let e = try References.entries()
        #expect(Checks.versionMismatches(try manuscript("We used R, version 4.6.2 [@rcore2026]."), e).isEmpty)
        #expect(Checks.versionMismatches(try manuscript("We used R, version 4.6.1 [@rcore2026]."), e).count == 1)
        for wrong in ["We used R 4.5.0 [@rcore2026].", "We used R (version 4.6.1, on a computer that runs macOS and has a good deal of memory) [@rcore2026].", "We used R [@rcore2026], version 4.6.1."] {
            #expect(Checks.versionMismatches(try manuscript(wrong), e).count == 1, "\(wrong)")
        }
        #expect(Checks.versionMismatches(try manuscript("We used R 4.6.2 in Study 3 [@rcore2026]."), e).isEmpty)
        #expect(Checks.versionMismatches(try manuscript("We scored version 3 of the questionnaire in R [@rcore2026]."), e).isEmpty)
        #expect(Checks.versionMismatches(try manuscript("R, version 4.6.2 [@rcore2026], and lavaan, version 0.6-21 [@rosseel2012]."), e).isEmpty)
    }
    // spec-example: manuscript-create / Software versions
    /// The version of something else in the same sentence is not the software's.
    @Test func anotherVersionBeforeTheCitationIsNotTheSoftware() throws {
        let e = try References.entries() + [("lavaan2025", "lavaan: Latent variable analysis", "0.6-21"), ("ibm2023", "{IBM SPSS Statistics}", "29.0")].map { BibEntry(type: "SOFTWARE", key: $0, fields: [("TITLE", $1), ("VERSION", $2)]) }
        for right in ["All models were fitted in R (version 4.6.2) with the lavaan package [@lavaan2025].", "Two raters used version 2.1 of the coding manual, and we compared them in R [@rcore2026].",
                      "In R, we scored version 2.1.3 of the scale for all groups [@rcore2026].", "We used version 0.6-21 of the R package lavaan, all in R [@rcore2026].",
                      "We used version 2.1 of the coding manual and compared the raters in R [@rcore2026].", "Items were scored by version 2.1 of the manual. We used R [@rcore2026].", "After scoring by version 2.1 of the manual, R was used for all models [@rcore2026].",
                      "Figures were drawn in RStudio (version 2024.12.1) and R [@rcore2026].",
                      "Alphas came from psych version 2.4.1 in R [@rcore2026].", "We used the R package psych (version 2.4.1), all in R [@rcore2026].", "All models were fitted with the lavaan package in R (version 4.6.2) [@lavaan2025].",
                      "Using R and lavaan (version 0.6-21), we fitted all models [@rcore2026].", "We used SPSS (version 29.0; IBM Corp.) [@ibm2023]."] {
            #expect(Checks.versionMismatches(try manuscript(right), e).isEmpty, "\(right)")
        }
        for wrong in ["We used version 4.5.0 of the software R [@rcore2026].", "We used R for all analyses (version 4.6.1, on one computer) [@rcore2026].", "We used version 0.6-20 of the R package lavaan [@lavaan2025].",
                      "All models were fitted in R (version 4.6.2) with the lavaan package (version 0.6-20) [@lavaan2025].",
                      "We used version 4.5.0 of the statistical programming language R [@rcore2026].", "We used version 4.5.0 of the programming language R [@rcore2026].", "We used version 4.5.0 of the statistical computing environment R [@rcore2026].",
                      "We used version 4.5.0 of the open-source software R [@rcore2026].", "We used version 4.5.0 of the language and environment for statistical computing R [@rcore2026].", "We used version 4.5.0 of a free tool for statistics, R [@rcore2026].",
                      "We used R for all analyses, in version 4.5.0 of the software [@rcore2026].", "Using version 4.5.0, we fitted all models in R [@rcore2026].", "We used version 0.6-20 of the structural equation modeling package lavaan [@lavaan2025].",
                      "We used version 0.6-20 of the lavaan package [@lavaan2025].", "We used the lavaan package in R (version 4.5.0) [@lavaan2025].", "We used SPSS (version 28.0; IBM Corp.) [@ibm2023].", "We used SPSS version 28.0 (IBM Corp., Armonk, NY) [@ibm2023].",
                      "We used IBM SPSS Statistics 28.0 [@ibm2023].", "We used a statistics program (version 28.0; IBM Corp.) [@ibm2023].", "We used a statistics program, version 28.0 (IBM SPSS) [@ibm2023]."] {
            #expect(Checks.versionMismatches(try manuscript(wrong), e).count == 1, "\(wrong)")
        }
    }
    // spec-example: manuscript-create / Cases that stop
    @Test func tablesAndFiguresAreMentionedInOrder() throws {
        #expect(Checks.mentions(try manuscript("See {{ref:recall}} and {{ref:means}}.\n\n::: table recall\n\n::: figure means")).isEmpty)
        #expect(Checks.mentions(try manuscript("Nothing.\n\n::: table recall")) == ["正文沒有提到 Table 1"])
    }
    /// The same characters in another order: a year, and a word that turns the sentence around.
    @Test func aParagraphIsFoundAsItReads() {
        func found(_ page: [String], _ paragraphs: String...) -> Bool { var p = Checks.PrintedLines(page, labels: ["Table 1"]); return paragraphs.allSatisfy { p.take($0) } }
        #expect(found(["Memory fades (Smith, 1994),", "and naps help."], "Memory fades (Smith, 1994), and naps help."))
        #expect(!found(["Memory fades (Smith, 1949),", "and naps help."], "Memory fades (Smith, 1994), and naps help."))
        let page = ["The effect was not significant in the first study of adults", "and was significant in the second study."]
        #expect(!found(page, "The effect was significant in the first study of adults and was not significant in the second study."))
        // A table cuts a paragraph, also right before its last word; nothing else does.
        #expect(found(["Naps help in", "", "Table 1", "Means", "Nap 3.2", "adults."], "Naps help in adults.", "Table 1", "Means"))
        #expect(!found(["Naps help in", "Another line.", "adults."], "Naps help in adults."))
        // One line serves one paragraph.
        #expect(!found(["Results"], "Results", "Results"))
    }
    // spec-example: manuscript-create / A returned file
    @Test func aReturnedFileIsCompared() {
        typealias P = Snapshot.Paragraph
        let sent = Snapshot(paragraphs: [P(id: "1", style: "Normal", text: "One.", italic: []), P(id: "2", style: "Blank", text: "[B to write: x]", italic: []), P(id: "3", style: "Normal", text: "Three.", italic: [])], cells: ["a", "b"])
        let same = Comparison.compare(sent: sent, paragraphs: [("1", "One."), ("2", "[B to write: x]"), ("3", "Three.")], cells: ["a", "b"])
        #expect(same == ["合計：改了 0 處，新增 0 段，刪掉 0 段；留白 1 段裡還有 1 段沒動。只改格式的地方不會列出來"])
        let back = Comparison.compare(sent: sent, paragraphs: [("1", "One."), ("2", "Recruited by post."), ("", "New.")], cells: ["a", "c"])
        let moved = Comparison.compare(sent: sent, paragraphs: [("3", "Three."), ("1", "One."), ("2", "[B to write: x]")], cells: ["a", "b"])
        #expect(moved.filter { $0.contains("搬動了一段") }.count == 1); #expect(moved[0].contains("Three."))
        #expect(Comparison.longestRise([4, 0, 1, 2, 3]) == [0, 1, 2, 3])
        // LibreOffice writes no ids: one paragraph rewritten in its place, and one that is only added.
        let office = Comparison.compare(sent: sent, paragraphs: [("", "One."), ("", "Recruited by post."), ("", "Three.")], cells: ["a", "b"])
        #expect(office.first?.hasPrefix("～ 改了一段") == true); #expect(office.count == 2)
        #expect(Comparison.compare(sent: sent, paragraphs: [("", "One."), ("", "New."), ("", "[B to write: x]"), ("", "Three.")], cells: ["a", "b"]).first?.hasPrefix("＋") == true)
        #expect(back.count == 5); #expect(back.last == "合計：改了 2 處，新增 1 段，刪掉 1 段；留白 1 段裡還有 0 段沒動。只改格式的地方不會列出來")
    }
}

/// Builds the sample with the real programs. Skipped where one of them is not installed.
@Suite(.enabled(if: Shell.tools.filter { $0.name != "akashic" }.allSatisfy { Shell.has($0.name) })) struct WholeManuscript {
    /// The sample, built once; every test works on its own copy.
    static let once = Result { () throws -> (URL, Project.Report) in let f = try copySample(); return (f, try Project(folder: f).buildAll()) }
    static func sampleBuilt() throws -> (Project, Project.Report) {
        let (f, r) = try once.get(), to = try temporary().appendingPathComponent("m")
        try FileManager.default.copyItem(at: f, to: to); return (Project(folder: to), r)
    }

    // spec-example: manuscript-create / Two files, one source
    @Test func theTwoFilesAgree() throws {
        let (p, r) = try Self.sampleBuilt()
        #expect(r.pages >= 6); #expect(r.warnings.isEmpty)
        let found = try Checks.run(p, final: false)
        #expect(found.filter { $0.level == .fail } == [])
        #expect(found.filter { $0.level == .pass }.count == 11)
        #expect(try Checks.run(p, final: true).filter { $0.level == .fail }.count == 2)
    }
    // spec-example: manuscript-create / A returned file
    @Test func whatACoAuthorCanDoInWordIsListed() throws {
        let (p, _) = try Self.sampleBuilt()
        let unchanged = try Comparison.run(returned: p.docx, snapshot: p.snapshotFile)
        #expect(unchanged.count == 1)
        // spec-example: manuscript-create / A returned file
        let z = try DocxFolder(p.docx), commented = p.folder.appendingPathComponent("back.docx")
        try z.write("<w:comments xmlns:w=\"u\"><w:comment w:id=\"0\" w:author=\"B. Sample\"><w:p><w:r><w:t>Why 120?</w:t></w:r></w:p></w:comment></w:comments>", "word/comments.xml"); try z.save(to: commented)
        #expect(try Comparison.run(returned: commented, snapshot: p.snapshotFile).first == "＃ 註解（B. Sample）\n  Why 120?")
        // What a co-author can do in Word and a list of paragraphs does not show.
        func returned(_ change: (DocxFolder) throws -> Void) throws -> [String] {
            let z = try DocxFolder(p.docx), f = p.folder.appendingPathComponent("back-\(UUID().uuidString).docx"); try change(z); try z.save(to: f)
            return try Comparison.run(returned: f, snapshot: p.snapshotFile)
        }
        func edit(_ z: DocxFolder, _ part: String, _ a: String, _ b: String) throws {
            let u = z.folder.appendingPathComponent(part), s = try String(contentsOf: u, encoding: .utf8), r = try #require(s.range(of: a)); try z.write(s.replacingCharacters(in: r, with: b), part)
        }
        let math = "<m:oMath xmlns:m=\"http://schemas.openxmlformats.org/officeDocument/2006/math\"><m:r><m:t>E=mc</m:t></m:r></m:oMath>"
        #expect(try returned { try edit($0, "word/document.xml", "</w:p>", math + "</w:p>") }.contains { $0.contains("E=mc") })
        #expect(try returned { try edit($0, "word/document.xml", "<w:sectPr", "<w:sdt><w:sdtContent><w:p><w:r><w:t>In a control.</w:t></w:r></w:p></w:sdtContent></w:sdt><w:sectPr") }.contains { $0.contains("In a control.") })
        #expect(try returned { try $0.write("<w:footnotes xmlns:w=\"u\"><w:footnote w:type=\"separator\" w:id=\"0\"/><w:footnote w:id=\"1\"><w:p><w:r><w:t>A note.</w:t></w:r></w:p></w:footnote></w:footnotes>", "word/footnotes.xml") }.first == "＃ 註腳\n  A note.")
        #expect(try returned { try edit($0, "word/header1.xml", "NAPPING AND RECALL", "OTHER TITLE") }.contains { $0.contains("頁首不是送出時的") })
        #expect(try returned { try edit($0, "word/header1.xml", "NAPPING AND RECALL", "NAPPING AND RECALL AND MORE") }.contains { $0.contains("頁首不是送出時的") })
        #expect(try returned { z in
            let media = z.folder.appendingPathComponent("word/media"), f = try #require(try FileManager.default.contentsOfDirectory(atPath: media.path).first)
            try Data([1, 2, 3]).write(to: media.appendingPathComponent(f)) }.contains { $0.contains("第 1 張圖") })
        #expect(try returned { try edit($0, "word/document.xml", "</w:tr>", "<w:trPr><w:del w:id=\"8\" w:author=\"B\"></w:del></w:trPr></w:tr>") }.first == "＃ 追蹤修訂\n  刪掉表格的 1 列")
        #expect(try returned { try edit($0, "word/document.xml", "<w:pStyle w:val=\"Blank\"></w:pStyle>", "<w:pStyle w:val=\"Blank\"></w:pStyle><w:rPr><w:del w:id=\"9\" w:author=\"B\"></w:del></w:rPr>") }.map { $0.prefix(1) } == ["～", "－", "合"])
    }
    // spec-example: manuscript-create / Two files, one source
    @Test func aChangeAfterTheBuildIsNoticed() throws {
        let (p, _) = try Self.sampleBuilt()
        for f in [p.docx, p.pdf] {
            let good = try Data(contentsOf: f); try (good + Data([10])).write(to: f)
            #expect(try Checks.run(p, final: false).contains { $0.level == .fail && $0.text.contains(f.lastPathComponent) }); try good.write(to: f)
        }
        // A source that changed after the build is noticed: a picture, the layout, the text.
        for f in ["figures/means.png", "layout/apa.tex", "layout/styles.xml", "values/values.csv"] {
            let u = p.folder.appendingPathComponent(f), good = try Data(contentsOf: u); try (good + Data([10])).write(to: u)
            #expect(try Checks.run(p, final: false).contains { $0.level == .fail && $0.text.contains(f) }, "\(f)"); try good.write(to: u)
        }
        let body = p.folder.appendingPathComponent("sections/body.md")
        try Data((String(contentsOf: body, encoding: .utf8) + "\nOne more sentence.\n").utf8).write(to: body)
        #expect(try Checks.run(p, final: false).contains { $0.level == .fail && $0.text.contains("原稿改過了") })
    }
    /// A manuscript of one section, without citations: it builds in a few seconds.
    static func small(_ body: String) throws -> Project {
        let f = try copySample(body: body), c = f.appendingPathComponent("manuscript.json")
        var o = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: c)) as? [String: Any]), a = try #require(o["formats"] as? [String: Any])
        a["apa"] = ["layout": "layout/apa.tex", "sections": ["sections/body.md"]]; o["formats"] = a
        try JSONSerialization.data(withJSONObject: o).write(to: c); return Project(folder: f)
    }
    // spec-example: manuscript-create / Two files, one source
    @Test(arguments: [("It began in 1994 with twelve adults.", "It began in 1949 with twelve adults."),
                      ("The effect was significant in the first study of adults and was not significant in the second study of the same adults.",
                       "The effect was not significant in the first study of adults and was significant in the second study of the same adults.")])
    func aPDFThatSaysSomethingElseFails(_ word: String, _ pdf: String) throws {
        let p = try Self.small(word), q = try Self.small(pdf); _ = try p.buildAll(); _ = try q.buildAll()
        #expect(try Checks.compareFiles(p, p.parse(), pages: 1).filter { $0.level == .fail } == [])
        try FileManager.default.removeItem(at: p.pdf); try FileManager.default.copyItem(at: q.pdf, to: p.pdf)
        let bad = try Checks.compareFiles(p, p.parse(), pages: 1).filter { $0.level == .fail }
        #expect(bad.count == 1); #expect(bad.first?.text.contains(word) == true)
    }
    // spec-example: manuscript-create / Two files, one source
    /// A table cuts a paragraph right before its last short line.
    @Test func aParagraphCutByATableIsFound() throws {
        let filler = "Every word in this line is a common word that fills the page with text and says nothing at all about it. "
        let body = String(repeating: "One line of text.\n\n", count: 11) + "See {{ref:recall}}.\n\n::: table recall\n\nThe paragraph starts here [@chen2007]. " + String(repeating: filler, count: 3) + "It ends here on the very first page of it.\n"
        let p = Project(folder: try copySample(body: body)), r = try p.buildAll()
        // The case is there: the short line stands alone, and the line before it belongs to the table.
        let lines = try Shell.run("pdftotext", ["-layout", p.pdf.path, "-"]).text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let last = try #require(lines.firstIndex(of: "page of it.")); #expect(!lines[last - 1].hasSuffix("the very first"))
        #expect(try Checks.compareFiles(p, p.parse(), pages: r.pages).filter { $0.level == .fail } == [])
    }
    @Test func aBuildStoppedHalfwayCanRunAgain() throws {
        let p = try Self.small("Twelve adults took part. Works agree with it [cite: a review]."); _ = try p.buildAll()
        // The Word file is the new one, the record is still the old one.
        let new = Data("new".utf8); try new.write(to: p.docx); #expect(BuildRecord.edited(p) == ["manuscript.docx"])
        try JSONEncoder().encode(BuildRecord(inputs: [:], outputs: ["manuscript.docx": Digest.of(new)])).write(to: p.nextRecord)
        #expect(BuildRecord.edited(p).isEmpty); _ = try p.buildAll(); #expect(!FileManager.default.fileExists(atPath: p.nextRecord.path))
        try FileManager.default.removeItem(at: p.recordFile)
        let e = #expect(throws: ManuscriptError.self) { try p.buildAll() }; #expect(e?.description.contains("沒有產生紀錄") == true)
    }
    // spec-example: manuscript-create / Cases that stop
    @Test func citationsWithoutAReferenceListStop() throws {
        let p = try Self.small("Works agree [@chen2007]."), e = #expect(throws: ManuscriptError.self) { try p.buildAll() }; #expect(e?.description.contains("::: references") == true)
    }
    // spec-example: manuscript-create / APA layout
    @Test func theFilesHaveTheAPALayout() throws {
        let (p, _) = try Self.sampleBuilt(), z = try DocxFolder(p.docx), read = { (f: String) in try String(contentsOf: z.folder.appendingPathComponent("word/" + f), encoding: .utf8) }
        let document = try read("document.xml"), styles = try read("styles.xml"), head = try read("header1.xml")
        for a in ["w:w=\"12240\" w:h=\"15840\"", "w:top=\"1440\" w:right=\"1440\" w:bottom=\"1440\" w:left=\"1440\"", "<w:tblHeader", "<w:top w:val=\"single\"", "<w:bottom w:val=\"single\""] { #expect(document.contains(a), "\(a)") }
        func style(_ id: String) throws -> String { let a = try #require(styles.range(of: "w:styleId=\"\(id)\"")); return String(styles[a.upperBound...]).components(separatedBy: "</w:style>")[0] }
        #expect(styles.contains("Times New Roman") && styles.contains("w:val=\"24\"")); #expect(head.contains("NAPPING AND RECALL") && head.contains("PAGE"))
        #expect(try style("Normal").contains("w:firstLine=\"720\"") && styles.contains("w:line=\"480\"")); #expect(try style("Reference").contains("w:hanging=\"720\""))
        #expect(try style("Heading1").contains("<w:b/>")); #expect(try style("Heading1").contains("center")); #expect(try style("Heading3").contains("<w:i/>")); #expect(try style("TableNumber").contains("<w:b/>")); #expect(try style("TableTitle").contains("<w:i/>"))
        // The PDF: its own report of the paper and the fonts, and the place of the header.
        #expect(try Shell.run("pdfinfo", [p.pdf.path]).text.contains("612 x 792")); #expect(try Shell.run("pdffonts", [p.pdf.path]).text.contains("TimesNewRoman"))
        let layout = try String(contentsOf: p.folder.appendingPathComponent("layout/apa.tex"), encoding: .utf8)
        for a in ["12pt, letterpaper", "margin=1in", "\\doublespacing", "\\raggedright", "\\setlength{\\parindent}{0.5in}", "\\hyphenpenalty=10000", "\\setlength{\\bibhang}{0.5in}"] { #expect(layout.contains(a), "\(a)") }
    }
    /// Text in brackets after a citation with a page, and two authors inside the writer's own parentheses.
    @Test func citationsReadTheSameInBothFiles() throws {
        let p = Project(folder: try copySample(body: "Works agree [@satorra2010, p. 245; @chen2007] [cite: a review] and @satorra2001 (see {@satorra2001}; {@rosseel2012}) [@rcore2026].")); _ = try p.buildAll()
        #expect(try Checks.run(p, final: false).filter { $0.level == .fail && !$0.text.hasPrefix("表與圖") } == [])
    }
    // spec-example: manuscript-create / Two files, one source
    /// LaTeX runs for seconds after the text is read; what is saved in the meantime would be in one output and not in the other.
    @Test func aFileSavedWhileTheBuildRunsStopsIt() throws {
        let p = Project(folder: try copySample(), format: "numbered"), folder = p.folder, saved = ["layout/numbered.tex", "sections/body.md", "values/values.csv"]
        let done = DispatchSemaphore(value: 0)
        Thread.detachNewThread {
            // body.tex is written when everything has been read, just before LaTeX starts.
            for _ in 0..<12_000 {
                let stage = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).first { $0.hasPrefix(".build-") }
                if let s = stage, FileManager.default.fileExists(atPath: folder.appendingPathComponent("\(s)/body.tex").path) {
                    for f in saved { let u = folder.appendingPathComponent(f); if let d = try? Data(contentsOf: u) { try? (d + Data([10])).write(to: u) } }
                    break
                }
                Thread.sleep(forTimeInterval: 0.005)
            }
            done.signal()
        }
        let e = #expect(throws: ManuscriptError.self) { try p.buildAll() }; done.wait()
        for f in saved + ["再跑一次 build"] { #expect(e?.description.contains(f) == true, "\(f): \(e?.description ?? "")") }
        #expect(!FileManager.default.fileExists(atPath: p.pdf.path)); #expect((try? p.buildAll()) != nil)
    }
    // spec-example: manuscript-create / Two files, one source
    @Test func aFailedBuildLeavesTheLastGoodFiles() throws {
        let (p, _) = try Self.sampleBuilt()
        // A Word file somebody wrote in is not overwritten.
        let good = try Data(contentsOf: p.docx); try (good + Data([10])).write(to: p.docx)
        #expect(throws: ManuscriptError.self) { try p.buildAll() }; #expect(try Data(contentsOf: p.docx) == good + Data([10])); try good.write(to: p.docx)
        let before = Digest.of(p.docx), page = p.folder.appendingPathComponent("sections/front.md"), front = try Data(contentsOf: page)
        try (front + Data("\nThe scale 親職 was used.\n".utf8)).write(to: page)
        #expect(throws: ManuscriptError.self) { try p.buildAll() }
        #expect(Digest.of(p.docx) == before); #expect(try Checks.run(p, final: false).contains { $0.level == .fail && $0.text.contains("sections/front.md") })
        #expect(try FileManager.default.contentsOfDirectory(atPath: p.folder.path).filter { $0.hasPrefix(".build") }.isEmpty)
        try front.write(to: page)
    }
    // spec-example: manuscript-create / Journal format
    @Test func aJournalFormatHasItsOwnLayout() throws {
        let p = Project(folder: try copySample(), format: "numbered"), extra = p.folder.appendingPathComponent("layout/extra.tex"), layout = p.folder.appendingPathComponent("layout/numbered.tex")
        try Data("% nothing yet\n".utf8).write(to: extra)
        try Data(String(contentsOf: layout, encoding: .utf8).replacingOccurrences(of: "\\input{meta.tex}", with: "\\input{meta.tex}\\input{extra.tex}").utf8).write(to: layout)
        let r = try p.buildAll()
        #expect(r.wrote.map(\.lastPathComponent) == ["manuscript.pdf"])
        #expect(try Shell.run("pdftotext", [p.pdf.path, "-"]).text.contains("[2"))
        #expect(try Checks.run(p, final: false).filter { $0.level == .fail } == [])
        try Data("% changed\n".utf8).write(to: extra)
        #expect(try Checks.run(p, final: false).contains { $0.level == .fail && $0.text.contains("layout/extra.tex") }); try Data("% nothing yet\n".utf8).write(to: extra)
        try Data("other".utf8).write(to: p.pdf)
        #expect(try Checks.run(p, final: false).contains { $0.level == .fail && $0.text.contains("manuscript.pdf") })
    }
    @Test(arguments: [false, true]) func aTableTallerThanThePageStops(_ supplement: Bool) throws {
        let f = try copySample(body: "{{ref:tall}} is long.\n\n::: table tall")
        let t = TableSpec(title: "Tall", header: ["A", "B"], rows: (1...90).map { ["r\($0)", "1"] }, note: "The last line.", supplement: supplement)
        try JSONEncoder().encode(t).write(to: f.appendingPathComponent("tables/tall.json"))
        let e = #expect(throws: ManuscriptError.self) { try Project(folder: f).buildAll() }
        #expect(e?.description.contains("比一頁還高") == true, "\(e?.description ?? "")")
    }
    @Test func theTemplateBuilds() throws {
        let to = try temporary().appendingPathComponent("m"); try FileManager.default.copyItem(at: template, to: to)
        let p = Project(folder: to); _ = try p.buildAll()
        #expect(try Checks.run(p, final: false).filter { $0.level == .fail } == [])
        // Before submission: what is still the template's own words, and what is still open.
        #expect(try Checks.run(p, final: true).filter { $0.level == .fail && $0.text.contains("title、runningHead") }.count == 1)
    }
}
