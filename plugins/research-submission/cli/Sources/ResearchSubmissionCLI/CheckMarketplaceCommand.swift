import ArgumentParser
import ResearchSubmissionKit

struct CheckMarketplaceCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "check-marketplace",
        abstract: "Check the plugin dependency declarations of a marketplace.",
        discussion: """
            Exit status: 0 no violation, 1 at least one violation (one line each on stdout), 2 marketplace.json or an \
            existing plugin.json could not be read, is not JSON, or does not have the expected shape (a message on \
            stderr, nothing on stdout). A plugin whose plugin.json does not exist is skipped.
            """
    )

    @Option(help: """
        Directory that holds .claude-plugin/marketplace.json (default: the top of the git working tree that holds \
        the current directory).
        """)
    var root: String?

    func run() throws {
        try finish(CheckMarketplace.run(root: root))
    }
}
