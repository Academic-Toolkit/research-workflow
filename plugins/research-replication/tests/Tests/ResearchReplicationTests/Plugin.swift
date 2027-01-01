import Foundation

/// plugins/research-replication，從這個檔案的位置找到。
let plugin = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()  // ResearchReplicationTests
    .deletingLastPathComponent()  // Tests
    .deletingLastPathComponent()  // tests
    .deletingLastPathComponent()  // research-replication

let repository = plugin.deletingLastPathComponent().deletingLastPathComponent()

func read(_ path: String, in folder: URL = plugin) throws -> String {
    try String(contentsOf: folder.appendingPathComponent(path), encoding: .utf8)
}

struct Output {
    let status: Int32
    let out: String
    let err: String
}

/// 執行一個程式，讀完它的輸出。環境只有給定的變數。輸出要短：先讀完 stdout 才讀 stderr。
func run(_ program: String, _ arguments: [String], environment: [String: String], in folder: URL? = nil) throws -> Output {
    let process = Process(), out = Pipe(), err = Pipe()
    process.executableURL = URL(fileURLWithPath: program)
    process.arguments = arguments
    process.environment = environment
    process.currentDirectoryURL = folder
    process.standardOutput = out
    process.standardError = err
    try process.run()
    let outData = out.fileHandleForReading.readDataToEndOfFile()
    let errData = err.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return Output(status: process.terminationStatus, out: String(decoding: outData, as: UTF8.self), err: String(decoding: errData, as: UTF8.self))
}

/// 在 `PATH` 裡找一個程式。
func find(_ name: String) -> String? {
    (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map { "\($0)/\(name)" }
        .first { FileManager.default.isExecutableFile(atPath: $0) }
}
