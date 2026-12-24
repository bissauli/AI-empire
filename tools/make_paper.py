"""Draws the material the interface is cut from: paper grain, cork, wood and stickers, into assets/paper.

python tools/make_paper.py
"""
import math, random
from pathlib import Path
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parent.parent / "assets" / "paper"
OUT.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(11)


def noise(w, h, cx, cy):
    """Smooth noise that repeats at the borders, from 0 to 1."""
    small = Image.fromarray((rng.random((cy, cx)) * 255).astype("uint8"))
    tiled = Image.new("L", (cx * 3, cy * 3))
    for x in range(3):
        for y in range(3):
            tiled.paste(small, (x * cx, y * cy))
    big = tiled.resize((w * 3, h * 3), Image.BICUBIC).crop((w, h, w * 2, h * 2))
    return np.asarray(big, float) / 255


def save(name, rgb):
    Image.fromarray(np.clip(rgb, 0, 255).astype("uint8")).save(OUT / f"{name}.webp", quality=88, method=6)


def grain():
    """Nearly white, to be multiplied by the colour of each paper: pulp, fibres and soft creases."""
    n = 512
    v = 240 + (noise(n, n, 7, 7) - 0.5) * 14 + (noise(n, n, 60, 60) - 0.5) * 9 + rng.normal(0, 3.0, (n, n))
    fibres = Image.new("L", (n * 3, n * 3), 0)
    pen, rnd = ImageDraw.Draw(fibres), random.Random(5)
    for _ in range(420):
        x, y, a, long = rnd.uniform(0, n), rnd.uniform(0, n), rnd.uniform(0, 6.28), rnd.uniform(5, 20)
        bend = rnd.uniform(-0.6, 0.6)
        line = [(x + math.cos(a + bend * t / 6) * long * t / 6, y + math.sin(a + bend * t / 6) * long * t / 6) for t in range(7)]
        for ox in range(3):
            for oy in range(3):
                pen.line([(px + ox * n, py + oy * n) for px, py in line], fill=rnd.randint(40, 130))
    v -= np.asarray(fibres.filter(ImageFilter.GaussianBlur(0.6)).crop((n, n, 2 * n, 2 * n)), float) * 0.11
    save("grain", np.stack([v, v - 0.5, v - 2.5], -1))


def cork():
    n = 512
    base = np.stack([noise(n, n, 40, 40) * 0.5 + noise(n, n, 90, 90) * 0.5] * 3, -1)
    rgb = np.array([150, 104, 62]) + (base - 0.5) * np.array([86, 72, 52])
    img, rnd = Image.fromarray(np.clip(rgb, 0, 255).astype("uint8")), random.Random(8)
    pen = ImageDraw.Draw(img, "RGBA")
    for _ in range(3000):
        x, y, r = rnd.uniform(0, n), rnd.uniform(0, n), rnd.uniform(1, 4.6)
        code = rnd.choice([(92, 56, 30), (182, 134, 84), (120, 78, 44), (206, 160, 106), (74, 44, 24)])
        turn = [(math.cos(k) * r * rnd.uniform(0.6, 1.3), math.sin(k) * r * rnd.uniform(0.5, 1.1)) for k in np.arange(0, 6.2, 0.9)]
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                if -9 < x + ox < n + 9 and -9 < y + oy < n + 9:
                    pen.polygon([(x + ox + a, y + oy + b) for a, b in turn], fill=code + (rnd.randint(50, 130),))
    save("cork", np.asarray(img.filter(ImageFilter.GaussianBlur(0.5)), float))


def wood():
    """Grain along X. Tiles both ways."""
    w, h = 512, 256
    y = np.arange(h)[:, None] / h * math.tau
    wave = np.sin(y * 9 + noise(w, h, 4, 5) * 9) * 0.5 + np.sin(y * 21 + noise(w, h, 5, 6) * 8) * 0.3 + (noise(w, h, 5, 110) - 0.5) * 1.6
    rgb = np.array([134, 82, 43]) + wave[..., None] * np.array([20, 15, 10]) + rng.normal(0, 2.5, (h, w, 1))
    save("wood", rgb)


S = 4  # Stickers are drawn this many times larger.


def sticker(name, draw, size=112):
    """`draw(pen, c)` in a square of 100 units. A white rim and a soft shade make it a sticker."""
    n = size * S
    art = Image.new("RGBA", (n, n))
    k = n / 128
    draw(ImageDraw.Draw(art), lambda *p: [((x + 14) * k, (y + 14) * k) for x, y in p], k)
    alpha = art.getchannel("A")
    rim = alpha.filter(ImageFilter.GaussianBlur(5 * k * 0.8)).point(lambda v: 255 if v > 18 else 0).filter(ImageFilter.GaussianBlur(S * 0.4))
    out = Image.new("RGBA", (n, n))
    out.paste((40, 24, 14, 95), (0, 0), ImageChops.offset(rim, int(2 * k), int(3 * k)).filter(ImageFilter.GaussianBlur(2 * k)).point(lambda v: v * 95 // 255))
    white = Image.new("RGBA", (n, n), (250, 246, 236, 255)); white.putalpha(rim)
    out.alpha_composite(white); out.alpha_composite(art)
    out.resize((size, size), Image.LANCZOS).save(OUT / f"st_{name}.webp", quality=92, method=6)


def star_points(cx, cy, r, inner, count=5):
    return [(cx + math.sin(i * math.pi / count) * (r if i % 2 == 0 else r * inner), cy - math.cos(i * math.pi / count) * (r if i % 2 == 0 else r * inner)) for i in range(count * 2)]


def disc(pen, c, k, x, y, rx, fill, ry=None):
    a, b = c((x - rx, y - (ry or rx)), (x + rx, y + (ry or rx)))
    pen.ellipse([a, b], fill=fill)


def face(pen, c, k, ink, x=50, y=54, s=1.0):
    for d in (-1, 1):
        disc(pen, c, k, x + d * 13 * s, y, 3.6 * s, ink, 4.8 * s)
        disc(pen, c, k, x + d * 23 * s, y + 9 * s, 4.6 * s, (240, 130, 120, 190), 3 * s)
    a, b = c((x - 7 * s, y - 1 * s), (x + 7 * s, y + 11 * s))
    pen.arc([a, b], 20, 160, fill=ink, width=int(2.8 * k * s))


INK = (43, 38, 34, 255)


def stickers():
    def star(pen, c, k):
        pen.polygon(c(*star_points(50, 53, 50, 0.52)), fill="#eebb36")
        pen.polygon(c(*star_points(50, 53, 41, 0.52)), fill="#f7d56a")
        face(pen, c, k, INK)

    def heart(pen, c, k):
        pts = [(50 + 2.9 * 16 * math.sin(t) ** 3, 47 - 2.9 * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))) for t in np.arange(0, 6.28, 0.07)]
        pen.polygon(c(*pts), fill="#c8344a")
        disc(pen, c, k, 29, 30, 9, (255, 190, 195, 230), 6)

    def paw(pen, c, k):
        disc(pen, c, k, 50, 66, 27, "#df7638", 23)
        for x, y in ((17, 42), (38, 21), (62, 21), (83, 42)):
            disc(pen, c, k, x, y, 11.5, "#df7638", 14)

    def bolt(pen, c, k):
        pen.polygon(c((62, 0), (16, 56), (45, 56), (34, 100), (86, 38), (55, 38)), fill="#eebb36")
        pen.polygon(c((58, 14), (30, 50), (52, 50), (46, 76), (72, 44), (49, 44)), fill="#fbe08a")

    def fish(pen, c, k):
        pen.polygon(c((66, 50), (98, 24), (92, 50), (98, 76)), fill="#2f7f8f")
        disc(pen, c, k, 40, 50, 38, "#4fa9b8", 25)
        for x in (44, 56):
            a, b = c((x - 9, 34), (x + 9, 66)); pen.arc([a, b], 290, 70, fill="#2f7f8f", width=int(3 * k))
        disc(pen, c, k, 20, 44, 5, INK); disc(pen, c, k, 18.5, 42.5, 1.7, "white")

    def check(pen, c, k):
        disc(pen, c, k, 50, 50, 47, "#2e7a4d"); disc(pen, c, k, 50, 50, 40, "#3f9562")
        pen.line(c((26, 52), (43, 69), (75, 32)), fill="#fbf6ea", width=int(11 * k), joint="curve")

    def flower(pen, c, k):
        for i in range(6):
            disc(pen, c, k, 50 + math.cos(i * math.tau / 6) * 28, 50 + math.sin(i * math.tau / 6) * 28, 19, "#d9789a")
        disc(pen, c, k, 50, 50, 19, "#f7d56a")
        face(pen, c, k, INK, 50, 47, 0.62)

    def coin(pen, c, k):
        disc(pen, c, k, 50, 50, 47, "#c98a1e"); disc(pen, c, k, 50, 50, 39, "#f2c64d")
        pen.arc([*c((36, 24), (64, 52))], 100, 350, fill="#a56c12", width=int(7 * k)); pen.arc([*c((36, 46), (64, 74))], 280, 170, fill="#a56c12", width=int(7 * k))
        pen.line(c((50, 15), (50, 85)), fill="#a56c12", width=int(6 * k))

    def chip(pen, c, k):
        for i in range(4):
            for a, b in (((0, 22 + i * 17), (100, 28 + i * 17)), ((22 + i * 17, 0), (28 + i * 17, 100))):
                pen.rectangle(c(a, b), fill="#c9a24a")
        pen.rounded_rectangle([*c((10, 10), (90, 90))], radius=9 * k, fill="#1f4f4b"); pen.rounded_rectangle([*c((22, 22), (78, 78))], radius=6 * k, fill="#2f7f73")
        face(pen, c, k, "#fbf6ea", 50, 45, 1.0)

    def cat(pen, c, k):
        pen.polygon(c((10, 46), (14, 2), (46, 24)), fill="#3a3430"); pen.polygon(c((90, 46), (86, 2), (54, 24)), fill="#3a3430")
        pen.polygon(c((18, 32), (20, 14), (34, 24)), fill="#d9789a"); pen.polygon(c((82, 32), (80, 14), (66, 24)), fill="#d9789a")
        disc(pen, c, k, 50, 56, 44, "#3a3430", 38)
        for d in (-1, 1):
            disc(pen, c, k, 50 + d * 19, 52, 10, "#f7d56a", 11); disc(pen, c, k, 50 + d * 19, 52, 3.4, INK, 9)
        pen.polygon(c((46, 66), (54, 66), (50, 71)), fill="#d9789a")

    for f in (star, heart, paw, bolt, fish, check, flower, coin, chip, cat):
        sticker(f.__name__, f)


grain(); cork(); wood(); stickers()
print("SAVED", len(list(OUT.glob("*.webp"))), "files,", sum(f.stat().st_size for f in OUT.glob("*.webp")) // 1024, "KB")
