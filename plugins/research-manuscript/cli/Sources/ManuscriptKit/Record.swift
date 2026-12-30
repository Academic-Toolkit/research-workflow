import Foundation

/// A short fingerprint of a file, to notice a change. It is not a protection against someone who wants to deceive.
enum Digest {
    static func of(_ d: Data) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325                                               // FNV-1a
        for b in d { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }
        return "\(d.count)-" + String(h, radix: 16)
    }
    static func of(_ u: URL) -> String { (try? Data(contentsOf: u)).map(of) ?? "missing" }
}

/// What a build read and what it wrote. `check` compares it with the files as they are now.
struct BuildRecord: Codable, Equatable {
    var program = programVersion
    var inputs: [String: String]
    var outputs: [String: String]

    static func inputs(_ project: Project, _ m: Manuscript) -> [String: String] {
        let more = (project.format == "apa" ? ["layout/styles.xml", "references/word.json"] : []) + (m.citedKeys.isEmpty ? [] : ["references/akashic.bib"])
        return Dictionary(uniqueKeysWithValues: Set(m.files + more).map { ($0, Digest.of(project.folder.appendingPathComponent($0))) })
    }

    /// Every file of the layout folder. Which of them LaTeX reads is known only after the run, when one can have changed.
    static func layoutFiles(_ project: Project) -> [String: String] {
        let layout = project.folder.appendingPathComponent("layout").resolvingSymlinksInPath()
        return Dictionary(uniqueKeysWithValues: ((try? FileManager.default.subpathsOfDirectory(atPath: layout.path)) ?? []).map { ("layout/" + $0, Digest.of(layout.appendingPathComponent($0))) })
    }

    /// The files of the layout folder that LaTeX read, from its own record of the run, with the fingerprints from before it.
    static func loaded(_ project: Project, before: [String: String]) -> [String: String] {
        let layout = project.folder.appendingPathComponent("layout").resolvingSymlinksInPath().path + "/", fls = (try? String(contentsOf: project.build.appendingPathComponent("manuscript.fls"), encoding: .utf8)) ?? ""
        let paths = fls.split(separator: "\n").filter { $0.hasPrefix("INPUT ") }.map { String($0.dropFirst(6)) }.map { URL(fileURLWithPath: $0.hasPrefix("/") ? $0 : project.build.path + "/" + $0).standardizedFileURL.resolvingSymlinksInPath().path }.filter { $0.hasPrefix(layout) }
        return Dictionary(uniqueKeysWithValues: Set(paths).map { path -> (String, String) in
            let name = "layout/" + String(path.dropFirst(layout.count))
            return (name, before[name] ?? Digest.of(URL(fileURLWithPath: path)))
        })
    }

    /// Files in the build folder that somebody changed there: a co-author may have written in the Word file.
    static func edited(_ project: Project) -> [String] {
        let r = (try? Data(contentsOf: project.recordFile)).flatMap { try? JSONDecoder().decode(BuildRecord.self, from: $0) }
        return [project.docx, project.pdf].filter { FileManager.default.fileExists(atPath: $0.path) && Digest.of($0) != r?.outputs[$0.lastPathComponent] }.map(\.lastPathComponent)
    }

    /// Nil when the files in the build folder come from the present source and nobody changed them.
    static func problem(_ project: Project, _ m: Manuscript) throws -> String? {
        guard let data = try? Data(contentsOf: project.recordFile), let r = try? JSONDecoder().decode(BuildRecord.self, from: data) else { throw ManuscriptError("還沒有產生過，先跑 research-manuscript build") }
        var now = inputs(project, m)
        for f in r.inputs.keys where now[f] == nil && f.hasPrefix("layout/") { now[f] = Digest.of(project.folder.appendingPathComponent(f)) }      // what the layout file loads
        let changed = Set(now.keys).union(r.inputs.keys).filter { now[$0] != r.inputs[$0] }.sorted()
        if !changed.isEmpty { return "原稿改過了，先重跑 research-manuscript build。改過的：\(changed.joined(separator: "、"))" }
        if r.program != programVersion { return "程式換了版本（\(r.program) → \(programVersion)），先重跑 research-manuscript build" }
        let edited = r.outputs.filter { Digest.of(project.build.appendingPathComponent($0.key)) != $0.value }.keys.sorted()
        return edited.isEmpty ? nil : "\(project.build.lastPathComponent)/ 裡的檔案在產生之後被改過：\(edited.joined(separator: "、"))。要改稿請改原稿，再重跑 research-manuscript build"
    }
}
