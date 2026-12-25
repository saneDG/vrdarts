#!/usr/bin/env python3
"""Composes the radio's five pieces and records them with the FluidR3 GM instruments.

Needs numpy, scipy, mido, ffmpeg, fluidsynth and FluidR3_GM.sf2 (Ubuntu: fluid-soundfont-gm).
Usage: make_music.py [piece ...]"""
import random
import re
import subprocess
import sys
import tempfile
from pathlib import Path

import mido
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, fftconvolve, sosfilt

OUT = Path(__file__).resolve().parents[1] / "assets" / "music"
FONT = "/usr/share/sounds/sf2/FluidR3_GM.sf2"
RATE = 44100
NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
NYLON, STEEL, BASS, STRINGS, CHOIR, FLUTE, RECORDER, HARP, CELESTA, VIBES, WARM, PIZZ, CLARINET = \
    24, 25, 32, 48, 52, 73, 74, 46, 8, 11, 89, 45, 71


def pitch(name):
    m = re.fullmatch(r"([A-G])([#b]?)(\d)", name)
    return NAMES[m[1]] + {"#": 1, "b": -1, "": 0}[m[2]] + 12 * (int(m[3]) + 1)


class Piece:
    def __init__(self, bpm, seed):
        self.bpm, self.events, self.channels, self.end = bpm, [], {}, 0
        self.r = random.Random(seed)

    def voice(self, name, program, volume, pan=64):
        channel = [c for c in range(16) if c != 9][len(self.channels)]
        self.channels[name] = channel
        self.events += [(0, 0, mido.Message("program_change", channel=channel, program=program)),
                        (0, 0, mido.Message("control_change", channel=channel, control=7, value=volume)),
                        (0, 0, mido.Message("control_change", channel=channel, control=10, value=pan)),
                        (0, 0, mido.Message("control_change", channel=channel, control=91, value=60))]

    def note(self, voice, beat, length, p, loud, loose=0.012):
        """One note. Nobody plays exactly on the beat or equally loud, so neither does this."""
        p = pitch(p) if isinstance(p, str) else p
        at = max(0.0, beat + self.r.gauss(0, loose))
        loud = int(min(120, max(8, loud * self.r.uniform(0.88, 1.10))))
        c = self.channels[voice] if voice != "drums" else 9
        self.events += [(at, 2, mido.Message("note_on", channel=c, note=p, velocity=loud)),
                        (at + length, 1, mido.Message("note_off", channel=c, note=p))]
        self.end = max(self.end, at + length)

    def tune(self, voice, beat, text, loud, shift=0, legato=0.96):
        """A melody such as "F#5:2 E5:1 -:1": notes with their length in beats, - for a rest."""
        for word in text.split():
            name, length = word.split(":")
            length = float(length)
            if name != "-":
                self.note(voice, beat, length * legato, pitch(name) + shift, loud, 0.02)
            beat += length
        return beat

    def chord(self, voice, beat, length, notes, loud, spread=0.0):
        for i, n in enumerate(notes.split()):
            self.note(voice, beat + i * spread, length - i * spread, n, loud)

    def bend(self, voice, beat, length, start, stop):
        """Slides the pitch from start to stop, in semitones, over some beats."""
        c = self.channels[voice]
        for number, value in ((101, 0), (100, 0), (6, 12)):  # a bend may reach an octave
            self.events.append((0, 0, mido.Message("control_change", channel=c, control=number, value=value)))
        for i in range(25):
            at = start + (stop - start) * i / 24
            self.events.append((beat + length * i / 24, 0, mido.Message("pitchwheel", channel=c, pitch=int(at / 12 * 8191))))

    def record(self, name, bright=6500, room=0.30):
        OUT.mkdir(exist_ok=True)
        y = self.render(bright, room)
        fade = int(4.0 * RATE)
        y[-fade:] *= np.cos(np.linspace(0, np.pi / 2, fade))[:, None] ** 2
        with tempfile.TemporaryDirectory() as folder:
            wet = str(Path(folder, "b.wav"))
            wavfile.write(wet, RATE, (y * 32767).astype(np.int16))
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wet, "-af", "loudnorm=I=-20:TP=-2:LRA=9", "-ar",
                            str(RATE), "-c:a", "libvorbis", "-q:a", "3", str(OUT / f"{name}.ogg")], check=True)

    def render(self, bright=6500, room=0.30, after=4.5):
        """The recording as stereo samples, with its hall, no louder than 0.77."""
        song = mido.MidiFile(ticks_per_beat=480)
        track = mido.MidiTrack()
        song.tracks.append(track)
        track.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(self.bpm)))
        now = 0
        for beat, _, message in sorted(self.events, key=lambda e: (e[0], e[1])):
            tick = int(beat * 480)
            track.append(message.copy(time=tick - now))
            now = tick
        with tempfile.TemporaryDirectory() as folder:
            midi, raw = str(Path(folder, "a.mid")), str(Path(folder, "a.wav"))
            song.save(midi)
            subprocess.run(["fluidsynth", "-ni", "-q", "-g", "0.5", "-R", "0", "-C", "0", "-r", str(RATE), "-F", raw, FONT, midi],
                           check=True, capture_output=True)
            x = wavfile.read(raw)[1].astype(np.float64) / 32768
            seconds = self.end * 60 / self.bpm + after
            x = np.pad(x, ((0, max(0, int(seconds * RATE) - len(x))), (0, 0)))[:int(seconds * RATE)]
            # A warm hall: noise that dies away, darker as it goes.
            g = np.random.default_rng(3)
            t = np.arange(int(2.6 * RATE)) / RATE
            tail = g.standard_normal((len(t), 2)) * np.exp(-t * 2.4)[:, None] * np.minimum(1, t / 0.02)[:, None]
            tail = sosfilt(butter(2, [180, 3200], "band", fs=RATE, output="sos"), tail, axis=0)
            tail /= np.sqrt((tail ** 2).sum(0))
            hall = np.stack([fftconvolve(x[:, i], tail[:, i])[:len(x)] for i in (0, 1)], 1)
            y = x + room * hall
            soft = sosfilt(butter(1, bright, "low", fs=RATE, output="sos"), y, axis=0)
            y = sosfilt(butter(2, 45, "high", fs=RATE, output="sos"), 0.25 * y + 0.75 * soft, axis=0)
            return y / (np.abs(y).max() * 1.3)


def picked(p, voice, bar, beats, notes, loud, order, step=0.5):
    """A broken chord, letting the strings ring."""
    notes = notes.split()
    for i in range(int(beats / step)):
        k = order[i % len(order)]
        if k is not None:
            p.note(voice, bar + i * step, max(step * 2.6, 1.2), notes[k], loud * (1.12 if i == 0 else 1.0 if i % 2 == 0 else 0.82))


def hearthlight():
    p = Piece(69, 1)
    p.voice("guitar", NYLON, 100, 54)
    p.voice("flute", FLUTE, 70, 74)
    p.voice("strings", STRINGS, 52, 64)
    p.voice("bass", BASS, 78, 60)
    shape = {"D": "D3 A3 D4 F#4 A4", "A": "C#3 A3 C#4 E4 A4", "Bm": "B2 F#3 B3 D4 F#4", "G": "G2 D3 G3 B3 D4",
             "Em": "E2 B2 G3 B3 E4", "A7": "A2 E3 A3 C#4 E4", "F#m": "F#2 C#3 A3 C#4 F#4"}
    verse, bridge = "D A Bm G D G Em A7".split(), "Bm F#m G D Em G A7 A7".split()
    a = ("F#5:2 E5:1 D5:1 E5:3 A4:1 D5:2 C#5:1 B4:1 B4:3 -:1 "
         "F#5:2 G5:1 A5:1 G5:2 F#5:1 E5:1 G5:1.5 F#5:0.5 E5:2 E5:3 -:1")
    b = ("D5:1.5 E5:0.5 F#5:2 A5:2 F#5:2 B5:2 A5:1 G5:1 F#5:3 -:1 "
         "G5:1 F#5:1 E5:2 D5:2 B4:2 C#5:1 D5:1 E5:2 E5:3 -:1")
    form = [("i", verse[:4]), ("a", verse), ("a2", verse), ("b", bridge), ("a2", verse), ("o", ["D", "G", "A7", "D"])]
    beat = 0
    for part, chords in form:
        if part in ("a", "a2"):
            p.tune("flute", beat, a, 58 if part == "a" else 66)
        if part == "b":
            p.tune("flute", beat, b, 64)
        for i, c in enumerate(chords):
            last = part == "o" and i == 3
            if last:
                p.chord("guitar", beat, 6, "D3 A3 D4 F#4 A4 D5", 56, 0.09)
            else:
                picked(p, "guitar", beat, 4, shape[c], 60, [0, 2, 3, 4, 3, 2, 1, 2] if i % 2 == 0 else [0, 2, 4, 3, 1, 3, 2, 3])
            if part not in ("i", "a"):
                p.chord("strings", beat, 4.1, " ".join(shape[c].split()[1:4]), 40)
            if part != "i":
                root = pitch(shape[c].split()[0])
                p.note("bass", beat, 2.6, root if root >= 40 else root + 12, 52)
            beat += 4
    p.record("hearthlight")


def moon_over_the_hall():
    p = Piece(60, 2)
    p.voice("harp", HARP, 92, 50)
    p.voice("celesta", CELESTA, 74, 80)
    p.voice("warm", WARM, 54, 64)
    p.voice("choir", CHOIR, 36, 64)
    shape = {"Am": "A2 E3 A3 B3 C4 E4 A4", "F": "F2 C3 F3 A3 C4 E4 A4", "C": "C3 G3 C4 D4 E4 G4 C5", "G": "G2 D3 G3 A3 B3 D4 G4",
             "Dm": "D3 A3 C4 D4 F4 A4 C5", "Em": "E2 B2 E3 G3 B3 D4 G4"}
    chords = "Am F C G Am F Dm Em".split()
    a = "E5:2 B5:2 A5:3 -:1 G5:2 E5:2 D5:3 -:1 C5:1 D5:1 E5:2 A4:3 -:1 F5:2 E5:1 D5:1 B4:3 -:1"
    b = "A5:3 C6:1 C6:2 A5:2 G5:3 E5:1 D5:2 G5:2 E5:3 C5:1 F5:2 E5:2 D5:1 E5:1 F5:2 E5:4"
    beat = 0
    for part in ("i", "a", "b", "a", "o"):
        if part in "ab":
            p.tune("celesta", beat, a if part == "a" else b, 56, 0, 1.4)
        for c in chords[:4] if part in "io" else chords:
            last = part == "o" and c == "G"
            if last:
                p.chord("harp", beat, 7, "A2 E3 A3 C4 E4 A4 B4", 50, 0.12)
                p.chord("warm", beat, 6, "A2 E3 C4", 40)
            else:
                picked(p, "harp", beat, 4, shape[c], 50, [0, 1, 2, 3, 4, 5, 6, 4])
                notes = shape[c].split()
                p.chord("warm", beat, 4.4, f"{notes[0]} {notes[1]} {notes[4]}", 42)
                if part == "b":
                    p.chord("choir", beat, 4.2, f"{notes[2]} {notes[4]} {notes[5]}", 46)
            beat += 4
    p.record("moon_over_the_hall", 6000, 0.42)


def the_mages_waltz():
    p = Piece(98, 3)
    p.voice("guitar", NYLON, 90, 50)
    p.voice("recorder", RECORDER, 58, 78)
    p.voice("pizz", PIZZ, 66, 84)
    p.voice("strings", STRINGS, 44, 64)
    p.voice("bass", BASS, 76, 60)
    shape = {"Em": ("E2", "G3 B3 E4"), "D": ("D3", "F#3 A3 D4"), "C": ("C3", "G3 C4 E4"), "G": ("G2", "G3 B3 D4"),
             "Am": ("A2", "A3 C4 E4")}
    chords = "Em Em D D C D Em Em G D Am Em C D Em Em".split()
    a = ("B4:2 E5:1 G5:2 F#5:1 A5:2 F#5:1 D5:3 E5:1 G5:1 E5:1 F#5:2 D5:1 E5:3 -:3 "
         "B5:2 G5:1 A5:2 F#5:1 C5:1 E5:1 A5:1 G5:2 E5:1 E5:2 G5:1 F#5:1 E5:1 D5:1 E5:3 -:3")
    low = ("G3:3 B3:3 A3:3 F#3:3 G3:3 A3:3 B3:3 B3:3 D4:3 D4:3 C4:3 B3:3 G3:3 A3:3 B3:3 B3:3")
    beat = 0
    for part in ("i", "a", "a2", "g", "a2", "o"):
        if part in ("a", "a2"):
            p.tune("recorder", beat, a, 54)
        if part == "a2":
            p.tune("strings", beat, low, 44, 0, 1.03)
        if part == "g":
            p.tune("pizz", beat, a, 60, -12)
            p.tune("strings", beat, low, 38, 0, 1.03)
        for i, c in enumerate(chords[8:] if part == "i" else ["C", "D", "Em"] if part == "o" else chords):
            root, upper = shape[c]
            if part == "o" and c == "Em":
                p.chord("guitar", beat, 6, "E2 B2 E3 G3 B3 E4", 50, 0.08)
            else:
                p.note("guitar", beat, 2.6, root, 58)
                p.chord("guitar", beat + 1, 0.9, upper, 38, 0.018)
                p.chord("guitar", beat + 2, 0.9, upper, 34, 0.018)
                if part not in ("i",) and i % 2 == 0:
                    n = pitch(root)
                    p.note("bass", beat, 2.4, n if n >= 40 else n + 12, 48)
            beat += 3
    p.record("the_mages_waltz")


def northern_lights():
    p = Piece(50, 4)
    p.voice("warm", WARM, 66, 64)
    p.voice("choir", CHOIR, 40, 50)
    p.voice("strings", STRINGS, 40, 80)
    p.voice("vibes", VIBES, 62, 78)
    p.voice("harp", HARP, 60, 46)
    chords = [("D3 A3 E4", "F#4 A4"), ("B2 F#3 D4", "E4 A4"), ("G2 D3 B3", "D4 F#4"), ("A2 E3 B3", "D4 E4")]
    sky = [pitch(n) for n in "A4 B4 D5 E5 F#5 A5 B5 D6".split()]
    at = 3
    beat = 0
    for turn in range(11):
        low, high = chords[turn % 4]
        long = 4 if turn == 10 else 0
        p.chord("warm", beat, 8.6 + long, low, 46)
        p.chord("choir", beat + 0.5, 8.2 + long, high, 38 + 4 * (turn % 3))
        if turn > 1:
            p.chord("strings", beat + 1, 7.4 + long, high, 34)
        # A slow wandering line that seldom leaps, over a harp that rolls each new chord.
        p.chord("harp", beat, 6, low + " " + high, 34, 0.22)
        t = beat + 2
        while t < beat + 7.5 and turn < 10:
            at = min(len(sky) - 1, max(0, at + p.r.choice([-2, -1, -1, 1, 1, 2])))
            p.note("vibes", t, 3.5, sky[at], 44, 0.03)
            t += p.r.choice([1, 1.5, 1.5, 2, 2.5])
        beat += 8
    p.record("northern_lights", 5200, 0.55)


def last_round():
    p = Piece(86, 5)
    p.voice("guitar", NYLON, 88, 46)
    p.voice("lead", STEEL, 76, 80)
    p.voice("clarinet", CLARINET, 46, 70)
    p.voice("bass", BASS, 84, 62)
    p.events.append((0, 0, mido.Message("control_change", channel=9, control=7, value=52)))
    shape = {"G": "G2 D3 G3 B3 D4", "F": "F2 C3 F3 A3 C4", "C": "C3 G3 C4 E4 G4", "D": "D3 A3 D4 F#4 A4", "Em": "E2 B2 G3 B3 E4",
             "Am": "A2 E3 A3 C4 E4"}
    verse, bridge = "G F C G G F C D".split(), "Em C G D Am C D D".split()
    a = ("B4:1 D5:1 G5:1.5 F5:0.5 A5:1 F5:1 C5:2 E5:1.5 D5:0.5 C5:1 E5:1 D5:3 -:1 "
         "D5:1 G5:1 B5:1 A5:0.5 G5:0.5 A5:1.5 G5:0.5 F5:2 E5:1 G5:1 E5:1 C5:1 D5:3 -:1")
    b = "G4:2 B4:2 C5:3 G4:1 B4:2 D5:2 A4:3 -:1 C5:2 E5:2 E5:1 D5:1 C5:2 A4:2 F#4:2 A4:3 -:1"
    beat = 0
    for part in ("i", "a", "a2", "b", "a2", "o"):
        chords = {"i": verse[:4], "b": bridge, "o": ["C", "D", "G"]}.get(part, verse)
        if part in ("a", "a2"):
            p.tune("lead", beat, a, 62, 0, 1.3)
        if part == "a2":
            p.tune("clarinet", beat, "D4:4 C4:4 E4:4 D4:4 D4:4 C4:4 E4:4 F#4:4", 44)
        if part == "b":
            p.tune("clarinet", beat, b, 56)
        for i, c in enumerate(chords):
            notes = shape[c].split()
            if part == "o" and i == 2:
                p.chord("guitar", beat, 6, "G2 D3 G3 B3 D4 G4", 54, 0.07)
                p.note("bass", beat, 5, "G2", 54)
                beat += 4
                continue
            picked(p, "guitar", beat, 4, shape[c], 54, [0, 3, 2, 4, 1, 3, 2, 3])
            root = pitch(notes[0])
            root = root if root >= 40 else root + 12
            if part != "i":
                p.note("bass", beat, 1.7, root, 62)
                p.note("bass", beat + 2, 1.6, pitch(notes[1]), 52)
                for k in (0, 1.5, 2.5):
                    p.note("drums", beat + k, 0.3, 64, 40 if k == 0 else 28)
                for k in (1, 3):
                    p.note("drums", beat + k, 0.3, 63, 34)
                for k in range(8):
                    p.note("drums", beat + k / 2, 0.2, 70, 20 if k % 2 else 28)
            beat += 4
    p.record("last_round", 7000, 0.24)


if __name__ == "__main__":
    pieces = [hearthlight, moon_over_the_hall, the_mages_waltz, northern_lights, last_round]
    for make in pieces:
        if len(sys.argv) == 1 or make.__name__ in sys.argv[1:]:
            make()
            print(make.__name__)
