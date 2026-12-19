import Foundation

/// A JSON Schema (draft 2020-12) validator for exactly the keywords `schema/venue.schema.json` uses, giving the
/// errors `jsonschema.Draft202012Validator(schema, format_checker=FormatChecker())` gives, in the same order and
/// with the same messages (jsonschema 4.24). A schema that uses any other keyword is refused when it is loaded,
/// so that a schema change cannot pass silently.
public struct ValidateSchema: @unchecked Sendable {
    /// One step of an error's location: a property name or an array index.
    public enum PathElement: Equatable, Sendable, CustomStringConvertible {
        case key(String)
        case index(Int)
        public var description: String {
            switch self {
            case let .key(k): return k
            case let .index(i): return String(i)
            }
        }
    }

    public struct SchemaError: Equatable, Sendable {
        public let path: [PathElement]
        public let message: String
    }

    /// Keywords that are checked.
    static let validationKeywords: Set<String> = [
        "$ref", "type", "enum", "const", "required", "additionalProperties", "properties", "items", "minItems",
        "minimum", "pattern", "format", "allOf", "oneOf", "if", "then",
    ]
    /// Keywords that only annotate; jsonschema has no validator for them.
    static let annotationKeywords: Set<String> = ["$schema", "$id", "$defs", "title", "description", "default"]
    /// The formats FormatChecker checks for these keywords on this machine's Python (see the report of #42).
    static let formats: Set<String> = ["date", "uri"]
    static let typeNames: Set<String> = ["object", "array", "string", "integer", "number", "boolean", "null"]

    let root: JSONValue
    var patterns: [String: ValidatePy.Regex] = [:]

    /// Check the schema once and compile its patterns; a keyword this validator does not implement stops.
    public init(_ schema: JSONValue) throws {
        root = schema
        try check(schema, at: "#")
    }

    private mutating func check(_ s: JSONValue, at where_: String) throws {
        switch s {
        case .bool: return
        case let .object(pairs):
            for (k, v) in pairs {
                let here = where_ + "/" + k
                if Self.annotationKeywords.contains(k) {
                    if k == "$defs" {
                        guard case let .object(defs) = v else { throw refuse(here, "$defs is not an object") }
                        for (name, sub) in defs { try check(sub, at: here + "/" + name) }
                    }
                    continue
                }
                guard Self.validationKeywords.contains(k) else { throw refuse(here, "keyword '\(k)' is not supported") }
                switch k {
                case "properties":
                    guard case let .object(props) = v else { throw refuse(here, "properties is not an object") }
                    for (name, sub) in props { try check(sub, at: here + "/" + name) }
                case "items", "additionalProperties", "if", "then":
                    try check(v, at: here)
                case "allOf", "oneOf":
                    guard case let .array(subs) = v, !subs.isEmpty else { throw refuse(here, "\(k) is not a non-empty array") }
                    for (n, sub) in subs.enumerated() { try check(sub, at: here + "/\(n)") }
                case "$ref":
                    guard let ref = v.stringValue, ref.hasPrefix("#/$defs/"),
                          root["$defs"]?[String(ref.dropFirst(8))] != nil, !ref.dropFirst(8).contains("/") else {
                        throw refuse(here, "only references of the form #/$defs/<name> to an existing definition are supported")
                    }
                case "type":
                    let names: [JSONValue] = v.arrayValue ?? [v]
                    for n in names {
                        guard let name = n.stringValue, Self.typeNames.contains(name) else { throw refuse(here, "unknown type \(n.dumps())") }
                    }
                case "format":
                    guard let f = v.stringValue, Self.formats.contains(f) else { throw refuse(here, "format \(v.dumps()) is not supported") }
                case "pattern":
                    guard let p = v.stringValue else { throw refuse(here, "pattern is not a string") }
                    do { patterns[p] = try ValidatePy.Regex(checking: p) } catch { throw refuse(here, "pattern does not compile") }
                case "required":
                    guard let names = v.arrayValue, names.allSatisfy({ $0.stringValue != nil }) else { throw refuse(here, "required is not a list of names") }
                case "enum":
                    guard v.arrayValue != nil else { throw refuse(here, "enum is not an array") }
                case "minItems", "minimum":
                    switch v {
                    case .int, .double: break
                    default: throw refuse(here, "\(k) is not a number")
                    }
                default: break
                }
            }
        default:
            throw refuse(where_, "a schema must be an object or a boolean")
        }
    }

    private func refuse(_ location: String, _ why: String) -> CommandStop {
        CommandStop(1, "schema/venue.schema.json: \(location): \(why); the validate command implements only the keywords this schema used when it was ported (#42)")
    }

    // MARK: validation

    /// `sorted(validator.iter_errors(instance), key=lambda e: list(e.path))`.
    public func errors(_ instance: JSONValue) -> [SchemaError] {
        let found = iterErrors(instance, root, path: [])
        return found.enumerated().sorted { a, b in
            let c = Self.compare(a.element.path, b.element.path)
            return c != 0 ? c < 0 : a.offset < b.offset
        }.map(\.element)
    }

    /// Python's list comparison of two paths; an int and a str at the same place do not occur here (the same
    /// value cannot be both an array and an object), so they are ordered strings first.
    static func compare(_ a: [PathElement], _ b: [PathElement]) -> Int {
        for (x, y) in zip(a, b) {
            switch (x, y) {
            case let (.key(p), .key(q)):
                if p != q { return ValidatePy.less(p, q) ? -1 : 1 }
            case let (.index(p), .index(q)):
                if p != q { return p < q ? -1 : 1 }
            case (.key, .index): return -1
            case (.index, .key): return 1
            }
        }
        return a.count == b.count ? 0 : (a.count < b.count ? -1 : 1)
    }

    func isValid(_ instance: JSONValue, _ schema: JSONValue) -> Bool {
        iterErrors(instance, schema, path: []).isEmpty
    }

    func resolve(_ ref: String) -> JSONValue {
        root["$defs"]![String(ref.dropFirst(8))]!
    }

    func iterErrors(_ instance: JSONValue, _ schema: JSONValue, path: [PathElement]) -> [SchemaError] {
        switch schema {
        case .bool(true): return []
        case .bool(false):
            return [SchemaError(path: path, message: "False schema does not allow \(ValidatePy.repr(instance))")]
        default: break
        }
        guard case let .object(keywords) = schema else { return [] }
        var out: [SchemaError] = []
        func fail(_ message: String) { out.append(SchemaError(path: path, message: message)) }
        let r = ValidatePy.repr
        for (k, v) in keywords {
            switch k {
            case "$ref":
                out += iterErrors(instance, resolve(v.stringValue!), path: path)
            case "type":
                let types = (v.arrayValue ?? [v]).compactMap(\.stringValue)
                if !types.contains(where: { Self.isType(instance, $0) }) {
                    fail("\(r(instance)) is not of type \(types.map { ValidatePy.reprString($0) }.joined(separator: ", "))")
                }
            case "enum":
                if !v.arrayValue!.contains(where: { Self.equal($0, instance) }) {
                    fail("\(r(instance)) is not one of \(r(v))")
                }
            case "const":
                if !Self.equal(instance, v) { fail("\(r(v)) was expected") }
            case "required":
                if case let .object(pairs) = instance {
                    for name in v.arrayValue!.compactMap(\.stringValue) where !pairs.contains(where: { $0.0 == name }) {
                        fail("\(ValidatePy.reprString(name)) is a required property")
                    }
                }
            case "additionalProperties":
                guard case let .object(pairs) = instance else { break }
                let declared = keywords.first(where: { $0.0 == "properties" })?.1.objectValue?.map(\.0) ?? []
                let extras = pairs.map(\.0).filter { !declared.contains($0) }.sorted(by: ValidatePy.less)
                if case .object = v {
                    for extra in extras {
                        out += iterErrors(instance[extra]!, v, path: path + [.key(extra)])
                    }
                } else if !ValidatePy.truthy(v), !extras.isEmpty {
                    let verb = extras.count == 1 ? "was" : "were"
                    fail("Additional properties are not allowed (\(extras.map { ValidatePy.reprString($0) }.joined(separator: ", ")) \(verb) unexpected)")
                }
            case "properties":
                guard case let .object(pairs) = instance else { break }
                for (name, sub) in v.objectValue! {
                    if let value = pairs.first(where: { $0.0 == name })?.1 {
                        out += iterErrors(value, sub, path: path + [.key(name)])
                    }
                }
            case "items":
                guard case let .array(items) = instance else { break }
                for (n, item) in items.enumerated() { out += iterErrors(item, v, path: path + [.index(n)]) }
            case "minItems":
                if case let .array(items) = instance, Self.number(v).map({ Double(items.count) < $0 }) == true {
                    let message = Self.equal(v, .int(1)) ? "should be non-empty" : "is too short"
                    fail("\(r(instance)) \(message)")
                }
            case "minimum":
                if let x = Self.number(instance), let m = Self.number(v), x < m {
                    fail("\(r(instance)) is less than the minimum of \(r(v))")
                }
            case "pattern":
                if case let .string(s) = instance, let p = v.stringValue, !(patterns[p]!.search(s)) {
                    fail("\(r(instance)) does not match \(ValidatePy.reprString(p))")
                }
            case "format":
                if case let .string(s) = instance, let f = v.stringValue, !ValidateFormats.check(s, format: f) {
                    fail("\(r(instance)) is not a \(ValidatePy.reprString(f))")
                }
            case "allOf":
                for sub in v.arrayValue! { out += iterErrors(instance, sub, path: path) }
            case "oneOf":
                let subs = v.arrayValue!
                var all: [SchemaError] = []
                var firstValid: Int?
                for (n, sub) in subs.enumerated() {
                    let errs = iterErrors(instance, sub, path: path)
                    if errs.isEmpty { firstValid = n; break }
                    all += errs
                }
                guard let first = firstValid else {
                    fail("\(r(instance)) is not valid under any of the given schemas")
                    break
                }
                var more = subs[(first + 1)...].filter { isValid(instance, $0) }
                if !more.isEmpty {
                    more.append(subs[first])
                    fail("\(r(instance)) is valid under each of \(more.map(r).joined(separator: ", "))")
                }
            case "if":
                if isValid(instance, v) {
                    if let then = keywords.first(where: { $0.0 == "then" })?.1 { out += iterErrors(instance, then, path: path) }
                }
            default:
                break  // annotations, and "then" (applied by "if")
            }
        }
        return out
    }

    // MARK: types and equality (jsonschema's type checker and `_utils.equal`)

    static func number(_ v: JSONValue) -> Double? {
        switch v {
        case let .int(i): return Double(i)
        case let .double(d): return d
        default: return nil
        }
    }

    static func isType(_ v: JSONValue, _ type: String) -> Bool {
        switch (type, v) {
        case ("object", .object), ("array", .array), ("string", .string), ("null", .null), ("boolean", .bool): return true
        case ("number", .int), ("number", .double), ("integer", .int): return true
        case let ("integer", .double(d)): return d.isFinite && d == d.rounded()
        default: return false
        }
    }

    /// Equality with `bool` kept apart from numbers, recursively.
    static func equal(_ a: JSONValue, _ b: JSONValue) -> Bool {
        switch (a, b) {
        case let (.string(x), .string(y)): return x == y
        case (.string, _), (_, .string): return false
        case let (.array(x), .array(y)): return x.count == y.count && zip(x, y).allSatisfy { equal($0, $1) }
        case let (.object(x), .object(y)):
            return x.count == y.count && x.allSatisfy { pair in y.first(where: { $0.0 == pair.0 }).map { equal(pair.1, $0.1) } ?? false }
        case let (.bool(x), .bool(y)): return x == y
        case (.bool, _), (_, .bool): return false
        case (.null, .null): return true
        default:
            if let x = number(a), let y = number(b) { return x == y }
            return false
        }
    }
}

/// The two formats the schema uses, checked as this machine's jsonschema checks them: `date` by
/// `re.fullmatch(r"^\d{4}-\d{2}-\d{2}$", s, re.ASCII)` plus `date.fromisoformat`, and `uri` by
/// `rfc3986_validator.validate_rfc3986(s, rule="URI")` (rfc3987 is not installed, so it is not the checker).
enum ValidateFormats {
    static let datePattern = ValidatePy.Regex("\\A[0-9]{4}-[0-9]{2}-[0-9]{2}\\z")

    /// `rfc3986_validator.URI_RE_COMP`, with its verbose whitespace and comments removed and `{,n}` written `{0,n}`
    /// (checked equal to the original with Python's `re._parser`).
    static let uriPattern = ValidatePy.Regex(uriSource)

    static func check(_ s: String, format: String) -> Bool {
        switch format {
        case "date":
            guard datePattern.search(s) else { return false }
            return (try? ValidatePy.fromISOFormat(s)) != nil
        case "uri":
            return uriPattern.matchAtStart(s)
        default:
            return true
        }
    }

    static let uriSource = ##"""
^[a-zA-Z][a-zA-Z0-9+.-]*:(?://(?:(?:[a-zA-Z0-9_.~\-!$&'()*+,;=:]|%[0-9A-Fa-f]{2})*@)?(?:\[(?:(?:(?:[0-9A-Fa-f]{1,4}:){6}(?:[0-9A-Fa-f]{1,4}:[0-9A-Fa-f]{1,4}|(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?))|::(?:[0-9A-Fa-f]{1,4}:){5}(?:[0-9A-Fa-f]{1,4}:[0-9A-Fa-f]{1,4}|(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?))|(?:[0-9A-Fa-f]{1,4})?::(?:[0-9A-Fa-f]{1,4}:){4}(?:[0-9A-Fa-f]{1,4}:[0-9A-Fa-f]{1,4}|(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?))|(?:(?:[0-9A-Fa-f]{1,4}:)?[0-9A-Fa-f]{1,4})?::(?:[0-9A-Fa-f]{1,4}:){3}(?:[0-9A-Fa-f]{1,4}:[0-9A-Fa-f]{1,4}|(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?))|(?:(?:[0-9A-Fa-f]{1,4}:){0,2}[0-9A-Fa-f]{1,4})?::(?:[0-9A-Fa-f]{1,4}:){2}(?:[0-9A-Fa-f]{1,4}:[0-9A-Fa-f]{1,4}|(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?))|(?:(?:[0-9A-Fa-f]{1,4}:){0,3}[0-9A-Fa-f]{1,4})?::(?:[0-9A-Fa-f]{1,4}:)(?:[0-9A-Fa-f]{1,4}:[0-9A-Fa-f]{1,4}|(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?))|(?:(?:[0-9A-Fa-f]{1,4}:){0,4}[0-9A-Fa-f]{1,4})?::(?:[0-9A-Fa-f]{1,4}:[0-9A-Fa-f]{1,4}|(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?))|(?:(?:[0-9A-Fa-f]{1,4}:){0,5}[0-9A-Fa-f]{1,4})?::[0-9A-Fa-f]{1,4}|(?:(?:[0-9A-Fa-f]{1,4}:){0,6}[0-9A-Fa-f]{1,4})?::)|v[0-9A-Fa-f]+\.[a-zA-Z0-9_.~\-!$&'()*+,;=:]+)\]|(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)|(?:[a-zA-Z0-9_.~\-!$&'()*+,;=]|%[0-9A-Fa-f]{2})*)(?::[0-9]*)?(?:/(?:[a-zA-Z0-9_.~\-!$&'()*+,;=:@]|%[0-9A-Fa-f]{2})*)*|/(?:(?:[a-zA-Z0-9_.~\-!$&'()*+,;=:@]|%[0-9A-Fa-f]{2})+(?:/(?:[a-zA-Z0-9_.~\-!$&'()*+,;=:@]|%[0-9A-Fa-f]{2})*)*)?|(?:[a-zA-Z0-9_.~\-!$&'()*+,;=:@]|%[0-9A-Fa-f]{2})+(?:/(?:[a-zA-Z0-9_.~\-!$&'()*+,;=:@]|%[0-9A-Fa-f]{2})*)*|)(?:\?(?:[a-zA-Z0-9_.~\-!$&'()*+,;=:@/?]|%[0-9A-Fa-f]{2})*)?(?:\#(?:[a-zA-Z0-9_.~\-!$&'()*+,;=:@/?]|%[0-9A-Fa-f]{2})*)?$
"""##
}
