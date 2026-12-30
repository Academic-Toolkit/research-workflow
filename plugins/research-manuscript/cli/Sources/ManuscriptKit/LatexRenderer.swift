import Foundation

public enum LatexRenderer {
    static let colors: [OpenKind: String] = [.blank: "openblank", .todo: "opentodo", .outline: "openoutline"]

    public static func escape(_ s: String) -> String {
        var out = "", previous: Unicode.Scalar?
        // Scalar by scalar, as LaTeX reads it: a percent sign with an accent on it is one Swift character that is no percent sign.
        for c in s.unicodeScalars {
            defer { previous = c }
            switch c {
            case "\\": out += "\\textbackslash{}"
            case "%", "&", "#", "_", "$", "{", "}": out += "\\\(c)"
            case "~": out += "\\textasciitilde{}"
            case "^": out += "\\textasciicircum{}"
            case "\u{00A0}": out += "~"
            case "-", "<", ">", ",", "'", "`": out += (previous == c ? "{}" : "") + String(c)       // LaTeX joins two of them into another sign
            default: out.unicodeScalars.append(c)
            }
        }
        return out
    }

    public static func inline(_ parts: [Inline], rank: [String: Int] = [:]) -> String {
        InlineParser.bound(parts).map { p in
            switch p {
            case .text(let t, let italic): return italic ? "\\textit{\(escape(t))}" : escape(t)
            case .missing(let t): return "[cite: \(escape(t))]"
            case .cite(var c):
                // APA: the works in one pair of parentheses stand in the order of the reference list. biblatex sorts them only when none has a page.
                if c.form != .narrative, !rank.isEmpty { c.items.sort { rank[$0.key, default: 0] < rank[$1.key, default: 0] } }
                let keys = c.items.map(\.key).joined(separator: ",")
                if c.form == .narrative { return "\\textcite{\(keys)}" }
                let command = c.form == .bare ? "\\cite" : "\\parencite"
                if c.items.allSatisfy({ $0.locator == nil }) { return "\(command){\(keys)}" }
                if c.items.count == 1 { return "\(command)[{\(escape(c.items[0].locator!))}]{\(keys)}" }
                // The command takes brackets and braces as long as they come, so the text behind it is held off.
                return command + "s" + c.items.map { ($0.locator.map { "[{\(escape($0))}]" } ?? "") + "{\($0.key)}" }.joined() + "\\relax{}"
            }
        }.joined()
    }

    /// Text that can follow `\\\\`: LaTeX would read a bracket there as an argument and drop it.
    static func line(_ parts: [Inline], _ rank: [String: Int]) -> String { let s = inline(parts, rank: rank); return s.hasPrefix("[") || s.hasPrefix("*") ? "{}" + s : s }

    public static func body(_ blocks: [Block], imageNames: [URL: String], rank: [String: Int] = [:]) -> String {
        func inline(_ p: [Inline]) -> String { Self.inline(p, rank: rank) }
        func line(_ p: [Inline]) -> String { Self.line(p, rank) }
        func top(_ label: String, _ title: [Inline]) -> String { "\\raggedright\\doublespacing\n\\noindent\\textbf{\(escape(label))}\\par\\noindent\\textit{\(inline(title))}\\par\n" }
        func note(_ n: [Inline]?) -> String { n.map { "\\vspace{0.3em}\\noindent\\textit{Note.} \(inline($0))\\par\n" } ?? "" }
        return blocks.map { b in
            switch b {
            case .title(let t): return "{\\centering\\bfseries \(inline(t))\\par}\n"
            case .center(let t): return "{\\centering \(inline(t))\\par}\n"
            case .noIndent(let t): return "\\noindent \(inline(t))\\par\n"
            case .heading(1, let t): return "\\FloatBarrier\n\\section{\(inline(t))}\n"
            case .heading(2, let t): return "\\subsection{\(inline(t))}\n"
            case .heading(_, let t): return "\\subsubsection{\(inline(t))}\n"
            case .paragraph(let t): return "\(inline(t))\\par\n"
            case .open(let k, let t): return "\\leavevmode{\\color{\(colors[k]!)}\(inline(t))}\\par\n"
            case .newPage: return "\\FloatBarrier\\clearpage\n"
            case .emptyLines(let n): return "\\vspace*{\(n)\\baselineskip}\n"
            case .references: return "\\printbibliography[heading=none]\n"
            case .figure(let f):
                return "\\begin{figure}[\(f.supplement ? "H" : "!tbp")]\n\(top(f.label, f.title))\\includegraphics[width=\\linewidth]{\(imageNames[f.image]!)}\n\(note(f.note))\\end{figure}\n"
            case .table(let t):
                let head = t.header.enumerated().map { j, lines -> String in
                    let h = lines.count == 1 ? inline(lines[0]) : "\\shortstack{\(lines.map(line).joined(separator: " \\\\ "))}"
                    return j == 0 ? "\\multicolumn{1}{c}{\(h)}" : h
                }.joined(separator: " & ")
                let rows = t.rows.map { $0.map { ($0.indented ? "\\hspace*{1em}" : "") + line($0.text) }.joined(separator: " & ") }.joined(separator: " \\\\\n")
                let small = TableMetrics.isWide(t) ? "\\setlength{\\tabcolsep}{1.5pt}\\fontsize{9}{11}\\selectfont" : ""
                return "\\begin{table}[\(t.supplement ? "H" : "!tbp")]\n\(top(t.label, t.title)){\\singlespacing\\footnotesize\(small)\n\\begin{tabular}{l\(String(repeating: "c", count: t.header.count - 1))}\n\\toprule\n\(head) \\\\\n\\midrule\n\(rows) \\\\\n\\bottomrule\n\\end{tabular}\\par}\n\(note(t.note))\\end{table}\n"
            }
        }.joined(separator: "\n")
    }

    /// What the layout reads from the configuration.
    public static func meta(_ c: Config) -> String {
        "% Generated by research-manuscript; do not edit.\n\\newcommand{\\ManuscriptRunningHead}{\(escape(c.runningHead.uppercased()))}\n"
    }
}

enum TableMetrics {
    static func columns(_ t: Table) -> [Int] {
        t.header.indices.map { j in max(t.header[j].map { InlineParser.plain($0).count }.max() ?? 0, t.rows.map { InlineParser.plain($0[j].text).count }.max() ?? 0) }
    }
    static func isWide(_ t: Table) -> Bool { columns(t).reduce(0, +) > 95 || t.header.count > 7 }
}
