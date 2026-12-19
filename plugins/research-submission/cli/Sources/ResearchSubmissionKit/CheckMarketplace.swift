import Foundation

/// Check the plugin dependency declarations of a marketplace (capability marketplace-dependencies, #42): the Swift
/// port of `scripts/check_marketplace.py`.
///
/// `claude plugin validate` accepts a dependency on a plugin of another marketplace even when the hosting marketplace
/// does not list that marketplace in `allowCrossMarketplaceDependenciesOn`. This reports:
/// 1. a dependency on another marketplace that is not on the allowlist, and an allowlist that is not a list of
///    marketplace names;
/// 2. a dependency in a plugin's `plugin.json` that names a marketplace (it belongs in the marketplace entry);
/// 3. a plugin whose `plugin.json` and marketplace entry disagree on the version.
///
/// Exit status: 0 no violation, 1 at least one violation (one line each on stdout), 2 marketplace.json or an existing
/// plugin.json could not be read, is not JSON, or does not have the expected shape (a message on stderr, nothing on
/// stdout). A plugin whose plugin.json does not exist is skipped.
public enum CheckMarketplace {
    public static let allowlistKey = "allowCrossMarketplaceDependenciesOn"

    /// The input is JSON but does not have the shape the checker reads.
    public struct ShapeError: Error, Equatable, CustomStringConvertible {
        public let description: String
        public init(_ description: String) { self.description = description }
    }

    /// The plugin.json of each plugin, by plugin name, in the order the marketplace lists them.
    public typealias Manifests = [(String, JSONValue)]

    typealias CMPy = CheckMarketplacePython

    // MARK: rules

    /// The name and the marketplace of a dependency written as a string or an object; the marketplace is nil if absent
    /// (or null).
    public static func parseDependency(_ dep: JSONValue) -> (name: String, marketplace: JSONValue?) {
        if case let .string(s) = dep {
            // str.partition("@") works on code points, so a combining mark after "@" does not hide it.
            let scalars = s.unicodeScalars
            guard let at = scalars.firstIndex(of: "@") else { return (s, nil) }
            return (String(scalars[..<at]), .string(String(scalars[scalars.index(after: at)...])))
        }
        let name = dep["name"].map(CMPy.str) ?? ""
        let marketplace = dep["marketplace"]
        return (name, marketplace == .null ? nil : marketplace)
    }

    /// The allowlisted marketplace names, and a violation line if the field is malformed.
    public static func allowlist(_ marketplace: JSONValue) -> (names: [JSONValue], problem: String?) {
        guard let value = marketplace[allowlistKey] else { return ([], nil) }
        if let items = value.arrayValue, items.allSatisfy({ $0.stringValue != nil }) {
            return (items, nil)
        }
        return ([], "marketplace.json: \(allowlistKey) must be a list of marketplace names; "
            + "no marketplace is treated as allowlisted")
    }

    /// `x or []` for a value expected to be a list.
    static func list(_ value: JSONValue?) -> [JSONValue] { value?.arrayValue ?? [] }

    /// `holder.get(key)` with JSON null read as absent.
    static func get(_ holder: JSONValue, _ key: String) -> JSONValue? {
        guard let v = holder[key], v != .null else { return nil }
        return v
    }

    /// The violations of a marketplace; `manifests` maps a plugin name to its plugin.json.
    public static func violations(_ marketplace: JSONValue, _ manifests: Manifests) -> [String] {
        let host = get(marketplace, "name")
        let (allowed, problem) = allowlist(marketplace)
        var found = problem.map { [$0] } ?? []
        for entry in list(marketplace["plugins"]) {
            let plugin = entry["name"].map(CMPy.str) ?? "?"
            for dep in list(entry["dependencies"]) {
                let (name, other) = parseDependency(dep)
                guard let other else { continue }
                let fromHost = host.map { CMPy.equal(other, $0) } ?? false
                if !fromHost, !allowed.contains(where: { CMPy.equal($0, other) }) {
                    found.append("\(plugin): dependency \(name) is in marketplace \(CMPy.str(other)), "
                        + "which is not in \(allowlistKey)")
                }
            }
            let manifest = manifests.last(where: { $0.0 == plugin })?.1 ?? .object([])
            for dep in list(manifest["dependencies"]) {
                let (name, other) = parseDependency(dep)
                if let other {
                    found.append("\(plugin): plugin.json dependency \(name) names marketplace \(CMPy.str(other)); "
                        + "declare it in the marketplace entry")
                }
            }
            if let manifestVersion = get(manifest, "version"), let entryVersion = get(entry, "version"),
               !CMPy.equal(manifestVersion, entryVersion) {
                found.append("\(plugin): plugin.json version \(CMPy.str(manifestVersion)) differs from "
                    + "marketplace entry version \(CMPy.str(entryVersion))")
            }
        }
        return found
    }

    // MARK: shape

    static func checkDependencies(_ place: String, _ holder: JSONValue) throws {
        guard let deps = get(holder, "dependencies") else { return }
        guard let items = deps.arrayValue, items.allSatisfy({ $0.stringValue != nil || $0.objectValue != nil }) else {
            throw ShapeError("\(place): dependencies must be a list of strings or objects")
        }
    }

    /// Throw when marketplace.json does not have the shape `load` and `violations` read.
    public static func checkMarketplaceShape(_ marketplace: JSONValue) throws {
        guard marketplace.objectValue != nil else { throw ShapeError("marketplace.json must hold a JSON object") }
        let plugins = get(marketplace, "plugins")
        if let plugins, plugins.arrayValue?.allSatisfy({ $0.objectValue != nil }) != true {
            throw ShapeError("marketplace.json: plugins must be a list of objects")
        }
        for entry in list(plugins) {
            if let name = entry["name"], name.stringValue == nil {
                throw ShapeError("marketplace.json: a plugin entry's name must be a string")
            }
            try checkDependencies("marketplace entry \(entry["name"]?.stringValue ?? "?")", entry)
        }
    }

    /// Throw when a plugin.json does not have the shape `violations` reads.
    public static func checkManifestShapes(_ manifests: Manifests) throws {
        for (name, manifest) in manifests {
            guard manifest.objectValue != nil else { throw ShapeError("plugin.json of \(name) must hold a JSON object") }
            try checkDependencies("plugin.json of \(name)", manifest)
        }
    }

    // MARK: reading

    /// Read marketplace.json under `root` and the plugin.json of every plugin whose source is a relative path.
    /// Errors are `ShapeError` or carry the text the Python script prints for them.
    public static func load(root: String) throws -> (JSONValue, Manifests) {
        let marketplace = try CMPy.loads(CMPy.readText(PyPath.join(root, ".claude-plugin", "marketplace.json")))
        try checkMarketplaceShape(marketplace)
        var manifests: Manifests = []
        for entry in list(marketplace["plugins"]) {
            guard let source = entry["source"]?.stringValue else { continue }
            let path = PyPath.join(root, source, ".claude-plugin", "plugin.json")
            // A plugin without plugin.json is skipped (issue 30 decides how to report it).
            guard CMPy.isFile(path) else { continue }
            let name = entry["name"]?.stringValue ?? "?"
            let manifest = try CMPy.loads(CMPy.readText(path))
            // A repeated name keeps its first position and its last manifest, as a Python dict does.
            if let k = manifests.firstIndex(where: { $0.0 == name }) { manifests[k].1 = manifest } else {
                manifests.append((name, manifest))
            }
        }
        try checkManifestShapes(manifests)
        return (marketplace, manifests)
    }

    /// The default root: the top of the git working tree holding `directory` (the nearest directory upwards that has a
    /// `.git` entry), or nil when there is none. The Python script finds its repository from its own location; a
    /// compiled command has no such location.
    public static func defaultRoot(from directory: String) -> String? {
        var url = URL(fileURLWithPath: directory).standardizedFileURL
        while true {
            if FileManager.default.fileExists(atPath: url.appendingPathComponent(".git").path) { return url.path }
            let parent = url.deletingLastPathComponent()
            if parent.path == url.path { return nil }
            url = parent
        }
    }

    /// Run the check on `root` (nil: the git top level of the current directory).
    public static func run(root: String?, currentDirectory: String = FileManager.default.currentDirectoryPath) -> CommandResult {
        guard let root = root ?? defaultRoot(from: currentDirectory) else {
            return CommandResult(stderr: "cannot find the repository root: \(currentDirectory) is not in a git working tree; "
                + "pass --root DIR\n", status: 2)
        }
        let marketplace: JSONValue, manifests: Manifests
        do {
            (marketplace, manifests) = try load(root: root)
        } catch {
            let text = (error as? ShapeError)?.description ?? (error as? CMPy.Failure)?.message ?? "\(error)"
            return CommandResult(stderr: "cannot read the marketplace under \(PyPath.normalize(root)): \(text)\n", status: 2)
        }
        let found = violations(marketplace, manifests)
        return CommandResult(stdout: found.map { $0 + "\n" }.joined(), status: found.isEmpty ? 0 : 1)
    }
}
