import Foundation

public struct Shell {
    public struct Result { public var status: Int32; public var out: Data; public var text: String { String(decoding: out, as: UTF8.self) } }

    @discardableResult
    public static func run(_ tool: String, _ arguments: [String], in directory: URL? = nil, environment: [String: String] = [:], allowFailure: Bool = false) throws -> Result {
        let p = Process(), pipe = Pipe(), errors = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env"); p.arguments = [tool] + arguments
        if let d = directory { p.currentDirectoryURL = d }
        p.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        p.standardOutput = pipe; p.standardError = errors; p.standardInput = FileHandle.nullDevice
        try p.run()
        // Both pipes are drained, so a tool that writes a lot cannot block. On a thread of its own: the shared ones can all be waiting here.
        nonisolated(unsafe) var errorData = Data()
        let group = DispatchGroup(); group.enter()
        Thread.detachNewThread { errorData = errors.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit(); group.wait()
        if p.terminationStatus != 0, !allowFailure {
            let tail = String(decoding: errorData.isEmpty ? data : errorData, as: UTF8.self).split(separator: "\n").suffix(6).joined(separator: "\n")
            throw ManuscriptError("\(tool) 失敗（結束碼 \(p.terminationStatus)）：\n\(tail)")
        }
        return Result(status: p.terminationStatus, out: data)
    }

    public static func has(_ tool: String) -> Bool { ((try? run("which", [tool], allowFailure: true))?.status ?? 1) == 0 }

    /// The tools the program calls, what each is for, and where it comes from.
    public static let tools: [(name: String, use: String, source: String)] = [
        ("akashic", "書目的來源", "akashic-mcp plugin"),
        ("macdoc", "產生 Word、排 Word 的引用", "macdoc plugin"),
        ("xelatex", "產生 PDF", "TeX Live 或 MacTeX"),
        ("biber", "排 PDF 的引用（biblatex-apa）", "TeX Live 或 MacTeX"),
        ("pdftotext", "核對 PDF", "poppler"),
        ("pdfinfo", "核對 PDF", "poppler"),
        ("unzip", "讀 Word", "系統內建"),
        ("zip", "寫 Word", "系統內建"),
    ]

    /// What the tools need besides themselves. Without the first a build stops; the other two are said, and the work can go on.
    public static func extras() -> [(name: String, there: Bool, needed: Bool, use: String, source: String)] {
        let style = has("kpsewhich") && !((try? run("kpsewhich", ["apa.bbx"], allowFailure: true))?.text ?? "").isEmpty
        return [("biblatex-apa", style, true, "PDF 的 APA 引用格式", "TeX Live 或 MacTeX 的 biblatex-apa 套件"),
                ("Times New Roman", has("xelatex") && hasFont("Times New Roman"), false, "版面檔用的字型", "系統字型；沒有的話，改 layout/apa.tex 的字型再產生"),
                ("soffice", has("soffice"), false, "把 Word 轉成 PDF 看版面", "LibreOffice；沒有的話，用 Word 打開來看")]
    }
    static func hasFont(_ name: String) -> Bool {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("research-manuscript-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: d) }
        guard (try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)) != nil,
              (try? Data("\\documentclass{article}\\usepackage{fontspec}\\begin{document}\\IfFontExistsTF{\(name)}{\\typeout{FONT-IS-THERE}}{}x\\end{document}".utf8).write(to: d.appendingPathComponent("f.tex"))) != nil else { return false }
        return (try? run("xelatex", ["-interaction=batchmode", "-no-shell-escape", "f.tex"], in: d, allowFailure: true)) != nil && ((try? String(contentsOf: d.appendingPathComponent("f.log"), encoding: .utf8)) ?? "").contains("\nFONT-IS-THERE")
    }
}
