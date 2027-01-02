#!/usr/bin/env python3
"""Collect the license texts of everything compiled into the Mac app.

Usage: licenses.py OUT.txt [METADATA.json]   (the metadata comes from cargo when left out)
"""
import json
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
PROGRAM = "sc98-desktop"
FREE = {"MIT", "MIT-0", "Apache-2.0", "Zlib", "0BSD", "BSD-2-Clause", "BSD-3-Clause", "ISC", "Unlicense", "Unicode-3.0", "CC0-1.0"}


def read_metadata():
    command = ["cargo", "metadata", "--locked", "--format-version", "1", "--filter-platform", "aarch64-apple-darwin",
               "--manifest-path", str(ROOT / "rust/Cargo.toml")]
    return json.loads(subprocess.run(command, check=True, stdout=subprocess.PIPE).stdout)


def compiled_in(metadata):
    """The packages in the program itself: no build tools, no test helpers."""
    packages = {p["id"]: p for p in metadata["packages"]}
    nodes = {n["id"]: n for n in metadata["resolve"]["nodes"]}
    todo = [i for i, p in packages.items() if p["name"] == PROGRAM]
    seen = set()
    while todo:
        package = todo.pop()
        if package in seen:
            continue
        seen.add(package)
        for dep in nodes[package]["deps"]:
            if any(kind["kind"] is None for kind in dep["dep_kinds"]):
                todo.append(dep["pkg"])
    return sorted((packages[i] for i in seen if packages[i]["source"]), key=lambda p: (p["name"], p["version"]))


def choice_is_free(expression):
    """True when one side of every choice is a license we accept."""
    flat = expression.replace("(", " ").replace(")", " ").replace("/", " OR ")
    return all(any(re.sub(r"\s+WITH\s+\S+", "", option).strip() in FREE for option in part.split(" OR "))
               for part in flat.split(" AND "))


def texts(package):
    folder = pathlib.Path(package["manifest_path"]).parent
    names = re.compile(r"(?i)^(licen[sc]e|copying|unlicense|notice)([-_.].*)?$")
    return [f for f in sorted(folder.iterdir()) if f.is_file() and names.match(f.name)]


def main():
    out = pathlib.Path(sys.argv[1])
    metadata = json.loads(pathlib.Path(sys.argv[2]).read_text()) if len(sys.argv) > 2 else read_metadata()
    packages = compiled_in(metadata)
    if not packages:
        raise SystemExit("licenses: found no packages")
    mit = (ROOT / "LICENSE").read_text().split("\n\n", 2)[2]
    parts = ["SolidCraft 98 contains these open-source packages. Their licenses follow.\n"]
    for p in packages:
        expression = p["license"] or ""
        if not choice_is_free(expression):
            raise SystemExit(f"licenses: {p['name']} is under {expression or 'no named license'}")
        parts.append("=" * 72 + f"\n{p['name']} {p['version']}   {expression}\n{p['repository'] or ''}\n")
        found = texts(p)
        if found:
            parts += [f.read_text(errors="replace").strip() + "\n" for f in found]
        elif "MIT" in expression:
            authors = ", ".join(re.sub(r"\s*<.*?>", "", a) for a in p["authors"]) or f"the {p['name']} authors"
            parts.append(f"MIT License\n\nCopyright (c) {authors}\n\n{mit.strip()}\n")
        else:
            raise SystemExit(f"licenses: {p['name']} ({expression}) has no license text")
    out.write_text("\n".join(parts))
    print(f"{len(packages)} packages, {out.stat().st_size} bytes of license texts")


if __name__ == "__main__":
    main()
