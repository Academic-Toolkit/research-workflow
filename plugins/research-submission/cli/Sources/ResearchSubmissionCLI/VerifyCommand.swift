import ArgumentParser
import Foundation
import ResearchSubmissionKit

struct VerifyCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "verify",
        abstract: "Refetch each venue's primary sources and check whether the stored snapshot still holds.",
        discussion: """
            Arguments are read as verify.py reads them: --write anywhere (prints that last_verified_at was \
            updated; no file is written), every argument not starting with -- is a venue path substring, \
            other -- arguments are ignored. The plugin root is RESEARCH_SUBMISSION_ROOT, else the folder \
            above the executable that holds venues/ and schema/.
            """
    )

    @Argument(parsing: .allUnrecognized, help: "Venue path substrings, and --write.") var arguments: [String] = []

    func run() throws {
        let root = Verify.pluginRoot(environment: ProcessInfo.processInfo.environment,
                                     executable: CommandLine.arguments[0])
        try finish(Verify.run(Verify.Options(arguments: arguments, root: root)))
    }
}
