"""Makes every texture and sound in assets/ from scratch. Needs numpy, scipy, opencv-python,
pillow, fonttools and brotli."""
import wave
from pathlib import Path

import cv2
import numpy as np
from scipy.signal import butter, sosfilt

ROOT = Path(__file__).resolve().parents[1] / "assets"
rng = np.random.default_rng(5)


def noise(h, w, sx, sy, seed):
    """Tiling smooth noise in 0..1."""
    r = np.random.default_rng(seed).standard_normal((h, w)).astype(np.float32)
    k = 3
    r = np.tile(r, (k, k))
    r = cv2.GaussianBlur(r, (0, 0), sigmaX=sx, sigmaY=sy)[h:2 * h, w:2 * w]
    r -= r.min()
    return r / r.max()


def save(name, img):
    cv2.imwrite(str(ROOT / "textures" / name), np.clip(img, 0, 255).astype(np.uint8))


def normal_map(height, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.dstack([-dx, dy, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return (n[:, :, ::-1] * 0.5 + 0.5) * 255


def planks(name, count, dark, light, seed):
    size = 1024
    h = size // count
    color = np.zeros((size, size, 3), np.float32)
    height = np.ones((size, size), np.float32)
    r = np.random.default_rng(seed)
    grain = noise(size, size, 60, 1.2, seed) * 0.6 + noise(size, size, 140, 5, seed + 1) * 0.6
    for i in range(count):
        y0, y1 = i * h, (i + 1) * h
        g = np.roll(grain, int(r.integers(0, size)), 1)[y0:y1]
        t = np.clip((g - 0.35) * 1.5 + r.uniform(-0.22, 0.22), 0, 1)[..., None]
        color[y0:y1] = np.array(dark) * (1 - t) + np.array(light) * t
        height[y0:y1] = 0.8 + g * 0.15
        cut = int(r.integers(0, size))
        for img, value in ((height, 0.2),):
            img[y0:y0 + 3] = value
            img[y0:y1, cut:cut + 3] = value
        color[y0:y0 + 3] *= 0.35
        color[y0:y1, cut:cut + 3] *= 0.35
    height = cv2.GaussianBlur(height, (0, 0), 0.8)
    save(f"{name}.png", color[:, :, ::-1])
    save(f"{name}_n.png", normal_map(height, 3.0))


def brick():
    size, rows, cols = 1024, 12, 4
    h, w = size / rows, size / cols
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    row = np.floor(yy / h)
    xo = (xx + (row % 2) * w / 2) % size
    col = np.floor(xo / w)
    wob = (noise(size, size, 9, 9, 3) - 0.5) * 7
    ex = np.minimum(xo % w, w - xo % w) + wob
    ey = np.minimum(yy % h, h - yy % h) + wob
    face = np.clip((np.minimum(ex, ey) - 5) / 5, 0, 1)
    tone = np.random.default_rng(9).uniform(0, 1, (rows, cols))[row.astype(int), col.astype(int)]
    speck = noise(size, size, 1.5, 1.5, 4) * 0.5 + noise(size, size, 14, 14, 6) * 0.5
    a, b = np.array([96, 44, 32.]), np.array([142, 74, 52.])
    c = a + (b - a) * tone[..., None]
    c = c * (0.65 + 0.7 * speck[..., None])
    mortar = np.array([88, 80, 72.]) * (0.7 + 0.5 * speck[..., None])
    c = mortar * (1 - face[..., None]) + c * face[..., None]
    save("brick.png", c[:, :, ::-1])
    save("brick_n.png", normal_map(cv2.GaussianBlur((face * 0.8 + speck * 0.35).astype(np.float32), (0, 0), 1), 2.5))


def sisal():
    n = noise(512, 512, 0.8, 0.8, 8) * 0.6 + noise(512, 512, 2.2, 2.2, 10) * 0.4
    save("sisal.png", np.clip((n - 0.5) * 1.7 + 0.5, 0, 1) * 255)


def sky():
    """A night sky to wrap around the world: soft stars, a moon and an aurora."""
    w, h = 4096, 2048
    r = np.random.default_rng(12)
    v = np.linspace(0, 1, h, dtype=np.float32)[:, None]  # 0 is straight up, 0.5 the horizon
    up = np.clip(1 - v / 0.5, 0, 1)
    img = (np.array([0.10, 0.045, 0.20], np.float32) * (1 - up[..., None]) ** 2.2 * 1.6
           + np.array([0.012, 0.018, 0.07], np.float32))
    img = np.repeat(img, w, 1)
    u = np.arange(w, dtype=np.float32) / w
    # Curtains of light: a wavy lower edge that fades upwards, with fine vertical rays.
    for k, (base, tint, amp) in enumerate([(0.33, (0.08, 0.75, 0.45), 1.0), (0.27, (0.12, 0.45, 0.80), 0.7),
                                           (0.36, (0.60, 0.20, 0.75), 0.55)]):
        wave = base + 0.045 * np.sin(2 * np.pi * (2 * u + 0.2 * k)) + 0.022 * np.sin(2 * np.pi * (5 * u + 0.37 * k))
        d = wave[None, :] - v  # above the edge is positive
        curtain = np.where(d > 0, np.exp(-d / 0.085), np.exp(d / 0.006))
        ray = r.standard_normal(w).astype(np.float32)
        rays = sum(np.fft.irfft(np.fft.rfft(ray) * np.exp(-(np.arange(w // 2 + 1) / f) ** 2), w) for f in (60, 160))
        rays = (rays - rays.min()) / (rays.max() - rays.min())
        reach = 0.5 + 0.5 * np.sin(2 * np.pi * (u + 0.13 + 0.31 * k))
        img += (curtain * (0.25 + 0.75 * rays[None, :]) * reach[None, :] * amp * 0.36)[..., None] * np.array(tint, np.float32)
    # Stars are round spots of a few pixels. Single bright pixels would sparkle as the head moves.
    stars = np.zeros((h, w, 3), np.float32)
    for _ in range(2600):
        y = np.arccos(r.uniform(-0.05, 1)) / np.pi
        x = r.uniform()
        size = r.uniform(1.1, 1.9) * (1 + (r.uniform() > 0.96) * 0.9)
        glow = r.uniform(0.15, 1) ** 2.2
        stretch = 1 / max(np.sin(np.pi * y), 0.12)
        cx, cy = int(x * w), int(y * h)
        rx, ry = int(4 * size * stretch) + 1, int(4 * size) + 1
        xs = np.arange(cx - rx, cx + rx + 1)
        ys = np.arange(max(cy - ry, 0), min(cy + ry + 1, h))
        spot = np.exp(-(((xs - cx) / stretch) ** 2)[None, :] / (2 * size ** 2) - ((ys - cy) ** 2)[:, None] / (2 * size ** 2))
        tint = np.array([[1, .92, .8], [.8, .88, 1], [1, 1, 1]][r.integers(3)], np.float32)
        stars[np.ix_(ys, xs % w)] += (spot * glow)[..., None] * tint
    img += stars * 0.9
    # The moon, up and to the right of the board.
    mx, my, size = 0.075, 0.262, 0.030
    dy = v - my
    dx = (u[None, :] - mx) * 2 * np.sin(np.pi * my)
    d = np.sqrt(dx ** 2 + dy ** 2)
    disc = np.clip((size - d) * h / 1.5, 0, 1)
    spots = noise(512, 512, 9, 9, 31) * 0.6 + noise(512, 512, 3, 3, 33) * 0.4
    face = cv2.resize(spots, (w, h))[..., None] * 0.35 + 0.72
    img = img * (1 - disc[..., None]) + disc[..., None] * face * np.array([1.0, 0.95, 0.82], np.float32)
    img += (np.exp(-np.clip(d - size, 0, None) / 0.03) * 0.30 * (1 - disc))[..., None] * np.array([0.75, 0.75, 1.0], np.float32)
    # A little noise hides the steps between dark shades, which stand out in a headset.
    img = np.clip(img, 0, 1) ** (1 / 1.6) * 255 + r.uniform(-0.8, 0.8, (h, w, 1))
    cv2.imwrite(str(ROOT / "textures" / "sky.jpg"), np.clip(img[:, :, ::-1], 0, 255).astype(np.uint8), [1, 93])


def glow():
    """A soft round spot, for flames, sparks and shadows."""
    y, x = np.mgrid[-1:1:128j, -1:1:128j]
    a = np.clip(1 - np.sqrt(x * x + y * y), 0, 1) ** 2
    cv2.imwrite(str(ROOT / "textures" / "glow.png"), np.dstack([np.full((128, 128, 3), 255), a * 255]).astype(np.uint8))


def numbers():
    """The ring of numbers, as one picture. Two pictures' worth of detail keeps them smooth when small."""
    import io
    from fontTools.ttLib import TTFont
    from PIL import Image, ImageDraw, ImageFont
    font = TTFont(ROOT / "fonts" / "barlow-condensed-latin-700-normal.woff2")
    font.flavor = None
    plain = io.BytesIO()
    font.save(plain)
    size, metres = 4096, 0.46  # drawn at twice the final size
    img = Image.new("L", (size, size))
    for i, n in enumerate([20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5]):
        plain.seek(0)
        f = ImageFont.truetype(plain, int(0.040 / metres * size))
        tile = Image.new("L", (700, 700))
        ImageDraw.Draw(tile).text((350, 350), str(n), 255, f, anchor="mm")
        turn = -i * 18 + (180 if 5 < i < 15 else 0)  # none of them upside down
        tile = tile.rotate(turn, Image.BICUBIC)
        a = np.radians(i * 18)
        x, y = size / 2 + np.sin(a) * 0.198 / metres * size, size / 2 - np.cos(a) * 0.198 / metres * size
        img.paste(255, (int(x - 350), int(y - 350)), tile)
    small = cv2.resize(np.array(img), (2048, 2048), interpolation=cv2.INTER_AREA)
    cv2.imwrite(str(ROOT / "textures" / "numbers.png"), small)


RATE = 44100


def band(x, lo, hi):
    return sosfilt(butter(2, [lo, hi], "band", fs=RATE, output="sos"), x)


def t_axis(sec):
    return np.arange(int(sec * RATE)) / RATE


def write(name, x, peak=0.8):
    x = x / np.max(np.abs(x)) * peak
    fade = min(len(x) // 4, 200)
    x[-fade:] *= np.linspace(1, 0, fade)
    with wave.open(str(ROOT / "sounds" / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((x * 32767).astype("<i2").tobytes())


def tone(freqs, sec, decay):
    t = t_axis(sec)
    return sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t * decay * (1 + 0.3 * i))
               for i, (f, a) in enumerate(freqs))


def sounds():
    for i in range(4):
        t = t_axis(0.22)
        r = rng.standard_normal(len(t))
        f = 128 + i * 9
        body = np.sin(2 * np.pi * (f * t + 26 * (1 - np.exp(-t * 60)) / 60 * 6)) * np.exp(-t * 38)
        write(f"thunk{i}", body + 0.9 * band(r, 500, 2600) * np.exp(-t * 130)
              + 0.35 * band(r, 2500, 7000) * np.exp(-t * 420), 0.9)
    t = t_axis(0.35)
    write("wood", tone([(310, 1), (735, .6), (1290, .35)], 0.35, 42)
          + 0.6 * band(rng.standard_normal(len(t)), 800, 4000) * np.exp(-t * 180))
    write("floor", tone([(2350, .6), (3720, .5), (5240, .3), (420, .7)], 0.5, 24)
          + np.roll(tone([(2410, .3), (3900, .25)], 0.5, 30), int(.11 * RATE)), 0.6)
    t = t_axis(0.18)
    swish = band(rng.standard_normal(len(t)), 700, 3200) * np.sin(np.pi * t / 0.18) ** 2
    write("throw", swish, 0.35)
    write("grab", tone([(1450, 1), (2900, .3)], 0.05, 120), 0.25)
    write("click", tone([(900, 1), (1800, .4)], 0.07, 90), 0.4)
    write("hover", tone([(1300, 1)], 0.03, 160), 0.12)
    bell = [(1, 1), (2.0, .35), (3.01, .14)]
    def notes(seq, gap, sec, decay):
        out = np.zeros(int((gap * len(seq) + sec) * RATE))
        for i, f in enumerate(seq):
            n = tone([(f * m, a) for m, a in bell], sec, decay)
            at = int(i * gap * RATE)
            out[at:at + len(n)] += n
        return out
    write("good", notes([659.3, 987.8], .08, .5, 9), 0.4)
    write("bust", notes([233.1, 185.0], .15, .5, 9), 0.45)
    write("win", notes([523.3, 659.3, 784.0, 1046.5], .12, 1.2, 4), 0.5)
    # Applause: a few dozen people clapping at their own pace.
    n = int(3.6 * RATE)
    out = np.zeros(n + RATE)
    for person in range(46):
        at = rng.uniform(0, .45)
        pace = rng.uniform(.17, .27)
        lo = rng.uniform(700, 1300)
        loud = rng.uniform(.25, 1)
        while at < 3.4:
            m = int(.03 * RATE)
            clap = band(rng.standard_normal(m), lo, lo * 2.6) * np.exp(-np.arange(m) / RATE * 170)
            env = min(1, at / .4) * min(1, (3.6 - at) / 1.8)
            k = int(at * RATE)
            out[k:k + m] += clap * loud * env
            at += pace * rng.uniform(.9, 1.1)
    wet = out.copy()
    for d, g in ((.019, .4), (.037, .3), (.061, .2)):
        wet += np.roll(out, int(d * RATE)) * g
    write("applause", wet[:n], 0.6)


def icon():
    s = 256
    img = np.zeros((s, s, 3), np.uint8)
    img[:] = (24, 26, 30)
    c = (s // 2, s // 2)
    for r, a, b in ((112, (52, 40, 200), (74, 120, 30)), (100, (28, 30, 34), (190, 216, 232)),
                    (68, (52, 40, 200), (74, 120, 30)), (56, (28, 30, 34), (190, 216, 232))):
        for i in range(20):
            cv2.ellipse(img, c, (r, r), 0, i * 18 - 9, i * 18 + 9, a if i % 2 else b, -1, cv2.LINE_AA)
    cv2.circle(img, c, 18, (74, 120, 30), -1, cv2.LINE_AA)
    cv2.circle(img, c, 9, (52, 40, 200), -1, cv2.LINE_AA)
    cv2.imwrite(str(ROOT / "icon.png"), img)


if __name__ == "__main__":
    planks("panel", 5, (38, 22, 14), (80, 46, 27), 20)
    sisal()
    sky()
    glow()
    numbers()
    sounds()
    icon()
