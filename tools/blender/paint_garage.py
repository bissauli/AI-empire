"""Paints the surfaces of the garage: grey detail that the model's own colours tint, their relief, and the pictures.

python tools/blender/paint_garage.py
"""
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / "assets/models/garage"
rng = np.random.default_rng(7)


def noise(size, cells, stretch=(1, 1)):
    """Smooth noise that repeats at the borders, 0 to 1."""
    f = np.fft.fft2(rng.standard_normal((size, size)))
    y, x = np.meshgrid(np.fft.fftfreq(size) * size, np.fft.fftfreq(size) * size, indexing="ij")
    f *= np.exp(-((x * stretch[0]) ** 2 + (y * stretch[1]) ** 2) / (2 * cells ** 2))
    n = np.fft.ifft2(f).real
    lo, hi = np.percentile(n, [1, 99])
    return np.clip((n - lo) / (hi - lo), 0, 1)


def save(name, tone, height, strength):
    Image.fromarray((np.clip(tone, 0, 1) * 255).astype(np.uint8)).convert("RGB").save(OUT / f"{name}.webp", quality=88)
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.dstack([-dx, dy, np.ones_like(dx)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(OUT / f"{name}_n.webp", quality=92)


def surfaces():
    s = 1024
    # Concrete under a worn coat of paint: clouds, specks and a few hairline cracks.
    h = noise(s, 60)
    specks = noise(s, 200)
    tone = 0.84 + 0.10 * noise(s, 5) + 0.05 * h - 0.12 * (specks > 0.93) + 0.07 * (specks < 0.05)
    cracks = np.exp(-(np.abs(noise(s, 4) - 0.5) / 0.0022) ** 2) * (noise(s, 3) > 0.62)
    save("concrete", tone - 0.22 * cracks, h * 0.35 - cracks, 1.4)
    # Plaster laid with a trowel.
    h = noise(s, 26, (1, 1.8)) * 0.7 + noise(s, 130) * 0.3
    save("plaster", 0.90 + 0.07 * noise(s, 4) + 0.03 * h, h, 1.1)
    # Boards 125 mm wide along U, each with its own tone and grain.
    v, u = np.mgrid[0:s, 0:s] / s
    boards = 8
    index = np.floor(v * boards).astype(int)
    inside = v * boards - index
    shift = rng.random(boards)[index]
    fibre = noise(s, 90, (9, 1))
    wave = noise(s, 9, (4, 1))
    rings = 0.5 + 0.5 * np.sin((inside * 5 + wave * 9 + shift * 20) * math.tau * 0.6)
    gap = np.exp(-(np.minimum(inside, 1 - inside) / 0.018) ** 2)
    tone = 0.80 + 0.10 * rng.random(boards)[index] + 0.09 * rings * fibre + 0.06 * fibre
    save("wood", tone - 0.45 * gap, fibre * 0.25 + rings * 0.2 - gap * 1.4, 1.6)
    s = 512
    # Powder-coated steel, a woven rug and a board with holes every 25 mm (half a metre per tile).
    h = noise(s, 110)
    save("metal", 0.93 + 0.05 * noise(s, 6) + 0.02 * h, h, 0.5)
    v, u = np.mgrid[0:s, 0:s]
    weave = 0.5 + 0.5 * np.sin(u * math.tau / 16) * np.sin(v * math.tau / 16 + (u // 16 % 2) * math.pi)
    save("fabric", 0.78 + 0.18 * weave + 0.06 * noise(s, 60), weave, 1.8)
    pitch = s / 20
    d = np.hypot((u + 0.5) % pitch - pitch / 2, (v + 0.5) % pitch - pitch / 2)
    hole = np.clip((5.2 - d) / 1.5, 0, 1)
    save("pegs", 0.93 + 0.05 * noise(s, 8) - 0.78 * hole, -hole + 0.1 * noise(s, 90), 1.2)


def cat(d, x, y, r, fill, eye):
    d.ellipse([x - r, y - r * 0.86, x + r, y + r * 0.86], fill=fill)
    for k in (-1, 1):
        d.polygon([(x + k * r * 0.95, y - r * 1.25), (x + k * r * 0.97, y - r * 0.1), (x + k * r * 0.22, y - r * 0.78)], fill=fill)
        d.ellipse([x + k * r * 0.42 - r * 0.12, y - r * 0.16, x + k * r * 0.42 + r * 0.12, y + r * 0.20], fill=eye)
    d.polygon([(x - r * 0.08, y + r * 0.25), (x + r * 0.08, y + r * 0.25), (x, y + r * 0.34)], fill=eye)
    for k in (-1, 1):
        d.arc([x + min(0, k * r * 0.22), y + r * 0.24, x + max(0, k * r * 0.22), y + r * 0.46], 0, 180, fill=eye, width=max(2, int(r * 0.05)))


def paw(d, x, y, r, fill):
    d.ellipse([x - r * 0.62, y - r * 0.18, x + r * 0.62, y + r * 0.78], fill=fill)
    for a, b in ((-0.78, -0.28), (-0.30, -0.72), (0.30, -0.72), (0.78, -0.28)):
        d.ellipse([x + (a - 0.22) * r, y + (b - 0.28) * r, x + (a + 0.22) * r, y + (b + 0.28) * r], fill=fill)


def fade(w, h, stops):
    t = np.linspace(0, 1, h)
    c = np.array([[int(k[i:i + 2], 16) for i in (0, 2, 4)] for _, k in stops], float)
    row = np.stack([np.interp(t, [p for p, _ in stops], c[:, i]) for i in range(3)], 1)
    return Image.fromarray(np.repeat(row[:, None], w, 1).astype(np.uint8))


def art():
    """An atlas of 4 x 2 pictures of 512 x 768: posters, signs and the rug's pattern in the last one."""
    k = 2
    w, h = 512 * k, 768 * k
    sheet = Image.new("RGB", (w * 4, h * 2), "#ffffff")

    def put(im, column, row):
        sheet.paste(im.resize((w, h)), (column * w, row * h))

    # A cat looking at the moon over the city.
    im = fade(w, h, [(0, "1d2350"), (0.55, "7a4f8f"), (1, "ff9f7a")])
    d = ImageDraw.Draw(im)
    for _ in range(90):
        x, y, r = rng.random() * w, rng.random() * h * 0.6, 1 + rng.random() * 4
        d.ellipse([x - r, y - r, x + r, y + r], fill="#fff4d8")
    d.ellipse([w * 0.30, h * 0.14, w * 0.80, h * 0.14 + w * 0.50], fill="#ffeebc")
    x = 0
    while x < w:
        b, t = 50 + rng.random() * 110, h * (0.62 + rng.random() * 0.16)
        d.rectangle([x, t, x + b, h], fill="#2a2450")
        for yy in np.arange(t + 24, h * 0.9, 44):
            for xx in np.arange(x + 14, x + b - 20, 34):
                if rng.random() < 0.45:
                    d.rectangle([xx, yy, xx + 14, yy + 20], fill="#ffd27a")
        x += b
    d.rectangle([0, h * 0.90, w, h], fill="#17132e")
    d.ellipse([w * 0.40, h * 0.68, w * 0.62, h * 0.93], fill="#17132e")
    cat(d, w * 0.51, h * 0.64, w * 0.115, "#17132e", "#17132e")
    d.line([(w * 0.60, h * 0.90), (w * 0.72, h * 0.86), (w * 0.74, h * 0.76), (w * 0.70, h * 0.70)], fill="#17132e", width=34, joint="curve")
    put(im, 0, 0)
    # A cat whose whiskers are circuit tracks.
    im = Image.new("RGB", (w, h), "#f3c64e")
    d = ImageDraw.Draw(im)
    for i in range(6):
        y = h * (0.40 + i * 0.05)
        for side in (-1, 1):
            x0, x1, x2 = w * (0.5 + side * 0.12), w * (0.5 + side * (0.26 + 0.02 * i)), w * (0.5 + side * 0.44)
            y2 = y + (i - 2.5) * h * 0.035
            d.line([(x0, y), (x1, y), (x1 + side * abs(y2 - y), y2), (x2, y2)], fill="#1f6f78", width=16, joint="curve")
            d.ellipse([x2 - 24, y2 - 24, x2 + 24, y2 + 24], fill="#1f6f78")
            d.ellipse([x2 - 10, y2 - 10, x2 + 10, y2 + 10], fill="#f3c64e")
    cat(d, w * 0.5, h * 0.50, w * 0.27, "#23384a", "#f3c64e")
    put(im, 1, 0)
    # Fan and snow.
    im = fade(w, h, [(0, "d8f2f5"), (1, "78c4d8")])
    d = ImageDraw.Draw(im)
    cx, cy, r = w / 2, h * 0.48, w * 0.36
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill="#ffffff")
    for i in range(7):
        a = i / 7 * math.tau
        pts = [(cx + math.cos(a + q * 0.62) * r * 0.90 * p, cy + math.sin(a + q * 0.62) * r * 0.90 * p) for q, p in ((0.0, 0.25), (0.15, 0.7), (0.35, 1.0), (1.0, 1.0), (1.15, 0.6), (0.9, 0.25))]
        d.polygon(pts, fill="#2f8fae")
    d.ellipse([cx - r * 0.27, cy - r * 0.27, cx + r * 0.27, cy + r * 0.27], fill="#f0785a")
    paw(d, cx, cy + 4, r * 0.13, "#ffffff")
    for _ in range(26):
        x, y, q = rng.random() * w, rng.random() * h, 12 + rng.random() * 18
        for a in range(3):
            t = a / 3 * math.pi
            d.line([(x - math.cos(t) * q, y - math.sin(t) * q), (x + math.cos(t) * q, y + math.sin(t) * q)], fill="#ffffff", width=5)
    put(im, 2, 0)
    # Sunset hills with a rail line.
    im = fade(w, h, [(0, "ffcf8a"), (0.5, "ff9a76"), (1, "d9607a")])
    d = ImageDraw.Draw(im)
    d.ellipse([w * 0.28, h * 0.22, w * 0.72, h * 0.22 + w * 0.44], fill="#fff1c9")
    for i, c in enumerate(["#c65b77", "#8f4672", "#573566", "#2d234c"]):
        xs = np.linspace(0, w, 60)
        ys = h * (0.52 + i * 0.12) + np.sin(xs / w * (5 + i * 2) + i * 2.1) * h * 0.045
        d.polygon([(0, h)] + list(zip(xs, ys)) + [(w, h)], fill=c)
    put(im, 3, 0)
    # Signs: a paw, a speech bubble with a heart, a lightning bolt.
    im = Image.new("RGB", (w, h), "#fff6e8")
    paw(ImageDraw.Draw(im), w / 2, h / 2, w * 0.36, "#f0785a")
    put(im, 0, 1)
    im = Image.new("RGB", (w, h), "#55c7b7")
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([w * 0.12, h * 0.26, w * 0.88, h * 0.62], 110, fill="#ffffff")
    d.polygon([(w * 0.30, h * 0.60), (w * 0.52, h * 0.60), (w * 0.28, h * 0.74)], fill="#ffffff")
    q = w * 0.12
    for s in (-1, 1):
        d.ellipse([w / 2 + s * q * 0.62 - q * 0.72, h * 0.37, w / 2 + s * q * 0.62 + q * 0.72, h * 0.37 + q * 1.44], fill="#f0785a")
    d.polygon([(w / 2 - q * 1.24, h * 0.37 + q * 0.98), (w / 2 + q * 1.24, h * 0.37 + q * 0.98), (w / 2, h * 0.37 + q * 2.35)], fill="#f0785a")
    put(im, 1, 1)
    im = Image.new("RGB", (w, h), "#ffd23f")
    d = ImageDraw.Draw(im)
    d.polygon([(w * 0.58, h * 0.20), (w * 0.24, h * 0.54), (w * 0.46, h * 0.54), (w * 0.38, h * 0.82), (w * 0.76, h * 0.44), (w * 0.53, h * 0.44)], fill="#23282e")
    put(im, 2, 1)
    # The rug: bands and paws. Its cell is stretched over the whole rug.
    im = Image.new("RGB", (w, h), "#e9dcc3")
    d = ImageDraw.Draw(im)
    for inset, c in ((0, "#2f6f7c"), (0.045, "#e9dcc3"), (0.065, "#f0a24a"), (0.095, "#3f8794")):
        d.rectangle([w * inset, h * inset * 2 / 3, w * (1 - inset), h * (1 - inset * 2 / 3)], fill=c)
    for i in range(3):
        for j in range(4):
            paw(d, w * (0.24 + i * 0.26), h * (0.17 + j * 0.22) + (i % 2) * h * 0.02, w * 0.062, "#4f9aa6")
    put(im, 3, 1)
    sheet.resize((2048, 1536), Image.LANCZOS).save(OUT / "art.webp", quality=88)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    surfaces()
    art()
    print("PAINTED", sum(p.stat().st_size for p in OUT.glob("*.webp")) // 1024, "KB")
