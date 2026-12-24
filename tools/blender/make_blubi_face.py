"""Draws Blubi's expressions: a 4 by 2 atlas. python tools/blender/make_blubi_face.py"""
import pathlib
from PIL import Image, ImageDraw

OUT = pathlib.Path(__file__).resolve().parents[2] / "assets/characters/blubi/blubi_face.webp"
CELL, UP = 256, 4
SKIN, INK, WHITE = "#ffe0c8", "#27344d", "#ffffff"
# expression -> (eyes, mouth). The game picks them by position.
FACES = [("open", "smile"), ("shut", "smile"), ("open", "talk"), ("dizzy", "wobble"), ("smug", "grin"), ("wide", "oh"), ("sad", "frown"), ("star", "laugh")]
sheet = Image.new("RGB", (CELL * 4, CELL * 2), SKIN)
for index, (eyes, mouth) in enumerate(FACES):
    s = CELL * UP / 256
    image = Image.new("RGB", (CELL * UP, CELL * UP), SKIN)
    d = ImageDraw.Draw(image)
    def oval(x, y, rx, ry, fill): d.ellipse([(x - rx) * s, (y - ry) * s, (x + rx) * s, (y + ry) * s], fill=fill)
    def arc(x, y, rx, ry, a, b, w, fill=INK): d.arc([(x - rx) * s, (y - ry) * s, (x + rx) * s, (y + ry) * s], a, b, fill, int(w * s))
    def line(points, w, fill=INK): d.line([(x * s, y * s) for x, y in points], fill, int(w * s), "curve")
    for side in (-1, 1):
        x = 128 + side * 50
        oval(x + side * 22, 172, 17, 9, "#ffb3a0")
        if eyes in ("open", "wide", "sad", "smug"):
            tall = {"open": 33, "wide": 37, "sad": 30, "smug": 31}[eyes]
            oval(x, 128, 25, tall, INK)
            oval(x, 137, 20, tall - 12, "#1d7d78")
            oval(x, 146, 14, 11, "#5fd8c6")
            oval(x - 8, 112, 9, 11, WHITE)
            oval(x + 9, 147, 5, 5, WHITE)
            arc(x, 122, 30, 34, 200, 340, 6)
            if eyes == "smug":
                d.rectangle([(x - 34) * s, 84 * s, (x + 34) * s, 118 * s], fill=SKIN)
                line([(x - 28, 119), (x + 28, 119)], 7)
            if eyes == "sad":
                line([(x - side * 24, 78), (x + side * 18, 88)], 6)
            elif eyes != "smug":
                arc(x, 84, 20, 9, 200, 340, 4)
        elif eyes == "shut":
            arc(x, 124, 25, 17, 15, 165, 7)
        elif eyes == "dizzy":
            points = []
            import math
            for k in range(60):
                t = k / 59 * math.tau * 2.4
                points.append((x + math.cos(t) * (3 + k * 0.4), 128 + math.sin(t) * (3 + k * 0.4)))
            line(points, 5)
        elif eyes == "star":
            import math
            oval(x, 128, 27, 33, INK)
            d.polygon([((x + math.cos(-math.pi / 2 + k * math.pi / 5) * (22 if k % 2 == 0 else 9.5)) * s, (128 + math.sin(-math.pi / 2 + k * math.pi / 5) * (22 if k % 2 == 0 else 9.5)) * s) for k in range(10)], fill="#ffd84a")
    if mouth == "smile": arc(128, 168, 15, 12, 20, 160, 5)
    elif mouth == "talk": oval(128, 183, 13, 14, "#a8433c"); oval(128, 190, 9, 6, "#ff8a70")
    elif mouth == "wobble": line([(104, 184), (112, 178), (120, 186), (128, 178), (136, 186), (144, 178), (152, 184)], 5)
    elif mouth == "grin": arc(133, 166, 20, 16, 10, 150, 5); d.polygon([(146 * s, 178 * s), (154 * s, 173 * s), (152 * s, 186 * s)], fill=WHITE)
    elif mouth == "oh": oval(128, 184, 8, 10, "#a8433c")
    elif mouth == "frown": arc(128, 194, 14, 11, 200, 340, 5)
    elif mouth == "laugh": d.pieslice([106 * s, 156 * s, 150 * s, 206 * s], 0, 180, fill="#a8433c"); oval(128, 197, 12, 7, "#ff8a70")
    sheet.paste(image.resize((CELL, CELL), Image.LANCZOS), ((index % 4) * CELL, (index // 4) * CELL))
OUT.parent.mkdir(parents=True, exist_ok=True)
sheet.save(OUT, quality=92, method=6)
print("done", OUT.stat().st_size // 1024, "KB")
