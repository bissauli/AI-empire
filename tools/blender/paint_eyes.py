"""Paints the irises of the crew: one picture per girl, drawn from shapes and noise.

python tools/blender/paint_eyes.py [sheet.png]

Every eye has a dark rim, a dark top under the lid, a bright lower half, rays around the pupil, a pupil with a
shape of its own and a few highlights. build_crew.py maps the whole picture onto each iris.
"""
import sys, pathlib
import numpy as np
from PIL import Image, ImageFilter

OUT = pathlib.Path(__file__).resolve().parents[2] / "assets/characters"
W, H = 768, 1024
# top, middle, low, glow: the iris from the lid down. ray: strands. rim: outline. pupil: [shape, dark, bright, outline].
EYES = {
    "engineer": {"top": "3d0a12", "mid": "a3201f", "low": "f0692a", "glow": "ffd27a", "ray": "ffe9b0", "rim": "2a060c", "pupil": ["ring", "33060d", "ff7a3a", "ffb765"], "extra": "spark"},
    "electrician": {"top": "28401f", "mid": "2f8a63", "low": "c9b21c", "glow": "fff06a", "ray": "fff7b8", "rim": "15301f", "pupil": ["round", "3d3208", "d9b91d", "fff2a0"], "extra": "stars"},
    "cleaner": {"top": "2b3f78", "mid": "3a7fc0", "low": "6fd0ea", "glow": "e6fbff", "ray": "ffffff", "rim": "1b2c5c", "pupil": ["diamond", "16305f", "e0453c", "ffb0a0"], "extra": "dots"},
    "curator": {"top": "3a1f7a", "mid": "6a4fd0", "low": "7fa8f5", "glow": "e8f1ff", "ray": "ffd9f2", "rim": "2a1560", "pupil": ["star", "5b2fa8", "fff3fb", "ff8fc8"], "extra": "heart"},
    "network": {"top": "0b3a52", "mid": "128a9c", "low": "3fe0d0", "glow": "d6fff4", "ray": "eafff9", "rim": "07293c", "pupil": ["slit", "05202f", "ff8a5c", "ffd2a8"], "extra": "dots"},
    "cooler": {"top": "23356b", "mid": "4a78b8", "low": "9cc6e6", "glow": "f3fbff", "ray": "ffb59a", "rim": "17234c", "pupil": ["slit", "1a2850", "ff8f78", "ffd9cc"], "extra": "dots"},
    "support": {"top": "57103f", "mid": "c0347c", "low": "ff8fb4", "glow": "ffe6ee", "ray": "fff0f4", "rim": "3f0a30", "pupil": ["slit", "4a0c36", "ff5f8f", "ffc4d8"], "extra": "heart"},
    "assembler": {"top": "3f0f3e", "mid": "a83a9c", "low": "ef86d6", "glow": "ffe3f8", "ray": "ffffff", "rim": "2c0a30", "pupil": ["ring", "2a0828", "ff5a3c", "ff9a7a"], "extra": "dots"},
    "courier": {"top": "5a0f2c", "mid": "d02a50", "low": "ff8a78", "glow": "ffe9d2", "ray": "fff2dc", "rim": "3f0a22", "pupil": ["diamond", "4a0a22", "ffb03c", "ffe3a0"], "extra": "stars"},
}


def rgb(code):
    return np.array([int(code[i:i + 2], 16) for i in (0, 2, 4)], np.float32) / 255


def soft(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def blur(mask, radius):
    image = Image.fromarray((np.clip(mask, 0, 1) * 255).astype(np.uint8))
    return np.asarray(image.filter(ImageFilter.GaussianBlur(radius)), np.float32) / 255


def paint(look, seed):
    rng = np.random.default_rng(seed)
    v, u = np.mgrid[0:H, 0:W].astype(np.float32)
    x, y = (u + 0.5) / W * 2 - 1, 1 - (v + 0.5) / H * 2  # The iris outline is the unit circle here; y up.
    r = np.hypot(x, y)
    angle = np.arctan2(y, x)
    edge = 2.5 / W
    color = np.zeros((H, W, 3), np.float32)

    def lay(mask, code, strength=1.0):
        nonlocal color
        m = np.clip(mask * strength, 0, 1)[..., None]
        color = color * (1 - m) + (rgb(code) if isinstance(code, str) else code) * m

    # The body of the iris, from dark under the lid to bright below.
    lay(np.ones_like(x), look["top"])
    lay(soft(0.72, 0.02, y + 0.10 * x * x), look["mid"])
    lay(soft(0.12, -0.55, y - 0.18 * x * x), look["low"])
    lay(soft(0.95, 0.15, np.hypot(x * 0.95, (y + 0.62) * 1.5)), look["glow"], 0.75)
    # Strands: noise around the circle at several widths, fading towards the rim and the lid.
    turn = (angle / (2 * np.pi) + 0.5)
    strands = np.zeros_like(x)
    for count, weight in ((46, 0.5), (110, 0.35), (230, 0.25)):
        noise = rng.random(count + 1)
        noise[-1] = noise[0]
        at = turn * count + 0.35 * np.sin(r * 9 + count)
        i = np.floor(at).astype(int) % count
        t = at - np.floor(at)
        t = t * t * (3 - 2 * t)
        strands += weight * (noise[i] * (1 - t) + noise[(i + 1) % count] * t)
    strands = soft(0.52, 0.86, strands)
    length = 0.62 + 0.26 * rng.random(90)[(turn * 90).astype(int) % 90]
    low = soft(0.35, -0.5, y)
    lay(strands * soft(0.30, 0.42, r) * soft(length, length - 0.22, r) * (0.18 + 0.82 * low), look["ray"], 0.85)
    dark = soft(0.55, 0.9, np.roll(strands, 40, 1))
    lay(dark * soft(0.40, 0.95, r) * (0.35 + 0.4 * soft(-0.2, 0.6, y)), look["rim"], 0.4)
    # A ring of small teeth where the rays end, as on a real iris.
    teeth = 0.5 + 0.5 * np.sin(angle * 38)
    lay(soft(0.03, 0.0, np.abs(r - 0.70 - 0.03 * teeth)) * low, look["glow"], 0.65)
    # The lid's shadow with a soft lower border, then the rim and a thin light line inside it.
    lay(soft(0.25, 0.8, y - 0.12 * np.cos(x * 2.4)), look["rim"], 0.62)
    lay(soft(0.80, 0.97, r), look["rim"], 0.92)
    lay(soft(0.02, 0.0, np.abs(r - 0.845)) * soft(0.5, -0.5, y), look["glow"], 0.7)

    # The pupil.
    kind, deep, bright, line = look["pupil"]
    px, py = x, (y - 0.02) * 1.28
    distance = np.hypot(px, py)
    shapes = {
        "round": distance - 0.36, "ring": distance - 0.34,
        "slit": (np.abs(px) + 0.20 * (py / 0.62) ** 2 * 1.0 - 0.20) * 1.0,
        "diamond": (np.abs(px) * 1.0 + np.abs(py) * 0.92) - 0.34,
        "star": (np.sqrt(np.abs(px)) + np.sqrt(np.abs(py) * 0.82)) - 0.76,
    }
    shape = shapes[kind]
    halo = blur(shape < 0.10, 26)
    if kind == "star":
        lay(blur(distance < 0.44, 20), deep, 0.75)
        lay(soft(0.03, 0.0, np.abs(distance - 0.47)), line, 0.8)
        lay(blur(shape < 0.05, 14), line, 0.9)
        lay(soft(edge * 2, -edge * 2, shape), bright)
    elif kind == "diamond":
        lay(blur(distance < 0.40, 18), deep, 0.9)
        lay(soft(0.025, 0.0, np.abs(distance - 0.45)), line, 0.55)
        lay(soft(0.035, 0.0, shape - 0.015), rgb(deep) * 0.6)
        lay(soft(edge * 2, -edge * 2, shape + 0.03), bright)
        lay(soft(edge * 2, -edge * 2, np.abs(px + 0.03) + np.abs(py - 0.07) * 0.92 - 0.15), line, 0.7)
        lay(soft(0.0, -0.35, py) * (shape < -0.03), rgb(bright) * 0.62, 0.8)
    elif kind == "slit":
        lay(halo, deep, 0.75)
        lay(soft(edge * 3, -edge * 3, shape), rgb(deep) * 0.7)
        inner = np.abs(px) + 0.075 * (py / 0.5) ** 2 - 0.075
        lay(blur(inner < 0.0, 7), bright, 0.95)
        lay(soft(edge * 2, -edge * 2, inner + 0.045), line)
    else:
        lay(halo, deep, 0.85)
        lay(soft(edge * 3, -edge * 3, shape), rgb(deep) * 0.6)
        if kind == "ring":
            ring = np.hypot(px * 1.35, py) - 0.15
            lay(blur(np.abs(ring) < 0.05, 6), bright, 0.95)
            lay(soft(0.022, 0.0, np.abs(ring)), line)
        else:
            lay(blur((distance < 0.31) & (py < 0.02 + 0.05 * np.sin(px * 30)), 6), bright, 0.9)
            lay(soft(0.02, 0.0, np.abs(distance - 0.36)), line, 0.6)
            lay(soft(0.015, 0.0, np.abs(np.hypot(px, py - 0.10) - 0.19)), rgb(deep) * 0.6, 0.8)

    # Light bounced up from below, then the highlights.
    lay(soft(0.06, 0.0, np.abs(np.hypot(x, y + 0.02) - 0.77)) * soft(-0.55, -0.75, y), "ffffff", 0.35)

    def blob(cx, cy, rx, ry, tilt=0.0, code="ffffff", outline=None):
        c, s = np.cos(tilt), np.sin(tilt)
        dx, dy = (x - cx), (y - cy) * H / W
        d = np.hypot((dx * c + dy * s) / rx, (-dx * s + dy * c) / ry)
        if outline:
            lay(soft(1.32, 1.12, d), outline, 0.9)
        lay(soft(1.06, 0.94, d), code)

    def star(cx, cy, size, code="ffffff"):
        dx, dy = np.abs(x - cx) / size, np.abs(y - cy) * H / W / size
        lay(blur(np.sqrt(dx) + np.sqrt(dy) < 1.0, 5), look["glow"], 0.8)
        lay(soft(1.02, 0.94, np.sqrt(dx) + np.sqrt(dy)), code)

    def heart(cx, cy, size, code="ffffff", outline=None):
        dx, dy = (x - cx) / size, (y - cy) * H / W / size
        d = (dx * dx + dy * dy - 0.42) ** 3 - dx * dx * dy ** 3 * 1.1
        if outline:
            ox, oy = dx / 1.22, dy / 1.22
            lay(((ox * ox + oy * oy - 0.42) ** 3 - ox * ox * oy ** 3 * 1.1) < 0, outline)
        lay(soft(0.004, -0.004, d), code)

    extra = look["extra"]
    if extra == "heart":
        heart(-0.40, 0.36, 0.27, "fff4f8", look["pupil"][3])
        blob(0.05, 0.60, 0.085, 0.075)
    else:
        blob(-0.34, 0.47, 0.20, 0.155, -0.35, "ffffff", look["glow"])
        blob(-0.09, 0.42, 0.055, 0.05)
    blob(0.47, -0.42, 0.085, 0.11, 0.5, "ffffff", look["glow"])
    blob(0.33, -0.60, 0.04, 0.04)
    if extra == "stars":
        star(0.30, 0.44, 0.20, "fff3b0")
        star(-0.32, -0.55, 0.19)
        star(0.52, 0.18, 0.11, "ffd98a")
    elif extra == "spark":
        star(0.34, 0.40, 0.17, "ffe0a0")
        star(-0.42, -0.46, 0.13)
    elif extra == "heart":
        star(0.42, 0.30, 0.13)
        blob(-0.42, -0.45, 0.045, 0.045)
    else:
        for cx, cy, s in ((0.36, 0.40, 0.045), (0.48, 0.26, 0.03), (0.26, 0.52, 0.025), (-0.44, -0.40, 0.045), (-0.34, -0.52, 0.028)):
            blob(cx, cy, s, s)
    return np.clip(color, 0, 1)


if __name__ == "__main__":
    pictures = {}
    for number, (role, look) in enumerate(EYES.items()):
        image = Image.fromarray((paint(look, 40 + number) * 255 + 0.5).astype(np.uint8), "RGB")
        (OUT / role).mkdir(parents=True, exist_ok=True)
        image.save(OUT / role / "iris.webp", quality=92, method=6)
        pictures[role] = image
    if len(sys.argv) > 1:
        sheet = Image.new("RGB", (5 * 390, 2 * 520), (235, 225, 220))
        mask = Image.new("L", (W, H), 0)
        from PIL import ImageDraw
        ImageDraw.Draw(mask).ellipse((0, 0, W - 1, H - 1), fill=255)
        for i, image in enumerate(pictures.values()):
            sheet.paste(image.resize((370, 494), Image.LANCZOS), (i % 5 * 390 + 10, i // 5 * 520 + 13), mask.resize((370, 494)))
        sheet.save(sys.argv[1])
    print("PAINTED", ", ".join(pictures))
