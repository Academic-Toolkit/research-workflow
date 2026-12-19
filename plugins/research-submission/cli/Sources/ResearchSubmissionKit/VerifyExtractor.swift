import Foundation

/// The text extraction of `scripts/verify.py` (#42): `extract_text`, a `TextExtractor` subclass of Python 3.13's
/// `html.parser.HTMLParser` fed once and never closed, ported step by step so that the extracted text (and so its
/// sha256) is the same as the script's. Extractor id "stdlib-htmlparser/1".
///
/// Only the paths reachable with `convert_charrefs=True` and a single `feed` are ported: the `&` branches of
/// `goahead` cannot be reached (data always stops at `<`), and input left unprocessed at the end of the one
/// `goahead(0)` call is dropped, as the script drops it by never calling `close()`.
public enum VerifyExtractor {
    static let skip: Set<String> = ["script", "style", "noscript", "svg", "head"]

    /// `extract_text(html)`.
    public static func extractText(_ html: String) -> String {
        var parser = VerifyHTMLParser(Array(html.unicodeScalars))
        parser.goahead()
        return Py.collapseSpace(parser.parts.joined(separator: " "))
    }

    /// `raw.decode("utf-8", errors="replace")`: each maximal invalid subpart becomes one U+FFFD, as CPython does.
    public static func decodeUTF8(_ data: Data) -> String {
        let b = [UInt8](data)
        var out = String.UnicodeScalarView()
        var i = 0
        let n = b.count
        while i < n {
            let c = b[i]
            if c < 0x80 { out.append(Unicode.Scalar(c)); i += 1; continue }
            var need = 0
            var lo: UInt8 = 0x80, hi: UInt8 = 0xBF
            var value: UInt32 = 0
            switch c {
            case 0xC2...0xDF: need = 1; value = UInt32(c & 0x1F)
            case 0xE0: need = 2; lo = 0xA0; value = UInt32(c & 0x0F)
            case 0xE1...0xEC, 0xEE, 0xEF: need = 2; value = UInt32(c & 0x0F)
            case 0xED: need = 2; hi = 0x9F; value = UInt32(c & 0x0F)
            case 0xF0: need = 3; lo = 0x90; value = UInt32(c & 0x07)
            case 0xF1...0xF3: need = 3; value = UInt32(c & 0x07)
            case 0xF4: need = 3; hi = 0x8F; value = UInt32(c & 0x07)
            default:
                out.append("\u{FFFD}"); i += 1; continue
            }
            var k = i + 1
            var ok = true
            for step in 0..<need {
                guard k < n else { ok = false; break }
                let cb = b[k]
                let (l, h) = step == 0 ? (lo, hi) : (UInt8(0x80), UInt8(0xBF))
                guard cb >= l, cb <= h else { ok = false; break }
                value = (value << 6) | UInt32(cb & 0x3F)
                k += 1
            }
            if ok, let scalar = Unicode.Scalar(value) {
                out.append(scalar)
            } else {
                out.append("\u{FFFD}")
            }
            i = k
        }
        return String(out)
    }
}

/// `HTMLParser` (Python 3.13.5) with `TextExtractor`'s handlers, on an array of code points.
struct VerifyHTMLParser {
    let raw: [Unicode.Scalar]
    let n: Int
    var cdataElem: String?
    var parts: [String] = []
    var skipDepth = 0

    init(_ raw: [Unicode.Scalar]) {
        self.raw = raw
        n = raw.count
    }

    // MARK: character helpers

    func at(_ p: Int) -> Unicode.Scalar? { p >= 0 && p < n ? raw[p] : nil }
    func isSpace(_ p: Int) -> Bool { at(p).map(Py.isSpace) ?? false }
    func isASCIILetter(_ s: Unicode.Scalar?) -> Bool {
        guard let s else { return false }
        return (s.value >= 0x41 && s.value <= 0x5A) || (s.value >= 0x61 && s.value <= 0x7A)
    }
    func startsWith(_ text: String, _ p: Int) -> Bool {
        var k = p
        for s in text.unicodeScalars {
            guard at(k) == s else { return false }
            k += 1
        }
        return true
    }
    func find(_ s: Unicode.Scalar, from p: Int) -> Int {
        var k = max(p, 0)
        while k < n { if raw[k] == s { return k }; k += 1 }
        return -1
    }
    func slice(_ a: Int, _ b: Int) -> String { String(String.UnicodeScalarView(raw[a..<b])) }

    // MARK: handlers (TextExtractor)

    mutating func handleData(_ data: String) {
        guard skipDepth == 0 else { return }
        let t = VerifyText.strip(data)
        if !t.isEmpty { parts.append(t) }
    }

    mutating func handleStartTag(_ tag: String) {
        if VerifyExtractor.skip.contains(tag) { skipDepth += 1 }
    }

    mutating func handleEndTag(_ tag: String) {
        if VerifyExtractor.skip.contains(tag), skipDepth > 0 { skipDepth -= 1 }
    }

    // MARK: goahead(0)

    mutating func goahead() {
        var i = 0
        while i < n {
            var j: Int
            if cdataElem == nil {
                j = find("<", from: i)
                if j < 0 {
                    let amppos = rfindAmp(from: max(i, n - 34))
                    if amppos >= 0, !hasSpaceOrSemicolon(from: amppos) { break }
                    j = n
                }
            } else {
                guard let m = searchCdataEnd(from: i) else { break }
                j = m
            }
            if i < j {
                let text = slice(i, j)
                handleData(cdataElem == nil ? Py.htmlUnescape(text) : text)
            }
            i = j
            if i == n { break }
            var k: Int
            if isASCIILetter(at(i + 1)) {
                k = parseStartTag(i)
            } else if startsWith("</", i) {
                k = parseEndTag(i)
            } else if startsWith("<!--", i) {
                k = parseComment(i)
            } else if startsWith("<?", i) {
                let p = find(">", from: i + 2)
                k = p < 0 ? -1 : p + 1
            } else if startsWith("<!", i) {
                k = parseHTMLDeclaration(i)
            } else if i + 1 < n {
                handleData("<")
                k = i + 1
            } else {
                break
            }
            if k < 0 { break }
            i = k
        }
    }

    func rfindAmp(from start: Int) -> Int {
        var k = n - 1
        while k >= start { if raw[k] == "&" { return k }; k -= 1 }
        return -1
    }

    func hasSpaceOrSemicolon(from p: Int) -> Bool {
        var k = p
        while k < n { if raw[k] == ";" || Py.isSpace(raw[k]) { return true }; k += 1 }
        return false
    }

    /// `re.compile(r'</\s*%s\s*>' % cdata_elem, re.I).search(rawdata, i)`, with Python's Unicode case folding.
    func searchCdataEnd(from start: Int) -> Int? {
        guard let elem = cdataElem else { return nil }
        let letters = Array(elem.unicodeScalars)
        var p = start
        while p + 1 < n {
            if raw[p] == "<", raw[p + 1] == "/" {
                var q = p + 2
                while isSpace(q) { q += 1 }
                var ok = true
                for l in letters {
                    guard let s = at(q), VerifyText.foldEquals(s, l) else { ok = false; break }
                    q += 1
                }
                if ok {
                    while isSpace(q) { q += 1 }
                    if at(q) == ">" { return p }
                }
            }
            p += 1
        }
        return nil
    }

    // MARK: start tags

    /// `tagfind_tolerant.match(rawdata, p)`: the end of the name and the end of the match, or nil.
    func tagfind(_ p: Int) -> (nameEnd: Int, end: Int)? {
        guard isASCIILetter(at(p)) else { return nil }
        var k = p + 1
        while let s = at(k), !"\t\n\r\u{0C} />\u{00}".unicodeScalars.contains(s) { k += 1 }
        let nameEnd = k
        return (nameEnd, skipSpaceOrSlash(k))
    }

    /// `(?:\s|/(?!>))*`.
    func skipSpaceOrSlash(_ p: Int) -> Int {
        var k = p
        while true {
            if isSpace(k) { k += 1 } else if at(k) == "/", at(k + 1) != ">" { k += 1 } else { return k }
        }
    }

    /// `(?:'[^']*'|"[^"]*"|(?!['"])[^>\s]*)` at p: its end, or nil.
    func attrValue(_ p: Int) -> Int? {
        if let q = at(p), q == "'" || q == "\"" {
            let close = find(q, from: p + 1)
            return close < 0 ? nil : close + 1
        }
        var k = p
        while let s = at(k), s != ">", !Py.isSpace(s) { k += 1 }
        return k
    }

    /// `\s*=+\s*VALUE` at p with the regex engine's backtracking order: its end, or nil.
    func attrAssignment(_ p: Int) -> Int? {
        var s1 = p
        while isSpace(s1) { s1 += 1 }
        var a = s1
        while a >= p {
            var e = a
            while at(e) == "=" { e += 1 }
            if e > a {
                var b = e
                while b > a {
                    var s2 = b
                    while isSpace(s2) { s2 += 1 }
                    var c = s2
                    while c >= b {
                        if let v = attrValue(c) { return v }
                        c -= 1
                    }
                    b -= 1
                }
            }
            a -= 1
        }
        return nil
    }

    /// The attribute name `(?<=['"\s/])[^\s/>][^\s/=>]*` at p: its end, or nil.
    func attrName(_ p: Int) -> Int? {
        guard let prev = at(p - 1), prev == "'" || prev == "\"" || prev == "/" || Py.isSpace(prev) else { return nil }
        guard let first = at(p), first != "/", first != ">", !Py.isSpace(first) else { return nil }
        var k = p + 1
        while let s = at(k), s != "/", s != "=", s != ">", !Py.isSpace(s) { k += 1 }
        return k
    }

    /// `attrfind_tolerant.match(rawdata, p)`: its end, or nil.
    func attrfind(_ p: Int) -> Int? {
        guard let nameEnd = attrName(p) else { return nil }
        let k = attrAssignment(nameEnd) ?? nameEnd
        return skipSpaceOrSlash(k)
    }

    /// `locatestarttagend_tolerant.match(rawdata, i).end()`.
    func locateStartTagEnd(_ i: Int) -> Int {
        var k = i + 1
        while let s = at(k), !"\t\n\r\u{0C} />\u{00}".unicodeScalars.contains(s) { k += 1 }
        // (?:[\s/]* (?:attribute)* )?
        while let s = at(k), s == "/" || Py.isSpace(s) { k += 1 }
        while let nameEnd = attrName(k) {
            var e = nameEnd
            if let v = attrAssignment(nameEnd) {
                e = v
                while isSpace(e) { e += 1 }
            }
            k = skipSpaceOrSlash(e)
        }
        while isSpace(k) { k += 1 }
        return k
    }

    func checkForWholeStartTag(_ i: Int) -> Int {
        let j = locateStartTagEnd(i)
        guard let next = at(j) else { return -1 }
        if next == ">" { return j + 1 }
        if next == "/" { return startsWith("/>", j) ? j + 2 : -1 }
        if isASCIILetter(next) || next == "=" { return -1 }
        return j > i ? j : i + 1
    }

    mutating func parseStartTag(_ i: Int) -> Int {
        let endpos = checkForWholeStartTag(i)
        if endpos < 0 { return endpos }
        let found = tagfind(i + 1)!
        var k = found.end
        let tag = slice(i + 1, found.nameEnd).lowercased()
        while k < endpos {
            guard let m = attrfind(k) else { break }
            k = m
        }
        let end = VerifyText.strip(slice(min(k, endpos), endpos))
        if end != ">", end != "/>" {
            handleData(slice(i, endpos))
            return endpos
        }
        if end.hasSuffix("/>") {
            handleStartTag(tag)
            handleEndTag(tag)
        } else {
            handleStartTag(tag)
            if tag == "script" || tag == "style" { cdataElem = tag }
        }
        return endpos
    }

    // MARK: end tags, comments, declarations

    /// `endtagfind.match(rawdata, i)`: `</\s*([a-zA-Z][-.a-zA-Z0-9:_]*)\s*>` → (name, end).
    func endtagfind(_ i: Int) -> (String, Int)? {
        var k = i + 2
        while isSpace(k) { k += 1 }
        guard isASCIILetter(at(k)) else { return nil }
        let start = k
        k += 1
        while let s = at(k), isASCIILetter(s) || ("0"..."9").contains(s) || "-.:_".unicodeScalars.contains(s) { k += 1 }
        let name = slice(start, k)
        while isSpace(k) { k += 1 }
        guard at(k) == ">" else { return nil }
        return (name, k + 1)
    }

    mutating func parseEndTag(_ i: Int) -> Int {
        let gt = find(">", from: i + 1)
        if gt < 0 { return -1 }
        let gtpos = gt + 1
        guard let (name, _) = endtagfind(i) else {
            if cdataElem != nil {
                handleData(slice(i, gtpos))
                return gtpos
            }
            guard let namematch = tagfind(i + 2) else {
                if startsWith("</>", i) { return i + 3 }
                return parseBogusComment(i)
            }
            let tagname = slice(i + 2, namematch.nameEnd).lowercased()
            let close = find(">", from: namematch.end)
            handleEndTag(tagname)
            return close + 1
        }
        let elem = name.lowercased()
        if let cdata = cdataElem, elem != cdata {
            handleData(slice(i, gtpos))
            return gtpos
        }
        handleEndTag(elem)
        cdataElem = nil
        return gtpos
    }

    func parseBogusComment(_ i: Int) -> Int {
        let pos = find(">", from: i + 2)
        return pos < 0 ? -1 : pos + 1
    }

    /// `_commentclose = re.compile(r'--\s*>')` searched from i + 4.
    func parseComment(_ i: Int) -> Int {
        var p = i + 4
        while p + 1 < n {
            if raw[p] == "-", raw[p + 1] == "-" {
                var q = p + 2
                while isSpace(q) { q += 1 }
                if at(q) == ">" { return q + 1 }
            }
            p += 1
        }
        return -1
    }

    func parseHTMLDeclaration(_ i: Int) -> Int {
        if startsWith("<!--", i) { return parseComment(i) }
        if startsWith("<![CDATA[", i) {
            // _markedsectionclose = ']\s*]\s*>' searched from i + 3
            var p = i + 3
            while p < n {
                if raw[p] == "]" {
                    var q = p + 1
                    while isSpace(q) { q += 1 }
                    if at(q) == "]" {
                        var r = q + 1
                        while isSpace(r) { r += 1 }
                        if at(r) == ">" { return r + 1 }
                    }
                }
                p += 1
            }
            return -1
        }
        if i + 9 <= n, slice(i, i + 9).lowercased() == "<!doctype" {
            let gt = find(">", from: i + 9)
            return gt < 0 ? -1 : gt + 1
        }
        return parseBogusComment(i)
    }
}

enum VerifyText {
    /// `str.strip()`.
    static func strip(_ s: String) -> String {
        let scalars = Array(s.unicodeScalars)
        var a = 0, b = scalars.count
        while a < b, Py.isSpace(scalars[a]) { a += 1 }
        while b > a, Py.isSpace(scalars[b - 1]) { b -= 1 }
        return String(String.UnicodeScalarView(scalars[a..<b]))
    }

    /// Python's `re.IGNORECASE` on a str pattern, for the letters of "script" and "style".
    static func foldEquals(_ s: Unicode.Scalar, _ letter: Unicode.Scalar) -> Bool {
        if s == letter { return true }
        if s.value < 0x80 { return s.value | 0x20 == letter.value }
        switch letter {
        case "s": return s.value == 0x17F
        case "i": return s.value == 0x130 || s.value == 0x131
        default: return false
        }
    }
}
