import ArgumentParser
import Foundation
import ManuscriptKit

@main
struct ResearchManuscript: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "research-manuscript", abstract: "One manuscript source, an APA 7 Word file and PDF.", version: programVersion,
        subcommands: [Doctor.self, Init.self, References.self, Build.self, Check.self, Compare.self])

    struct Folder: ParsableArguments {
        @Argument(help: "The manuscript folder.") var folder: String = "manuscript"
        var url: URL { URL(fileURLWithPath: folder) }
    }

    struct Doctor: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Check that every tool is installed.")
        func run() throws {
            var missing = false
            for t in Shell.tools { let ok = Shell.has(t.name); missing = missing || !ok; print("\(ok ? "✓" : "✗") \(t.name)：\(t.use)\(ok ? "" : "；沒有安裝，來源是 \(t.source)")") }
            for e in Shell.extras() { missing = missing || (e.needed && !e.there); print("\(e.there ? "✓" : e.needed ? "✗" : "·") \(e.name)：\(e.use)\(e.there ? "" : "；沒有，來源是 \(e.source)")") }
            if missing { throw ExitCode.failure }
        }
    }

    struct Init: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Copy the empty manuscript into a new folder.")
        @OptionGroup var target: Folder
        @Option(help: "The template folder of the plugin.") var template: String
        func run() throws {
            try Project.start(at: target.url, template: URL(fileURLWithPath: template))
            print("→ 已建立 \(target.folder)")
        }
    }

    struct References: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Export the cited records from the Akashic library.")
        @OptionGroup var target: Folder
        @Option(help: "The format in manuscript.json.") var format = "apa"
        func run() throws { let keys = try Project(folder: target.url, format: format).exportReferences(); print("→ 已匯出 \(keys.count) 筆到 references/akashic.bib：\(keys.joined(separator: "、"))") }
    }

    struct Build: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Write the PDF, and in the apa format the Word file.")
        @OptionGroup var target: Folder
        @Option(help: "The format in manuscript.json.") var format = "apa"
        func run() throws {
            let r = try Project(folder: target.url, format: format).buildAll()
            r.wrote.forEach { print("→ \($0.path)") }
            print("PDF \(r.pages) 頁；引用 \(r.manuscript.citedKeys.count) 筆；沒寫完 \(r.manuscript.openItems.count) 處；沒讀過全文的引用 \(r.manuscript.missingSources.count) 處")
            r.warnings.forEach { print("！ \($0)") }
            for i in r.manuscript.openItems { print("  \(i.place) [\(i.kind.rawValue)\(i.who.isEmpty ? "" : " \(i.who)")] \(i.text.prefix(80))") }
        }
    }

    struct Check: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Compare the files with the source and with each other.")
        @OptionGroup var target: Folder
        @Option(help: "The format in manuscript.json; needed with --final when there are several.") var format: String?
        @Flag(help: "Before submission: open items and unread sources fail.") var final = false
        func run() throws {
            let formats = try SourceParser.loadConfig(target.url).formats.keys.sorted()
            // The files to submit are the ones to check: with several formats, a check of the wrong one would pass.
            if final, format == nil, formats.count > 1 { throw ManuscriptError("稿件有 \(formats.count) 種格式，用 --format 指定要投的那一種：\(formats.joined(separator: "、"))") }
            let found = try Checks.run(Project(folder: target.url, format: format ?? "apa"), final: final)
            for f in found { print("\(f.level == .pass ? "✓" : f.level == .note ? "·" : "✗") \(f.text)") }
            if found.contains(where: { $0.level == .fail }) { throw ExitCode.failure }
        }
    }

    struct Compare: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "List what a co-author changed in the Word file.")
        @Argument(help: "The Word file that came back.") var returned: String
        @Option(help: "The snapshot.json of the version that was sent.") var snapshot: String
        func run() throws { try Comparison.run(returned: URL(fileURLWithPath: returned), snapshot: URL(fileURLWithPath: snapshot)).forEach { print($0 + "\n") } }
    }
}
