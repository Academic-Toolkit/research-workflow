import ArgumentParser
import ResearchSubmissionKit

/// Print a YAML file as JSON, loaded as PyYAML's safe_load loads it (for the parity checks of #42).
struct DebugYAMLCommand: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "debug-yaml", shouldDisplay: false)

    @Argument var path: String

    func run() throws {
        do {
            try finish(CommandResult(stdout: try YAMLLoader.load(path: path).dumps(indent: 1) + "\n"))
        } catch let stop as CommandStop {
            try finish(CommandResult(stderr: stop.message + "\n", status: stop.status))
        }
    }
}
