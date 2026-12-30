import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The real network, subprocess and clock behind `SampleReviewTimes.Environment.live`.
enum SampleReviewTimesLive {
    struct Failure: Error, CustomStringConvertible { let description: String }

    /// `urllib.request.urlopen(Request(url, headers=UA), timeout=60).read()`: urllib raises for a status outside
    /// 200–299 (after following redirects), so this throws for those too.
    @Sendable static func fetch(_ url: String) throws -> Data {
        guard let u = URL(string: url) else { throw Failure(description: "invalid URL: \(url)") }
        var request = URLRequest(url: u, timeoutInterval: 60)
        request.setValue(SampleReviewTimes.userAgent, forHTTPHeaderField: "User-Agent")
        let box = Box()
        let done = DispatchSemaphore(value: 0)
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error {
                box.result = .failure(error)
            } else if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                box.result = .failure(Failure(description: "HTTP Error \(http.statusCode)"))
            } else {
                box.result = .success(data ?? Data())
            }
            done.signal()
        }.resume()
        done.wait()
        return try box.result!.get()
    }

    final class Box: @unchecked Sendable { var result: Result<Data, Error>? }

    /// `subprocess.run(argv, capture_output=True, text=True, timeout=timeout)`: the program is looked up on PATH
    /// (missing: an error, as FileNotFoundError); past the timeout it is killed and this throws (TimeoutExpired);
    /// output is decoded as strict UTF-8 with `\r\n` and `\r` turned into `\n`.
    @Sendable static func run(_ argv: [String], _ timeout: Double) throws -> (Int32, String, String) {
        guard let executable = lookUp(argv[0]) else {
            throw Failure(description: "[Errno 2] No such file or directory: '\(argv[0])'")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = Array(argv.dropFirst())
        let outPipe = Pipe(), errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = FileHandle.nullDevice
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        try process.run()
        let outBox = DataBox(), errBox = DataBox()
        let reads = DispatchGroup()
        for (pipe, box) in [(outPipe, outBox), (errPipe, errBox)] {
            reads.enter()
            DispatchQueue.global().async {
                box.data = pipe.fileHandleForReading.readDataToEndOfFile()
                reads.leave()
            }
        }
        if exited.wait(timeout: .now() + timeout) == .timedOut {
            kill(process.processIdentifier, SIGKILL)
            exited.wait()
            reads.wait()
            throw Failure(description: "Command '\(argv)' timed out after \(timeout) seconds")
        }
        reads.wait()
        func text(_ data: Data) throws -> String {
            guard let s = String(data: data, encoding: .utf8) else { throw Failure(description: "output is not UTF-8") }
            return s.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        }
        return (process.terminationStatus, try text(outBox.data), try text(errBox.data))
    }

    final class DataBox: @unchecked Sendable { var data = Data() }

    /// The program as `execvp` finds it.
    static func lookUp(_ name: String) -> String? {
        if name.contains("/") { return FileManager.default.isExecutableFile(atPath: name) ? name : nil }
        let path = ProcessInfo.processInfo.environment["PATH"] ?? ":/bin:/usr/bin"
        for dir in path.split(separator: ":", omittingEmptySubsequences: false) {
            let candidate = (dir.isEmpty ? "." : String(dir)) + "/" + name
            if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
        }
        return nil
    }

    /// `time.strftime("%Y-%m-%d")` in local time.
    @Sendable static func today() -> String {
        var now = time(nil)
        var parts = tm()
        localtime_r(&now, &parts)
        return String(format: "%04d-%02d-%02d", Int(parts.tm_year) + 1900, Int(parts.tm_mon) + 1, Int(parts.tm_mday))
    }
}
