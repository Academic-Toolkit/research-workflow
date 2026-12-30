import Foundation

/// The comparison table of venues (capability venue-table, #42): the Swift port of `scripts/venue_table.py`.
/// Every cell comes straight from the record; a value this cannot read is printed as "?" with a warning on
/// stderr, never guessed. Each column is read as the script reads it, including where the script raises: a
/// column that would raise is printed as "?" (the script's `safe`), anything outside a column stops the run.
public enum VenueTable {
    typealias V = VenueTableValue

    static let unknown = "?"
    static let notPublished = "未公布"
    static let statusLabel: [(String, String)] = [
        ("not_published", notPublished), ("not_found", "未取得"), ("not_applicable", "不適用"),
    ]
    static let pageUnitLabel: [(String, String)] = [("pages_double_spaced", "頁雙行距"), ("pages_typeset", "頁（排版後）")]
    /// Standard field -> known aliases, tried in order.
    public static let aliases: [String: [String]] = [
        "first_decision": ["time_to_first_decision"],
        "sub_to_accept": ["time_submission_to_acceptance", "submission_to_acceptance", "time_to_acceptance"],
    ]
    static let reviewLabel: [(String, String)] = [
        ("double_anonymized", "雙匿名"), ("double_anonymous", "雙匿名"), ("double-anonymous", "雙匿名"),
        ("double_blind", "雙盲"), ("single_anonymized", "單匿名"), ("single_blind", "單盲"),
        ("single_anonymized_interactive", "單匿名＋互動式"), ("referee_anonymous", "審稿人匿名"),
    ]
    static let quartileValues = ["Q1", "Q2", "Q3", "Q4"]
    static let estimateKeys = ["sub_to_accept": "sub_to_acceptance"]
    static let publisherShort: [(String, String)] = [
        ("elsevier", "Elsevier"), ("wiley", "Wiley"), ("springer", "Springer Nature"), ("mdpi", "MDPI"),
        ("multidisciplinary digital", "MDPI"), ("frontiers", "Frontiers"), ("public library of science", "PLOS"),
        ("plos", "PLOS"), ("american psychological", "APA"), ("sage", "SAGE"), ("taylor", "Taylor & Francis"),
        ("oxford", "OUP"), ("cambridge", "CUP"), ("association for computing machinery", "ACM"),
    ]
    static let acmWord = Pattern("\\bacm\\b")
    public static let columns: [(String, String)] = [
        ("name", "期刊"), ("publisher", "出版社"), ("index", "收錄"), ("if", "IF"), ("q", "分區"), ("accept", "接受率"),
        ("first", "首次決定（中位）"), ("sub_accept", "投稿→接受（中位）"), ("apc", "APC"),
        ("discount", "機構折扣"), ("review", "審稿"), ("length", "篇幅"),
    ]
    public static let formats = ["markdown", "latex", "json", "quartiles"]

    static func lookup(_ table: [(String, String)], _ key: String) -> String? {
        table.first { VenueTableText.same($0.0, key) }?.1
    }

    // MARK: helpers of the script

    /// `get(d, *keys)`.
    static func get(_ d: V, _ keys: String...) -> V {
        var d = d
        for k in keys {
            guard d.isDict else { return .none }
            d = d[k]
        }
        return d
    }

    /// `v in STATUS_LABEL` (TypeError for an unhashable value).
    static func inStatusLabel(_ v: V) throws -> Bool {
        guard v.hashable else { throw VenueTableRaise("TypeError", "unhashable type: '\(v.typeName)'") }
        if case let .str(s) = v { return lookup(statusLabel, s) != nil }
        return false
    }

    static func isUnknown(_ v: V) -> Bool { v.isDict && v.has("status") && !v.has("value") }

    static func statusLabel(of v: V) throws -> String {
        let s = try v.method(get: "status")
        guard s.hashable else { throw VenueTableRaise("TypeError", "unhashable type: '\(s.typeName)'") }
        return s.string.flatMap { lookup(statusLabel, $0) } ?? notPublished
    }

    static func isStatusOnly(_ v: V) throws -> Bool {
        guard v.isDict else { return false }
        return try inStatusLabel(v["status"]) && !v.has("amount") && !v.has("value")
    }

    /// `num(v)`: nil when the value is not a number or text.
    static func num(_ v: V) -> V? {
        let n: V
        if v.isDict { n = v.has("value") ? v["value"] : v["value_days"] } else { n = v }
        if n.isScalarNumberOrText { return n }
        return Optional<V>.none
    }

    static func isConference(_ rec: V) throws -> Bool { try rec.method(get: "kind").equals("conference") }

    static func notApplicableOrUnknown(_ m: V) -> String {
        m["_conference"].truthy ? lookup(statusLabel, "not_applicable")! : unknown
    }

    // MARK: 收錄

    static func wos(_ rec: V) throws -> String {
        var ind = get(rec, "identity", "indexing")
        let alt = get(rec, "identity", "metrics", "indexing")
        if ind.isNone || (!ind.truthy && alt.truthy) { ind = alt }
        if ind.isNone, try isConference(rec) { return lookup(statusLabel, "not_applicable")! }
        if try isStatusOnly(ind) { return try statusLabel(of: ind) }
        guard ind.isDict else { return unknown }
        var ssci: Bool?, scie: Bool?
        if ind.has("web_of_science") {
            let ws = ind["web_of_science"]
            if try isStatusOnly(ws) { return try statusLabel(of: ws) }
            guard ws.isDict, case let .bool(sc) = ws["scie"], case let .bool(ss) = ws["ssci"] else { return unknown }
            return joinIndex(scie: sc, ssci: ss)
        }
        let cw = ind["clarivate_wos"]
        if cw.isDict, cw["in_ssci"].isDict {
            ssci = try cw["in_ssci"].method(get: "value").truthy
            let s = cw["in_scie"].truthy ? cw["in_scie"] : V.dict([])
            scie = try s.method(get: "value").truthy
        } else if ind["wos_ssci_scie"].isDict {
            let w = ind["wos_ssci_scie"]
            ssci = VenueTableText.contains(VenueTableRepr.str(w["value"]), "SSCI")
            scie = w["scie"].truthy || VenueTableText.contains(VenueTableRepr.str(w["value"]), "SCIE")
        } else {
            let m = ind["clarivate_mjl"]
            if m.isDict {
                if m.has("ssci") || m.has("scie") { ssci = m["ssci"].truthy; scie = m["scie"].truthy }
                let col = VenueTableRepr.str(m.has("web_of_science_core_collection") ? m["web_of_science_core_collection"] : .str(""))
                if !col.isEmpty {
                    ssci = (ssci == true) ? true : VenueTableText.contains(col, "Social Sciences Citation Index")
                    scie = (scie == true) ? true : VenueTableText.contains(col, "Science Citation Index Expanded")
                }
            }
        }
        if ssci == nil && scie == nil { return unknown }
        return joinIndex(scie: scie ?? false, ssci: ssci ?? false)
    }

    static func joinIndex(scie: Bool, ssci: Bool) -> String {
        let parts = (scie ? ["SCIE"] : []) + (ssci ? ["SSCI"] : [])
        return parts.isEmpty ? "兩者皆無" : parts.joined(separator: "＋")
    }

    // MARK: 指標

    static func impactFactor(_ m: V) throws -> String {
        let v = m["impact_factor"]
        if v.isList { return unknown }
        if v.isNone { return notApplicableOrUnknown(m) }
        if isUnknown(v) { return try statusLabel(of: v) }
        return num(v).map(VenueTableRepr.str) ?? unknown
    }

    static func singleQuartile(_ q: V) -> V {
        guard q.isDict, q["system"].string != nil else { return q }
        let v = !q["quartile"].isNone ? q["quartile"] : q["value"]
        guard let s = v.string, quartileValues.contains(where: { VenueTableText.same($0, s) }) else { return q }
        var pairs = q.pairs!
        if let i = pairs.firstIndex(where: { V.pyEquals($0.0, .str("quartile")) }) {
            pairs[i].1 = v
        } else {
            pairs.append((.str("quartile"), v))
        }
        return .list([.dict(pairs)])
    }

    static func quartile(_ m: V) throws -> String {
        var q = m["quartiles"]
        if q.isNone {
            let r = get(m, "jcr_category_rank", "ranks")
            guard r.truthy else { return notApplicableOrUnknown(m) }
            q = .list(try r.iterate().map { x in
                .dict([(.str("system"), .str("JCR")), (.str("quartile"), try x.method(get: "quartile")),
                       (.str("category"), try x.method(get: "category"))])
            })
        }
        q = singleQuartile(q)
        if q.isDict { return "未取得" }
        guard case let .list(items) = q else { return unknown }
        if items.isEmpty { return "未取得" }
        let readable = items.filter { $0.isDict && $0["quartile"].string != nil }
        for system in ["JCR", "SJR"] {
            var qs: [String] = []
            for x in readable where x["system"].equals(system) && x["quartile"].truthy {
                let s = x["quartile"].string!
                if !qs.contains(where: { VenueTableText.same($0, s) }) { qs.append(s) }
            }
            if !qs.isEmpty { return qs.sorted(by: VenueTableText.less).joined(separator: "／") + "（\(system)）" }
        }
        return unknown
    }

    /// The quartile and rank of each subject category, e.g. `Business Q1（48/323，JCR 2025）`.
    public static func quartileDetail(_ m: VenueTableValue) throws -> [String] {
        guard case let .list(items) = singleQuartile(m["quartiles"]) else { return [] }
        var best: [([V], V)] = []
        for x in items {
            guard x.isDict, let quart = x["quartile"].string, !quart.unicodeScalars.isEmpty else { continue }
            let rawCat = x.has("category") ? x["category"] : .str("")
            let cat = VenueTableText.replace(VenueTableRepr.str(rawCat).lowercased(), "&", "and")
            let system = x["system"]
            guard system.hashable else { throw VenueTableRaise("TypeError", "unhashable type: '\(system.typeName)'") }
            let key: [V] = [system, .str(Py.split(cat).joined(separator: " ")), .str(quart)]
            let same = { (k: [V]) in zip(k, key).allSatisfy { V.pyEquals($0, $1) } }
            if let i = best.firstIndex(where: { same($0.0) }) {
                if x["rank"].truthy && !best[i].1["rank"].truthy { best[i].1 = x }
            } else {
                best.append((key, x))
            }
        }
        return best.map { _, x in
            let rank = x["rank"].truthy ? VenueTableRepr.str(x["rank"]) + "，" : ""
            let year = x.has("year") ? VenueTableRepr.str(x["year"]) : ""
            let text = "\(VenueTableRepr.str(x["category"])) \(x["quartile"].string!)（\(rank)\(VenueTableRepr.str(x["system"])) \(year)）"
            return VenueTableText.replace(text, " ）", "）")
        }
    }

    static func acceptance(_ m: V) throws -> String {
        var v = m["acceptance_rate"]
        if v.isNone || v.isList { return unknown }
        if v.isDict && v.has("insights_page") {
            let sub = v["editorial_2023_cohort"].truthy ? v["editorial_2023_cohort"] : V.dict([])
            if try sub.contains("value") {
                let value = VenueTableRepr.fmtInt(try sub.item("value"))
                let cohort = VenueTableRepr.str(try sub.method(get: "cohort", .str("2023 年投稿世代")))
                return "\(value)%（\(cohort)，社論）"
            }
            v = try v.item("insights_page")
        }
        if isUnknown(v) {
            let rej = get(m, "rejection_rate", "by_year")
            if rej.truthy {
                let last = try rej.item(0)
                return "\(notPublished)（拒絕率 \(VenueTableRepr.str(try last.item("year")))：\(VenueTableRepr.fmtInt(try last.item("value_percent")))%）"
            }
            return notPublished
        }
        guard let n = num(v) else { return unknown }
        var s = VenueTableRepr.str(n)
        if !VenueTableText.hasSuffix(s, "%") { s += "%" }
        let y = v.isDict ? v["year"] : V.none
        return y.truthy ? "\(s)（\(VenueTableRepr.str(y))）" : s
    }

    // MARK: durations

    /// The note for an own estimate, then the cell; the cell may still raise after the note is added.
    static func estimateOrUnpublished(_ m: V, _ key: String, notes: inout [(V, String, String)]) throws -> String {
        let estimates = m["estimates"].truthy ? m["estimates"] : V.dict([])
        let e = try estimates.method(get: estimateKeys[key] ?? "")
        if !e.truthy { return notPublished }
        if !(try e.contains("value")) { return notPublished }
        let method = VenueTableRepr.str(try e.method(get: "method", .str("")))
        let n = VenueTableRepr.str(try e.method(get: "n"))
        let q1 = VenueTableRepr.fmtInt(try e.method(get: "q1")), q3 = VenueTableRepr.fmtInt(try e.method(get: "q3"))
        let caveats = try firstTwo(try e.method(get: "caveats", .list([]))).joined(separator: "；")
        notes.append((m.has("_id") ? m["_id"] : .str("?"), "估計",
                      "‡ 自行抽樣估計，不是官方統計：\(method) 樣本 n=\(n)；四分位 \(q1)–\(q3) 天；限制：\(caveats)"))
        return "\(notPublished)（自行估計中位約 \(try VenueTableRepr.formatG(try e.item("value"))) 天‡）"
    }

    /// `x[:2]` joined with a str separator: every item must be text.
    static func firstTwo(_ v: V) throws -> [String] {
        switch v {
        case let .list(l):
            return try l.prefix(2).map {
                guard let s = $0.string else { throw VenueTableRaise("TypeError", "sequence item: expected str instance") }
                return s
            }
        case let .str(s): return s.unicodeScalars.prefix(2).map { String($0) }
        default: throw VenueTableRaise("TypeError", "'\(v.typeName)' object is not subscriptable")
        }
    }

    static func duration(_ m: V, _ key: String, notes: inout [(V, String, String)]) throws -> String {
        for k in aliases[key]! where !m[k].isNone {
            let v = m[k]
            if isUnknown(v) { return try estimateOrUnpublished(m, key, notes: &notes) }
            guard let n = num(v) else { return unknown }
            var s = VenueTableRepr.fmtInt(n) + " 天"
            if v.isDict {
                let tag = v["period"].truthy ? v["period"] : v["year"]
                var kind = false
                switch tag {
                case .str, .int, .bool: kind = true
                default: break
                }
                let text = VenueTableRepr.str(tag)
                if kind, tag.truthy, !["not_published", "not_found", "not_applicable"].contains(where: { VenueTableText.same($0, text) }) {
                    s += "（\(VenueTableText.beforeFirst(text, "（"))）"
                }
            }
            return s
        }
        return notApplicableOrUnknown(m)
    }

    // MARK: 費用、審稿、篇幅

    static func apcKind(_ rec: V, _ a: V, useOpenAccess: Bool = true) -> String? {
        if case .bool(true) = a["mandatory"] { return "必付" }
        if case .bool(false) = a["mandatory"] { return "選付" }
        let st = a["status"].string ?? ""
        if VenueTableText.hasPrefix(st, "mandatory") { return "必付" }
        if VenueTableText.same(st, "optional") { return "選付" }
        if useOpenAccess && get(rec, "identity", "open_access").truthy { return "必付" }
        if a["applies_when"].truthy { return "選付" }
        return nil
    }

    static func apc(_ rec: V) throws -> String {
        let raw = get(rec, "requirements", "fees")
        let fees = raw.truthy ? raw : V.dict([])
        if try isStatusOnly(fees) { return try statusLabel(of: fees) }
        let a = fees.isDict ? fees["apc"] : V.none
        if try isStatusOnly(a) { return try statusLabel(of: a) }
        guard a.isDict else { return unknown }
        var cur = a["currency"].truthy ? a["currency"] : fees["currency"]
        var amt = a["amount"]
        var alias = false
        if amt.isNone, case let .list(rates) = a["currency_rates"] {
            let usd = rates.filter { $0.isDict && $0["currency"].equals("USD") }
            if let first = usd.first, first["value"].isPrice {
                cur = .str("USD"); amt = first["value"]; alias = true
            }
        }
        if amt.isNone, case let .dict(tiers) = a["list_price_usd"], !tiers.isEmpty {
            let values = tiers.map(\.1)
            if values.allSatisfy(\.isPrice) {
                var top = values[0]
                for x in values.dropFirst() where x.numeric! > top.numeric! { top = x }
                cur = .str("USD"); amt = top; alias = true
            }
        }
        if try isStatusOnly(amt) {
            let optional = apcKind(rec, a, useOpenAccess: false) == "選付"
            let label = try statusLabel(of: amt)
            return optional ? "\(label)（選付）" : label
        }
        if amt.isBool { return unknown }
        if let n = amt.numeric, n == 0 { return "不收費" }
        if amt.isDict { cur = .str("USD"); amt = amt["usd"] }
        if amt.isNone {
            for k in ["all_other_articles", "a_type"] where a[k].isDict {
                amt = a[k]["amount"]
                cur = a[k]["currency"].truthy ? a[k]["currency"] : cur
                break
            }
        }
        if amt.isNone || amt.isBool || !amt.isScalarNumberOrText { return unknown }
        if !cur.isNone && cur.string == nil { return unknown }
        let text = cur.truthy ? cur.string! : ""
        let code = VenueTableText.prefix(VenueTableText.strip(VenueTableText.beforeFirst(text, "（")), 3)
        return "\(code) \(VenueTableRepr.fmtInt(amt))（\(apcKind(rec, a, useOpenAccess: !alias) ?? unknown)）"
    }

    static func review(_ rec: V) throws -> String {
        let r = get(rec, "requirements", "review")
        if try isStatusOnly(r) { return try statusLabel(of: r) }
        var cands: [V] = []
        for c in [get(r, "type"), get(r, "model"), get(r, "model_by_track", "research")] {
            if c.isDict, !(try isStatusOnly(c)), c["value"].string != nil { cands.append(c["value"]) } else { cands.append(c) }
        }
        for t in cands {
            if let s = t.string, !s.unicodeScalars.isEmpty, lookup(statusLabel, s) == nil {
                return lookup(reviewLabel, s) ?? s
            }
        }
        for t in cands {
            if try isStatusOnly(t) { return try statusLabel(of: t) }
            if let s = t.string, let label = lookup(statusLabel, s) { return label }
        }
        return unknown
    }

    static func length(_ rec: V, notes: inout [(V, String, String)]) throws -> String {
        let req = try rec.method(get: "requirements")
        guard req.isDict else { return unknown }
        guard let L = ["length", "length_policy", "length_note", "length_limit"].lazy.map({ req[$0] }).first(where: \.isDict)
        else { return unknown }
        if L["limit"].equals("none_stated_as_unlimited") || get(L, "word_limit", "status").equals("not_applicable") {
            return "無上限"
        }
        if isUnknown(L) { return notPublished }
        let rng = L["recommended_range"]
        let unit = L["unit"]
        if !unit.isNone && unit.string == nil { return unknown }
        if rng.truthy && unit.equals("words") {
            return "建議 \(VenueTableRepr.fmtInt(try rng.item(0)))–\(VenueTableRepr.fmtInt(try rng.item(1))) 字"
        }
        let v = L["value"]
        if v.isNone || v.isBool || !v.isScalarNumberOrText { return unknown }
        var out: String
        if unit.equals("words") {
            out = "\(VenueTableRepr.fmtInt(v)) 字"
        } else if let u = unit.string, let label = lookup(pageUnitLabel, u) {
            out = "\(VenueTableRepr.fmtInt(v)) \(label)"
        } else {
            out = VenueTableText.strip("\(VenueTableRepr.fmtInt(v)) \(unit.truthy ? unit.string! : "")")
        }
        let noteValue = L["note"].truthy ? L["note"] : (L["exceptions"].truthy ? L["exceptions"] : .str(""))
        let note = VenueTableRepr.str(noteValue)
        if ["單一研究", "多研究", "Research Report", "其他類型"].contains(where: { VenueTableText.contains(note, $0) }) {
            notes.append((try rec.item("id"), "篇幅", note))
            out += "†"
        }
        return out
    }

    static func publisher(_ rec: V) throws -> String {
        let raw = get(rec, "identity", "publisher")
        if try isStatusOnly(raw) { return try statusLabel(of: raw) }
        let structured = !raw.isNone && raw.string == nil
        var p = ""
        switch raw {
        case .dict: p = ["name", "value"].lazy.compactMap { raw[$0].string }.first ?? ""
        case let .list(l): p = l.lazy.compactMap(\.string).first ?? ""
        case let .str(s): p = s
        default: break
        }
        let low = p.lowercased()
        for (k, v) in publisherShort where VenueTableText.contains(low, k) { return v }
        if acmWord.search(low) { return "ACM" }
        if structured { return unknown }
        let head = VenueTableText.strip(VenueTableText.beforeFirst(p, "（"))
        return head.isEmpty ? unknown : head
    }

    // MARK: rows

    /// One table: the notes and institutional discounts the script keeps as module globals.
    public struct Builder {
        public var notes: [(VenueTableValue, String, String)] = []
        public var discounts: [(VenueTableValue, VenueTableValue)] = []
        public init() {}

        /// `safe(fn)`: any exception prints "?" and drops the notes the column added.
        mutating func safe(_ f: (inout [(VenueTableValue, String, String)]) throws -> String) -> String {
            let kept = notes.count
            do {
                return try f(&notes)
            } catch {
                notes.removeSubrange(kept...)
                return VenueTable.unknown
            }
        }

        /// `row(rec)`: ordered cells. Raises (an uncaught error of the script) when the record has no `id` or is
        /// not a mapping.
        public mutating func row(_ rec: VenueTableValue) throws -> [(String, VenueTableValue)] {
            let raw = get(rec, "identity", "metrics")
            let bad = !raw.isNone && !raw.isDict
            let id = try rec.item("id")
            let conference = try isConference(rec) && !bad
            var pairs = raw.pairs ?? []
            for (k, v) in [("_id", id), ("_conference", V.bool(conference))] {
                if let i = pairs.firstIndex(where: { V.pyEquals($0.0, .str(k)) }) { pairs[i].1 = v } else { pairs.append((.str(k), v)) }
            }
            let m = V.dict(pairs)
            let name = get(rec, "identity", "name")
            var cells: [(String, V)] = [("id", id)]
            cells.append(("publisher", .str(safe { _ in try publisher(rec) })))
            if discounts.isEmpty {
                cells.append(("discount", .none))
            } else {
                guard id.hashable else { throw VenueTableRaise("TypeError", "unhashable type: '\(id.typeName)'") }
                cells.append(("discount", discounts.first { V.pyEquals($0.0, id) }?.1 ?? .str("—")))
            }
            let nameCell: V = name.isNone || name.equals("") ? id : (name.string != nil ? name : .str(unknown))
            cells.append(("name", nameCell))
            cells.append(("index", .str(safe { _ in try wos(rec) })))
            cells.append(("if", .str(safe { _ in try impactFactor(m) })))
            cells.append(("q", .str(safe { _ in try quartile(m) })))
            cells.append(("accept", .str(safe { _ in try acceptance(m) })))
            cells.append(("first", .str(safe { try duration(m, "first_decision", notes: &$0) })))
            cells.append(("sub_accept", .str(safe { try duration(m, "sub_to_accept", notes: &$0) })))
            cells.append(("apc", .str(safe { _ in try apc(rec) })))
            cells.append(("review", .str(safe { _ in try review(rec) })))
            cells.append(("length", .str(safe { try length(rec, notes: &$0) })))
            return cells
        }
    }

    /// The cells of a row as a dictionary of their printed form (`str(r[k])`), for tests.
    public static func text(_ row: [(String, VenueTableValue)]) -> [String: String] {
        Dictionary(uniqueKeysWithValues: row.map { ($0.0, VenueTableRepr.str($0.1)) })
    }

    static func tex(_ s: String) -> String {
        var s = s
        for (a, b) in [("\\", "\\textbackslash{}"), ("&", "\\&"), ("%", "\\%"), ("$", "\\$"), ("#", "\\#"),
                       ("_", "\\_"), ("→", "$\\to$")] {
            s = VenueTableText.replace(s, a, b)
        }
        return s
    }

    // MARK: files

    /// `load(venue_id, root)`.
    public static func load(_ venueID: String, root: String) throws -> VenueTableValue {
        let path = PyPath.join(root, "venues", venueID + ".yaml")
        guard FileManager.default.fileExists(atPath: path) else {
            throw CommandStop(1, "✗ 找不到記錄 \(path)（先用 add-venue 收錄）")
        }
        return try VenueTableLoad.yaml(try readText(path))
    }

    static func readText(_ path: String) throws -> String {
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue {
            throw VenueTableRaise("IsADirectoryError", "[Errno 21] Is a directory: \(VenueTableRepr.reprString(path))")
        }
        guard FileManager.default.fileExists(atPath: path), let handle = FileHandle(forReadingAtPath: path),
              let data = try? handle.readToEnd() ?? Data() else {
            throw VenueTableRaise("FileNotFoundError", "[Errno 2] No such file or directory: \(VenueTableRepr.reprString(path))")
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw VenueTableRaise("UnicodeDecodeError", "'utf-8' codec can't decode \(VenueTableRepr.reprString(path))")
        }
        // Text mode reads with universal newlines.
        return VenueTableText.replace(VenueTableText.replace(text, "\r\n", "\n"), "\r", "\n")
    }

    /// The plugin root used when `--root` is not given: `$RESEARCH_SUBMISSION_ROOT`, else the nearest folder
    /// above the executable holding `venues/` and `schema/` (the binary is built inside the plugin's `cli/`),
    /// else the current directory.
    public static func defaultRoot(environment: [String: String] = ProcessInfo.processInfo.environment,
                                   executable: String? = Bundle.main.executablePath) -> String {
        if let root = environment["RESEARCH_SUBMISSION_ROOT"], !root.isEmpty { return root }
        if let executable {
            var url = URL(fileURLWithPath: executable).resolvingSymlinksInPath().deletingLastPathComponent()
            while url.path != "/" {
                let fm = FileManager.default
                if fm.fileExists(atPath: url.appendingPathComponent("venues").path),
                   fm.fileExists(atPath: url.appendingPathComponent("schema").path) {
                    return url.path
                }
                url = url.deletingLastPathComponent()
            }
        }
        return FileManager.default.currentDirectoryPath
    }

    // MARK: command

    public struct Options: Sendable {
        public var ids: [String] = []
        public var orderFile: String?
        public var root: String?
        public var discounts: String?
        public var format = "markdown"
        public init() {}
    }

    /// Run the command; stdout and stderr are returned, not printed.
    public static func run(_ o: Options, environment: [String: String] = ProcessInfo.processInfo.environment) -> CommandResult {
        var result = CommandResult()
        do {
            guard formats.contains(o.format) else {
                throw CommandStop(2, "venue-table: error: argument --format: invalid choice: "
                    + "\(VenueTableRepr.reprString(o.format)) (choose from markdown, latex, json, quartiles)")
            }
            let root = o.root ?? defaultRoot(environment: environment)
            var builder = Builder()
            if let path = o.discounts {
                let json: JSONValue
                do {
                    json = try JSONValue.parse(Data(try readText(path).utf8))
                } catch let e as JSONError {
                    throw VenueTableRaise("json.decoder.JSONDecodeError", e.description)
                }
                builder.discounts = try discountPairs(VenueTableLoad.json(json))
            }
            var ids = o.ids
            if let path = o.orderFile {
                ids += VenueTableText.splitlines(try readText(path)).filter {
                    !VenueTableText.strip($0).isEmpty && !VenueTableText.hasPrefix(VenueTableText.lstrip($0), "#")
                }.map(VenueTableText.strip)
            }
            if ids.isEmpty { throw CommandStop(1, "✗ 沒有 venue id") }
            let cols = builder.discounts.isEmpty ? columns.filter { $0.0 != "discount" } : columns
            var rows: [[(String, V)]] = []
            for i in ids { rows.append(try builder.row(try load(i, root: root))) }
            for r in rows {
                let cell = Dictionary(r, uniquingKeysWith: { a, _ in a })
                for (k, label) in cols {
                    let v = cell[k]!
                    if v.equals(unknown) || VenueTableText.contains(VenueTableRepr.str(v), unknown) {
                        result.stderr += "⚠ \(VenueTableRepr.str(cell["id"]!))：「\(label)」讀不出來（記錄結構認不得，不是官方未公布）— 請查記錄或補別名\n"
                    }
                }
            }
            let notes = builder.notes.map { i, k, n in
                k == "估計" ? "\(VenueTableRepr.str(i)) \(k)：\(n)" : "† \(VenueTableRepr.str(i)) \(k)：\(VenueTableText.prefix(n, 140))"
            }
            var out = ""
            switch o.format {
            case "quartiles":
                for i in ids {
                    let m = get(try load(i, root: root), "identity", "metrics")
                    let detail = (try? quartileDetail(m.isDict ? m : .dict([]))) ?? []
                    out += i + "\t" + detail.joined(separator: "；") + "\n"
                }
            case "json":
                let array = JSONValue.array(try rows.map { r in .object(try r.map { ($0.0, try VenueTableLoad.toJSON($0.1)) }) })
                out = array.dumps(indent: 2) + "\n"
            case "markdown":
                out += "| " + cols.map(\.1).joined(separator: " | ") + " |\n"
                out += "|" + Array(repeating: "---", count: cols.count).joined(separator: "|") + "|\n"
                for r in rows {
                    let cell = Dictionary(r, uniquingKeysWith: { a, _ in a })
                    out += "| " + cols.map { VenueTableRepr.str(cell[$0.0]!) }.joined(separator: " | ") + " |\n"
                }
                for n in notes { out += "\n\(n)\n" }
            default:
                for r in rows {
                    let cell = Dictionary(r, uniquingKeysWith: { a, _ in a })
                    out += cols.map { k, _ in
                        VenueTableText.replace(VenueTableText.replace(tex(VenueTableRepr.str(cell[k]!)), "†", "\\textsuperscript{†}"),
                                       "‡", "\\textsuperscript{‡}")
                    }.joined(separator: " & ") + " \\\\\n"
                }
                for n in notes { out += "% " + n + "\n" }
            }
            result.stdout = out
        } catch let stop as CommandStop {
            result.stderr += stop.message + "\n"
            result.status = stop.status
        } catch {
            // An exception the script does not catch: Python prints a traceback ending in this line.
            result.stderr += "venue-table: \(error)\n"
            result.status = 1
        }
        return result
    }

    /// `DISCOUNTS.update(value)`: a mapping, or a list of two-item pairs.
    static func discountPairs(_ v: V) throws -> [(V, V)] {
        var out: [(V, V)] = []
        func put(_ k: V, _ value: V) throws {
            guard k.hashable else { throw VenueTableRaise("TypeError", "unhashable type: '\(k.typeName)'") }
            if let i = out.firstIndex(where: { V.pyEquals($0.0, k) }) { out[i].1 = value } else { out.append((k, value)) }
        }
        switch v {
        case let .dict(p): for (k, value) in p { try put(k, value) }
        case let .list(l):
            for (n, item) in l.enumerated() {
                guard let parts = try? item.iterate() else {
                    throw VenueTableRaise("TypeError", "cannot convert dictionary update sequence element #\(n) to a sequence")
                }
                guard parts.count == 2 else {
                    throw VenueTableRaise("ValueError", "dictionary update sequence element #\(n) has length \(parts.count); 2 is required")
                }
                try put(parts[0], parts[1])
            }
        default:
            throw VenueTableRaise("TypeError", "'\(v.typeName)' object is not iterable")
        }
        return out
    }
}
