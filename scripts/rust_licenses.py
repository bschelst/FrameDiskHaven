#!/usr/bin/env python3
# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
"""Writes the licenses of all Rust libraries that are in the app to one file.

usage: scripts/rust_licenses.py OUTPUT_FILE
"""
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TARGETS = ("x86_64-unknown-linux-gnu", "aarch64-unknown-linux-gnu")


def used_packages():
    found = {}
    for target in TARGETS:
        raw = subprocess.run(["cargo", "metadata", "--format-version", "1", "--locked", "--filter-platform", target],
                             cwd=ROOT, check=True, capture_output=True).stdout
        data = json.loads(raw)
        nodes = {node["id"]: node for node in data["resolve"]["nodes"]}
        todo = list(data["workspace_members"])
        seen = set()
        while todo:
            item = todo.pop()
            if item in seen:
                continue
            seen.add(item)
            # test tools are not in the app
            todo += [dep["pkg"] for dep in nodes[item]["deps"] if any(kind["kind"] != "dev" for kind in dep["dep_kinds"])]
        found.update({p["id"]: p for p in data["packages"] if p["id"] in seen and p["source"]})
    return sorted(found.values(), key=lambda p: (p["name"], p["version"]))


def texts_of(package):
    folder = Path(package["manifest_path"]).parent
    names = ("license", "licence", "copying", "notice", "unlicense")
    return [(f.name, f.read_text(errors="replace").strip()) for f in sorted(folder.iterdir())
            if f.is_file() and f.name.lower().startswith(names)]


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    parts = ["Rust libraries in FrameDiskHaven. The source of each one is at the address next to its name.\n"
             "The text of MPL-2.0, for the godot libraries, is at https://www.mozilla.org/MPL/2.0/\n"]
    for package in used_packages():
        where = f"https://crates.io/crates/{package['name']}/{package['version']}"
        parts.append(f"{'=' * 78}\n{package['name']} {package['version']}  ({package['license'] or 'see below'})\n{where}\n")
        texts = texts_of(package)
        if not texts:
            print(f"no license text in {package['name']}, only the name of it", file=sys.stderr)
        parts += [f"--- {name}\n\n{text}\n" for name, text in texts]
    Path(sys.argv[1]).write_text("\n".join(parts))


if __name__ == "__main__":
    main()
