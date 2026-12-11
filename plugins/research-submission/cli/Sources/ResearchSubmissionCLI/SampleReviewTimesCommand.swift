import ArgumentParser
import Foundation
import ResearchSubmissionKit

struct SampleReviewTimesCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "sample-review-times",
        abstract: "Estimate submission-to-acceptance times from the dates of published articles (an own sample, not an official statistic).",
        discussion: """
        Crossref samples articles at random by ISSN (at most 100 per request); europepmc lists every open full text \
        of the period and draws from it with --seed (reproducible, as Python's random.Random(seed).shuffle). Prints \
        the median, quartiles, 10th and 90th percentiles and the sample size.

        Presets: frontiers (article page), plos (article page; publication date from Crossref), europepmc (history \
        of the full-text XML; publication date firstPublicationDate), mdpi-safari (mdpi.com answers curl with 403, \
        so pages are read through safari-browser; any host other than https://www.mdpi.com/ or https://mdpi.com/ \
        is refused). Try a new publisher with --n 5 first: n_parsed must equal n_sampled.
        """
    )

    // The values are read as argparse reads them (int, float, choices) by the Kit; `unconditionalSingleValue` takes the next
    // word even when it starts with "-", so that "--n -5" works as it does with argparse. Arrays keep every value of
    // a repeated option, which argparse checks one by one.
    @Option(parsing: .unconditionalSingleValue, help: "The journal's ISSN.") var issn: [String] = []
    @Option(parsing: .unconditionalSingleValue, help: "frontiers, plos, europepmc or mdpi-safari.") var preset: [String] = []
    @Option(parsing: .unconditionalSingleValue, help: "Articles published in this year.") var year: [String] = []
    @Option(name: .customLong("from-date"), parsing: .unconditionalSingleValue, help: "First publication date (YYYY-MM-DD).") var fromDate: [String] = []
    @Option(name: .customLong("until-date"), parsing: .unconditionalSingleValue, help: "Last publication date (YYYY-MM-DD).") var untilDate: [String] = []
    @Option(parsing: .unconditionalSingleValue, help: "Sample size (default 200).") var n: [String] = []
    @Option(parsing: .unconditionalSingleValue, help: "For europepmc: seed of the draw, reproducible (default 20261013).") var seed: [String] = []
    @Option(name: .customLong("journal-path"), parsing: .unconditionalSingleValue, help: "For frontiers, e.g. journals/psychology.") var journalPath: [String] = []
    @Option(parsing: .unconditionalSingleValue, help: "Seconds between two article pages (default 1.2).") var delay: [String] = []
    @Option(parsing: .unconditionalSingleValue, help: "Also write the result with every row and failure to this JSON file.") var out: [String] = []

    func run() throws {
        var o = SampleReviewTimes.Options()
        o.issn = issn.last
        o.preset = preset.last
        o.year = year.last
        o.fromDate = fromDate.last
        o.untilDate = untilDate.last
        o.n = n.last
        o.seed = seed.last
        o.journalPath = journalPath.last
        o.delay = delay.last
        o.out = out.last
        // argparse checks every value of a repeated option and keeps the last
        for (name, values) in [("issn", issn), ("preset", preset), ("year", year), ("from-date", fromDate),
                               ("until-date", untilDate), ("n", n), ("seed", seed), ("journal-path", journalPath),
                               ("delay", delay), ("out", out)] {
            o.earlier += values.dropLast().map { (option: name, value: $0) }
        }
        var environment = SampleReviewTimes.Environment.live
        // Progress lines appear while the articles are read, as the script prints them.
        environment.progress = { line in FileHandle.standardError.write(Data((line + "\n").utf8)) }
        try finish(SampleReviewTimes.run(o, environment: environment))
    }
}
