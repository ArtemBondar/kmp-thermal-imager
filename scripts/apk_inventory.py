#!/usr/bin/env python3
"""Produce a read-only, reproducible inventory without extracting APK contents."""
import argparse
import hashlib
import json
import zipfile
from pathlib import Path

EXPECTED_SHA256 = "383f16c04406e5c7b5bf2d73c32774c49729f61bceb77ba63d4de9c580fb99d1"


def inventory(path: Path) -> dict:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    sha = digest.hexdigest()
    with zipfile.ZipFile(path) as archive:
        entries = sorted(
            ({"name": item.filename, "size": item.file_size, "compressed_size": item.compress_size}
             for item in archive.infolist() if not item.is_dir()),
            key=lambda item: item["name"],
        )
    return {"file": path.name, "size": path.stat().st_size, "sha256": sha,
            "matches_specification_sha256": sha == EXPECTED_SHA256, "entries": entries}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    args = parser.parse_args()
    try:
        print(json.dumps(inventory(args.apk), indent=2))
    except (OSError, zipfile.BadZipFile) as exc:
        parser.exit(1, f"Cannot inventory APK: {exc}\n")


if __name__ == "__main__":
    main()
