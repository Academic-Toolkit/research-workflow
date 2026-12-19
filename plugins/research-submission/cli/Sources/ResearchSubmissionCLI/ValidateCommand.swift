import ArgumentParser
import Foundation
import ResearchSubmissionKit

struct ValidateCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "validate",
        abstract: "Validate venue records: JSON Schema plus lint rules L1–L4 (errors) and W1–W3 (warnings).",
        discussion: "With no files, every .yaml under venues/ of the plugin is checked. The plugin folder is "
            + "RESEARCH_SUBMISSION_ROOT if set, else the nearest folder above this executable (then above the "
            + "working directory) that holds schema/venue.schema.json."
    )

    @Argument(help: "Venue records to check (default: venues/**/*.yaml).") var files: [String] = []

    func run() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let root = Validate.locateRoot(
            environment: environment,
            executable: Bundle.main.executableURL?.path,
            cwd: FileManager.default.currentDirectoryPath
        ) else {
            try finish(CommandResult(
                stderr: "cannot find the plugin folder (schema/venue.schema.json); set RESEARCH_SUBMISSION_ROOT\n",
                status: 1))
        }
        try finish(Validate.run(Validate.Options(files: files, root: root)))
    }
}
