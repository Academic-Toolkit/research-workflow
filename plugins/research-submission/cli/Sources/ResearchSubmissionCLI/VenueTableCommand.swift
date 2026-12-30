import ArgumentParser
import ResearchSubmissionKit

struct VenueTableCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "venue-table",
        abstract: "Build the comparison table of venues from the corpus records (official facts only, never guessed)."
    )

    @Argument(help: "venue id, e.g. wiley/journal-of-consumer-psychology") var ids: [String] = []
    @Option(name: .customLong("order-file"), help: "One venue id per line; sets the row order (# starts a comment, blank lines skipped).")
    var orderFile: String?
    @Option(help: "The plugin root holding venues/ (default: $RESEARCH_SUBMISSION_ROOT, else the plugin this binary was built in).")
    var root: String?
    @Option(help: "JSON file {venue-id: text}: institutional APC discounts; adds the column 機構折扣.") var discounts: String?
    @Option(help: "markdown, latex, json or quartiles.") var format = "markdown"

    func run() throws {
        var o = VenueTable.Options()
        o.ids = ids
        o.orderFile = orderFile
        o.root = root
        o.discounts = discounts
        o.format = format
        try finish(VenueTable.run(o))
    }
}
