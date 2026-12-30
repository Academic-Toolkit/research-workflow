import ArgumentParser
import ResearchSubmissionKit

struct TitleCensusCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "title-census",
        abstract: "How a journal writes its titles: measure every title it has published (no network requests)."
    )

    @Option(help: "Read the pages saved for this ISSN from the cache folder.") var issn: String?
    @Option(name: .customLong("from-file"), help: "A saved Crossref works response (repeatable).") var files: [String] = []
    @Option(name: .customLong("from-akashic"), help: "The JSON printed by `akashic query --journal <name> --json`.") var akashic: String?
    @Flag(name: .customLong("next-url"), help: "With --issn: print the next page's URL and the file to save it as.") var nextURL = false
    @Flag(name: .customLong("allow-incomplete"), help: "Measure an incomplete set of pages.") var allowIncomplete = false
    @Option(help: "List research titles containing every given word (repeatable).") var like: [String] = []
    @Option(help: "How many titles --like lists.") var examples = 10
    @Option(help: "Write akashic create-entry JSON to this file.") var entries: String?
    @Option(name: .customLong("skip-dois"), help: "Leave out every DOI found in this file.") var skipDOIs: String?
    @Flag(help: "Print the report as JSON.") var json = false

    func run() throws {
        var o = TitleCensus.Options()
        o.issn = issn
        o.files = files
        o.akashic = akashic
        o.nextURL = nextURL
        o.allowIncomplete = allowIncomplete
        o.like = like
        o.examples = examples
        o.entries = entries
        o.skipDOIs = skipDOIs
        o.json = json
        try finish(TitleCensus.run(o))
    }
}
