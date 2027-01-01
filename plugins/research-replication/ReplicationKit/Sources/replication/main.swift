import Foundation
import ReplicationKit

// replication write [資料夾]   產生報告
// replication check [資料夾]   只核對，報告過時就以 1 結束
//
// 資料夾本身有 paper.json：只處理那一篇，產生 results/agreement.md。
// 資料夾底下有好幾篇：處理每一篇，另外產生總表 STATUS.md。
let arguments = Array(CommandLine.arguments.dropFirst())
guard let mode = arguments.first, ["write", "check"].contains(mode), arguments.count <= 2 else {
    FileHandle.standardError.write(Data("用法：replication write|check [資料夾]\n".utf8)); exit(2)
}
let root = URL(fileURLWithPath: arguments.count > 1 ? arguments[1] : ".")
do {
    let outputs = try Workspace.outputs(root: root)
    var stale: [String] = []
    for (path, text) in outputs.sorted(by: { $0.key < $1.key }) {
        let url = root.appendingPathComponent(path)
        if (try? String(contentsOf: url, encoding: .utf8)) == text { continue }
        stale.append(path)
        if mode == "write" {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        }
    }
    print(stale.isEmpty ? "\(outputs.count) 個檔案都是最新的" : (mode == "write" ? "已更新：" : "過時，請執行 replication write：") + stale.joined(separator: "、"))
    exit(mode == "check" && !stale.isEmpty ? 1 : 0)
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8)); exit(1)
}
