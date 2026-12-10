#!/usr/bin/env python3
"""Which YAML files under venues/ are venue records.

An Ursatz (see docs/spectra/specs/venue-ursatz) lives beside a venue record and is also YAML.
Every tool that enumerates venue records uses the functions below, so that an Ursatz file is
never read as a record.
"""
from pathlib import Path

URSATZ_LIST_SUFFIX = ".ursatz.yaml"
URSATZ_DIR_SUFFIX = ".ursatz"


def is_ursatz_file(path) -> bool:
    """True when the file name ends with .ursatz.yaml or a directory component ends with .ursatz."""
    path = Path(path)
    if path.name.endswith(URSATZ_LIST_SUFFIX):
        return True
    return any(part.endswith(URSATZ_DIR_SUFFIX) for part in path.parts[:-1])


def venue_record_files(root) -> list:
    """Every venue record under <root>/venues, sorted, with Ursatz files left out."""
    venues = Path(root) / "venues"
    return sorted(p for p in venues.rglob("*.yaml") if not is_ursatz_file(p.relative_to(venues)))
