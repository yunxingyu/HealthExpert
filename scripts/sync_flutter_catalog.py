#!/usr/bin/env python3
"""Syncs the health catalog into the Flutter renderer as a bundled asset.

`renderers/flutter/assets/catalog.json` is a byte-for-byte copy of
`catalogs/a2ui-health/catalog.json`, which stays the one source: the package
cannot reference a file outside its own directory, so it carries a generated
copy, and `--check` is how drift is caught.

    python scripts/sync_flutter_catalog.py            # write
    python scripts/sync_flutter_catalog.py --check    # fail if the copy is stale
"""

from __future__ import annotations

import argparse
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCE = ROOT / "catalogs" / "a2ui-health" / "catalog.json"
TARGET = ROOT / "renderers" / "flutter" / "assets" / "catalog.json"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check", action="store_true", help="exit non-zero if the bundled copy is stale"
    )
    args = parser.parse_args()

    source = SOURCE.read_bytes()
    if args.check:
        if not TARGET.exists() or TARGET.read_bytes() != source:
            stale = TARGET.relative_to(ROOT).as_posix()
            print(
                f"catalog drift: {stale} is stale, run scripts/sync_flutter_catalog.py",
                file=sys.stderr,
            )
            return 1
        return 0

    TARGET.parent.mkdir(parents=True, exist_ok=True)
    TARGET.write_bytes(source)
    print(
        f"synced {SOURCE.relative_to(ROOT).as_posix()} -> "
        f"{TARGET.relative_to(ROOT).as_posix()}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
