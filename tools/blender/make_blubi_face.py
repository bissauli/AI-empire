"""Draws Blubi's pictures. python tools/blender/make_blubi_face.py

blubi_face.webp: her expressions, a 4 by 3 atlas. The game takes brows, eyes and mouth from different cells (game/toon.gd), so they
must stay in their own areas. Its alpha marks the inside of the eyes, where the gaze moves: opaque there and lower elsewhere.
blubi_cloth.webp: the skirt (top), the apron (bottom left) and the lace of the ruffles (bottom right).
"""
import math, pathlib
from PIL import Image, ImageDraw, ImageFilter

OUT = pathlib.Path(__file__).resolve().parents[2] / "assets/characters/blubi"
CELL, UP = 512, 3
SKIN, INK, WHITE = "#fff0e8", "#1d1836", "#ffffff"
LIP, WARM = "#6e2f3f", "#6b2c40" # Lines on the skin are never plain black.
S = CELL * UP / 256 # The cells are drawn in units of 1/256.
# expression -> (eyes, brows, mouth)
FACES = [("open", "calm", "smile"), ("shut", "calm", "smile"), ("open", "calm", "talk"), ("dizzy", "sad", "wobble"),
    ("half", "flat", "cat"), ("wide", "up", "oh"), ("sad", "sad", "frown"), ("joy", "up", "laugh"),
    ("lid1", "calm", "ah"), ("lid2", "calm", "eh"), ("wink", "up", "sleep"), ("sparkle", "up", "grin")]
CLOSING = {"lid1": 0.42, "lid2": 0.76} # How far the lids of a blink have come down.
OPEN_LASH = ([(-34, 115), (-27, 101), (-12, 91.5), (8, 88), (26, 91.5), (41, 102), (54, 120)], [(-34, 115), (-23, 109.5), (-10, 105.5), (6, 104), (21, 106), (34, 113), (54, 120)])
SHUT_LASH = ([(-30, 129), (-19, 137), (-8, 140), (4, 141), (20, 138), (34, 128), (46, 118)], [(-30, 129), (-20, 142), (-9, 147), (4, 149), (21, 146), (37, 134), (46, 118)])
# Measured on the design sheets: 0 is the middle of the face, the chin is at 200 and one unit is 1/256 of FACE_SPAN.
EYE_X, EYE_Y = 64, 127


def rgb(code):
    return tuple(int(code[i:i + 2], 16) for i in (1, 3, 5))


def gradient(size, stops):
    """A vertical gradient; stops are (height 0..1, colour)."""
    column = Image.new("RGB", (1, size[1]))
    for y in range(size[1]):
        t = y / max(1, size[1] - 1)
        for (a, ca), (b, cb) in zip(stops, stops[1:]):
            if t <= b:
                k = (t - a) / max(1e-6, b - a)
                column.putpixel((0, y), tuple(round(p + (q - p) * k) for p, q in zip(rgb(ca), rgb(cb))))
                break
    return column.resize(size)


class Pen:
    def __init__(self, image, scale):
        self.image, self.d, self.s = image, ImageDraw.Draw(image), scale

    def oval(self, x, y, rx, ry, fill):
        self.d.ellipse([(x - rx) * self.s, (y - ry) * self.s, (x + rx) * self.s, (y + ry) * self.s], fill=fill)

    def poly(self, points, fill):
        self.d.polygon([(x * self.s, y * self.s) for x, y in points], fill=fill)

    def stroke(self, points, width, fill=INK):
        """A brush line through the points; width is a number or one per point, so that lines can taper."""
        fine = []
        for i in range(len(points) - 1):
            p = [points[max(0, i - 1)], points[i], points[i + 1], points[min(len(points) - 1, i + 2)]]
            for k in range(24):
                t = k / 24
                xy = [0.5 * (2 * p[1][a] + (p[2][a] - p[0][a]) * t + (2 * p[0][a] - 5 * p[1][a] + 4 * p[2][a] - p[3][a]) * t * t
                    + (3 * p[1][a] - p[0][a] - 3 * p[2][a] + p[3][a]) * t ** 3) for a in (0, 1)]
                w = width if not isinstance(width, (list, tuple)) else width[i] + (width[i + 1] - width[i]) * t
                fine.append((*xy, w))
        fine.append((*points[-1], width if not isinstance(width, (list, tuple)) else width[-1]))
        for (x0, y0, w0), (x1, y1, w1) in zip(fine, fine[1:]):
            for k in range(3):
                t = k / 3
                self.oval(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, (w0 + (w1 - w0) * t) / 2, (w0 + (w1 - w0) * t) / 2, fill)


def soft(image, x, y, rx, ry, colour, strength, blur):
    mask = Image.new("L", image.size, 0)
    Pen(mask, S).oval(x, y, rx, ry, int(255 * strength))
    image.paste(Image.new("RGB", image.size, colour), (0, 0), mask.filter(ImageFilter.GaussianBlur(blur * S)))


def block(x, y, rx, ry, power=2.5, count=72):
    """An oval with flat sides, the shape of an iris."""
    bend = lambda k: math.copysign(abs(k) ** (2 / power), k)
    return [(x + rx * bend(math.cos(k * math.tau / count)), y + ry * bend(math.sin(k * math.tau / count))) for k in range(count)]


def curve(points, steps=16):
    """The points of a smooth line through these."""
    fine = []
    for i in range(len(points) - 1):
        p = [points[max(0, i - 1)], points[i], points[i + 1], points[min(len(points) - 1, i + 2)]]
        for k in range(steps):
            t = k / steps
            fine.append(tuple(0.5 * (2 * p[1][a] + (p[2][a] - p[0][a]) * t + (2 * p[0][a] - 5 * p[1][a] + 4 * p[2][a] - p[3][a]) * t * t
                + (3 * p[1][a] - p[0][a] - 3 * p[2][a] + p[3][a]) * t ** 3) for a in (0, 1)))
    return fine + [points[-1]]


def lash(image, out, top, bottom, inside=None):
    """The upper lashes, a solid shape between two lines that warms up towards the outer corner."""
    shape = Image.new("L", image.size, 0)
    line = [(out(k), y) for k, y in curve(top)] + [(out(k), y) for k, y in curve(bottom)][::-1]
    Pen(shape, S).poly(line, 255)
    if inside: Pen(inside, S).poly(line, 0)
    image.paste(Image.new("RGB", image.size, INK), (0, 0), shape)
    warm = Image.new("L", image.size, 0)
    Pen(warm, S).oval(out(50), 124, 15, 22, 170)
    image.paste(Image.new("RGB", image.size, WARM), (0, 0), Image.composite(warm.filter(ImageFilter.GaussianBlur(4 * S)), Image.new("L", image.size, 0), shape))


def eye(image, side, kind, opening):
    """`side` is -1 on the left of the picture. The outer corner is away from the middle. `opening` gets the inside of the eye."""
    if kind == "wink": kind = "open" if side < 0 else "joy"
    x, y = 128 + side * EYE_X, EYE_Y
    out = lambda k: x + side * k
    pen = Pen(image, S)
    if kind == "shut":
        lash(image, out, [(-30, 129), (-18, 137), (0, 141), (20, 138), (36, 127), (45, 118)], [(-30, 129), (-19, 142), (0, 149), (22, 146), (39, 133), (45, 118)])
        for k, h, a, b in ((24, 143, 31, 151), (33, 137, 43, 142), (12, 146, 15, 154)): pen.stroke([(out(k), h), (out(a), b)], [4.5, 0.7])
        return
    if kind == "joy":
        lash(image, out, [(-31, 145), (-20, 126), (-2, 116), (18, 120), (33, 134), (43, 149)], [(-31, 145), (-18, 133), (-2, 126), (16, 130), (29, 141), (43, 149)])
        for k, h, a, b in ((25, 127, 37, 122), (33, 135, 46, 133), (14, 121, 21, 112)): pen.stroke([(out(k), h), (out(a), b)], [5, 0.7])
        return
    if kind == "dizzy":
        pen.stroke([(x + math.cos(k * 0.42) * (1.5 + k * 0.62), y + 3 + math.sin(k * 0.42) * (1.5 + k * 0.62)) for k in range(38)], 4.4, "#2b3478")
        return
    rx, ry = {"wide": (23, 26)}.get(kind, (27, 30))
    low = {"half": 14, "sad": 2}.get(kind, 0) # How far the lid comes down.
    white, iris, core = (Image.new("L", image.size, 0) for _ in range(3))
    Pen(white, S).poly(block(out(7), y + 2, 36, 25, 2.3), 255)
    Pen(iris, S).poly(block(x, y, rx, ry), 255)
    Pen(core, S).poly(block(x, y, rx - 1.7, ry - 1.5), 255)
    closing = CLOSING.get(kind, 0)
    lids = [[(a + (c - a) * closing, b + (d - b) * closing) for (a, b), (c, d) in zip(*pair)] for pair in zip(OPEN_LASH, SHUT_LASH)]
    if closing:
        above = [(out(a), (b + d) / 2) for (a, b), (_, d) in zip(curve(lids[0]), curve(lids[1]))]
        for mask in (white, iris, core): Pen(mask, S).poly([(out(-60), 60), (out(-60), above[0][1])] + above + [(out(64), above[-1][1]), (out(64), 60)], 0)
    if low:
        for mask in (white, iris, core): Pen(mask, S).poly([(x - 60, y - 70), (x + 60, y - 70), (x + 60, 101 + low), (x - 60, 101 + low)], 0)
    ball = Image.new("RGB", image.size, "#fdfcff")
    ball.paste(Image.new("RGB", image.size, "#1f2760"), (0, 0), iris)
    # Night blue above, and light that gathers at the bottom in three clear steps.
    inside = Image.new("RGB", image.size)
    top, tall = int((y - ry) * S), int(ry * 2 * S)
    inside.paste(gradient((image.size[0], tall), [(0, "#262b66"), (0.42, "#33478f"), (0.68, "#3f66b4"), (1, "#4a83cc")]), (0, top))
    for h, a, b, colour in ((15.5, rx * 0.87, 14.5, "#5b9fdb"), (20, rx * 0.70, 9.5, "#84c5ee"), (23.5, rx * 0.44, 5, "#c4eafa")):
        layer = Image.new("L", image.size, 0)
        Pen(layer, S).oval(x, y + h * ry / 29, a, b * ry / 29, 255)
        inside.paste(Image.new("RGB", image.size, colour), (0, 0), layer.filter(ImageFilter.GaussianBlur(0.8 * S)))
    Pen(inside, S).oval(x, y - 1, 5.4, 9.5, "#141a4a")
    ball.paste(inside, (0, 0), core)
    shade = Image.new("L", image.size, 0)
    Pen(shade, S).oval(out(5), 96 + low, 46, 15, 120)
    ball.paste(Image.new("RGB", image.size, "#3a3672"), (0, 0), shade.filter(ImageFilter.GaussianBlur(1.6 * S)))
    b = Pen(ball, S)
    if kind == "sparkle":
        b.oval(x - 7, y - 9, 8.5, 9.5, WHITE)
        b.oval(x + 9, y + 11, 5, 5, "#f2fbff")
        b.oval(x - 10, y + 14, 2.6, 2.6, "#f2fbff")
        b.oval(x + 8, y - 13, 3, 3, WHITE)
    elif kind == "half":
        b.oval(x - 5, y - 4, 8.5, 6.5, WHITE)
    else:
        b.oval(x - 7, y - 12.5 + low, 5.4, 5.6, WHITE)
        b.oval(x + 5.5, y - 15.5 + low, 2.5, 2.7, WHITE)
        if kind in ("sad", "wide"): b.oval(x + 9, y + 13, 3.6, 3.2, "#f2fbff")
    image.paste(ball, (0, 0), white)
    image.paste(ball, (0, 0), iris)
    opening.paste(255, (0, 0), white)
    opening.paste(255, (0, 0), iris)
    pen = Pen(image, S)
    if kind == "half":
        lash(image, out, [(-32, 109), (-10, 107), (14, 109), (36, 113), (50, 119)], [(-32, 114), (-10, 117.5), (14, 119.5), (36, 122), (50, 119)], opening)
    elif closing:
        lash(image, out, *lids, opening)
        for k, h, a, b2 in ((42, 107 + 24 * closing, 56, 109 + 30 * closing), (30, 98 + 42 * closing, 40, 90 + 60 * closing)): pen.stroke([(out(k), h), (out(a), b2)], [5, 0.7])
    else:
        up = -4 if kind == "wide" else 0
        slant = (lambda k: 0.13 * (k + 5)) if kind == "sad" else (lambda k: 0.0)
        put = lambda line: [(k, h + up + low * 0.5 + slant(k)) for k, h in line]
        lash(image, out, put(OPEN_LASH[0]), put(OPEN_LASH[1]), opening)
        for k, h, a, b2 in ((-14, 95, -21, 85), (-5, 92, -9, 83.5), (43, 106, 58, 108)):
            pen.stroke([(out(k), h + up + low * 0.5 + slant(k)), (out(a), b2 + up + low * 0.5 + slant(a))], [6, 0.7])
        pen.stroke([(out(42), 112 + up + slant(40)), (out(45), 125 + slant(40)), (out(41), 139)], [7, 4.4, 0.8], WARM)
        pen.stroke([(out(-14), 78 + up + slant(-14)), (out(3), 75 + up), (out(20), 78.5 + up + slant(20))], [0.7, 2, 0.7], "#dc9f94")
    pen.stroke([(out(25), 153), (out(33), 149), (out(38), 143)], [0.7, 2.2, 0.8], "#a45a66")


def face(eyes, brows, mouth):
    image = Image.new("RGB", (CELL * UP, CELL * UP), SKIN)
    opening = Image.new("L", image.size, 0)
    # The shadow of the bangs on the forehead.
    image.paste(gradient((image.size[0], int(84 * S)), [(0, "#f6cfc6"), (0.6, "#fadcd2"), (1, SKIN)]), (0, 0))
    for side in (-1, 1):
        x = 128 + side * EYE_X
        soft(image, x + side * 9, 164, 20, 9.5, "#ff8f88", 0.72, 5)
        eye(image, side, eyes, opening)
        pen = Pen(image, S)
        for k in (-1, 0, 1): pen.stroke([(x + side * 9 + k * 7 + 2, 161), (x + side * 9 + k * 7 - 2, 168)], [1, 1.5], "#ee7f80")
        inner, outer = {"calm": (0, 0), "up": (-4, -5), "sad": (-7, 6), "flat": (5, 1)}[brows]
        pen.stroke([(x - side * 21, 53 + inner), (x - side * 5, 50 + (inner + outer) / 2), (x + side * 13, 55 + outer)], [1.4, 3, 1], "#343568")
    pen = Pen(image, S)
    red, tongue = "#a8323f", "#f58a8c"
    if mouth == "smile": pen.stroke([(112, 169), (119, 173.5), (128, 175), (137, 173.5), (144, 169)], [1.2, 2.3, 2.5, 2.3, 1.2], LIP)
    elif mouth == "cat": pen.stroke([(113, 170), (117, 175), (123, 175), (128, 170), (133, 175), (139, 175), (143, 170)], [1.2, 2.3, 2.5, 2.4, 2.5, 2.3, 1.2], LIP)
    elif mouth == "wobble": pen.stroke([(108, 175), (114, 170), (121, 176), (128, 170), (135, 176), (142, 170), (148, 175)], 2.5, LIP)
    elif mouth == "oh": pen.oval(128, 174, 5, 6, LIP); pen.oval(128, 174, 3.4, 4.4, red)
    elif mouth == "frown": pen.stroke([(119, 176), (124, 171.5), (132, 171.5), (137, 176)], [1.2, 2.5, 2.5, 1.2], LIP)
    elif mouth == "sleep": pen.oval(128, 174, 3.6, 3.2, LIP); pen.oval(128, 174.2, 2, 1.7, red)
    else:
        wide, deep, at = {"talk": (10, 12, 168), "ah": (7, 7.5, 170), "eh": (13, 7, 169), "grin": (15, 16, 165), "laugh": (20, 25, 162)}[mouth]
        shape = lambda g: curve([(128 - wide - g, at - g), (128, at + 1.6 - g), (128 + wide + g, at - g)]) + curve([(128 + wide + g, at - g), (128 + wide * 0.74 + g, at + deep * 0.68), (128, at + deep + g), (128 - wide * 0.74 - g, at + deep * 0.68), (128 - wide - g, at - g)])
        pen.poly(shape(1.7), LIP)
        inner = Image.new("L", image.size, 0)
        Pen(inner, S).poly(shape(0), 255)
        fill = Image.new("RGB", image.size, red)
        f = Pen(fill, S)
        f.oval(128, at + deep * 1.02, wide * 0.72, deep * 0.42, tongue)
        if mouth == "laugh":
            for side in (-1, 1): f.poly([(128 + side * 17.5, at - 1), (128 + side * 10, at + 0.5), (128 + side * 13.5, at + 7)], WHITE)
        image.paste(fill, (0, 0), inner)
    image.putalpha(opening.point(lambda k: 150 + k * 105 // 255)) # Never 0, or the importer repaints what is under it.
    return image.resize((CELL, CELL), Image.LANCZOS)


def whale(pen, x, y, k, body="#3a62b8", belly="#dfeaff"):
    """Her emblem: a round calf with its spout, drawn from scratch."""
    p = lambda points: [(x + a * k, y + b * k) for a, b in points]
    pen.oval(x, y, 34 * k, 24 * k, body)
    pen.stroke(p([(24, 4), (40, 2), (50, -12)]), [26 * k, 15 * k, 8 * k], body)
    for a, b in ((37, -23), (66, -20)):
        pen.stroke(p([(51, -11), ((51 + a) / 2, (b - 11) / 2 - 3), (a, b)]), [9 * k, 13 * k, 2 * k], body)
    pen.d.pieslice([(x - 32 * k) * pen.s, (y - 16 * k) * pen.s, (x + 22 * k) * pen.s, (y + 23 * k) * pen.s], 14, 172, fill=belly)
    pen.oval(x - 17 * k, y - 3 * k, 3.4 * k, 4.4 * k, "#141c4e")
    pen.oval(x - 18 * k, y - 4.6 * k, 1.3 * k, 1.5 * k, WHITE)
    pen.stroke(p([(6, 8), (12, 17), (21, 17)]), [8 * k, 7 * k, 2 * k], body)
    for a in (-1, 1):
        pen.stroke(p([(-4, -29), (-4 + 4 * a, -41), (-4 + 13 * a, -43), (-4 + 17 * a, -36)]), [2.5 * k, 4.5 * k, 5 * k, 2 * k], "#4f8fe6")


def cloth():
    up = 2
    image = Image.new("RGB", (1024 * up, 1024 * up), "#2e3166")
    pen = Pen(image, up)
    gold, pale = "#cfa86e", "#ecd0a0"
    # Skirt: 1024 by 384, waist above. The pattern repeats 8 times around.
    image.paste(gradient((1024 * up, 384 * up), [(0, "#353a72"), (0.55, "#2f3368"), (1, "#282b5a")]), (0, 0))
    for n in range(8):
        x = n * 128
        for a, b in ((x + 64, 1), (x + 64, -1)):
            pen.stroke([(a, 322), (a + 16 * b, 306), (a + 34 * b, 312), (a + 36 * b, 326), (a + 26 * b, 326)], [2, 4, 4, 3.4, 2.4], gold)
            pen.stroke([(a + 34 * b, 311), (a + 48 * b, 298), (a + 63 * b, 306)], [3, 3.6, 3], gold)
            pen.stroke([(a + 20 * b, 304), (a + 25 * b, 291), (a + 18 * b, 284)], [3, 3.4, 1.4], gold)
            pen.oval(a + 50 * b, 322, 3, 3, pale)
        pen.stroke([(x + 64, 318), (x + 64, 296), (x + 64, 276)], [4, 5, 1], gold)
        for b in (-1, 1): pen.stroke([(x + 64, 300), (x + 64 + 9 * b, 290), (x + 64 + 8 * b, 280)], [3, 4.5, 1.2], pale)
        pen.oval(x + 64, 324, 4.4, 4.4, pale)
    for y, w in ((342, 6), (356, 2.6)):
        pen.d.rectangle([0, (y - w / 2) * up, 1024 * up, (y + w / 2) * up], fill=gold)
    # Apron: 512 by 512, with the emblem and a stitched edge.
    apron = Image.new("RGB", (512 * up, 512 * up), "#f8f6fb")
    pen = Pen(apron, up)
    whale(pen, 240, 282, 2.0)
    image.paste(apron, (0, 512 * up))
    # Lace: 512 by 128; the free edge is below.
    pen = Pen(image, up)
    pen.d.rectangle([512 * up, 512 * up, 1024 * up, 1024 * up], fill="#f8f6fb")
    for n in range(16):
        x = 512 + n * 32 + 16
        pen.oval(x, 598, 9.5, 9.5, "#cfd0ea")
        pen.oval(x, 598, 5.6, 5.6, "#f8f6fb")
        pen.oval(x + 16, 616, 3.6, 3.6, "#cfd0ea")
        pen.oval(x, 574, 3, 3, "#d9daf0")
    return image.resize((1024, 1024), Image.LANCZOS)


sheet = Image.new("RGBA", (CELL * 4, CELL * 3), SKIN)
for index, parts in enumerate(FACES):
    sheet.paste(face(*parts), ((index % 4) * CELL, (index // 4) * CELL))
OUT.mkdir(parents=True, exist_ok=True)
for name, picture in (("blubi_face", sheet), ("blubi_cloth", cloth())):
    path = OUT / (name + ".webp")
    picture.save(path, quality=92, method=6)
    print("done", path.name, path.stat().st_size // 1024, "KB")
