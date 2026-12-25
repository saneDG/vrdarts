#!/usr/bin/env python3
"""Makes the score sounds, the voices of the regulars and the sounds of the hall.

Needs what make_music.py needs."""
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, fftconvolve, resample_poly, sosfilt

sys.path.insert(0, str(Path(__file__).parent))
from make_music import RATE, Piece, pitch  # noqa: E402

OUT = Path(__file__).resolve().parents[1] / "assets" / "sounds"
GLOCK, CELESTA, HARP, BELL, TRUMPET, TROMBONE, BRASS, TIMPANI, OOH, AAH, XYLO, BLOCK, APPLAUSE = \
    9, 8, 46, 14, 56, 57, 61, 47, 53, 52, 13, 115, 126
rng = np.random.default_rng(21)


def save(name, x, peak, ogg=False, trim=True):
    if x.ndim == 2:
        x = x.mean(1)
    if trim:
        loud = np.flatnonzero(np.abs(x) > np.abs(x).max() * 0.02)
        x = x[max(loud[0] - 100, 0):loud[-1] + 4000].copy()
        tail = min(len(x) // 3, 12000)
        x[-tail:] *= np.linspace(1, 0, tail) ** 1.5
    x = x / np.abs(x).max() * peak
    data = (x * 32767).astype(np.int16)
    if not ogg:
        wavfile.write(OUT / f"{name}.wav", RATE, data)
        return
    with tempfile.TemporaryDirectory() as folder:
        wav = str(Path(folder, "a.wav"))
        wavfile.write(wav, RATE, data)
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "3",
                        str(OUT / f"{name}.ogg")], check=True)


def band(x, lo, hi):
    return sosfilt(butter(2, [lo, hi], "band", fs=RATE, output="sos"), x)


def run(p, voice, beat, notes, step, length, loud, more=0):
    for i, n in enumerate(notes.split()):
        p.note(voice, beat + i * step, length, n, loud + i * more, 0)
    return beat + len(notes.split()) * step


def scores():
    p = Piece(120, 1)  # a double: two clear chimes
    p.voice("a", GLOCK, 100)
    p.voice("b", CELESTA, 90)
    run(p, "a", 0, "G5 D6", 0.22, 1.5, 84)
    run(p, "b", 0, "G4 D5", 0.22, 1.5, 80)
    save("double", p.render(9000, 0.18, 1.0), 0.45)

    p = Piece(120, 2)  # a treble: a quick run up
    p.voice("a", GLOCK, 92)
    p.voice("h", HARP, 110)
    run(p, "h", 0, "D5 F#5 A5 D6 F#6", 0.11, 1.5, 84, 3)
    run(p, "a", 0.44, "A6 D7", 0.16, 1.6, 66)
    save("treble", p.render(9000, 0.2, 1.2), 0.5)

    p = Piece(120, 3)  # treble 20: longer, with a bell on top
    p.voice("a", GLOCK, 96)
    p.voice("h", HARP, 112)
    p.voice("t", BRASS, 70)
    run(p, "h", 0, "D4 F#4 A4 D5 F#5 A5 D6 F#6 A6", 0.085, 1.8, 82, 3)
    for n in "D4 A4 D5 F#5".split():
        p.note("t", 0.8, 1.0, n, 84, 0)
    run(p, "a", 0.8, "D7 A6 D7", 0.2, 1.8, 72)
    save("treble20", p.render(9000, 0.24, 1.4), 0.55)

    p = Piece(120, 4)  # 25
    p.voice("b", BELL, 100)
    p.voice("a", CELESTA, 90)
    p.note("b", 0, 2.4, "A4", 84, 0)
    run(p, "a", 0.05, "A5 E6", 0.2, 1.6, 76)
    save("bull25", p.render(8000, 0.2, 1.2), 0.48)

    p = Piece(120, 5)  # the bull
    p.voice("b", BELL, 112)
    p.voice("h", HARP, 110)
    p.voice("a", GLOCK, 96)
    p.voice("t", TIMPANI, 100)
    p.note("t", 0, 1.5, "D2", 96, 0)
    p.note("b", 0, 3.0, "D5", 96, 0)
    run(p, "h", 0.1, "D4 G4 A4 D5 G5 A5 D6 G6 A6 D7", 0.09, 1.8, 84, 2)
    run(p, "a", 1.0, "D7 F#7 A7", 0.14, 1.8, 68)
    save("bull", p.render(9000, 0.26, 1.6), 0.58)

    def fanfare(name, seed, tune, chord, bang, peak):
        q = Piece(132, seed)
        q.voice("t", TRUMPET, 96, 54)
        q.voice("s", BRASS, 92, 74)
        q.voice("d", TIMPANI, 104)
        beat = 0
        for word in tune.split():
            n, length = word.split(":")
            length = float(length)
            for part, shift, loud in (("t", 0, 92), ("s", -12, 84)):
                q.note(part, beat, length * 0.9, pitch(n) + shift, loud, 0.004)
            beat += length
        for n in chord.split():
            q.note("s", beat, 2.0, n, 96, 0.004)
            q.note("t", beat, 1.9, n, 74, 0.004)
        q.note("d", beat, 2, "D2", 104, 0)
        if bang:
            for i in range(8):
                q.note("d", beat - 1 + i / 8, 0.12, "A2", 56 + i * 6, 0)
            q.note("drums", beat, 3, 49, 96, 0)
        save(name, q.render(8000, 0.30, 1.6), peak, True)

    fanfare("score100", 6, "A4:0.33 A4:0.33 A4:0.34", "D4 F#4 A4 D5", False, 0.5)
    fanfare("score140", 7, "D5:0.33 D5:0.33 D5:0.34 F#5:0.75 E5:0.25", "D4 A4 D5 F#5 A5", True, 0.55)
    fanfare("score180", 8, "D5:0.33 D5:0.33 D5:0.34 G5:0.66 F#5:0.34 G5:0.5 A5:0.5 B5:0.75 A5:0.25", "D4 A4 D5 F#5 A5 D6", True, 0.62)
    fanfare("matchwon", 9, "A4:0.5 D5:0.5 F#5:0.5 A5:1 F#5:0.5 A5:1", "D4 F#4 A4 D5 F#5 A5 D6", True, 0.6)

    p = Piece(100, 10)  # bust: the trombone that everybody knows
    p.voice("t", TROMBONE, 108)
    p.bend("t", 0, 0.01, 0, 0)
    for i, n in enumerate("D4 C#4 C4".split()):
        p.note("t", i * 0.62, 0.52, n, 84, 0)
    p.note("t", 1.86, 1.9, "B3", 90, 0)
    p.bend("t", 2.3, 1.4, 0, -2.2)
    save("bust", p.render(3800, 0.2, 0.8), 0.5, True)

    p = Piece(120, 11)  # low score: two dry plucks downwards
    p.voice("b", 45, 104)
    run(p, "b", 0, "E3 C3", 0.36, 0.5, 78)
    save("lowscore", p.render(5000, 0.15, 0.6), 0.36)


def voices():
    def say(name, program, low, high, length, shape, peak, choir=True):
        p = Piece(120, len(name))
        p.voice("v", program, 112)
        p.voice("w", program, 90)
        for i, n in enumerate((low + " " + high).split()):
            for v, loud in (("v", 92), ("w", 70)):
                p.note(v, i * 0.03 + (0.05 if v == "w" else 0), length, n, loud, 0.02)
        at = 0
        for part, start, stop in shape:
            p.bend("v", at, part, start, stop)
            p.bend("w", at, part, start - 0.12, stop + 0.15)
            at += part
        save(name, p.render(4200, 0.12 if choir else 0.05, 0.5), peak)

    # One regular each; the game shifts them higher or lower to suit whoever speaks.
    say("voice_cheer", AAH, "A3", "", 0.95, [(0.25, -4, 2), (0.7, 2, 3)], 0.5, False)
    say("voice_ooh", OOH, "E3", "", 1.5, [(0.5, -3, 3), (1.0, 3, -1)], 0.5, False)
    say("voice_aww", AAH, "G3", "", 1.4, [(0.3, 1, 2), (1.1, 2, -6)], 0.45, False)
    # And all of them together.
    say("crowd_cheer", AAH, "D3 A3", "D4 F4 B3", 1.5, [(0.35, -5, 2), (1.1, 2, 0)], 0.55)
    say("crowd_ooh", OOH, "C3 G3", "C4 E4", 2.0, [(0.8, -4, 3), (1.2, 3, 0)], 0.5)
    say("crowd_aww", AAH, "D3 A3", "C4 F4", 1.8, [(0.4, 0, 1), (1.4, 1, -7)], 0.45)
    p = Piece(120, 30)
    p.voice("a", APPLAUSE, 120)
    p.voice("b", APPLAUSE, 110)
    p.note("a", 0, 6.0, "C4", 104, 0)
    p.note("b", 0.3, 5.4, "F4", 96, 0)
    y = p.render(8000, 0.12, 1.2).mean(1)
    y *= np.interp(np.arange(len(y)) / RATE, [0, 0.25, 1.8, 3.8], [0, 1, 1, 0])
    save("applause", y[:int(3.8 * RATE)], 0.6, True)
    for k in range(2):  # skeletons rattle
        p = Piece(120, 40 + k)
        p.voice("x", XYLO, 100)
        p.voice("w", BLOCK, 110)
        t = 0
        for i in range(9 - k * 2):
            p.note("w" if i % 3 else "x", t, 0.1, 62 + p.r.randrange(22), 92 - i * 5, 0)
            t += p.r.uniform(0.07, 0.18)
        save(f"bones{k}", p.render(7000, 0.06, 0.4), 0.42)


def wrap(x, seconds, cross=2.0):
    """Makes a sound that can go round for ever: its end fades over its beginning."""
    n, c = int(seconds * RATE), int(cross * RATE)
    fade = np.sqrt(np.linspace(0, 1, c))
    out = x[:n].copy()
    out[:c] = out[:c] * fade + x[n:n + c] * fade[::-1]
    return out


def murmur(seconds):
    """A dozen people talking at the far end of the hall. Voice-like buzzes pass through moving vowels."""
    rate = 11025
    n = int(seconds * rate)
    total = np.zeros(n)
    vowels = np.array([[730, 1090, 2440], [530, 1840, 2480], [390, 1990, 2550], [570, 840, 2410], [440, 1020, 2240],
                       [300, 870, 2240], [640, 1190, 2390]])
    for person in range(13):
        base = rng.uniform(88, 135) if person % 3 else rng.uniform(165, 215)
        t = 0.0
        voice = np.zeros(n)
        while t < seconds - 0.4:
            for _ in range(rng.integers(3, 13)):  # a sentence
                length = rng.uniform(0.09, 0.24)
                m = int(length * rate)
                k = int(t * rate)
                if k + m >= n:
                    break
                f = base * 2 ** (rng.normal(0, 2.0) / 12) * np.linspace(1.03, 0.96, m)
                phase = np.cumsum(f) / rate
                buzz = (phase % 1.0) ** 6 - 0.14 + rng.normal(0, 0.03, m)
                v = vowels[rng.integers(len(vowels))] * (1.0 if base < 150 else 1.13)
                sound = sum(g * sosfilt(butter(1, [c * 0.90, c * 1.10], "band", fs=rate, output="sos"), buzz)
                            for c, g in zip(v, (1, 0.55, 0.2)))
                voice[k:k + m] += sound * np.sin(np.pi * np.linspace(0, 1, m)) ** 0.7 * rng.uniform(0.6, 1)
                t += length * rng.uniform(0.85, 1.15) + (0.04 if rng.uniform() < 0.3 else 0)
            t += rng.uniform(0.5, 3.8)
        total += voice * rng.uniform(0.4, 1.0)
    x = resample_poly(total, 4, 1)
    d = np.arange(int(1.4 * RATE)) / RATE
    hall = rng.standard_normal(len(d)) * np.exp(-d * 4.5)
    hall /= np.sqrt((hall ** 2).sum())
    x = 0.35 * x + 0.9 * fftconvolve(x, hall)[:len(x)]
    return sosfilt(butter(2, [130, 1700], "band", fs=RATE, output="sos"), x)


def fire(seconds):
    n = int(seconds * RATE)
    slow = np.interp(np.arange(n), np.linspace(0, n, int(seconds * 5)), rng.uniform(0.5, 1, int(seconds * 5)))
    x = band(rng.standard_normal(n), 60, 420) * slow * 0.5
    for _ in range(int(seconds * 15)):
        k = rng.integers(0, n - 3000)
        m = rng.integers(60, 700)
        x[k:k + m] += band(rng.standard_normal(m), 1200, 6500) * np.exp(-np.arange(m) / m * 6) * rng.pareto(2.6) * 0.8
    return np.tanh(x * 0.9)


def hall():
    save("murmur", wrap(murmur(34), 30), 0.5, True, False)
    save("fire", wrap(fire(20), 17), 0.5, True, False)

    def ring(parts, seconds, decay):
        t = np.arange(int(seconds * RATE)) / RATE
        return sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t * decay * (0.7 + f / 5000)) for f, a in parts)

    for k in range(2):  # two mugs meet
        f = (1890, 2230)[k]
        a = ring([(f, 1), (f * 2.32, 0.6), (f * 4.2, 0.25)], 0.7, 9)
        b = ring([(f * 1.17, 0.8), (f * 2.9, 0.4)], 0.7, 11)
        a[int(0.012 * RATE):] += b[:-int(0.012 * RATE)]
        save(f"clink{k}", a, 0.35)
    t = np.arange(int(0.9 * RATE)) / RATE  # a chair or a floorboard creaks
    rub = np.cumsum(38 + 30 * np.sin(t * 3.4) + rng.normal(0, 4, len(t))) / RATE
    teeth = (np.diff(np.floor(rub), prepend=0) > 0).astype(float)
    creak = sum(band(teeth, f * 0.94, f * 1.06) * g for f, g in ((410, 1), (930, 0.8), (1720, 0.4)))
    save("creak", creak * np.sin(np.pi * t / 0.9) ** 0.8, 0.3)
    hoot = np.zeros(int(1.7 * RATE))  # an owl outside
    for at, length in ((0, 0.16), (0.32, 0.14), (0.55, 0.62)):
        m = int(length * RATE)
        s = np.linspace(0, 1, m)
        f = 392 + 26 * np.sin(np.pi * s) + 5 * np.sin(2 * np.pi * 7 * s * length)
        tone = np.sin(2 * np.pi * np.cumsum(f) / RATE)
        hoot[int(at * RATE):int(at * RATE) + m] += (tone + 0.12 * tone ** 3) * np.sin(np.pi * s) ** 0.6
    d = np.arange(int(1.6 * RATE)) / RATE
    far = rng.standard_normal(len(d)) * np.exp(-d * 3.5)
    far /= np.sqrt((far ** 2).sum())
    save("owl", 0.5 * np.pad(hoot, (0, RATE)) + 0.5 * band(fftconvolve(hoot, far)[:len(hoot) + RATE], 250, 900), 0.3)
    coins = np.zeros(int(0.8 * RATE))
    for i in range(6):
        c = ring([(rng.uniform(3300, 5200), 1), (rng.uniform(6000, 8800), 0.5)], 0.25, 26) * rng.uniform(0.4, 1)
        k = int(rng.uniform(0, 0.4) * RATE)
        coins[k:k + len(c)] += c
    save("coins", coins, 0.22)


if __name__ == "__main__":
    scores()
    voices()
    hall()
