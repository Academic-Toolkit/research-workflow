#!/usr/bin/env python3
"""Check the plugin dependency declarations of a marketplace.

Capability marketplace-dependencies. `claude plugin validate` accepts a dependency on a plugin of another
marketplace even when the hosting marketplace does not list that marketplace in
`allowCrossMarketplaceDependenciesOn`. What happens next depends on where the dependency is declared: in the
marketplace entry, `claude plugin install` refuses the install; in the plugin's `plugin.json`, the install
completes without the dependency and the plugin fails to load. This script reports:

1. a dependency on another marketplace that is not on the allowlist, and an allowlist that is not a list of
   marketplace names;
2. a dependency in a plugin's `plugin.json` that names a marketplace (it belongs in the marketplace entry);
3. a plugin whose `plugin.json` and marketplace entry disagree on the version.

Usage: check_marketplace.py [--root DIR]      DIR holds .claude-plugin/marketplace.json (default: the repository root)
Exit status: 0 no violation, 1 at least one violation (one line each on stdout), 2 marketplace.json or an existing
plugin.json could not be read, is not JSON, or does not have the expected shape (a message on stderr, nothing on
stdout). A plugin whose plugin.json does not exist is skipped.
"""
import argparse
import json
import sys
from pathlib import Path

DEFAULT_ROOT = Path(__file__).resolve().parents[3]
ALLOWLIST = "allowCrossMarketplaceDependenciesOn"


class ShapeError(ValueError):
    """The input is JSON but does not have the shape the checker reads."""


def parse_dependency(dep):
    """Return (name, marketplace) of a dependency written as a string or an object; marketplace is None if absent."""
    if isinstance(dep, str):
        name, at, marketplace = dep.partition("@")
        return name, (marketplace if at else None)
    return str(dep.get("name", "")), dep.get("marketplace")


def allowlist(marketplace):
    """Return (names, problem): the allowlisted marketplace names, and a violation line if the field is malformed."""
    if ALLOWLIST not in marketplace:
        return [], None
    value = marketplace[ALLOWLIST]
    if isinstance(value, list) and all(isinstance(item, str) for item in value):
        return value, None
    return [], f"marketplace.json: {ALLOWLIST} must be a list of marketplace names; no marketplace is treated as allowlisted"


def violations(marketplace, manifests):
    """Violations of a marketplace dict; `manifests` maps a plugin name to its plugin.json dict."""
    host = marketplace.get("name")
    allowed, problem = allowlist(marketplace)
    found = [problem] if problem else []
    for entry in marketplace.get("plugins") or []:
        plugin = entry.get("name", "?")
        for dep in entry.get("dependencies") or []:
            name, other = parse_dependency(dep)
            if other is not None and other != host and other not in allowed:
                found.append(f"{plugin}: dependency {name} is in marketplace {other}, "
                             f"which is not in {ALLOWLIST}")
        manifest = manifests.get(plugin) or {}
        for dep in manifest.get("dependencies") or []:
            name, other = parse_dependency(dep)
            if other is not None:
                found.append(f"{plugin}: plugin.json dependency {name} names marketplace {other}; "
                             f"declare it in the marketplace entry")
        manifest_version, entry_version = manifest.get("version"), entry.get("version")
        if manifest_version is not None and entry_version is not None and manifest_version != entry_version:
            found.append(f"{plugin}: plugin.json version {manifest_version} differs from "
                         f"marketplace entry version {entry_version}")
    return found


def check_dependencies(where, holder):
    deps = holder.get("dependencies")
    if deps is None:
        return
    if not isinstance(deps, list) or not all(isinstance(d, (str, dict)) for d in deps):
        raise ShapeError(f"{where}: dependencies must be a list of strings or objects")


def check_marketplace_shape(marketplace):
    """Raise ShapeError when marketplace.json does not have the shape `load` and `violations` read."""
    if not isinstance(marketplace, dict):
        raise ShapeError("marketplace.json must hold a JSON object")
    plugins = marketplace.get("plugins")
    if plugins is not None and (not isinstance(plugins, list) or not all(isinstance(p, dict) for p in plugins)):
        raise ShapeError("marketplace.json: plugins must be a list of objects")
    for entry in plugins or []:
        if "name" in entry and not isinstance(entry["name"], str):
            raise ShapeError("marketplace.json: a plugin entry's name must be a string")
        check_dependencies(f"marketplace entry {entry.get('name', '?')}", entry)


def check_manifest_shapes(manifests):
    """Raise ShapeError when a plugin.json does not have the shape `violations` reads."""
    for name, manifest in manifests.items():
        if not isinstance(manifest, dict):
            raise ShapeError(f"plugin.json of {name} must hold a JSON object")
        check_dependencies(f"plugin.json of {name}", manifest)


def load(root):
    """Read marketplace.json under `root` and the plugin.json of every plugin whose source is a relative path."""
    marketplace = json.loads((root / ".claude-plugin" / "marketplace.json").read_text(encoding="utf-8"))
    check_marketplace_shape(marketplace)
    manifests = {}
    for entry in marketplace.get("plugins") or []:
        source = entry.get("source")
        if not isinstance(source, str):
            continue
        path = root / source / ".claude-plugin" / "plugin.json"
        if path.is_file():  # a plugin without plugin.json is skipped (issue 30 decides how to report it)
            manifests[entry.get("name", "?")] = json.loads(path.read_text(encoding="utf-8"))
    check_manifest_shapes(manifests)
    return marketplace, manifests


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--root", type=Path, default=DEFAULT_ROOT,
                        help="directory that holds .claude-plugin/marketplace.json (default: the repository root)")
    args = parser.parse_args(argv)
    try:
        marketplace, manifests = load(args.root)
    except (OSError, ValueError, RecursionError) as exc:
        print(f"cannot read the marketplace under {args.root}: {exc}", file=sys.stderr)
        return 2
    found = violations(marketplace, manifests)
    for line in found:
        print(line)
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
