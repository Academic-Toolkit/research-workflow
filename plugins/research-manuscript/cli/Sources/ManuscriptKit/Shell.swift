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
        // Both pipes are drained, so a tool that writes a lot cannot block.
        nonisolated(unsafe) var errorData = Data()
        let group = DispatchGroup(); group.enter()
        DispatchQueue.global().async { errorData = errors.fileHandleForReading.readDataToEndOfFile(); group.leave() }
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
}
