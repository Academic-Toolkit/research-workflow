import ArgumentParser
import ResearchSubmissionKit

struct VenueTopicScanCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "venue-topic-scan",
        abstract: "What a journal actually published on a topic: scan its titles on OpenAlex.",
        discussion: """
            --term is repeatable; a multi-word term is a phrase unless --loose. --pair is repeatable: a
            case-insensitive regular expression (Python `re` syntax) counted in each term's result titles.
            Set OPENALEX_MAILTO=<email> to join OpenAlex's polite pool.
            """
    )

    @Option(help: "venue id, e.g. biometrika-trust/biometrika") var venue: String?
    @Option var issn: String?
    @Option(parsing: .singleValue) var term: [String] = []
    @Option(parsing: .singleValue) var pair: [String] = []
    @Flag(help: "A multi-word term is not a phrase: every word appearing is enough.") var loose = false
    @Option(parsing: .unconditional) var since: Int?
    @Option(parsing: .unconditional) var until: Int?
    @Option(parsing: .unconditional) var examples = 8
    @Flag var json = false

    func validate() throws {
        if venue != nil && issn != nil { throw ValidationError("argument --issn: not allowed with argument --venue") }
        if venue == nil && issn == nil { throw ValidationError("one of the arguments --venue --issn is required") }
        if term.isEmpty { throw ValidationError("the following arguments are required: --term") }
    }

    func options() -> VenueTopicScan.Options {
        var o = VenueTopicScan.Options()
        o.venue = venue
        o.issn = issn
        o.terms = term
        o.pairs = pair
        o.loose = loose
        o.since = since
        o.until = until
        o.examples = examples
        o.json = json
        return o
    }

    func run() throws {
        try finish(VenueTopicScan.run(options()))
    }
}
