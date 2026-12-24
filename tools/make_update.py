#!/usr/bin/env python3
"""Lays out build/release: the archives people install from, the single files the game updates
itself with, and update.json, which describes them. Usage: make_update.py VERSION"""
import hashlib
import json
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"
# Must match FILES in scripts/updater.gd.
FILES = {
    "steam-frame": ["frame-darts.arm64", "frame-darts.pck", "launch.sh", "vrpreferences.json"],
    "windows": ["FrameDarts.exe", "FrameDarts.pck"],
}


def main():
    version = sys.argv[1]
    out = BUILD / "release"
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir(parents=True)
    platforms = {}
    for platform, names in FILES.items():
        platforms[platform] = []
        for name in names:
            source = BUILD / platform / name
            asset = f"update-{platform}-{name}"
            shutil.copyfile(source, out / asset)
            data = source.read_bytes()
            platforms[platform].append({"name": name, "asset": asset, "size": len(data),
                                        "sha256": hashlib.sha256(data).hexdigest()})
    for archive in ("frame-darts-steam-frame.tar.gz", "frame-darts-windows.zip"):
        shutil.copyfile(BUILD / "dist" / archive, out / archive)
    (out / "update.json").write_text(json.dumps({"version": version, "platforms": platforms}, indent=1) + "\n")
    print(f"build/release is ready for v{version}")


if __name__ == "__main__":
    main()
