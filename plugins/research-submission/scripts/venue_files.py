#!/usr/bin/env python3
"""Which YAML files under venues/ are venue records.

An Ursatz (see docs/spectra/specs/venue-ursatz) lives beside a venue record and is also YAML.
Every tool that enumerates venue records takes Ursatz files out with the functions below, and
changes nothing else about how it enumerates: the record validator keeps its glob (hidden files
are not read, symlinked directories are followed) and the freshness script keeps its rglob.
"""
from pathlib import Path

URSATZ_LIST_SUFFIX = ".ursatz.yaml"
URSATZ_DIR_SUFFIX = ".ursatz"


def is_ursatz_file(path) -> bool:
    """For a path RELATIVE TO venues/: its name ends with .ursatz.yaml, or a directory in it ends with .ursatz."""
    path = Path(path)
    if path.name.endswith(URSATZ_LIST_SUFFIX):
        return True
    return any(part.endswith(URSATZ_DIR_SUFFIX) for part in path.parts[:-1])


def is_ursatz_argument(path) -> bool:
    """For a path someone typed: judged by the part below its last `venues` directory.

    A directory ABOVE venues/ whose name ends with .ursatz (a checkout, a worktree) says nothing
    about the file. Without a `venues` directory in the path, only the file name is looked at.
    """
    parts = Path(path).parts
    if "venues" in parts[:-1]:
        index = len(parts) - 1 - parts[::-1].index("venues")
        return is_ursatz_file(Path(*parts[index + 1:]))
    return Path(path).name.endswith(URSATZ_LIST_SUFFIX)


def without_ursatz(paths, venues) -> list:
    """The given paths, all under the directory `venues`, with Ursatz files left out. Order is kept."""
    venues = Path(venues)
    return [path for path in paths if not is_ursatz_file(Path(path).relative_to(venues))]
