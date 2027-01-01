// 檢查 scripts/replication 怎麼取得判定工具（capability replication-tool）。
//
// 每個測試在一個用完就刪的資料夾裡執行指令的副本。`PATH` 只有那個資料夾的 bin：需要的系統程式用捷徑，
// uname、curl、codesign、swift 換成假的。所以測試不連網路，也不看這台電腦是什麼系統。

import Foundation
import Testing

/// 路徑故意有空格與中文。
final class Sandbox {
    let root: URL
    var cache: URL { root.appendingPathComponent("快取") }
    private var bin: URL { root.appendingPathComponent("bin") }
    private var script: URL { root.appendingPathComponent("plugin 資料夾/scripts/replication") }
    private var log: URL { root.appendingPathComponent("log") }

    /// 假的工具：印出收到的參數，用 TOOL_STATUS 結束。
    static let tool = "#!/bin/bash\necho \"tool:$*\"\nexit ${TOOL_STATUS:-0}\n"

    init(system: String, swift: Bool) throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("launcher \(UUID().uuidString)")
        for folder in [bin, cache, script.deletingLastPathComponent()] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        for name in ["bash", "dirname", "mkdir", "mktemp", "mv", "rm", "cat", "chmod", "shasum", "sha256sum", "perl"] {
            guard let real = find(name) else { continue }
            try FileManager.default.createSymbolicLink(atPath: bin.appendingPathComponent(name).path, withDestinationPath: real)
        }
        try write(Self.tool, to: root.appendingPathComponent("tool"))
        try fake("uname", "echo \(system)")
        // 只認 -o。CURL=fail 什麼都沒下載，CURL=partial 寫了一半才斷線，CURL=silent 沒有檔案卻回報成功。
        try fake("curl", """
            for last; do :; done; echo "curl $last" >> "$LOG"
            while [ $# -gt 0 ]; do [ "$1" = -o ] && file=$2; shift; done
            case "$CURL" in
              fail) exit 6 ;;
              silent) exit 0 ;;
              partial) echo half > "$file"; exit 18 ;;
              *) cat "$TOOL" > "$file" ;;
            esac
            """)
        try fake("codesign", "printf '%s\\n' \"$@\" > \"$LOG.codesign\"; exit ${CODESIGN:-0}")
        if swift {
            try fake("swift", """
                while [ $# -gt 0 ]; do
                  case "$1" in --scratch-path) scratch=$2 ;; --show-bin-path) show=1 ;; esac; shift
                done
                if [ -n "$show" ]; then echo "$scratch/release"; exit 0; fi
                echo "swift build" >> "$LOG"
                [ -z "$SWIFT_FAILS" ] || exit 1
                mkdir -p "$scratch/release"; cat "$TOOL" > "$scratch/release/replication"
                """)
        }
        let text = try read("scripts/replication")
        try write(text.replacing(/(?m)^SHA256=.*$/, with: "SHA256=\(try hashOfTool())"), to: script)
    }
    deinit { try? FileManager.default.removeItem(at: root) }

    private func write(_ text: String, to url: URL) throws {
        try text.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }
    private func fake(_ name: String, _ body: String) throws {
        try write("#!/bin/bash\n\(body)\n", to: bin.appendingPathComponent(name))
    }
    private func hashOfTool() throws -> String {
        let file = root.appendingPathComponent("tool").path
        let environment = ["PATH": ProcessInfo.processInfo.environment["PATH"] ?? ""]
        let program = try #require(find("sha256sum") ?? find("shasum"))
        let options = program.hasSuffix("shasum") ? ["-a", "256"] : []
        return String(try ResearchReplicationTests.run(program, options + [file], environment: environment).out.prefix(64))
    }

    func run(_ arguments: [String] = ["check", "."], _ extra: [String: String] = [:]) throws -> Output {
        let environment = ["PATH": bin.path, "HOME": root.path, "REPLICATION_CACHE": cache.path, "LOG": log.path,
                           "TOOL": root.appendingPathComponent("tool").path, "TMPDIR": root.path]
        return try ResearchReplicationTests.run(script.path, arguments, environment: environment.merging(extra) { $1 }, in: root)
    }
    /// 做過的事：curl 的網址、swift build。
    var actions: [String] { ((try? String(contentsOf: log, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init) }
    /// 指令傳給 codesign 的參數。
    var codesignArguments: [String] {
        get throws { try String(contentsOfFile: log.path + ".codesign", encoding: .utf8).split(separator: "\n").map(String.init) }
    }
    /// 快取裡的檔案，不含空資料夾。
    var cached: [String] {
        (FileManager.default.enumerator(atPath: cache.path)?.allObjects as? [String] ?? []).filter {
            var isFolder: ObjCBool = false
            return FileManager.default.fileExists(atPath: cache.appendingPathComponent($0).path, isDirectory: &isFolder) && !isFolder.boolValue
        }
    }
}

@Suite("取得判定工具")
struct LauncherTests {
    @Test("macOS：下載指定的版本，第二次直接用快取；參數與結束碼原樣傳遞")
    func download() throws {
        let s = try Sandbox(system: "Darwin", swift: true)
        let first = try s.run(["write", "有 空格"])
        #expect(first.status == 0 && first.out == "tool:write 有 空格\n", "\(first)")
        let action = try #require(s.actions.first)
        #expect(s.actions.count == 1)
        #expect(action.hasPrefix("curl https://github.com/Academic-Toolkit/research-workflow/releases/download/replication-v"))
        #expect(!action.contains("latest"))
        let second = try s.run(["check"], ["TOOL_STATUS": "1"])
        #expect(second.status == 1 && second.out == "tool:check\n")
        #expect(s.actions.count == 1)
        #expect(s.cached.count == 1)
    }

    @Test("macOS：下載的檔案不對就停下，不執行、不留在快取、也不改用建置", arguments: ["SHA-256", "簽章"])
    func wrongFile(check: String) throws {
        let s = try Sandbox(system: "Darwin", swift: true)
        let other = s.root.appendingPathComponent("other")
        try "#!/bin/bash\necho 壞的\n".write(to: other, atomically: true, encoding: .utf8)
        let r = try s.run(["check"], check == "SHA-256" ? ["TOOL": other.path] : ["CODESIGN": "3"])
        #expect(r.status == 1 && r.out.isEmpty && r.err.contains(check), "\(r)")
        #expect(s.cached.isEmpty && s.actions.count == 1)
    }

    #if os(macOS)
    @Test("簽章的條件寫法正確：真的 codesign 讀得懂，並擋下別人簽的程式")
    func signatureRule() throws {
        let s = try Sandbox(system: "Darwin", swift: false)
        _ = try s.run()
        let r = try ResearchReplicationTests.run("/usr/bin/codesign", s.codesignArguments.dropLast() + ["/bin/ls"], environment: [:])
        #expect(r.status == 3, "3 是條件不符，1 是條件的語法錯誤：\(r)")
    }
    #endif

    @Test("macOS：下載失敗而有 Swift，說一聲再建置", arguments: ["fail", "partial", "silent"])
    func buildInstead(curl: String) throws {
        let s = try Sandbox(system: "Darwin", swift: true)
        let r = try s.run(["check"], ["CURL": curl])
        #expect(r.status == 0 && r.out == "tool:check\n" && r.err.contains("下載失敗") && r.err.contains("建置"), "\(r)")
        #expect(s.actions.last == "swift build" && s.cached.count == 1)
    }

    @Test("macOS：下載失敗也沒有 Swift，說明兩種解法", arguments: ["fail", "partial", "silent"])
    func neither(curl: String) throws {
        let s = try Sandbox(system: "Darwin", swift: false)
        let r = try s.run(["check"], ["CURL": curl])
        #expect(r.status == 1 && r.out.isEmpty && s.cached.isEmpty, "\(r)")
        #expect(r.err.contains("網路") && r.err.contains("https://www.swift.org/install"))
    }

    @Test("其他系統：從附的原始碼建置一次，不下載")
    func build() throws {
        let s = try Sandbox(system: "Linux", swift: true)
        #expect(try s.run().out == "tool:check .\n")
        #expect(try s.run().out == "tool:check .\n")
        #expect(s.actions == ["swift build"] && s.cached.count == 1)
    }

    @Test("其他系統：沒有 Swift 就停下，說明怎麼裝")
    func noSwift() throws {
        let s = try Sandbox(system: "Linux", swift: false)
        let r = try s.run()
        #expect(r.status == 1 && r.out.isEmpty && r.err.contains("https://www.swift.org/install") && s.cached.isEmpty, "\(r)")
    }

    @Test("建置失敗就停下，快取裡不留檔案")
    func buildFails() throws {
        let s = try Sandbox(system: "Linux", swift: true)
        let r = try s.run(["check"], ["SWIFT_FAILS": "1"])
        #expect(r.status == 1 && r.out.isEmpty && r.err.contains("建置失敗") && s.cached.isEmpty, "\(r)")
    }

    @Test("指令寫著版本與 SHA-256")
    func constants() throws {
        let text = try read("scripts/replication")
        #expect(text.contains(/(?m)^VERSION=\d+\.\d+\.\d+$/))
        #expect(text.contains(/(?m)^SHA256=[0-9a-f]{64}$/))
    }
}
