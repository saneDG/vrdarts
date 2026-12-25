#!/usr/bin/env python3
"""Prepares the freely licensed music and hall recordings. See assets/music/CREDITS.txt.

Usage: import_audio.py FOLDER, where FOLDER holds the original files listed below. Needs ffmpeg."""
import subprocess
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1] / "assets"
RATE = 44100
MUSIC = {"spinning_tavern": "spinning_tavern.ogg", "night_town": "night_town.ogg", "tavern_in_the_mist": "0ad_Tavern_in_the_Mist.ogg",
         "mountain_idyll": "0ad_Mountain_Idyll.ogg", "sylvan_waltz": "sylvan_waltz.ogg", "kings_feast": "kings_feast.ogg"}


def seconds(path):
    return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path],
                                capture_output=True, text=True, check=True).stdout)


def music(source):
    for name, file in MUSIC.items():
        path = str(source / file)
        end = seconds(path)
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", path, "-map_metadata", "-1", "-af",
                        f"loudnorm=I=-20:TP=-2:LRA=9,afade=t=in:d=0.4,afade=t=out:st={end - 3:.2f}:d=3", "-ar", str(RATE),
                        "-c:a", "libvorbis", "-q:a", "3", str(ROOT / "music" / f"{name}.ogg")], check=True)


def loop(source, name, start, length, filters, loud, cross=2.0):
    """Cuts a piece that can go round for ever: its end fades over its beginning."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-ss", str(start), "-t", str(length + cross), "-i", str(source), "-af", filters,
                          "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, np.float32).astype(np.float64)
    c = int(cross * RATE)
    n = len(x) - c
    fade = np.sqrt(np.linspace(0, 1, c))
    y = x[:n].copy()
    y[:c] = y[:c] * fade + x[n:] * fade[::-1]
    y *= loud / np.sqrt((y ** 2).mean())
    y = np.tanh(y)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-", "-c:a", "libvorbis",
                    "-q:a", "4", str(ROOT / "sounds" / f"{name}.ogg")], input=y.astype(np.float32).tobytes(), check=True)


def main():
    source = Path(sys.argv[1])
    music(source)
    # Softened: a fire a few metres away, guests at the far end of the hall, and a night outside.
    loop(source / "fireplace.ogg", "fire", 0.3, 23, "highpass=f=70,lowpass=f=6500", 0.035)
    far = "highpass=f=140,lowpass=f=1900,aecho=0.8:0.7:45|90:0.25|0.15"
    loop(source / "coffee-shop.ogg", "guests_a", 0.2, 14.5, far, 0.035)
    loop(source / "coffee-shop.ogg", "guests_b", 3.1, 11.2, far, 0.035)
    loop(source / "summer-night.ogg", "night", 1, 44, "highpass=f=200,lowpass=f=5200", 0.030, 3.0)


main()
