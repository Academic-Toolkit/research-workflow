import ArgumentParser
import Foundation
import ResearchSubmissionKit

@main
struct ResearchSubmission: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "research-submission",
        abstract: "Tools of the research-submission plugin (macOS only).",
        version: "0.1.0",
        subcommands: [
            TitleCensusCommand.self, ValidateCommand.self, VerifyCommand.self, VenueTableCommand.self,
            VenueTopicScanCommand.self, SampleReviewTimesCommand.self, CheckMarketplaceCommand.self, DebugYAMLCommand.self,
        ]
    )
}

/// Print a command's result and exit with its status.
func finish(_ result: CommandResult) throws -> Never {
    FileHandle.standardOutput.write(Data(result.stdout.utf8))
    FileHandle.standardError.write(Data(result.stderr.utf8))
    throw ExitCode(result.status)
}
