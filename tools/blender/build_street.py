"""Builds the street: one block closed at both ends, the outsides of the three places, the row in front and the sky.

blender -b --factory-startup --python tools/blender/build_street.py

Same pieces and coordinates as build_garage.py (metres, Y up, the garage at the origin). Nothing out here is lit by the
game: the daylight, its shadows and the dark of the two arches are painted into the vertex colours.
Writes town.glb, gate_arm.glb and data/street.json, with what stops the player inside the corridor.
"""
import json
import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_garage import DARK, HIGH, LOW, OUT, PANES, Kit, at, tone

DATA = Path(__file__).resolve().parents[2] / "data/street.json"
SUN = Vector((-0.45, 0.80, -0.55)).normalized()
WEST, EAST, NORTH, SOUTH = -34.5, 9.0, 3.25, 8.9  # Where one walks.
KERB, FAR_KERB, AXIS = 4.3, 8.3, 6.3  # The road, and the middle of its arches.
DEEP = 8.0  # Metres of road inside each arch.
PLACES = {"garage": 0.0, "workshop": -11.0, "warehouse": -20.0}  # As in sim/places.gd.
TRIM, STONE, GLASS = "fffaf0", "cfc9bf", "7fb3cf"
GREENS = ("5f9f5c", "6fae62", "7dba6a")
PETALS = ("f2a7b5", "f3d25a", "e8765a", "ffffff", "b79ae0")
BRICK = ("c4745a", "bb6b52", "cc7f64", "b66550")  # The workshop's.
HALL = ("a9563f", "a04f3a", "b25f46", "984a37", "ac5a44")  # The warehouse's.
RAIL = ("a8705a", "9f6753", "b27a63", "966050")  # The viaduct's.
random.seed(11)
solids, gates, lamps = [], [], []


def solid(x, z, w, d, h):
    """Stands on the ground at (x, z)."""
    solids.append({"x": round(x, 3), "y": round(h / 2, 3), "z": round(z, 3), "w": round(w, 3), "h": round(h, 3), "d": round(d, 3)})


# Flat pieces, added face by face with their own colours

def cuts(a, b, step):
    n = max(1, math.ceil((b - a) / step - 1e-6))
    return [a + (b - a) * i / n for i in range(n + 1)]


def tint(code, gain):
    return [min(1.0, x * gain) for x in tone(code)]


def shade_of(code, gain):
    """The same colour as a code, darker or lighter."""
    return "".join("%02x" % min(255, int(int(code[i:i + 2], 16) * gain)) for i in (0, 2, 4))


def slot_of(k, mat):
    if mat not in k.mats:
        k.mats.append(mat)
    return k.mats.index(mat)


def patch(k, points, rgb):
    """One face, seen from where its points turn anticlockwise."""
    f = k.bm.faces.new([k.bm.verts.new(p) for p in points])
    f.material_index, f.smooth = slot_of(k, "town"), True
    for loop in f.loops:
        loop[k.color] = (*rgb, 1)


def surf(k, us, vs, place, color, wall=False):
    """A grid. `place(u, v)`: its points; `color`: a code or f(u, v) -> rgb. Floors look up; walls look to their +Z."""
    slot = slot_of(k, "town")
    paint = color if callable(color) else (lambda u, v, c=tone(color): c)
    grid = [[(k.bm.verts.new(place(u, v)), (*paint(u, v), 1)) for v in vs] for u in us]
    for a, b in zip(grid, grid[1:]):
        for j in range(len(vs) - 1):
            ring = [a[j], a[j + 1], b[j + 1], b[j]]
            if wall:
                ring.reverse()
            f = k.bm.faces.new([p[0] for p in ring])
            f.material_index, f.smooth = slot, True
            for loop, p in zip(f.loops, ring):
                loop[k.color] = p[1]


def floor(k, x0, x1, z0, z1, y, color, step=0.25):
    surf(k, cuts(x0, x1, step), cuts(z0, z1, step), lambda u, v: (u, y, v), color)


def wall(k, m, x0, x1, y0, y1, color, step=0.5):
    surf(k, cuts(x0, x1, step), cuts(y0, y1, step), lambda u, v: m @ Vector((u, v, 0)), color, True)


def decal(k, x, z, w, d, yaw, y, color, step=0.25):
    m = at(x, y, z, yaw)
    surf(k, cuts(-w / 2, w / 2, step), cuts(-d / 2, d / 2, step), lambda u, v: m @ Vector((u, 0, v)), color)


def stroke(k, p, q, wide, y, color):
    """A strip painted on the road from `p` to `q`."""
    c = (p + q) / 2
    decal(k, c.x, c.z, (q - p).length + 0.012, wide, math.degrees(math.atan2(-(q.z - p.z), q.x - p.x)), y, color, 0.3)


def masonry(k, m, spans, top, colors, bu=0.32, bv=0.105, mortar="b99a86", chunk=0.8, proud=0.007):
    """Courses of bricks on the XY of `m`. `spans(y)`: the stretches of wall there are at that height."""
    base, row, y = tone(mortar), 0, 0.0
    while y < top - 0.02:
        y1 = min(y + bv, top)
        for a, b in spans((y + y1) / 2):
            if b - a < 0.03:
                continue
            marks = [a] + [i * chunk for i in range(math.ceil(a / chunk + 1e-6), math.ceil(b / chunk - 1e-6))] + [b]
            for p, q in zip(marks, marks[1:]):
                patch(k, [m @ Vector(c) for c in ((p, y, 0), (q, y, 0), (q, y1, 0), (p, y1, 0))], base)
            i = math.floor(a / bu) - 1
            while i * bu < b:
                p, q = max(a, (i + 0.5 * (row % 2)) * bu + 0.006), min(b, (i + 1 + 0.5 * (row % 2)) * bu - 0.006)
                if q - p > 0.03:
                    c = tint(random.choice(colors), random.uniform(0.94, 1.06))
                    patch(k, [m @ Vector(v) for v in ((p, y + 0.006, proud), (q, y + 0.006, proud), (q, y1 - 0.006, proud), (p, y1 - 0.006, proud))], c)
                i += 1
        y, row = y1, row + 1


# Pieces that repeat

def bar(k, m, w, h, d, code, x=0.0, y=0.0, z=0.0, roll=0.0):
    k.box((w, h, d), m @ at(x, y, z, 0, 0, roll), "town", code, 0)


def window(k, m, w, h, trim=TRIM, bars=(1, 1), sill=True, curtain=None, shutters=None, flowers=False, glass=GLASS):
    """`m`: its middle, on the wall, looking out."""
    top, low = tint(glass, 0.80), tint(glass, 1.18)
    wall(k, m @ at(0, 0, 0.018), -w / 2, w / 2, -h / 2, h / 2, lambda u, v: top if v > 0 else low, 2.0)
    if curtain:
        c = tint(curtain, 0.92)
        for s in (-1, 1):
            p = [(s * w * 0.5, -h / 2), (s * w * 0.40, -h / 2), (s * w * 0.34, -h * 0.10), (s * w * 0.12, h / 2), (s * w * 0.5, h / 2)]
            patch(k, [m @ Vector((x, y, 0.024)) for x, y in (p if s < 0 else p[::-1])], c)
    glint = tint("d5eef8", 1.0)
    for x, wide in ((-0.18, 0.13), (0.02, 0.05)):
        patch(k, [m @ Vector((a * w, b * h, 0.027)) for a, b in ((x, -0.34), (x + wide, -0.34), (x + wide + 0.17, 0.30), (x + 0.17, 0.30))], glint)
    for s in (-1, 1):
        bar(k, m, 0.075, h + 0.15, 0.09, trim, s * (w / 2 + 0.0375), 0, 0.045)
        bar(k, m, w, 0.075, 0.085, trim, 0, s * (h / 2 + 0.0375), 0.0425)
    for i in range(bars[0]):
        bar(k, m, 0.04, h, 0.05, trim, ((i + 1) / (bars[0] + 1) - 0.5) * w, 0, 0.030)
    for i in range(bars[1]):
        bar(k, m, w, 0.04, 0.045, trim, 0, ((i + 1) / (bars[1] + 1) - 0.5) * h, 0.0285)
    if sill:
        bar(k, m, w + 0.28, 0.07, 0.19, trim, 0, -h / 2 - 0.105, 0.095)
    if shutters:
        for s in (-1, 1):
            q = m @ at(s * (w * 0.75 + 0.09), 0, 0.03)
            bar(k, q, w * 0.48, h + 0.10, 0.045, shutters)
            for i in range(6):
                bar(k, q, w * 0.36, 0.05, 0.02, shade_of(shutters, 0.82), 0, (i - 2.5) * h * 0.155, 0.028)
    if flowers:
        q = m @ at(0, -h / 2 - 0.02, 0.17)
        bar(k, q, w * 0.94, 0.17, 0.19, "9a6a48")
        for i in range(int(w / 0.10)):
            x = (i + 0.5) * 0.10 - w / 2 + random.uniform(-0.02, 0.02)
            k.ball(random.uniform(0.065, 0.09), q @ at(x, 0.10, random.uniform(-0.05, 0.06)), "town", random.choice(GREENS), 6)
            k.ball(random.uniform(0.045, 0.06), q @ at(x, 0.17, random.uniform(-0.03, 0.10)), "town", random.choice(PETALS[:4]), 8)


def digits(k, m, text, h, code):
    lit = {"0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "6": "afgedc", "8": "abcdefg"}
    w, t = h * 0.52, h * 0.15
    spot = {"a": (0, h / 2, 1), "g": (0, 0, 1), "d": (0, -h / 2, 1), "b": (w / 2, h / 4, 0), "c": (w / 2, -h / 4, 0), "f": (-w / 2, h / 4, 0), "e": (-w / 2, -h / 4, 0)}
    for i, letter in enumerate(text):
        for s in lit[letter]:
            x, y, flat = spot[s]
            bar(k, m, w + t if flat else t, t if flat else h / 2 + t * 0.9, 0.012, code, x + (i - (len(text) - 1) / 2) * (w + t * 2.6), y, 0.006 + 0.0006 * flat)


def plate(k, m, text, code="35606c"):
    k.box((0.42, 0.26, 0.022), m @ at(0, 0, 0.011), "town", code, 0.02)
    digits(k, m @ at(0, 0, 0.022), text, 0.13, "ffffff")


def wall_lamp(k, m, code="3f5560", reach=0.42):
    """A goose neck with its shade."""
    k.rod(0.06, 0.03, m @ at(0, 0, 0, pitch=90), "town", code, 10)
    k.tube([m @ Vector(p) for p in ((0, 0, 0.02), (0, 0.10, 0.12), (0, 0.13, reach * 0.65), (0, 0.06, reach * 0.95), (0, 0.0, reach))], 0.016, "town", code, 6)
    k.lathe([(0.17, -0.10), (0.15, -0.05), (0.06, 0.02), (0.03, 0.05), (0, 0.05)], m @ at(0, 0, reach), "town", code, 14)
    k.lathe([(0, -0.09), (0.15, -0.09)], m @ at(0, 0, reach), "town", "ffe9ac", 14)
    k.ball(0.065, m @ at(0, -0.10, reach), "town", "fff3c4", 8)


def leaf_door(k, m, code, w=0.95, h=2.05, number=None):
    """A house's own door: closed, with a step and a lamp."""
    bar(k, m, w + 0.24, h + 0.12, 0.08, TRIM, 0, (h + 0.12) / 2, 0.04)
    bar(k, m, w, h, 0.10, code, 0, h / 2, 0.05)
    dark = shade_of(code, 0.80)
    for s in (-1, 1):
        for y, tall in ((0.48, 0.56), (1.14, 0.44)):
            bar(k, m, w * 0.34, tall, 0.02, dark, s * w * 0.22, y, 0.105)
    wall(k, m @ at(0, 0, 0.104), -w * 0.36, w * 0.36, h - 0.52, h - 0.16, "ffe7ae", 2)
    bar(k, m, 0.03, 0.36, 0.02, code, 0, h - 0.34, 0.11)
    k.ball(0.035, m @ at(w * 0.38, 0.98, 0.13), "town", "e8c04f", 8)
    k.box((w + 0.5, 0.13, 0.30), m @ at(0, 0.065, 0.15), "town", STONE, 0.02)
    if number:
        plate(k, m @ at(w / 2 + 0.42, 1.62, 0), number)
    wall_lamp(k, m @ at(0, h + 0.42, 0), reach=0.30)


def slats(k, m, w, code, y=2.72, drop=0.42, reach=0.72):
    """A striped awning; its foot ends in scallops."""
    n = max(3, round(w / 0.30)) | 1
    step, long = w / n, math.hypot(drop, reach)
    lean = math.degrees(math.atan2(drop, reach))
    for i in range(n):
        c, x = [code, TRIM][i % 2], (i - (n - 1) / 2) * step
        k.box((step, 0.03, long), m @ at(x, y - drop / 2, reach / 2, 0, lean), "town", c, 0)
        arc = [(math.cos(t / 6 * math.pi) * step / 2, -math.sin(t / 6 * math.pi) * step * 0.42 - 0.07) for t in range(7)]
        k.slab([(step / 2, 0)] + arc + [(-step / 2, 0)], 0.02, m @ at(x, y - drop + 0.01, reach - 0.015), "town", c)
    bar(k, m, w + 0.06, 0.09, 0.07, shade_of(code, 0.8), 0, y + 0.02, 0.035)


def icon(k, m, name, code="ffffff", s=1.0):
    """What a shop sells, instead of words. About 0.4 wide."""
    q = m @ Matrix.Scale(s, 4)

    def disc(x, y, r, c, z=0.0, n=14):
        k.slab([(x + math.cos(i / n * math.tau) * r, y + math.sin(i / n * math.tau) * r) for i in range(n)], 0.02, q @ at(0, 0, z), "town", c)
    if name == "cup":
        k.slab([(-0.13, 0.08), (0.11, 0.08), (0.08, -0.12), (-0.10, -0.12)], 0.02, q, "town", code)
        k.tube([q @ Vector(p) for p in ((0.10, 0.05, 0.01), (0.18, 0.04, 0.01), (0.17, -0.04, 0.01), (0.09, -0.06, 0.01))], 0.016, "town", code, 5)
        bar(k, q, 0.34, 0.025, 0.02, code, 0, -0.15, 0.01)
        for x in (-0.06, 0.03):
            k.tube([q @ Vector(p) for p in ((x, 0.12, 0.01), (x + 0.02, 0.16, 0.01), (x, 0.21, 0.01))], 0.010, "town", code, 5)
    elif name == "cake":
        k.slab([(-0.12, 0.0), (0.12, 0.0), (0.08, -0.16), (-0.08, -0.16)], 0.02, q, "town", "f0b06c")
        for x, y, r in ((-0.08, 0.03, 0.07), (0.08, 0.03, 0.07), (0, 0.06, 0.09), (0, 0.13, 0.055)):
            disc(x, y, r, code, 0.004 + r * 0.05)
        disc(0, 0.20, 0.035, "e2483d", 0.02)
    elif name == "flower":
        for i in range(6):
            a = i / 6 * math.tau
            disc(math.cos(a) * 0.105, math.sin(a) * 0.105, 0.075, code, 0.001 * (i % 2))
        disc(0, 0, 0.07, "f3d25a", 0.012)
    elif name == "book":
        for t in (-1, 1):
            k.slab([(0, -0.12), (t * 0.19, -0.08), (t * 0.19, 0.13), (0, 0.09)], 0.02, q, "town", code)
        bar(k, q, 0.018, 0.21, 0.03, "8a5f3f", 0, -0.015, 0.015)
    elif name == "gear":
        k.lathe([(0.075, 0), (0.15, 0), (0.15, 0.02), (0.075, 0.02), (0.075, 0)], q @ at(0, 0, 0, 0, 90), "town", code, 20)
        for i in range(8):
            a = i / 8 * math.tau
            bar(k, q @ at(math.cos(a) * 0.17, math.sin(a) * 0.17, 0.01, 0, 0, math.degrees(a)), 0.07, 0.065, 0.02, code)


def goods(k, m, w, kind):
    """What a shop window shows: `m` is the middle of its floor."""
    n = max(2, int(w / 0.27))
    spines = ("e8765a", "4fa9b8", "f3d25a", "7a6ab0", "f4f1ea", "5f9f5c")
    for i in range(n):
        x, z = (i + 0.5) * w / n - w / 2, 0.10
        if kind == "cake":
            k.rod(0.09, 0.02, m @ at(x, 0.10, z), "town", "ffffff", 10)
            k.rod(0.012, 0.10, m @ at(x, 0, z), "town", "ffffff", 6)
            k.rod(0.07, 0.07, m @ at(x, 0.12, z), "town", random.choice(("f6c9a0", "f2a7b5", "8a5f3f", "ffe7a8")), 10)
            k.ball(0.025, m @ at(x, 0.21, z), "town", "e2483d", 6)
        elif kind == "cup":
            k.rod(0.045, 0.09, m @ at(x, 0, z), "town", random.choice(("ffffff", "f0a24a", "4fa9b8")), 10)
            k.box((0.16, 0.10, 0.06), m @ at(x, 0.62, z - 0.03), "town", random.choice(("c99c68", "e2b57a")), 0.02)
        elif kind == "book":
            for j in range(4):
                for y, h, d in ((0, random.uniform(0.20, 0.30), z), (0.565, random.uniform(0.18, 0.26), z - 0.03)):
                    k.box((0.045, h, 0.10), m @ at(x - 0.08 + j * 0.052, y + h / 2, d), "town", random.choice(spines), 0)
        elif kind == "flower":
            k.lathe([(0, 0), (0.05, 0), (0.07, 0.13), (0, 0.13)], m @ at(x, 0, z), "town", random.choice(("e8765a", "f4f1ea", "4fa9b8")), 8)
            c = random.choice(PETALS)
            for j in range(4):
                k.ball(0.05, m @ at(x + math.cos(j * 1.6) * 0.05, 0.19 + 0.03 * j, z + math.sin(j * 1.6) * 0.04), "town", [c, c, "6fae62", c][j], 6)
    if kind in ("cup", "book"):
        bar(k, m, w, 0.025, 0.12, "8a5f3f", 0, 0.55, 0.07)


def shopfront(k, m, w, code, kind):
    """Two windows and a door between them, under an awning with its sign."""
    dark = shade_of(code, 0.72)
    bar(k, m, w, 0.08, 0.16, dark, 0, 2.62, 0.08)
    bar(k, m, w, 0.46, 0.10, code, 0, 2.98, 0.05)
    bar(k, m, w + 0.06, 0.07, 0.20, dark, 0, 3.24, 0.10)
    icon(k, m @ at(0, 2.98, 0.10), kind, "ffffff", 0.95)
    gap = 0.56
    warm, deep, glint = tint("ffe3b4", 1.05), tone("b98a62"), tone("fff6e2")
    for s in (-1, 1):
        wide = w / 2 - gap - 0.10
        c = m @ at(s * (gap + wide / 2), 0, 0)
        bar(k, c, wide + 0.10, 0.50, 0.14, code, 0, 0.25, 0.07)
        bar(k, c, wide * 0.80, 0.30, 0.02, dark, 0, 0.25, 0.15)
        bar(k, c, wide + 0.14, 0.05, 0.22, TRIM, 0, 0.525, 0.11)
        wall(k, c @ at(0, 0, 0.006), -wide / 2, wide / 2, 0.55, 2.58, lambda u, v: warm if v > 1.4 else deep, 1.1)
        goods(k, c @ at(0, 0.55, 0), wide - 0.10, kind)
        for t in (-1, 1):
            bar(k, c, 0.08, 2.08, 0.18, TRIM, t * wide / 2, 1.58, 0.09)
        bar(k, c, wide, 0.06, 0.17, TRIM, 0, 2.05, 0.085)
        for x, thick in ((-0.12, 0.05), (0.0, 0.025)):
            patch(k, [c @ Vector((a * wide, b, 0.172)) for a, b in ((x, 1.45), (x + thick, 1.45), (x + thick + 0.12, 1.98), (x + 0.12, 1.98))], glint)
        bar(k, m, 0.12, 2.60, 0.20, dark, s * (w / 2 - 0.05), 1.30, 0.10)
    bar(k, m, gap * 2 - 0.12, 2.30, 0.05, TRIM, 0, 1.15, 0.025)
    bar(k, m, 0.84, 2.16, 0.07, dark, 0, 1.08, 0.035)
    wall(k, m @ at(0, 0, 0.074), -0.30, 0.30, 0.72, 1.98, "cfe6ee", 2)
    k.box((0.04, 0.30, 0.04), m @ at(0.35, 1.08, 0.10), "town", "e8c04f", 0.01)
    k.box((0.20, 0.13, 0.012), m @ at(0, 1.52, 0.085), "town", "f3d25a", 0)
    bar(k, m, 1.0, 0.04, 0.20, STONE, 0, 0.02, 0.10)
    slats(k, m, w - 0.02, code)


def tile_roof(k, m, w, d, h, rise, code, over=0.35, front=0.35, back=0.35, rows=6):
    """Two slopes of tiles; the ridge runs along Z, from z = -d to 0."""
    z0, z1 = -d - back, front
    slope = math.atan2(rise, w / 2)
    long = math.hypot(rise, w / 2) + over
    zs = cuts(z0, z1, 1.0)
    ridge = Vector((0, h + rise, 0))
    for s in (-1, 1):
        out = Vector((s * math.cos(slope), -math.sin(slope), 0))  # Down the slope.
        up = Vector((s * math.sin(slope), math.cos(slope), 0))
        c = ridge + out * (long / 2) + up * 0.03
        k.box((long, 0.06, z1 - z0), m @ at(c.x, c.y, (z0 + z1) / 2, 0, 0, -s * math.degrees(slope)), "town", shade_of(code, 0.72), 0)
        for r in range(rows):
            c = ridge + out * (long * (r + 0.5) / rows + 0.03) + up * 0.097
            for a, b in zip(zs, zs[1:]):
                k.box((long / rows + 0.05, 0.05, b - a - 0.012), m @ at(c.x, c.y, (a + b) / 2, 0, 0, -s * (math.degrees(slope) - 3)), "town", shade_of(code, random.choice((0.93, 1.0, 1.0, 1.07))), 0)
    for a, b in zip(zs, zs[1:]):
        k.box((0.26, 0.10, b - a - 0.015), m @ at(0, h + rise + 0.11, (a + b) / 2), "town", shade_of(code, 0.86), 0.03)


def gable(k, m, w, h, rise, color):
    """The triangle under a roof, with points in its middle for the light to fall on."""
    surf(k, cuts(-1, 1, 0.2), [0, 0.2, 0.45, 0.7, 1], lambda u, v: m @ Vector((u * w / 2 * (1 - v), h + rise * v, 0)), color, True)


def chimney(k, m, h=1.3, code="b5675a"):
    k.box((0.52, h, 0.52), m @ at(0, h / 2, 0), "town", code, 0, cells=0.4)
    bar(k, m, 0.66, 0.12, 0.66, STONE, 0, h, 0)
    for s in (-1, 1):
        k.lathe([(0.08, 0), (0.07, 0.24), (0.05, 0.24), (0.05, 0.05)], m @ at(s * 0.13, h + 0.06, 0), "town", "c8764f", 8)


def barge(k, m, w, h, rise, z, code=TRIM):
    """The boards under the two slopes of a gable."""
    a, long = math.atan2(rise, w / 2), math.hypot(rise, w / 2) + 0.35
    for s in (-1, 1):
        bar(k, m, long, 0.16, 0.05, code, s * math.cos(a) * long / 2, h + rise - math.sin(a) * long / 2 - 0.05, z, -s * math.degrees(a))


def row_house(k, x0, x1, wall_code, roof, z=9.0, d=5.6, floors=2, top="gable", shop=None, kind="cup", door="4f7285", shutters=None, number=None, side=1, curtain="fff1d8", blind=()):
    """One of the row in front, between `x0` and `x1`, looking at the street."""
    w, m = x1 - x0, at((x0 + x1) / 2, 0, z, 180)
    ground = 3.3 if shop else 2.95
    h = ground + 2.55 * (floors - 1)
    k.box((w, h, d), m @ at(0, h / 2, -d / 2), "town", wall_code, 0, cells=0.5)
    if not shop:
        bar(k, m, w + 0.02, 0.42, d + 0.06, "b8aea2", 0, 0.21, -d / 2)
    for s in (-1, 1):  # Corner stones.
        for i in range(int(h / 0.34)):
            wide = 0.30 if i % 2 else 0.20
            bar(k, m, wide, 0.27, 0.035, TRIM, s * (w / 2 - wide / 2), 0.17 + i * 0.34, 0.0175)
    n = 3 if w > 4.7 and not shutters else 2
    for f in range(1, floors):
        bar(k, m, w + 0.04, 0.13, 0.09, TRIM, 0, ground + 0.02 + 2.55 * (f - 1), 0.045)
        for i in range(n):
            window(k, m @ at((i - (n - 1) / 2) * w / (n + 0.1), ground + 1.32 + 2.55 * (f - 1), 0), 0.72 if shutters else 0.86, 1.20, shutters=shutters, flowers=f == 1, curtain=curtain)
    for s in blind:  # Windows on a side that is seen: -1 looks east, 1 west.
        for f in range(1, floors):
            for q in (-0.95, -3.2):
                window(k, m @ at(s * w / 2, ground + 1.32 + 2.55 * (f - 1), q, s * 90), 0.72, 1.20, flowers=True, curtain=curtain, shutters=shutters)
        k.tube([m @ Vector(p) for p in ((s * (w / 2 + 0.07), h - 0.1, -2.1), (s * (w / 2 + 0.07), 0.1, -2.1))], 0.038, "town", "8d979c", 8)
    if shop:
        shopfront(k, m, w - 0.36, shop, kind)
    else:
        leaf_door(k, m @ at(side * w * 0.27, 0, 0), door, number=number)
        window(k, m @ at(-side * w * 0.20, 1.55, 0), min(1.35, w * 0.32), 1.20, bars=(2, 1), flowers=True, curtain=curtain)
    if top == "gable":
        rise = w * 0.36
        k.slab([(-w / 2, h), (w / 2, h), (0, h + rise)], d, m @ at(0, 0, -d), "town", wall_code)
        gable(k, m @ at(0, 0, 0.004), w, h, rise, wall_code)
        tile_roof(k, m, w, d, h, rise, roof)
        window(k, m @ at(0, h + rise * 0.34, 0), 0.62, 0.66, sill=False)
        barge(k, m, w, h, rise, 0.37)
        chimney(k, m @ at(w * 0.27, h + rise * 0.35, -d * 0.55))
    elif top == "side":
        rise = d * 0.30
        for s in (-1, 1):
            k.slab([(-d / 2, h), (d / 2, h), (0, h + rise)], 0.06, m @ at(s * (w / 2 - 0.03), 0, -d / 2, 90) @ at(0, 0, -0.03), "town", wall_code)
        tile_roof(k, m @ at(w / 2, 0, -d / 2, 90), d, w, h, rise, roof, front=0.10, back=0.10)
        for s in (-1, 1):  # Dormers.
            q = m @ at(s * w * 0.24, h + 0.40, -0.60)
            k.box((0.95, 0.95, 1.5), q @ at(0, 0.42, -0.75), "town", wall_code, 0)
            window(k, q @ at(0, 0.42, 0), 0.60, 0.62, sill=False)
            k.slab([(-0.475, 0.89), (0.475, 0.89), (0, 1.28)], 1.5, q @ at(0, 0, -1.5), "town", wall_code)
            tile_roof(k, q, 0.95, 1.5, 0.89, 0.39, roof, over=0.14, front=0.14, back=0.0, rows=2)
        bar(k, m, w + 0.1, 0.12, 0.16, TRIM, 0, h - 0.02, 0.08)
        chimney(k, m @ at(-w * 0.36, h + rise * 0.5, -d * 0.5), 1.5)
    else:
        bar(k, m, w, 0.55, 0.25, wall_code, 0, h + 0.275, -0.125)
        for s in (-1, 1):
            bar(k, m, 0.25, 0.55, d - 0.25, wall_code, s * (w / 2 - 0.125), h + 0.275, -d / 2 - 0.125)
        bar(k, m, w + 0.16, 0.12, 0.42, TRIM, 0, h + 0.60, -0.10)
        bar(k, m, w + 0.10, 0.16, 0.22, TRIM, 0, h + 0.02, 0.05)
        for i in range(int(w / 0.42)):
            bar(k, m, 0.12, 0.16, 0.14, TRIM, (i + 0.5) * w / int(w / 0.42) - w / 2, h - 0.13, 0.07)
        chimney(k, m @ at(w * 0.30, h, -d * 0.6), 1.7)
        q = m @ at(0, h + 0.66, -0.12)
        k.slab([(math.cos(i / 10 * math.pi) * w * 0.22, math.sin(i / 10 * math.pi) * 0.55) for i in range(11)], 0.2, q @ at(0, 0, -0.1), "town", TRIM)
        k.ball(0.13, q @ at(0, 0.66, 0), "town", roof, 10)


def house(k, x, z, yaw, w=6.0, d=5.0, h=4.6, wall="f3e3cb", roof="c8614a", trim="ffffff", shop=None, near=True):
    w0 = at(x, 0, z, yaw)
    k.box((w, h, d), w0 @ at(0, h / 2, 0), "town", wall, 0, cells=1.0)
    k.box((w + 0.12, 0.35, d + 0.12), w0 @ at(0, 0.17, 0), "town", "a9a39a", 0)
    # A gable towards the street or along it.
    rise, over = w * 0.34, 0.35
    k.slab([(-w / 2, h), (w / 2, h), (0, h + rise)], d, w0 @ at(0, 0, -d / 2), "town", wall)
    gable(k, w0 @ at(0, 0, d / 2 + 0.004), w, h, rise, wall)
    slope = math.degrees(math.atan2(rise, w / 2))
    long = math.hypot(rise, w / 2) + over
    for s in (-1, 1):
        k.box((long, 0.16, d + 2 * over), w0 @ at(s * (w / 4 + over * 0.42), h + rise / 2 - over * 0.12, 0, 0, 0, -s * slope), "town", roof, 0)
    k.box((0.55, 1.5, 0.55), w0 @ at(w * 0.24, h + rise * 0.72, -d * 0.18), "town", "b5675a", 0)
    k.box((0.68, 0.14, 0.68), w0 @ at(w * 0.24, h + rise * 0.72 + 0.78, -d * 0.18), "town", "d8d0c4", 0)
    floors = max(1, round(h / 2.5))

    def pane(m, wide, tall):
        k.box((wide + 0.16, tall + 0.16, 0.08), m, "town", trim, 0)
        k.box((wide, tall, 0.10), m, "town", "7fb3cf", 0)
        if near:
            k.box((0.06, tall, 0.13), m, "town", trim, 0)
            k.box((wide, 0.06, 0.13), m, "town", trim, 0)
            k.box((wide + 0.3, 0.08, 0.26), m @ at(0, -tall / 2 - 0.10, 0.06), "town", trim, 0)

    for f in range(floors):
        y = 1.55 + f * 2.45
        for i in (-1, 0, 1):
            if f == 0 and (i == 0 or shop):
                continue
            pane(w0 @ at(i * w * 0.31, y, d / 2), 0.85, 1.15)
        for s in (-1, 1):
            for q in (-1, 1):
                pane(w0 @ at(s * w / 2, y, q * d * 0.24, 90), 0.85, 1.15)
    pane(w0 @ at(0, h + rise * 0.36, d / 2), 0.6, 0.6)
    k.box((1.0, 2.1, 0.10), w0 @ at(0, 1.05, d / 2), "town", shop or "7d5a4a", 0)
    if shop:
        for s in (-1, 1):
            pane(w0 @ at(s * w * 0.30, 1.35, d / 2), w * 0.26, 1.4)
        for i in range(10):
            k.box((w * 0.095, 0.06, 1.1), w0 @ at((i - 4.5) * w * 0.095, 2.55, d / 2 + 0.5, 0, 22), "town", [shop, "ffffff"][i % 2], 0)


def tree(k, x, z, size=1.0, pine=False):
    if pine:
        k.rod(0.14 * size, 0.9 * size, (x, 0, z), "town", "6d5140", 8)
        for i in range(4):
            k.lathe([(0, 0), ((1.25 - i * 0.26) * size, 0), (0, 1.35 * size)], (x, (0.7 + i * 0.82) * size, z), "town", ["3f7a55", "4a8a5e"][i % 2], 10)
        return
    k.lathe([(0.20 * size, 0), (0.13 * size, 1.2 * size), (0.10 * size, 2.4 * size)], (x, 0, z), "town", "7a5a44", 8)
    tone = random.choice([("5f9f5c", "74b368"), ("6fae62", "86c173"), ("e59a5c", "f0b06c")] if random.random() < 0.25 else [("5f9f5c", "74b368"), ("6fae62", "86c173")])
    for i in range(6):
        a = i * 2.4
        r = 0.75 * size if i else 0
        k.ball((1.05 if i == 0 else 0.62 + 0.18 * random.random()) * size, (x + math.cos(a) * r, (2.9 + 0.35 * math.sin(i * 1.7)) * size, z + math.sin(a) * r), "town", tone[i % 2], 10)


def street_tree(k, x, z, size, colors):
    """Tall enough to walk under, in its pit."""
    k.lathe([(0.13 * size, 0), (0.085 * size, 0.5), (0.075 * size, 2.0), (0.06 * size, 2.9)], (x, 0, z), "town", "7a5a44", 8)
    for a in (0.4, 2.6, 4.6):
        k.tube([(x, 2.0, z), (x + math.cos(a) * 0.42 * size, 2.80, z + math.sin(a) * 0.36 * size)], 0.035, "town", "7a5a44", 5)
    for i in range(9):
        a, ring, low = i * 2.4, 0 if i == 0 else 0.46 * size, i % 3 == 0
        y = 3.55 if i == 0 else 3.26 if low else 3.55 + 0.25 * math.sin(i)
        k.ball((0.80 if i == 0 else random.uniform(0.46, 0.60)) * size, (x + math.cos(a) * ring, y, z + math.sin(a) * ring), "town", colors[0 if low else 1 + i % 2], 12)
    decal(k, x, z, 0.86, 0.62, 0, 0.016, "6b5140", 0.22)
    for s in (-1, 1):
        k.box((0.94, 0.05, 0.05), (x, 0.022, z + s * 0.33), "town", STONE, 0.01)
        k.box((0.05, 0.05, 0.62), (x + s * 0.445, 0.022, z), "town", STONE, 0.01)
    for i in range(7):
        k.ball(0.05, (x + random.uniform(-0.34, 0.34), 0.045, z + random.choice((-1, 1)) * random.uniform(0.17, 0.25)), "town", random.choice(PETALS + GREENS), 6)
    solid(x, z, 0.30, 0.30, 2.6)


def fence(k, x0, z0, x1, z1):
    length = math.hypot(x1 - x0, z1 - z0)
    turn = math.degrees(math.atan2(-(z1 - z0), x1 - x0))
    w = at((x0 + x1) / 2, 0, (z0 + z1) / 2, turn)
    n = int(length / 0.26)
    for i in range(n):
        k.box((0.10, 0.75, 0.03), w @ at((i + 0.5) * 0.26 - length / 2, 0.42, 0), "town", "fbf8f0", 0)
    for y in (0.24, 0.60):
        k.box((length, 0.07, 0.04), w @ at(0, y, -0.03), "town", "fbf8f0", 0)


def hedge(k, x0, x1, z, h=0.7, d=0.42, flowers=None):
    long = x1 - x0
    k.box((long, h * 0.86, d), ((x0 + x1) / 2, h * 0.43, z), "town", GREENS[0], 0, cells=0.3)
    n = max(2, int(long / 0.26))
    for i in range(n):
        x = x0 + (i + 0.5) * long / n
        k.ball(random.uniform(0.20, 0.26), (x, h * 0.84, z + random.uniform(-0.04, 0.04)), "town", random.choice(GREENS), 8)
        for s in (-1, 1):
            k.ball(random.uniform(0.17, 0.21), (x, h * 0.42, z + s * d * 0.42), "town", random.choice(GREENS[:2]), 8)
            if flowers:
                for _ in range(2):
                    k.ball(random.uniform(0.04, 0.06), (x + random.uniform(-0.1, 0.1), h * random.uniform(0.5, 1.05), z + s * (d * 0.42 + random.uniform(0.15, 0.17))), "town", flowers, 8)


def low_wall(k, x0, x1, z, h, colors=("d9c9b0", "cfbea5", "e0d2bb"), facing=180):
    """Stones on the face that looks at the street, and a cap."""
    m, half = at((x0 + x1) / 2, 0, z), (x1 - x0) / 2
    k.box((x1 - x0 - 0.01, h, 0.18), m @ at(0, h / 2, 0), "town", colors[1], 0, cells=0.5)
    masonry(k, m @ at(0, 0, 0, facing) @ at(0, 0, 0.092), lambda y: [(-half, half)], h, colors, 0.40, 0.155, "b8a990")
    k.box((x1 - x0 + 0.02, 0.07, 0.27), m @ at(0, h + 0.035, 0), "town", TRIM, 0.012)


def cat(k, m, code="e59a4c", belly="fff1dc", asleep=False):
    """Looks to the +Z of `m`, sitting on its origin."""
    if asleep:
        k.ball(0.12, m @ at(0, 0.085, 0) @ Matrix.Diagonal((1.5, 1, 1.0, 1)), "town", code, 12, 0.72)
        head = m @ at(0.15, 0.10, 0.05)
    else:
        k.lathe([(0, 0), (0.095, 0.005), (0.105, 0.06), (0.080, 0.16), (0.050, 0.23), (0, 0.25)], m, "town", code, 12)
        k.ball(0.062, m @ at(0, 0.11, 0.058), "town", belly, 10, 1.3)
        for s in (-1, 1):
            k.ball(0.028, m @ at(s * 0.042, 0.02, 0.095), "town", belly, 8)
        head = m @ at(0, 0.295, 0.025)
    k.ball(0.082, head, "town", code, 12, 0.88)
    k.ball(0.036, head @ at(0, -0.022, 0.060), "town", belly, 8, 0.75)
    for s in (-1, 1):
        k.slab([(-0.032, 0), (0.032, 0), (s * 0.012, 0.062)], 0.018, head @ at(s * 0.046, 0.050, -0.01), "town", code)
        k.ball(0.011, head @ at(s * 0.033, 0.012, 0.074), "town", DARK, 6)
    k.ball(0.009, head @ at(0, -0.010, 0.096), "town", "e2796a", 6)
    k.tube([m @ Vector(p) for p in ((0, 0.03, -0.09), (0.09, 0.025, -0.14), (0.18, 0.03, -0.10), (0.21, 0.06, -0.02))], 0.022, "town", code, 6)


def lamp_post(k, x, z, way):
    """`way`: towards the road, along Z."""
    code = "35606c"
    k.lathe([(0.11, 0), (0.11, 0.10), (0.07, 0.16), (0.065, 0.55), (0.045, 0.62), (0.038, 3.20), (0.055, 3.24), (0.03, 3.32), (0, 3.36)], (x, 0, z), "town", code, 10)
    k.tube([(x, 3.0, z), (x, 3.32, z + way * 0.08), (x, 3.52, z + way * 0.26), (x, 3.52, z + way * 0.46), (x, 3.40, z + way * 0.54)], 0.024, "town", code, 6)
    k.tube([(x, 2.72, z), (x, 2.86, z + way * 0.16), (x, 3.08, z + way * 0.17), (x, 3.16, z + way * 0.06)], 0.013, "town", code, 5)
    p = z + way * 0.54
    k.lathe([(0.20, 0), (0.17, 0.07), (0.07, 0.13), (0.03, 0.18), (0, 0.18)], (x, 3.24, p), "town", code, 14)
    k.lathe([(0, 0), (0.20, 0)], (x, 3.243, p), "town", "ffe9ac", 14)
    k.ball(0.115, (x, 3.21, p), "town", "fff6d2", 10)
    # A basket of flowers on one side.
    k.tube([(x, 2.45, z), (x + 0.30, 2.50, z)], 0.012, "town", code, 5)
    k.tube([(x + 0.29, 2.50, z), (x + 0.29, 2.20, z)], 0.006, "town", code, 4)
    k.lathe([(0, 0), (0.07, 0.01), (0.13, 0.12), (0, 0.12)], (x + 0.29, 2.10, z), "town", "8a5f3f", 10)
    for i in range(9):
        k.ball(random.uniform(0.045, 0.07), (x + 0.29 + math.cos(i * 2.4) * 0.10, 2.21 + 0.05 * (i % 3), z + math.sin(i * 2.4) * 0.10), "town", [random.choice(PETALS[:4]), "6fae62"][i % 2], 8)
    solid(x, z, 0.22, 0.22, 3.2)
    lamps.append({"x": x, "y": 3.2, "z": round(p, 3)})


def seat(k, x, z, yaw, w=1.3):
    """A bench: whoever sits looks to its +Z."""
    m = at(x, 0, z, yaw)
    for i in range(3):
        k.box((w, 0.035, 0.10), m @ at(0, 0.44, -0.10 + i * 0.12), "town", "c98a52", 0.008)
        k.box((w, 0.09, 0.03), m @ at(0, 0.56 + i * 0.12, -0.185 - i * 0.022, 0, -10), "town", "c98a52", 0.008)
    for s in (-1, 1):
        q = m @ at(s * (w / 2 - 0.13), 0, 0)
        k.tube([q @ Vector(p) for p in ((0, 0, 0.16), (0, 0.41, 0.14), (0, 0.41, -0.15), (0, 0.86, -0.255))], 0.018, "town", "35606c", 6)
        k.tube([q @ Vector(p) for p in ((0, 0.41, -0.15), (0, 0, -0.18))], 0.018, "town", "35606c", 6)


def planter(k, x, z, w=0.9, d=0.32, code="c98a52", tall=True):
    k.box((w, 0.36, d), (x, 0.20, z), "town", code, 0.012)
    for s in (-1, 1):
        k.box((w + 0.03, 0.05, d + 0.03), (x, 0.20 + s * 0.12, z), "town", shade_of(code, 0.8), 0.008)
    n = int(w / 0.13)
    for i in range(n):
        q = x + (i + 0.5) * w / n - w / 2
        k.ball(random.uniform(0.09, 0.13), (q, 0.43, z + random.uniform(-0.05, 0.05)), "town", random.choice(GREENS), 8)
        k.ball(random.uniform(0.045, 0.07), (q + random.uniform(-0.04, 0.04), 0.56, z + random.uniform(-0.08, 0.09)), "town", PETALS[(i * 7 + int(w * 10)) % 4], 8)
    if tall:
        for s in (-1, 1):
            k.ball(0.15, (x + s * (w / 2 - 0.16), 0.62, z), "town", GREENS[2], 10)
            k.ball(0.10, (x + s * (w / 2 - 0.16), 0.81, z), "town", GREENS[1], 8)
    solid(x, z, w + 0.04, d + 0.04, 0.7)


def litter_bin(k, x, z):
    k.lathe([(0, 0.05), (0.15, 0.05), (0.18, 0.62), (0.20, 0.64), (0.20, 0.70), (0.17, 0.70), (0.16, 0.60), (0, 0.55)], (x, 0, z), "town", "4f8c98", 14)
    for i in range(10):
        a = i / 10 * math.tau
        k.tube([(x + math.cos(a) * 0.165, 0.10, z + math.sin(a) * 0.165), (x + math.cos(a) * 0.188, 0.58, z + math.sin(a) * 0.188)], 0.010, "town", "3f7480", 4)
    k.lathe([(0, 0.85), (0.23, 0.86), (0.18, 0.95), (0, 0.98)], (x, 0, z), "town", "4f8c98", 14)
    for s in (-1, 1):
        k.tube([(x + s * 0.18, 0.66, z), (x + s * 0.18, 0.88, z)], 0.012, "town", "3f7480", 5)
    k.rod(0.10, 0.06, (x, 0, z), "town", DARK, 10)
    solid(x, z, 0.42, 0.42, 0.95)


def post_box(k, x, z):
    k.lathe([(0, 0), (0.20, 0), (0.20, 0.10), (0.17, 0.14), (0.17, 1.16), (0.215, 1.20), (0.215, 1.27), (0.12, 1.36), (0, 1.40)], (x, 0, z), "town", "e2483d", 16)
    k.lathe([(0.205, 0.0), (0.205, 0.09)], (x, 0, z), "town", DARK, 16)
    m = at(x, 0, z, 180)
    bar(k, m, 0.22, 0.045, 0.02, DARK, 0, 1.02, 0.166)
    bar(k, m, 0.16, 0.12, 0.014, "fff2d8", 0, 0.80, 0.167)
    solid(x, z, 0.42, 0.42, 1.4)


def hydrant(k, x, z):
    k.lathe([(0, 0), (0.13, 0), (0.13, 0.05), (0.085, 0.07), (0.085, 0.44), (0.115, 0.46), (0.115, 0.50), (0.08, 0.57), (0.03, 0.61), (0.03, 0.66), (0, 0.66)], (x, 0, z), "town", "e8765a", 12)
    for yaw in (0, 90, -90):
        k.rod(0.045, 0.14, at(x, 0.33, z, yaw, 90), "town", "f3d25a", 8)
    solid(x, z, 0.30, 0.30, 0.66)


def bicycle(k, x, z, code="4fa9b8"):
    """Along X, leaning on its rack."""
    m, r = at(x, 0, z, 0, -7), 0.31
    for s in (-1, 1):
        hub = Vector((s * 0.50, r + 0.02, 0))
        k.tube([m @ (hub + Vector((math.cos(i / 20 * math.tau) * r, math.sin(i / 20 * math.tau) * r, 0))) for i in range(21)], 0.018, "town", DARK, 5)
        for i in range(5):
            v = Vector((math.cos(i / 5 * math.pi) * r, math.sin(i / 5 * math.pi) * r, 0))
            k.tube([m @ (hub + v), m @ (hub - v)], 0.004, "town", "d5dade", 3)
    back, crank, post, head = (-0.50, 0.33), (-0.04, 0.30), (-0.20, 0.78), (0.33, 0.80)
    for a, b in ((back, crank), (crank, post), (back, post), (crank, head), (post, head), (head, (0.50, 0.33))):
        k.tube([m @ Vector((*a, 0)), m @ Vector((*b, 0))], 0.017, "town", code, 6)
    k.tube([m @ Vector((-0.20, 0.78, 0)), m @ Vector((-0.23, 0.90, 0))], 0.012, "town", "aeb6bd", 5)
    k.box((0.24, 0.05, 0.13), m @ at(-0.24, 0.92, 0), "town", "8a5f3f", 0.02)
    k.tube([m @ Vector(p) for p in ((0.33, 0.80, 0), (0.30, 0.96, 0), (0.33, 0.98, 0))], 0.012, "town", "aeb6bd", 5)
    k.tube([m @ Vector(p) for p in ((0.20, 0.99, -0.24), (0.33, 0.98, -0.10), (0.33, 0.98, 0.10), (0.20, 0.99, 0.24))], 0.014, "town", "8a5f3f", 5)
    k.box((0.24, 0.17, 0.26), m @ at(0.52, 0.80, 0), "town", "d9a86a", 0.01)
    for i in range(4):
        k.ball(0.06, m @ at(0.46 + 0.04 * i, 0.91, -0.07 + 0.05 * i), "town", [PETALS[0], GREENS[1], PETALS[1], PETALS[2]][i], 6)


def bollard(k, x, z):
    k.lathe([(0, 0), (0.085, 0), (0.085, 0.06), (0.06, 0.09), (0.055, 0.72), (0.075, 0.74), (0.075, 0.78), (0.05, 0.86), (0, 0.88)], (x, 0, z), "town", "35606c", 10)
    k.lathe([(0.060, 0.54), (0.062, 0.56), (0.061, 0.64), (0.058, 0.66)], (x, 0, z), "town", TRIM, 10)


def chain(k, a, b, sag):
    a, b = Vector(a), Vector(b)
    long = (b - a).length
    n, yaw = max(3, int(long / 0.055)), math.degrees(math.atan2(-(b - a).z, (b - a).x))
    for i in range(n):
        t = (i + 0.5) / n
        p = a.lerp(b, t) - Vector((0, sag * 4 * t * (1 - t), 0))
        k.box((0.062, 0.022, 0.012) if i % 2 else (0.062, 0.012, 0.022), at(*p, yaw, 0, math.degrees(-sag * 4 * (1 - 2 * t) / long)), "town", "e8c04f", 0)


def bunting(k, a, b, sag=0.55):
    a, b = Vector(a), Vector(b)
    n = int((b - a).length / 0.30)
    line = [a.lerp(b, i / n) - Vector((0, sag * 4 * (i / n) * (1 - i / n), 0)) for i in range(n + 1)]
    k.tube(line, 0.007, "town", "f4f1ea", 4)
    for i, (p, q) in enumerate(zip(line, line[1:])):
        way, mid = (q - p) * 0.40, (p + q) / 2
        ring = [mid - way, mid + way, mid + Vector((0.04 * math.sin(i * 1.7), -0.27, 0))]
        for points in (ring, ring[::-1]):
            patch(k, points, tone(("e8765a", "f3d25a", "4fa9b8", "fffaf0", "7dba6a")[i % 5]))


# The ground of the corridor

def ripple(x, z):
    return 0.5 + 0.25 * math.sin(x * 0.9 + 1.3 * math.sin(z * 0.8)) + 0.25 * math.sin(x * 2.3 - z * 1.9 + 0.7)


def road(k):
    a, b = tone("83868c"), tone("90939a")

    def asphalt(x, z):
        t, off = ripple(x, z), abs(z - AXIS)
        worn = 0.05 * math.exp(-((off - 1.05) / 0.35) ** 2)  # Where the wheels go.
        g = random.uniform(0.965, 1.035) + 0.05 * max(0.0, off - 1.6) - worn
        return [(a[i] * (1 - t) + b[i] * t) * g for i in range(3)]
    floor(k, WEST, EAST, KERB, FAR_KERB, -0.015, asphalt, 0.19)
    for x0, x1 in ((EAST, EAST + DEEP + 0.3), (WEST - DEEP - 0.3, WEST)):
        floor(k, x0, x1, NORTH - 0.4, SOUTH + 0.6, -0.015, "86898f", 0.5)
    # Repairs, in other asphalts, with their seams of tar.
    for x, z, w, d, c in ((-4.6, 7.2, 1.7, 1.0, "74777d"), (-13.2, 5.2, 2.4, 0.8, "9a9da2"), (-17.0, 7.3, 1.2, 1.3, "767980"), (-24.3, 6.9, 2.8, 0.9, "75787e"), (-31.0, 5.1, 1.5, 1.1, "999ca1"), (3.4, 5.0, 1.1, 0.7, "777a80")):
        decal(k, x, z, w, d, 0, -0.011, c, 0.22)
        for s in (-1, 1):
            decal(k, x, z + s * d / 2, w + 0.04, 0.03, 0, -0.009, "5e6167", 0.5)
            decal(k, x + s * w / 2, z, 0.03, d, 0, -0.009, "5e6167", 0.5)
    for x, z, n in ((-2.4, 5.0, 9), (-8.9, 7.6, 12), (-19.5, 5.3, 10), (-27.6, 7.7, 11), (4.0, 7.5, 7), (-22.0, 7.9, 8), (-14.8, 6.7, 9)):  # Cracks.
        p, way = Vector((x, 0, z)), random.uniform(-0.5, 0.5)
        for i in range(n):
            turn = way + random.uniform(-0.8, 0.8)
            q = p + Vector((math.cos(turn), 0, math.sin(turn))) * random.uniform(0.10, 0.22)
            q.z = max(KERB + 0.1, min(q.z, FAR_KERB - 0.1))
            stroke(k, p, q, 0.020 * (1 - i / n * 0.6), -0.0085, "5b5e64")
            p = q
    # The worn middle line and the crossing.
    x = WEST + 0.9
    while x < EAST - 0.6:
        if not 3.7 < x < 7.4:
            for i in range(5):
                if random.random() > 0.06:
                    decal(k, x + (i - 2) * 0.262, AXIS, 0.26, 0.12 * random.uniform(0.86, 1.0), 0, -0.010, shade_of("f4f0e2", random.uniform(0.88, 1.0)), 0.5)
        x += 2.45
    for i in range(5):
        for j in range(8):
            decal(k, 5.12 + j * 0.25, KERB + 0.42 + i * 0.79, 0.251, 0.44 * random.uniform(0.94, 1.0), 0, -0.010, shade_of("f7f3e6", random.uniform(0.90, 1.0)), 0.25)
    decal(k, 7.55, 7.3, 0.22, 1.7, 0, -0.010, "f1ecdd", 0.25)
    # Tyre marks that come out of the docks and of the garage.
    for x0, x1 in ((-30.9, -34.0), (-27.3, -31.2), (0.6, -3.4)):
        for s in (-0.55, 0.55):
            path = []
            for t in cuts(0, 1, 0.06):  # A quarter of a turn.
                c, r = Vector((x1, 0, KERB + 0.05)), x0 - x1
                a = t * math.pi / 2
                path.append(c + Vector((math.cos(a) * (r + s), 0, math.sin(a) * (r + s) * 1.9 / r)))
            for p, q in zip(path, path[1:]):
                stroke(k, p, q, 0.12, -0.0095, "7a7d83")
    # Manholes and drains.
    for x, z in ((-7.6, 6.7), (-22.9, 5.6), (2.5, 7.4), (-32.6, 6.8)):
        for r, y, c in ((0.36, -0.0085, "5e6167"), (0.315, -0.0065, "848a90")):
            k.lathe([(0, 0), (r, 0)][::-1], (x, y, z), "town", c, 20)
        k.lathe([(0.23, 0), (0.20, 0)], (x, -0.0050, z), "town", "646a70", 20)
        for i in range(6):
            a = i * math.pi / 3
            decal(k, x + math.cos(a) * 0.10, z - math.sin(a) * 0.10, 0.15, 0.022, i * 60, -0.0045, "646a70", 1)
    for x in (-5.0, -15.2, -23.3, 4.4, -33.2):
        for z in (KERB + 0.18, FAR_KERB - 0.18):
            decal(k, x, z, 0.56, 0.28, 0, -0.0085, "9aa0a6", 1)
            for i in range(6):
                decal(k, x - 0.20 + i * 0.08, z, 0.045, 0.20, 0, -0.0060, "3a4046", 1)


def pavements(k):
    aprons = [(x - 1.75, x + 1.75) for x in PLACES.values()] + [(-31.75, -28.65), (-28.15, -25.05)]
    joint = "a9a295"

    def paved(x0, x1, z0, z1):
        floor(k, x0, x1, z0, z1, 0.002, joint, 0.5)
        n, deep = max(1, round((x1 - x0) / 0.55)), max(1, round((z1 - z0) / 0.55))
        for i in range(n):
            for j in range(deep):
                a, b = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
                p, q = z0 + (z1 - z0) * j / deep, z0 + (z1 - z0) * (j + 1) / deep
                c = tint(random.choice(("d3ccbf", "cdc6b8", "d9d2c6", "cfc6b6")), random.uniform(0.97, 1.03))
                surf(k, cuts(a + 0.008, b - 0.008, 0.28), cuts(p + 0.008, q - 0.008, 0.28), lambda u, v: (u, 0.012, v), lambda u, v: c)

    def kerb(x0, x1, z, way, y=0.014, code="e3ddd1"):
        """`way`: where the road is, along Z."""
        marks = cuts(x0, x1, 0.95)
        for a, b in zip(marks, marks[1:]):
            c = shade_of(code, random.uniform(0.95, 1.02))
            floor(k, a + 0.006, b - 0.006, z - 0.075, z + 0.075, y, c, 0.32)
            wall(k, at((a + b) / 2, 0, z + way * 0.075, 0 if way > 0 else 180), -(b - a) / 2, (b - a) / 2, -0.02, y, shade_of(code, 0.80), 0.5)
        floor(k, x0, x1, z - 0.07, z + 0.07, y - 0.006, joint, 1.0)
    # The near side, cut by the entrances.
    x = WEST
    for a, b in sorted(aprons) + [(EAST, EAST)]:
        if a > x:
            paved(x, a, 3.14, KERB - 0.15)
            kerb(x, a, KERB - 0.075, 1)
        if b > a:
            c = ("bdb9b1", "c4c0b8") if a < -18 else ("c9b79f", "d0bfa8")
            floor(k, a, b, 3.18, KERB - 0.15, 0.001, shade_of(c[0], 0.82), 0.5)
            deep = (KERB - 0.15 - 3.18) / 3
            for i in range(3):  # Poured in slabs.
                for j in range(2):
                    p = a + (b - a) / 2 * j
                    floor(k, p + 0.012, p + (b - a) / 2 - 0.012, 3.19 + deep * i, 3.17 + deep * (i + 1), 0.007, random.choice(c), 0.22)
            kerb(a, b, KERB - 0.075, 1, 0.004, "c9c2b5")
        x = max(x, b)
    paved(WEST, EAST, FAR_KERB + 0.15, 9.02)
    kerb(WEST, EAST, FAR_KERB + 0.075, -1)
    for a, b in ((EAST, EAST + DEEP), (WEST - DEEP, WEST)):  # Under the arches.
        for z0, z1 in ((3.9, 4.30), (8.30, 8.7)):
            floor(k, a, b, z0, z1, 0.014, "d3ccbf", 0.5)
    # Petals and leaves the wind has left.
    for i in range(150):
        z = random.choice((random.uniform(3.3, 4.1), random.uniform(4.36, 4.7), random.uniform(7.9, 8.24), random.uniform(8.5, 8.9)))
        decal(k, random.uniform(WEST + 1, EAST - 0.3), z, random.uniform(0.04, 0.07), random.uniform(0.03, 0.045), random.uniform(0, 180), -0.004 if KERB < z < FAR_KERB else 0.0165, random.choice(("f2a7b5", "f2a7b5", "f7c6cf", "e9b95c", "8fbf6a")), 1)


# The three places

def facade(k, at_x, wall_code, base, roof, front=0.35):
    """A place seen from the street: walls over the room's, the trim of its openings, a floor and a gable roof. `base`: with siding too, or nothing."""
    far, start = 3.215, len(k.bm.verts)
    # Its floor lies under the room's, for when one does not live here.
    k.box((7.44, 0.10, 6.44), (0, -0.07, 0), "town", "b9aea0", 0, cells=0.25)
    # (size, centre) of each stretch of wall: the front around the door, the back, the plain side and the one with windows.
    spans = [((2.21, 3.2, 0.03), (s * 2.605, 1.6, far)) for s in (-1, 1)]
    spans += [((3.0, 0.72, 0.03), (0, 2.84, far)), ((7.46, 3.2, 0.03), (0, 1.6, -far)), ((0.03, 3.2, 6.4), (-3.715, 1.6, 0))]
    for y0, y1, z0, z1 in ((0.0, LOW, -3.2, 3.2), (HIGH, 3.2, -3.2, 3.2), (LOW, HIGH, -3.2, PANES[0] - 0.44), (LOW, HIGH, PANES[0] + 0.44, PANES[1] - 0.44), (LOW, HIGH, PANES[1] + 0.44, 3.2)):
        spans.append(((0.03, y1 - y0, z1 - z0), (3.715, (y0 + y1) / 2, (z0 + z1) / 2)))
    for size, where in spans:
        k.box(size, where, "town", wall_code, 0, cells=0.25)
    if base:
        dark = shade_of(wall_code, 0.86)  # The shadow under each board.
        m = at(-3.7335, 0, 0, -90)
        for i in range(3, 16):
            y = i * 0.2
            for a, b in ((-3.65, -1.55), (1.55, 3.65)) if y < 2.60 else ((-3.65, 3.65),):
                surf(k, cuts(a, b, 0.5), [y, y + 0.016], lambda u, v: (u, v, far + 0.0185), dark, True)
            surf(k, cuts(-3.1, 3.1, 0.5), [y, y + 0.016], lambda u, v: m @ Vector((u, v, 0)), dark, True)
    for s in (-1, 1):
        if base:  # Broken only by the door.
            k.box((2.21, 0.5, 0.02), (s * 2.605, 0.25, far + 0.025), "town", base, 0, cells=0.25)
            k.box((0.02, 0.5, 6.4), (s * 3.74, 0.25, 0), "town", base, 0, cells=0.25)
            for z in (-3.2, 3.2):
                k.box((0.12, 3.2, 0.12), (s * 3.71, 1.6, z), "town", TRIM, 0, cells=0.5)
        k.box((0.10, 2.5, 0.06), (s * 1.50, 1.25, far + 0.025), "town", TRIM, 0, cells=0.5)
    k.box((3.1, 0.12, 0.06), (0, 2.52, far + 0.025), "town", TRIM, 0)
    for z in PANES:
        for y in (LOW - 0.04, HIGH + 0.04):
            k.box((0.05, 0.08, 0.96), (3.755, y, z), "town", TRIM, 0)
        for s in (-1, 1):
            k.box((0.05, HIGH - LOW, 0.08), (3.755, (LOW + HIGH) / 2, z + s * 0.44), "town", TRIM, 0)
    # The roof, its ridge running back from the street.
    w, h, rise = 7.46, 3.2, 1.5
    for z in (-3.23, 3.19):
        k.slab([(-w / 2, h), (w / 2, h), (0, h + rise)], 0.04, at(0, 0, z), "town", wall_code)
    if base:
        gable(k, at(0, 0, 3.232), w, h, rise, wall_code)
    tile_roof(k, at(0, 0, 3.23), w, 6.46, h, rise, roof, front=front, rows=7)
    k.bm.verts.ensure_lookup_table()
    for v in k.bm.verts[start:]:
        v.co.x += at_x


def garage(k):
    facade(k, 0.0, "f6e7c9", "4f8c98", "c8614a")
    face = 3.23
    # Boards in the gable, a round window and the lamp.
    for i in range(1, 7):
        y = 3.2 + i * 0.2
        half = 3.73 * (1 - (y - 3.2) / 1.5) - 0.05
        surf(k, cuts(-half, half, 0.6), [y, y + 0.016], lambda u, v: (u, v, face + 0.0060), shade_of("f6e7c9", 0.86), True)
    bar(k, at(0, 3.17, face), 7.4, 0.14, 0.05, TRIM, 0, 0, 0.025)
    q = at(0, 3.92, face)
    k.lathe([(0, 0), (0.40, 0), (0.40, 0.07), (0.30, 0.07), (0.30, 0.03), (0, 0.03)], q @ at(0, 0, 0, 0, 90), "town", TRIM, 22)
    k.lathe([(0.295, 0), (0, 0)], q @ at(0, 0, 0.036, 0, 90), "town", GLASS, 22)
    for w, h in ((0.60, 0.04), (0.04, 0.60)):
        bar(k, q, w, h, 0.03, TRIM, 0, 0, 0.05)
    barge(k, at(0, 0, face), 7.46, 3.2, 1.5, 0.37)
    for s in (-1, 1):
        k.box((0.14, 0.11, 7.2), (s * 4.13, 3.00, 0), "town", "8d979c", 0.02)  # Gutters.
        k.tube([(s * 4.13, 2.97, 3.40), (s * 3.90, 2.80, 3.36), (s * 3.70, 2.70, 3.34), (s * 3.62, 2.55, 3.32), (s * 3.62, 0.14, 3.32), (s * 3.62, 0.06, 3.42)], 0.036, "town", "8d979c", 8)
        for y in (0.7, 2.1):
            k.box((0.12, 0.05, 0.12), (s * 3.62, y, 3.28), "town", "6f7a80", 0)
        q = at(s * 2.55, 2.72, face)  # Louvres under the eaves.
        bar(k, q, 0.62, 0.30, 0.03, TRIM, 0, 0, 0.015)
        for i in range(4):
            k.box((0.52, 0.045, 0.03), q @ at(0, -0.09 + i * 0.06, 0.035, 0, 25), "town", "b9c2c6", 0)
    wall_lamp(k, at(0, 2.80, face), "e8765a", 0.46)
    plate(k, at(-1.98, 1.92, face + 0.005), "12")
    # The meter, a coiled hose and what grows by the wall.
    k.box((0.36, 0.48, 0.14), (-2.70, 1.40, face + 0.07), "town", "b9c2c6", 0.015)
    k.lathe([(0, 0), (0.09, 0), (0.09, 0.02), (0, 0.02)], at(-2.70, 1.48, face + 0.14, 0, 90), "town", "ffffff", 12)
    k.tube([(-2.70, 1.18, face + 0.06), (-2.70, 0.02, face + 0.06)], 0.022, "town", "8d979c", 6)
    k.tube([(2.95 + math.cos(t * 0.5) * (0.17 + 0.004 * (t % 5)), 1.25 + math.sin(t * 0.5) * 0.17, face + 0.05 + 0.02 * math.sin(t * 0.13)) for t in range(52)], 0.016, "town", "5f9f5c", 5)
    k.box((0.10, 0.10, 0.10), (2.95, 1.25, face + 0.05), "town", "8d979c", 0.01)
    planter(k, -2.65, 3.47, 1.15, 0.34)
    planter(k, 2.95, 3.47, 0.95, 0.34, "e8765a", False)
    # A cat turns with the wind on the ridge.
    k.tube([(0, 4.75, 2.4), (0, 5.60, 2.4)], 0.018, "town", DARK, 6)
    for dx, dz in ((0.28, 0), (-0.28, 0), (0, 0.28), (0, -0.28)):
        k.tube([(0, 5.25, 2.4), (dx, 5.25, 2.4 + dz)], 0.012, "town", DARK, 5)
        k.ball(0.03, (dx, 5.25, 2.4 + dz), "town", "e8c04f", 6)
    k.slab([(-0.26, 0), (0.20, 0), (0.21, 0.14), (0.29, 0.16), (0.32, 0.26), (0.28, 0.36), (0.25, 0.29), (0.19, 0.29), (0.16, 0.36), (0.13, 0.24), (0.05, 0.19), (-0.20, 0.20), (-0.30, 0.32), (-0.40, 0.34), (-0.36, 0.28), (-0.27, 0.16)], 0.02, at(0, 5.58, 2.39), "town", DARK)


def workshop(k):
    x = PLACES["workshop"]
    facade(k, x, "c4745a", None, "4f7285", -0.12)
    door, face, mortar = 1.45, 3.232, "cfa892"
    steps = ((3.75, 3.74), (4.35, 2.50), (4.95, 1.25))  # Its front goes up in steps and hides the roof.

    def spans(y):
        half = next((w for top, w in steps if y < top), 0)
        return [(-half, -door), (door, half)] if y < 2.50 else [(-half, half)]
    masonry(k, at(x, 0, face), spans, 4.95, BRICK, mortar=mortar)
    low = 3.2
    for top, half in steps:
        k.box((half * 2, top - low, 0.24), (x, (top + low) / 2, face - 0.122), "town", BRICK[1], 0, cells=0.6)
        k.box((half * 2 + 0.14, 0.11, 0.40), (x, top + 0.055, face - 0.10), "town", TRIM, 0.015)
        low = top
    for s in (-1, 1):  # Piers at the corners, with their stones.
        q = at(x + s * 3.60, 0, face)
        masonry(k, q @ at(0, 0, 0.055), lambda y: [(-0.16, 0.16)], 3.68, BRICK, mortar=mortar)
        for t in (-1, 1):
            masonry(k, q @ at(t * 0.16, 0, 0.0275, t * 90), lambda y: [(-0.0275, 0.0275)], 3.68, BRICK, mortar=mortar)
        k.box((0.40, 0.22, 0.12), q @ at(0, 0.11, 0.06), "town", STONE, 0.01)
    marks = [-3.22] + sorted(-p + s * 0.44 for p in PANES for s in (-1, 1)) + [3.22]
    masonry(k, at(x - 3.733, 0, 0, -90), lambda y: [(-3.22, 3.22)], 3.2, BRICK, mortar=mortar)
    masonry(k, at(x + 3.733, 0, 0, 90), lambda y: list(zip(marks[::2], marks[1::2])) if LOW < y < HIGH else [(-3.22, 3.22)], 3.2, BRICK, mortar=mortar)
    masonry(k, at(x, 0, -3.232, 180), lambda y: [(-3.73, 3.73)], 3.2, BRICK, mortar=mortar)
    # A band without words, with what is done here, and the awning.
    k.box((3.5, 0.52, 0.07), (x, 3.40, face + 0.035), "town", "2c5866", 0.012)
    for s in (-1, 1):
        bar(k, at(x, 3.40, face + 0.07), 3.40, 0.025, 0.014, "f0a24a", 0, s * 0.21, 0.007)
        icon(k, at(x + s * 1.25, 3.40, face + 0.07), "gear", "f0a24a", 0.75)
    icon(k, at(x, 3.40, face + 0.07), "gear", "fffaf0", 1.0)
    slats(k, at(x, 0, face), 3.3, "4f8c98", 3.06, 0.36, 0.82)
    wall_lamp(k, at(x, 4.02, face), "35606c", 0.5)
    plate(k, at(x - 1.98, 1.98, face + 0.008), "14", "e8765a")
    window(k, at(x - 2.62, 1.55, face + 0.008), 0.86, 1.05, trim="35606c", bars=(2, 2), glass="8fbccb")
    # Tyres, a barrel and a planter.
    for i in range(3):
        k.lathe([(0.11, 0), (0.20, 0), (0.22, 0.04), (0.22, 0.12), (0.20, 0.16), (0.11, 0.16), (0.11, 0)], (x + 2.72, 0.012 + i * 0.165, 3.52), "town", "3a4046", 14)
    solid(x + 2.72, 3.52, 0.46, 0.46, 0.55)
    k.lathe([(0, 0), (0.19, 0), (0.20, 0.02), (0.185, 0.2), (0.20, 0.22), (0.185, 0.4), (0.20, 0.42), (0.20, 0.62), (0.18, 0.63), (0, 0.63)], (x + 3.22, 0.01, 3.52), "town", "4fa9b8", 14)
    solid(x + 3.22, 3.52, 0.42, 0.42, 0.65)
    planter(k, x - 2.62, 3.47, 1.0, 0.32, "4f8c98")


def warehouse(k):
    x0 = PLACES["warehouse"]
    west, east, back, front, eaves, high, tooth = -12.6, 3.7, -19.2, 3.2, 5.4, 2.0, 4.075
    m, middle = at(x0, 0, front), (front + back) / 2
    # A thin shell; its inside is another model.
    plain, mortar, steel = "a9583f", "bd8871", "35606c"
    k.box((east - west - 0.06, 0.08, front - back - 0.06), (x0 + (west + east) / 2, -0.07, middle), "town", "a8a49c", 0, cells=1.5)
    for size, where in (((0.03, eaves, front - back), (west + 0.015, eaves / 2, middle)), ((0.03, eaves, front - back), (east - 0.015, eaves / 2, middle)), ((east - west, eaves, 0.03), ((west + east) / 2, eaves / 2, back + 0.015))):
        k.box(size, (x0 + where[0], where[1], where[2]), "town", plain, 0, cells=1.0)
    for a, b, y0, y1 in ((west, -1.45, 0, eaves), (1.45, east, 0, eaves), (-1.45, 1.45, 2.49, eaves)):
        k.box((b - a, y1 - y0, 0.03), (x0 + (a + b) / 2, (y0 + y1) / 2, front - 0.016), "town", plain, 0, cells=1.0)
    borders = [west + i * tooth for i in range(4)]

    def spans(y):
        if y < 2.49:
            return [(west, -1.45), (1.45, east)]
        return [(west, east)] if y < eaves else [(a + (y - eaves) / high * tooth, a + tooth) for a in borders]
    masonry(k, m, spans, eaves + high - 0.03, HALL, mortar=mortar)
    # The side that is seen between the workshop and the hall, and the start of the other.
    masonry(k, at(x0 + east, 0, -2.8, 90), lambda y: [(-6.0, 6.0)], eaves, HALL, mortar=mortar)
    masonry(k, at(x0 + west, 0, 0.2, -90), lambda y: [(-3.0, 3.0)], eaves, HALL, mortar=mortar)
    # The roof: slopes with their seams, and the glass that looks east.
    slope, long = math.degrees(math.atan2(high, tooth)), math.hypot(high, tooth)
    top, low = tint("8cc3dd", 0.85), tint("a9dcee", 1.1)
    for a in borders:
        b = a + tooth
        ring = [(x0 + a, eaves), (x0 + b, eaves), (x0 + b, eaves + high)]
        patch(k, [(x, y, front - 0.02) for x, y in ring], tone(plain))
        patch(k, [(x, y, back) for x, y in ring[::-1]], tone(plain))
        surf(k, cuts(back, front, 1.1), cuts(0, 1, 0.2), lambda v, u, a=a: (x0 + a + u * tooth, eaves + u * high, v), "8fa0ab", True)
        for z in cuts(back + 0.2, front - 0.35, 0.75):
            k.box((long, 0.05, 0.05), at(x0 + (a + b) / 2, eaves + high / 2 + 0.02, z, 0, 0, slope), "town", "a9b8c1", 0)
        g, half = at(x0 + b, 0, middle, 90), (front - back) / 2
        wall(k, g, -half, half, eaves, eaves + high, lambda u, v: top if v > eaves + 1 else low, 1.12)
        bar(k, g, half * 2, 0.34, 0.08, "6d7c86", 0, eaves + 0.17, 0.04)
        for y in (eaves + 0.92, eaves + 1.40, eaves + 1.93):
            bar(k, g, half * 2, 0.05, 0.06, "5a6a75", 0, y, 0.03)
        for u in cuts(-half, half, 1.12):
            bar(k, g, 0.055, high, 0.07, "5a6a75", max(-half + 0.03, min(half - 0.03, u)), eaves + high / 2, 0.035)
        for i in range(7):
            u = half - 1.1 - i * 3
            patch(k, [g @ Vector((u + p, q, 0.012)) for p, q in ((0, eaves + 0.5), (0.18, eaves + 0.5), (0.75, eaves + 1.85), (0.57, eaves + 1.85))], tone("dff4fb"))
        # Stones along the edge of each tooth.
        k.box((long + 0.10, 0.12, 0.34), at(x0 + (a + b) / 2, eaves + high / 2 + 0.06, front - 0.07, 0, 0, slope), "town", STONE, 0.012)
        k.box((0.20, 0.16, 0.40), (x0 + b, eaves + high + 0.08, front - 0.07), "town", STONE, 0.012)
        k.box((0.16, high, 0.05), (x0 + b - 0.08, eaves + high / 2, front + 0.02), "town", STONE, 0)
        v = at(x0 + a + tooth * 0.70, eaves + 0.52, front + 0.008)  # A round vent.
        k.lathe([(0, 0), (0.36, 0), (0.36, 0.06), (0.28, 0.06), (0.28, 0.02), (0, 0.02)], v @ at(0, 0, 0, 0, 90), "town", STONE, 20)
        for j in range(4):
            y = -0.18 + j * 0.12
            k.box((math.sqrt(0.0784 - y * y) * 1.9, 0.075, 0.02), v @ at(0, y, 0.035, 0, 30), "town", "6d7c86", 0)
    # A stone course at the eaves, a base and the piers.
    bar(k, m, east - west + 0.04, 0.16, 0.08, STONE, (west + east) / 2, eaves - 0.04, 0.04)
    for a, b in ((west, -11.75), (-8.65, -8.15), (-5.05, -1.55), (2.25, east)):
        k.box((b - a, 0.40, 0.035), m @ at((a + b) / 2, 0.20, 0.0175), "town", "8b8378", 0, cells=0.4)
    for x, wide in ((west + 0.19, 0.38), (-8.40, 0.36), (-4.62, 0.40), (east - 0.19, 0.38)):
        masonry(k, m @ at(x, 0, 0.075), lambda y: [(-wide / 2, wide / 2)], eaves - 0.12, HALL, mortar=mortar)
        for t in (-1, 1):
            masonry(k, m @ at(x + t * wide / 2, 0, 0.0375, t * 90), lambda y: [(-0.0375, 0.0375)], eaves - 0.12, HALL, mortar=mortar)
        k.box((wide + 0.06, 0.44, 0.11), m @ at(x, 0.22, 0.055), "town", STONE, 0.012)
    # The way in: a steel frame, its canopy and its lamp.
    for s in (-1, 1):
        k.box((0.12, 2.56, 0.26), m @ at(s * 1.46, 1.28, -0.07), "town", steel, 0, cells=0.5)
        k.tube([m @ Vector((s * 1.6, 3.45, 0.02)), m @ Vector((s * 1.6, 2.92, 0.88))], 0.014, "town", "5a6a75", 5)
    k.box((3.16, 0.14, 0.26), m @ at(0, 2.51, -0.07), "town", steel, 0)
    k.box((3.5, 0.06, 0.95), m @ at(0, 2.93, 0.47, 0, 6), "town", "4f8c98", 0.01)
    k.box((3.5, 0.14, 0.04), m @ at(0, 2.85, 0.95), "town", steel, 0)
    wall_lamp(k, m @ at(0, 2.74, 0), "f0a24a", 0.5)
    plate(k, m @ at(-2.02, 1.95, 0.008), "16", "e8765a")
    # The docks.
    for n, x in enumerate((-10.2, -6.6)):
        q = m @ at(x, 0, 0)
        for i in range(16):
            k.box((2.80, 0.196, 0.05), q @ at(0, 0.10 + i * 0.2, 0.02, 0, -5), "town", ["8fb0ba", "86a7b2"][i % 2], 0)
        bar(k, q, 2.80, 0.14, 0.08, steel, 0, 0.08, 0.04)
        for s in (-1, 1):
            bar(k, q, 0.17, 3.24, 0.11, "f3c23c", s * 1.485, 1.62, 0.055)
            for i in range(9):  # Black and yellow.
                patch(k, [q @ Vector((s * 1.485 + u, 0.26 + i * 0.36 + v, 0.1125)) for u, v in ((-0.085, -0.16), (0.085, 0.0), (0.085, 0.17), (-0.085, 0.01))], tone("2b3138"))
            k.box((0.26, 0.42, 0.17), q @ at(s * 1.10, 0.40, 0.13), "town", "2f343a", 0.03)  # What a truck leans on.
            for y in (0.30, 0.50):
                bar(k, q, 0.16, 0.03, 0.01, "8d979c", s * 1.10, y, 0.218)
            bar(k, q, 0.05, 0.28, 0.03, "e8ebee", s * 0.25, 0.72, 0.06)
        k.box((3.30, 0.36, 0.14), q @ at(0, 3.40, 0.07), "town", steel, 0.02)
        digits(k, q @ at(0, 3.40, 0.14), "12"[n], 0.20, "ffffff")
    for px in (x0 - 11.92, x0 - 8.40, x0 - 4.88):  # Posts that guard the edges.
        k.rod(0.07, 0.85, (px, 0, 3.62), "town", "f3c23c", 10, 0.02)
        for y in (0.30, 0.58):
            k.lathe([(0.0705, 0), (0.0715, 0.01), (0.0715, 0.10), (0.0705, 0.11)], (px, y, 3.62), "town", "2b3138", 10)
        solid(px, 3.62, 0.16, 0.16, 0.85)
    c = m @ at(-8.40, 3.98, 0)
    k.box((7.4, 0.07, 1.15), c @ at(0, 0, 0.56, 0, 7), "town", "4f8c98", 0.01)
    for i in range(25):
        k.box((0.06, 0.05, 1.13), c @ at((i - 12) * 0.30, 0.045, 0.56, 0, 7), "town", "62a0ac", 0)
    k.box((7.44, 0.17, 0.05), c @ at(0, -0.10, 1.13), "town", steel, 0)
    for x in (-3.5, 0, 3.5):
        k.tube([c @ Vector((x, 0.72, 0.03)), c @ Vector((x, 0.0, 1.05))], 0.018, "town", "5a6a75", 5)
    for x in (-1.8, 1.8):
        wall_lamp(k, c @ at(x, -0.12, 0), "f0a24a", 0.55)
    # Steel windows high in the walls.
    for x, y, w, h in ((-10.4, 4.82, 1.9, 0.72), (-6.4, 4.82, 1.9, 0.72), (-3.05, 4.28, 1.7, 1.45), (0.0, 4.42, 2.3, 1.10), (2.45, 4.28, 1.25, 1.45), (-3.25, 1.98, 1.35, 1.55)):
        q = m @ at(x, y, 0.010)
        window(k, q, w, h, steel, (max(2, round(w / 0.40)) - 1, max(2, round(h / 0.40)) - 1), False, glass="8cc3dd")
        k.box((w + 0.34, 0.10, 0.16), q @ at(0, -h / 2 - 0.12, 0.08), "town", STONE, 0.01)
        k.box((w + 0.34, 0.16, 0.07), q @ at(0, h / 2 + 0.15, 0.035), "town", STONE, 0.01)
    for z in (1.6, -0.8, -3.2):
        window(k, at(x0 + east + 0.010, 4.0, z, 90), 1.6, 1.2, steel, (3, 2), False, glass="8cc3dd")
    for x in (-4.98, -12.10, 3.16):
        k.box((0.24, 0.26, 0.18), m @ at(x, 5.12, 0.13), "town", "6d7c86", 0.02)
        k.tube([m @ Vector(p) for p in ((x, 5.0, 0.12), (x, 0.16, 0.12), (x, 0.07, 0.22))], 0.038, "town", "6d7c86", 8)
        for y in (0.6, 1.7, 2.7, 3.8):
            k.box((0.12, 0.05, 0.16), m @ at(x, y, 0.08), "town", "5a6a75", 0)
    # Loads that wait, under the window.
    q = at(x0 - 3.35, 0.012, 3.64)
    for i in range(2):
        for j in range(5):
            k.box((0.16, 0.022, 0.62), q @ at((j - 2) * 0.20, i * 0.14 + 0.125, 0), "town", "d2a568", 0)
        for z in (-0.25, 0, 0.25):
            k.box((0.96, 0.09, 0.08), q @ at(0, i * 0.14 + 0.066, z), "town", "b98a52", 0)
    for x, y, s, c in ((-0.24, 0.277, 0.44, "c99c68"), (0.24, 0.277, 0.40, "d3a873"), (-0.02, 0.647, 0.38, "c99c68")):
        w = q @ at(x, y + s * 0.42, 0, random.uniform(-6, 6))
        k.box((s, s * 0.84, s), w, "town", c, 0.008)
        k.box((0.06, s * 0.84 + 0.004, s + 0.004), w, "town", "ead9ae", 0)
    solid(x0 - 3.35, 3.64, 1.0, 0.66, 1.0)
    # The chimney of the old factory, behind.
    k.lathe([(1.0, 0), (0.72, 10.6), (0.86, 10.7), (0.86, 11.1), (0.70, 11.2), (0.68, 12.0), (0.80, 12.1), (0.80, 12.4), (0.55, 12.4), (0.5, 11.8)], (x0 - 9.4, 0, -21.5), "town", plain, 16)
    for y in (8.6, 9.5):
        k.lathe([(0.80, 0), (0.79, 0.4)], (x0 - 9.4, y, -21.5), "town", TRIM, 16)


# The two ends

def arch_spans(half, spring, rise, x0, x1):
    def spans(y):
        if y >= spring + rise:
            return [(x0, x1)]
        u = half * math.sqrt(1 - (max(0.0, y - spring) / rise) ** 2)
        return [(x0, -u), (u, x1)]
    return spans


def tunnel(k, m, half, spring, rise, code, stones, wedge="ddd3c2"):
    """The way in under a building: a ring of stones, the vault and its dark end."""
    line = [Vector((-half, y, 0)) for y in cuts(0, spring, 0.65)[:-1]]
    line += [Vector((-math.cos(i / 16 * math.pi) * half, spring + math.sin(i / 16 * math.pi) * rise, 0)) for i in range(17)]
    line += [Vector((half, y, 0)) for y in cuts(0, spring, 0.65)[:-1][::-1]]
    zs = [0.0] + [-z for z in cuts(0.10, DEEP, 0.55)]
    colors = [tone(code), tint(code, 0.84)]
    for a, b in zip(line, line[1:]):
        for i, (p, q) in enumerate(zip(zs, zs[1:])):
            patch(k, [m @ Vector(v) for v in ((a.x, a.y, p), (b.x, b.y, p), (b.x, b.y, q), (a.x, a.y, q))][::-1], colors[i % 4 == 3])
    wall(k, m @ at(0, 0, -DEEP + 0.01), -half - 0.1, half + 0.1, -0.05, spring + rise + 0.1, "20242c", 1.0)
    for i in range(stones):
        a, b = math.pi * i / stones + 0.012, math.pi * (i + 1) / stones - 0.012
        key = i == stones // 2
        pts = [(math.cos(t) * (half - 0.03), spring + math.sin(t) * (rise - 0.03)) for t in (a, (a + b) / 2, b)]
        out = 0.52 if key else 0.40
        pts += [(math.cos(t) * (half + out), spring + math.sin(t) * (rise + out)) for t in (b, (a + b) / 2, a)]
        k.slab(pts, 0.19 if key else 0.12, m @ at(0, 0, -0.02), "town", shade_of(wedge, 1.06 if i % 2 else 0.96))
    for s in (-1, 1):
        for i in range(int(spring / 0.39)):
            w = 0.42 if i % 2 else 0.30
            k.box((w, 0.38, 0.13), m @ at(s * (half - 0.03 + w / 2), 0.195 + i * 0.39, 0.045), "town", shade_of(wedge, 1.0 if i % 2 else 0.94), 0.012)
        for z in (-1.6, -3.8, -6.0):  # Lamps in the dark.
            k.box((0.07, 0.24, 0.14), m @ at(s * (half - 0.035), 2.05, z), "town", "3f5560", 0.01)
            k.box((0.05, 0.16, 0.09), m @ at(s * (half - 0.09), 2.05, z), "glow", shade_of("ffdf9a", 1.0 + z * 0.09), 0.01)


def dial(k, m, r):
    k.lathe([(0, 0), (r * 1.14, 0), (r * 1.14, 0.07), (r, 0.07), (r, 0.045), (0, 0.045)], m @ at(0, 0, 0, 0, 90), "town", "35606c", 24)
    k.lathe([(r * 0.99, 0), (0, 0)], m @ at(0, 0, 0.052, 0, 90), "town", "ffffff", 24)
    for i in range(12):
        a = i / 12 * math.tau
        bar(k, m @ at(math.sin(a) * r * 0.82, math.cos(a) * r * 0.82, 0.058, 0, 0, -math.degrees(a)), r * 0.07, r * 0.18, 0.01, DARK)
    bar(k, m @ at(0, 0, 0.068, 0, 0, 55), r * 0.09, r * 0.50, 0.01, DARK, 0, r * 0.22)
    bar(k, m @ at(0, 0, 0.074, 0, 0, -60), r * 0.07, r * 0.74, 0.01, DARK, 0, r * 0.33)
    k.ball(r * 0.08, m @ at(0, 0, 0.08), "town", "e8c04f", 8)


def gatehouse(k):
    """The town's gate at the east end, with rooms over the road."""
    m = at(EAST, 0, AXIS, -90)
    half, spring, rise, w, h, middle = 2.12, 2.35, 1.60, 3.42, 6.3, -DEEP / 2 - 0.1
    stones = ("efdfc0", "e8d6b4", "f4e6cb", "ead9ba")
    masonry(k, m, arch_spans(half, spring, rise, -w, w), h, stones, 0.74, 0.30, "cdb994", 0.74, 0.010)
    tunnel(k, m, half, spring, rise, "d9c7a6", 15)
    for s in (-1, 1):
        masonry(k, m @ at(s * w, 0, middle, s * 90), lambda y: [(middle, -middle)], h, stones, 0.74, 0.30, "cdb994", 0.74, 0.010)
        for z in (-1.8, -4.2, -6.6):
            window(k, m @ at(s * (w + 0.012), 5.0, z, s * 90), 0.72, 1.15, shutters="4f8c98", flowers=True)
        q = m @ at(s * (w - 0.10), 0, -0.05)  # A little tower on each side.
        k.box((0.62, h + 0.7, 0.62), q @ at(0, (h + 0.7) / 2, 0), "town", stones[1], 0, cells=0.6)
        k.box((0.74, 0.50, 0.74), q @ at(0, 0.25, 0), "town", STONE, 0.02)
        k.box((0.80, 0.16, 0.80), q @ at(0, h + 0.75, 0), "town", TRIM, 0.02)
        k.lathe([(0, 0), (0.55, 0), (0, 0.95)], q @ at(0, h + 0.83, 0, 45), "town", "4f7285", 4)
        k.ball(0.09, q @ at(0, h + 1.80, 0), "town", "e8c04f", 8)
    wall(k, m @ at(0, 0, -DEEP - 0.2, 180), -w, w, 0, h, stones[0], 1.0)
    bar(k, m, w * 2 + 0.1, 0.17, 0.16, TRIM, 0, 4.42, 0.08)
    bar(k, m, w * 2 + 0.2, 0.18, 0.26, TRIM, 0, h, 0.10)
    for i in range(16):
        bar(k, m, 0.16, 0.20, 0.18, TRIM, (i - 7.5) * 0.39, h - 0.19, 0.09)
    tile_roof(k, m @ at(w, 0, middle, 90), DEEP + 0.2, w * 2, h + 0.08, 1.9, "4f7285", 0.25, 0.1, 0.1, 7)
    for s in (-1, 1):
        k.slab([(middle, h), (-middle, h), (0, h + 1.95)], 0.05, m @ at(s * (w - 0.025), 0, middle, 90) @ at(0, 0, -0.025), "town", stones[0])
    for x in (-1.75, 0, 1.75):
        window(k, m @ at(x, 5.20, 0.012), 0.70, 1.10, shutters="4f8c98", flowers=True, curtain="ffd9cf")
    # A turret with the clock, over the middle.
    t = m @ at(0, h + 0.4, -1.1)
    k.box((1.9, 2.4, 1.9), t @ at(0, 1.2, 0), "town", stones[2], 0, cells=0.6)
    k.box((2.2, 0.16, 2.2), t @ at(0, 2.45, 0), "town", TRIM, 0.02)
    k.lathe([(0, 0), (1.62, 0), (0.9, 0.95), (0, 2.3)], t @ at(0, 2.52, 0, 45), "town", "4f7285", 4)
    k.tube([t @ Vector((0, 4.7, 0)), t @ Vector((0, 5.9, 0))], 0.03, "town", TRIM, 6)
    for a, b, c in ((0.0, 0.5, "e8765a"), (0.5, 1.0, "d9644a")):
        flag = [t @ Vector((0.03 + u, 5.85 - 0.22 * u + v, 0.06 * math.sin(u * 5))) for u, v in ((a, -0.55 + 0.42 * a), (b, -0.55 + 0.42 * b), (b, 0.0), (a, 0.0))]
        patch(k, flag, tone(c))
        patch(k, flag[::-1], tone(c))
    dial(k, t @ at(0, 1.35, 0.95), 0.66)


def viaduct(k):
    """The railway crosses over the west end."""
    m = at(WEST, 0, AXIS, 90)
    half, spring, rise, h, a, b = 2.12, 2.35, 1.80, 6.5, -18.0, 27.0
    masonry(k, m, arch_spans(half, spring, rise, -8.0, 9.6), h, RAIL, 0.40, 0.135, "c0a08e")
    tunnel(k, m, half, spring, rise, "a87a66", 17, "d8c5ae")
    for p, q in ((a, -8.0), (9.6, b)):
        wall(k, m, p, q, 0, h, RAIL[0], 1.0)
    wall(k, m @ at(0, 0, -DEEP - 0.3, 180), -b, -a, 0, h, RAIL[0], 2.0)
    for x in (a, b):
        wall(k, m @ at(x, 0, -DEEP / 2 - 0.15, 90 if x > 0 else -90), -DEEP / 2 - 0.15, DEEP / 2 + 0.15, 0, h, RAIL[0], 2.0)
    # Piers, a course on brackets and the parapet.
    for x in (-15.5, -9.6, -3.05, 3.05, 9.6, 15.5, 21.5):
        out = 0.34 if abs(x) > 4 else 0.24
        k.box((0.62, h - 0.3, out), m @ at(x, (h - 0.3) / 2, out / 2), "town", RAIL[1], 0, cells=0.6)
        k.box((0.76, 0.55, out + 0.10), m @ at(x, 0.275, out / 2 + 0.05), "town", "c9b8a4", 0.02)
        k.box((0.78, 0.20, out + 0.14), m @ at(x, h - 0.38, out / 2 + 0.07), "town", "d8c5ae", 0.02)
    k.box((b - a, 0.22, 0.44), m @ at((a + b) / 2, h - 0.05, 0.10), "town", "d8c5ae", 0)
    for i in range(int((b - a) / 0.5)):
        bar(k, m, 0.20, 0.20, 0.30, RAIL[3], a + 0.25 + i * 0.5, h - 0.26, 0.12)
    for z in (0.10, -DEEP - 0.2):
        k.box((b - a, 0.62, 0.24), m @ at((a + b) / 2, h + 0.35, z), "town", RAIL[2], 0, cells=1.0)
        k.box((b - a, 0.10, 0.36), m @ at((a + b) / 2, h + 0.70, z), "town", "d8c5ae", 0)
    k.box((b - a, 0.20, DEEP + 0.2), m @ at((a + b) / 2, h - 0.08, -DEEP / 2 - 0.05), "town", "a89f94", 0)
    # A plaque with a wheel over the arch.
    q = m @ at(0, 5.40, 0.01)
    k.lathe([(0, 0), (0.52, 0), (0.52, 0.09), (0.42, 0.09), (0.42, 0.05), (0, 0.05)], q @ at(0, 0, 0, 0, 90), "town", "d8c5ae", 24)
    k.lathe([(0.22, 0.05), (0.30, 0.05), (0.30, 0.09), (0.22, 0.09), (0.22, 0.05)], q @ at(0, 0, 0, 0, 90), "town", "8a5a48", 18)
    for i in range(3):
        bar(k, q @ at(0, 0, 0.07, 0, 0, i * 60), 0.50, 0.05, 0.03, "8a5a48")
    # The track, the little train that waits and its signal.
    for s in (-1, 1):
        k.box((b - a, 0.10, 0.07), m @ at((a + b) / 2, h + 0.07, -1.5 + s * 0.55), "town", "8d979c", 0)
    train(k, m @ at(-3.0, h + 0.12, -1.5))
    s = m @ at(-5.4, h, -0.45)
    k.tube([s @ Vector((0, 0, 0)), s @ Vector((0, 3.2, 0))], 0.05, "town", TRIM, 8)
    k.box((0.34, 0.80, 0.18), s @ at(0, 2.8, 0.08), "town", DARK, 0.03)
    for y, c in ((3.0, "6a3a36"), (2.62, "6fe09a")):
        k.ball(0.10, s @ at(0, y, 0.17), "town", c, 10)


def train(k, m):
    """Runs along X: an engine with a round nose, towards -X, and two coaches."""
    def wheels(x, n):
        for i in range(n):
            for z in (0.52, -0.62):
                k.rod(0.24, 0.10, m @ at(x + (i - (n - 1) / 2) * 0.62, 0.24, z, 0, 90), "town", "3a4046", 12)
    for x, code in ((4.9, "f0a24a"), (8.9, "4fa9b8")):
        q = m @ at(x, 0, 0)
        k.box((3.5, 1.05, 1.5), q @ at(0, 0.90, 0), "town", code, 0.06)
        k.box((3.44, 0.72, 1.44), q @ at(0, 1.70, 0), "town", "fff2d8", 0.05)
        k.box((3.7, 0.16, 1.68), q @ at(0, 2.13, 0), "town", "8d6a5a", 0.07)
        k.box((3.3, 0.07, 1.54), q @ at(0, 1.14, 0), "town", "fff2d8", 0)
        for i in range(5):
            k.box((0.46, 0.46, 1.50), q @ at((i - 2) * 0.64, 1.70, 0), "town", GLASS, 0.04)
        wheels(x - 1.0, 2)
        wheels(x + 1.0, 2)
        k.box((0.6, 0.12, 0.3), q @ at(-2.0, 0.50, 0), "town", DARK, 0)
    red, lie = "e2584a", at(0, 0, 0, 0, 0, 90)  # The boiler lies along -X.
    k.box((3.2, 0.24, 1.40), m @ at(0.6, 0.62, 0), "town", "3a4046", 0.03)
    k.lathe([(0, -0.90), (0.62, -0.90), (0.62, 1.10), (0.45, 1.28), (0, 1.30)], m @ at(0.05, 1.30, 0) @ lie, "town", red, 18)
    for x in (-0.6, 0.2):
        k.lathe([(0.62, -0.05), (0.645, -0.04), (0.645, 0.04), (0.62, 0.05)], m @ at(x, 1.30, 0) @ lie, "town", "f3d25a", 18)
    k.lathe([(0, 0), (0.42, 0), (0.42, 0.05), (0, 0.05)], m @ at(-1.24, 1.30, 0) @ lie, "town", "3a4046", 18)
    k.box((1.25, 1.70, 1.46), m @ at(1.55, 1.55, 0), "town", red, 0.05)
    k.box((0.72, 0.56, 1.50), m @ at(1.55, 1.85, 0), "town", GLASS, 0.04)
    k.box((1.55, 0.13, 1.70), m @ at(1.55, 2.45, 0), "town", "35606c", 0.05)
    k.lathe([(0.12, 0), (0.12, 0.42), (0.20, 0.62), (0.20, 0.70), (0, 0.70)], m @ at(-0.80, 1.86, 0), "town", "3a4046", 12)
    k.lathe([(0.20, 0), (0.20, 0.14), (0.10, 0.27), (0, 0.29)], m @ at(0.02, 1.86, 0), "town", "f3d25a", 12)
    for dx, dy, r in ((0.05, 0.95, 0.20), (0.35, 1.30, 0.28), (0.85, 1.62, 0.36), (1.50, 1.85, 0.30)):
        k.ball(r, m @ at(-0.80 + dx, 1.86 + dy, 0), "town", "ffffff", 10)
    wheels(-0.55, 2)
    for z in (0.56, -0.66):
        k.rod(0.36, 0.10, m @ at(0.95, 0.36, z, 0, 90), "town", "e8c04f", 14)


def ends(k):
    """What says that one does not go on: the gates' posts, chains on the pavements and a round sign."""
    for x, way in ((EAST, -1), (WEST, 1)):
        post = x + way * 0.33
        arm = post + way * 0.21
        for z, yaw in ((KERB - 0.14, 0.0), (FAR_KERB + 0.16, 180.0)):
            k.box((0.26, 0.96, 0.26), (post, 0.49, z), "town", "f3c23c", 0.02)
            k.box((0.30, 0.10, 0.30), (post, 1.01, z), "town", "35606c", 0.02)
            k.box((0.32, 0.08, 0.32), (post, 0.045, z), "town", "8b8378", 0.01)
            for y in (0.30, 0.62):
                k.box((0.268, 0.10, 0.268), (post, y, z), "town", "2b3138", 0)
            k.rod(0.06, 0.09, at(post + way * 0.12, 0.90, z, 0, 0, -90 * way), "town", "8d979c", 12)
            k.ball(0.05, (post, 1.09, z), "town", "e2483d", 8)
            gates.append({"x": round(arm, 3), "y": 0.90, "z": round(z, 3), "yaw": yaw})
        inner = arm + way * 0.10
        solid((x + inner) / 2, AXIS, abs(inner - x), FAR_KERB - KERB + 0.62, 1.15)
        for z in (3.86, 3.48, 8.76):
            bollard(k, post, z)
        for a, b, sag in ((3.86, 3.48, 0.10), (3.48, 3.22, 0.04), (8.76, 8.98, 0.03)):
            chain(k, (post, 0.70, a), (post, 0.70, b), sag)
        solid(post, 3.62, 0.22, 0.72, 0.9)
        solid(post, 8.76, 0.22, 0.27, 0.9)
        # No way through.
        p = at(post + way * 0.10, 0, 3.66, 90 * way)
        k.tube([p @ Vector((0, 0, 0)), p @ Vector((0, 2.62, 0))], 0.028, "town", "aeb6bd", 8)
        k.lathe([(0, 0), (0.30, 0), (0.30, 0.03), (0, 0.03)], p @ at(0, 2.36, 0.03, 0, 90), "town", "ffffff", 24)
        k.lathe([(0.27, 0), (0, 0)], p @ at(0, 2.36, 0.064, 0, 90), "town", "e2483d", 24)
        bar(k, p, 0.38, 0.095, 0.012, "ffffff", 0, 2.36, 0.070)


# What stands along the street

def front_garden(k, x0, x1, wall_code, roof, number, blossom, gate=1, **more):
    """A house a little back, behind its low wall."""
    w, mid = x1 - x0, (x0 + x1) / 2
    path = mid - gate * w * 0.27  # In front of its door: the house looks the other way.
    floor(k, x0, x1, 9.0, 11.3, 0.006, "86bb69", 0.35)
    for i in range(4):
        k.box((0.72, 0.03, 0.40), at(path, 0.015, 9.38 + i * 0.50, random.uniform(-6, 6)), "town", STONE, 0.012)
    for a, b in ((x0, path - 0.50), (path + 0.50, x1)):
        low_wall(k, a, b, 9.07, 0.465)
        hedge(k, a + 0.12, b - 0.12, 9.50, 0.98, 0.40, blossom)
    for s in (-1, 1):
        k.box((0.24, 0.98, 0.24), (path + s * 0.50, 0.49, 9.07), "town", "e0d2bb", 0.015)
        k.box((0.32, 0.08, 0.32), (path + s * 0.50, 1.01, 9.07), "town", TRIM, 0.015)
        k.ball(0.11, (path + s * 0.50, 1.14, 9.07), "town", TRIM, 10)
    for i in range(6):
        k.box((0.075, 0.68 + 0.10 * math.sin((i + 0.5) / 6 * math.pi), 0.03), (path - 0.31 + i * 0.125, 0.44, 9.05), "town", "4f8c98", 0.008)
    for y in (0.28, 0.62):
        k.box((0.76, 0.06, 0.03), (path, y, 9.08), "town", "3f7480", 0)
    row_house(k, x0 + 0.12, x1 - 0.12, wall_code, roof, 11.25, 4.4, number=number, side=gate, **more)


def park(k, x0, x1):
    """A corner with a tree and two benches, behind its railing."""
    mid = (x0 + x1) / 2
    floor(k, x0, x1, 9.0, 15.2, 0.005, lambda x, z: tint("86bf6a", 0.95 + 0.10 * ripple(x * 2, z * 2)), 0.3)
    # Sand round the tree and to the gate.
    surf(k, cuts(0, 1.62, 0.3), [i / 26 * math.tau for i in range(27)], lambda r, a: (mid + math.cos(a) * r, 0.016, 11.7 - math.sin(a) * r), "ead7b0", True)
    floor(k, mid - 0.55, mid + 0.55, 9.0, 10.4, 0.014, "ead7b0", 0.25)
    low_wall(k, x0, x1, 9.07, 0.31)
    n = int((x1 - x0) / 0.17)
    for i in range(n):
        x = x0 + (i + 0.5) * (x1 - x0) / n
        k.tube([(x, 0.36, 9.07), (x, 1.12, 9.07)], 0.012, "town", "35606c", 5)
        k.lathe([(0, 0), (0.022, 0), (0, 0.08)], (x, 1.11, 9.07), "town", "e8c04f", 5)
    for y in (0.48, 1.02):
        k.box((x1 - x0, 0.035, 0.03), (mid, y, 9.07), "town", "35606c", 0)
    for x in (x0 + 0.10, mid - 0.70, mid + 0.70, x1 - 0.10):
        k.box((0.20, 1.22, 0.24), (x, 0.61, 9.07), "town", "e0d2bb", 0.015)
        k.box((0.28, 0.08, 0.32), (x, 1.25, 9.07), "town", TRIM, 0.015)
    # The tree, in blossom.
    x, z = mid, 11.7
    k.lathe([(0.34, 0), (0.22, 0.35), (0.18, 1.6), (0.16, 2.9)], (x, 0, z), "town", "7a5a44", 10)
    for a, r in ((0.2, 1.2), (2.3, 1.1), (4.2, 1.0)):
        k.tube([(x, 2.1, z), (x + math.cos(a) * r * 0.6, 2.8, z + math.sin(a) * r * 0.6), (x + math.cos(a) * r, 3.4, z + math.sin(a) * r)], 0.08, "town", "7a5a44", 7)
    for i in range(14):
        a, ring = i * 2.4, 0.0 if i == 0 else 0.75 + 0.55 * (i % 3) / 2
        k.ball(1.25 if i == 0 else random.uniform(0.62, 0.86), (x + math.cos(a) * ring, 4.1 + 0.55 * math.sin(i * 1.9), z + math.sin(a) * ring), "town", ("f0a7b8", "f6bfca", "f9d3da")[i % 3], 12)
    seat(k, x - 1.75, 12.9, 155)
    seat(k, x + 1.75, 12.9, 205)
    hedge(k, x0 + 0.05, x1 - 0.05, 15.1, 1.9, 0.6)
    for cx in (x0 + 0.75, x1 - 0.75):
        k.lathe([(0.52, 0), (0.55, 0.12), (0.48, 0.14), (0, 0.14)], (cx, 0, 9.95), "town", "b98a6a", 16)
        for i in range(20):
            r = 0.42 * math.sqrt((i + 0.5) / 20)
            k.ball(random.uniform(0.07, 0.10), (cx + math.cos(i * 2.4) * r, 0.18 + (0.45 - r) * 0.35, 9.95 + math.sin(i * 2.4) * r), "town", PETALS[i % 4] if i % 3 else GREENS[1], 6)
    cat(k, at(x + 1.62, 0.455, 12.86, 200), "8d8f96", "f4f1ea", True)


def tower(k, x, z):
    k.box((3.4, 11.0, 3.4), (x, 5.5, z), "town", "efe0c2", 0, cells=1.6)
    k.box((3.9, 0.4, 3.9), (x, 11.0, z), "town", TRIM, 0)
    k.lathe([(0, 0), (2.9, 0), (0, 4.4)], at(x, 11.2, z, 45), "town", "c8614a", 4)
    dial(k, at(x, 8.9, z - 1.7, 180), 1.15)
    for y in (3.2, 5.6):
        window(k, at(x, y, z - 1.71, 180), 0.8, 1.2)


def row(k):
    """The other side of the street, from the gatehouse to the viaduct, without a gap."""
    solid((WEST + EAST) / 2, 9.25, EAST - WEST, 0.6, 3.0)
    row_house(k, 5.1, 9.0, "f6dfae", "4f7285", top="flat", shop="4f8c98", kind="cup")
    row_house(k, 1.1, 5.1, "f3cfc4", "c8614a", shop="e8765a", kind="cake", shutters="8fbf9a", blind=(1,))
    front_garden(k, -3.3, 1.1, "cfe3d6", "a8574a", "21", "f2a7b5", 1, door="e8765a", shutters="4f8c98")
    row_house(k, -7.8, -3.3, "f4ead6", "4f7285", top="side", shop="7a6ab0", kind="book", shutters="b7a2e0", blind=(-1, 1))
    park(k, -13.2, -7.8)
    row_house(k, -17.2, -13.2, "dfe9ea", "c8614a", shop="5f9f7a", kind="flower", shutters="e8a0a8", blind=(-1, 1))
    front_garden(k, -21.8, -17.2, "f0cfa6", "7d5a4a", "24", "f3d25a", -1, door="4f8c98", shutters="7dba6a")
    row_house(k, -25.6, -21.8, "e8b9a0", "4f7285", floors=3, top="flat", door="35606c", number="28", blind=(-1, 1))
    row_house(k, -29.8, -25.6, "ead9ef", "6a5a96", shop="d9803a", kind="cake", shutters="f0b06c")
    row_house(k, -34.5, -29.8, "d6e4c4", "c8614a", top="side", door="e8765a", shutters=TRIM, number="30", side=-1)
    # Behind, for depth.
    for x, z, w, d, h, wall_code, roof in ((6.5, 20.5, 6.4, 5.4, 7.4, "f0c9bf", "5c5a86"), (-1.8, 21.5, 6.2, 5.4, 5.0, "f6dfae", "c8614a"), (-17.6, 20.8, 6.4, 5.4, 7.4, "cfe3d6", "a8574a"), (-24.6, 21.4, 6.2, 5.4, 7.4, "f3e3cb", "4f7285"), (-31.5, 20.6, 6.0, 5.4, 7.4, "f0cfa6", "c8614a"), (14.5, 21, 6.0, 5.4, 5.0, "dfe9ea", "4f7285"), (15.0, 13.2, 6.0, 5.0, 5.0, "ead9ef", "6a5a96")):
        house(k, x, z, 180, w, d, h, wall_code, roof, near=False)
    tower(k, -10.5, 33.0)
    for x, z, size, pine in ((2.6, 17.0, 1.5, 0), (-6.0, 17.4, 1.5, 0), (-13.4, 17.8, 1.2, 0), (-19.8, 17.2, 1.6, 0), (-27.6, 17.4, 1.5, 0), (10.8, 17.4, 1.3, 0), (2.4, 27, 2.0, 1), (-5.6, 27, 1.9, 1), (-15.0, 28, 2.1, 1), (-20.0, 26.5, 1.9, 1), (-28.0, 27, 2.1, 1), (10.5, 27, 2.0, 1), (19, 25, 1.9, 1), (20.5, 16, 1.7, 1)):
        tree(k, x, z, size, bool(pine))


def boards(k, x0, x1, z, h, code):
    """A blind gate."""
    n = round((x1 - x0) / 0.19)
    w = (x1 - x0) / n
    for i in range(n):
        k.box((w - 0.012, h - 0.05 * (i % 2), 0.035), (x0 + (i + 0.5) * w, h / 2, z), "town", shade_of(code, random.uniform(0.92, 1.05)), 0, cells=0.5)
    for y in (0.35, h - 0.35):
        k.box((x1 - x0, 0.11, 0.03), ((x0 + x1) / 2, y, z + 0.032), "town", shade_of(code, 0.8), 0)
    k.box((0.10, 0.14, 0.04), ((x0 + x1) / 2 + 0.1, 1.05, z + 0.03), "town", "e8c04f", 0.01)


def yards(k):
    """The near side between the places, closed at the line of the houses."""
    # The garden that the garage's windows see.
    lawn = lambda x, z: tint("8cc46f", 0.94 + 0.10 * ripple(x * 1.4, z * 1.4))
    floor(k, 3.80, 12.0, -14.0, 3.10, -0.045, lawn, 0.45)
    low_wall(k, 3.78, EAST - 0.02, 3.06, 0.465, facing=0)
    hedge(k, 6.2, EAST - 0.25, 2.45, 0.85, 0.4, "f2a7b5")
    fence(k, 3.85, 2.84, EAST - 0.05, 2.84)
    fence(k, 7.9, -14, 7.9, 2.0)
    for i in range(17):
        z = -13.2 + i * 0.86
        k.ball(random.uniform(0.34, 0.50), (8.55 + random.random() * 0.4, 0.22, z), "town", random.choice(GREENS), 10)
        for j in range(3):
            k.ball(0.09, (8.28 + random.random() * 0.2, 0.46 + random.random() * 0.22, z + random.uniform(-0.35, 0.35)), "town", PETALS[(i + j) % 4], 6)
    for x, z, size in ((10.3, -6.1, 1.15), (10.2, 1.4, 0.80), (10.6, -13.5, 1.2)):
        tree(k, x, z, size)
    house(k, 14.6, -1.9, -90, 6.4, 5.4, 5.0, "f6dfae", "c8614a")
    house(k, 14.8, -10.6, -90, 6.4, 5.4, 5.0, "dfe9ea", "4f7285", shop="4fa9b8")
    house(k, 14.8, -19.6, -90, 5.6, 5.0, 3.0, "f0c9bf", "6a5a96")
    for x, z, a, b in ((25.0, -5.8, "ead9ef", "a8574a"), (26.0, 3.6, "cfe3d6", "5c5a86"), (25.5, -15.5, "f3e3cb", "4f7285")):
        house(k, x, z, -90, 6.4, 5.4, 7.4, a, b, near=False)
    for x, z, size in ((20.0, -1.2, 1.6), (20.2, -10.6, 1.7), (20.6, 7.5, 1.6), (31, -1, 2.0), (32, -11, 2.2), (31, 9, 2.0)):
        tree(k, x, z, size, True)
    # A bath for the birds, among flowers.
    k.lathe([(0, 0), (0.20, 0), (0.10, 0.08), (0.07, 0.62), (0.30, 0.74), (0.33, 0.82), (0.28, 0.82), (0, 0.76)], (5.7, -0.04, -0.75), "town", "e3dccd", 16)
    k.lathe([(0.285, 0), (0, 0)], (5.7, 0.765, -0.75), "town", "8ed0e6", 16)
    for i in range(9):
        a = i / 9 * math.tau
        k.ball(0.12, (5.7 + math.cos(a) * 0.46, 0.02, -0.75 + math.sin(a) * 0.46), "town", [PETALS[i % 4], GREENS[1]][i % 2], 8)
    # Between the garage and the workshop: a yard with the washing out.
    a, b = -7.24, -3.78
    floor(k, a, b, -9.0, 3.12, -0.045, lawn, 0.45)
    low_wall(k, a, b, 3.06, 0.62, BRICK, 0)
    n = int((b - a) / 0.17)
    for i in range(n):
        k.box((0.09, 0.60, 0.025), (a + (i + 0.5) * (b - a) / n, 1.02, 3.06), "town", TRIM, 0)
    for y in (0.85, 1.17):
        k.box((b - a, 0.06, 0.03), ((a + b) / 2, y, 3.032), "town", "e6e0d2", 0)
    hedge(k, a + 0.1, b - 0.1, 2.58, 0.95, 0.42)
    for x in (a + 0.35, b - 0.35):
        k.tube([(x, -0.05, 0.6), (x, 2.15, 0.6)], 0.035, "town", TRIM, 6)
    k.tube([(a + 0.35, 2.10, 0.6), ((a + b) / 2, 2.02, 0.6), (b - 0.35, 2.10, 0.6)], 0.008, "town", TRIM, 4)
    for x, w, h, c in ((-6.35, 0.50, 0.62, "ffffff"), (-5.75, 0.42, 0.50, "f0a24a"), (-5.22, 0.36, 0.56, "4fa9b8"), (-4.66, 0.50, 0.66, "f2a7b5")):
        k.box((w, h, 0.02), (x, 2.05 - h / 2, 0.6, random.uniform(-9, 9)), "town", c, 0)
    tree(k, -5.0, -3.4, 1.0)
    for x, z, wall_code, roof in ((-5.4, -12.0, "f3cfc4", "4f7285"), (-12.6, -13.0, "f0cfa6", "c8614a"), (2.4, -13.5, "cfe3d6", "a8574a")):
        house(k, x, z, 0, 6.2, 5.0, 5.0, wall_code, roof, near=False)
    for x, z, size in ((-1.2, -17, 1.8), (-9.2, -19, 2.0), (-13.8, -21, 1.9), (6.5, -20, 1.9), (-26, -27, 2.2), (-19, -26, 2.0)):
        tree(k, x, z, size, True)
    # Between the workshop and the hall: an alley with a gate of boards.
    a, b = -16.28, -14.76
    floor(k, a, b, -9.0, 3.12, -0.045, "b9b2a4", 0.45)
    boards(k, a, b, 3.02, 2.05, "5f9f94")
    boards(k, a, b, -6.0, 2.2, "b98a52")
    # And between the hall and the viaduct, with ivy.
    a, b = -34.48, -32.62
    floor(k, a, b, -9.0, 3.12, -0.045, lawn, 0.45)
    boards(k, a, b, 3.02, 2.05, "c98a52")
    for i in range(26):
        k.ball(random.uniform(0.10, 0.17), (a + 0.08 + random.random() ** 2 * 1.2, 2.10 - random.random() * 1.1 + (0.2 if i % 3 else 0), 3.06), "town", random.choice(GREENS), 8)
    tree(k, -33.65, -1.5, 0.70)


def furniture(k):
    street_tree(k, -5.35, 3.72, 0.92, ("5f9f5c", "74b368", "88c676"))
    street_tree(k, -15.52, 3.70, 0.92, ("e08f55", "eda45f", "f3b873"))
    for x in (4.45, -7.62, -17.35, -23.75):
        lamp_post(k, x, 4.05, 1)
    for x in (-3.45, -12.95, -21.95, -30.3):
        lamp_post(k, x, 8.60, -1)
    for x, w in ((7.75, 1.25), (-6.5, 1.1)):
        seat(k, x, 3.46, 0, w)
        solid(x, 3.43, w, 0.5, 0.9)
    litter_bin(k, 4.0, 3.48)
    litter_bin(k, -17.05, 3.50)
    hydrant(k, -4.15, 4.00)
    post_box(k, 4.35, 8.62)
    for i in range(3):  # Where the bicycles are left.
        x, z = -5.7 + (i - 1) * 0.62, 8.60
        k.tube([(x, 0, z - 0.16), (x, 0.62, z - 0.16), (x, 0.72, z - 0.08), (x, 0.72, z + 0.04), (x, 0.62, z + 0.12), (x, 0, z + 0.12)], 0.020, "town", "8d979c", 6)
    bicycle(k, -5.6, 8.58)
    solid(-5.65, 8.58, 1.80, 0.46, 1.0)
    # A table outside the café.
    x, z = 7.65, 8.60
    k.rod(0.16, 0.02, (x, 0.012, z), "town", "35606c", 12)
    k.rod(0.022, 0.70, (x, 0.02, z), "town", "35606c", 8)
    k.rod(0.24, 0.025, (x, 0.71, z), "town", TRIM, 16)
    k.rod(0.034, 0.07, (x - 0.07, 0.735, z), "town", "e8765a", 10)
    k.rod(0.034, 0.07, (x + 0.09, 0.735, z + 0.05), "town", "4fa9b8", 10)
    for s in (-1, 1):
        k.rod(0.14, 0.04, (x + s * 0.40, 0.43, z), "town", "e8765a", 12)
        for a in (0.5, 2.6, 4.7):
            k.tube([(x + s * 0.40, 0.44, z), (x + s * 0.40 + math.cos(a) * 0.14, 0.012, z + math.sin(a) * 0.14)], 0.012, "town", "35606c", 5)
    solid(x, z, 1.12, 0.48, 0.75)
    # Buckets at the flower shop.
    for i in range(5):
        x, z = -16.75 + i * 0.34 + (1.30 if i > 1 else 0), 8.72
        k.lathe([(0, 0), (0.10, 0), (0.13, 0.26), (0.11, 0.26), (0, 0.24)], (x, 0.012, z), "town", ("b9c2c6", "8fbcc4")[i % 2], 10)
        for j in range(9):
            r = 0.10 * math.sqrt((j + 0.5) / 9)
            k.ball(random.uniform(0.045, 0.065), (x + math.cos(j * 2.4) * r * 1.2, 0.30 + (0.11 - r) * 0.8, z + math.sin(j * 2.4) * r * 1.2), "town", GREENS[1] if j % 4 == 3 else PETALS[i], 6)
    solid(-16.58, 8.72, 0.62, 0.30, 0.45)
    solid(-14.43, 8.72, 0.96, 0.30, 0.45)
    # A board with the day's cake.
    for s in (-1, 1):
        k.box((0.50, 0.80, 0.03), at(1.85, 0.40, 8.62 + s * 0.11, 0, -s * 14), "town", "8a5f3f", 0.01)
    board = at(1.85, 0.40, 8.51, 0, 14) @ at(0, 0, -0.016, 180)
    k.box((0.42, 0.66, 0.012), board, "town", "2f4a44", 0)
    icon(k, board @ at(0, 0, 0.006), "cake", "ffffff", 1.0)
    solid(1.85, 8.62, 0.52, 0.44, 0.8)
    planter(k, -23.0, 8.68, 1.0, 0.28, "4f8c98", True)
    planter(k, -29.0, 8.68, 0.62, 0.28, "e8765a", False)
    planter(k, -33.0, 8.68, 1.0, 0.28, "c98a52", True)
    # Cats: on the two garden walls and on the boxes that wait.
    cat(k, at(5.35, 0.535, 3.06, 20))
    cat(k, at(-2.62, 0.535, 9.07, 190), "3f4650", "f4f1ea")
    cat(k, at(-23.38, 0.982, 3.66, -10), "f4e6cb", "ffffff", True)
    # Flags from house to house.
    for a, b in (((0.0, 4.55, 3.62), (1.3, 5.75, 8.95)), ((-8.6, 4.30, 3.25), (-6.6, 5.6, 8.95)), ((-13.4, 4.25, 3.25), (-15.2, 5.6, 8.95)), ((-22.6, 5.25, 3.3), (-23.7, 6.0, 8.95)), ((-31.4, 5.25, 3.3), (-32.2, 5.5, 8.95))):
        bunting(k, a, b)


def country(k):
    """The sky, the grass, the hills and the clouds, all round the middle of the block."""
    mid, seg, rows = (WEST + EAST) / 2, 44, 12
    bm = bmesh.new()
    grid = [[bm.verts.new((mid + math.cos(i / seg * math.tau) * math.cos(j / rows * 1.5) * 125, math.sin(j / rows * 1.5) * 125 - 6, math.sin(i / seg * math.tau) * math.cos(j / rows * 1.5) * 125)) for i in range(seg)] for j in range(rows + 1)]
    for a, b in zip(grid, grid[1:]):
        for i in range(seg):
            bm.faces.new([a[i], a[(i + 1) % seg], b[(i + 1) % seg], b[i]])
    k.add(bm, "sky", "ffffff")
    floor(k, mid - 66, mid + 66, -62, 66, -0.13, lambda x, z: tint("8cc06f", 0.93 + 0.14 * ripple(x * 0.3, z * 0.3)), 3.0)
    for far, high, code, seed in ((62, 9.0, "8fc49a", 1.0), (86, 17.0, "a9cfd0", 2.6)):
        bm, n, rings = bmesh.new(), 90, []
        for r, t in ((far - 14, 0), (far - 7, 0.55), (far, 1), (far + 12, 0)):
            rings.append([bm.verts.new((mid + math.cos(i / n * math.tau) * r, -0.3 + t * high * (0.55 + 0.28 * math.sin(i / n * math.tau * 5 + seed) + 0.17 * math.sin(i / n * math.tau * 11 + seed * 3)), math.sin(i / n * math.tau) * r)) for i in range(n)])
        for a, b in zip(rings, rings[1:]):
            for i in range(n):
                bm.faces.new([a[i], b[i], b[(i + 1) % n], a[(i + 1) % n]])
        bm.normal_update()
        if sum(f.normal.y for f in bm.faces) < 0:
            bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        k.add(bm, "town", code)
    for i in range(26):
        a = i / 26 * math.tau + random.random() * 0.12
        r, y = 90 + random.random() * 8, 25 + random.random() * 24
        for j in range(6):
            t = a + (j - 2.5) * 0.030
            size = (3.6 - abs(j - 2.5) * 0.8) * (0.8 + random.random() * 0.5)
            k.ball(size, (mid + math.cos(t) * r, y + random.random() * 1.2, math.sin(t) * r), "town", "ffffff", 10, 0.62)


# Light, checks and export

def daylight(kit):
    """Paints sun, shade, cast shadows and the soft dark of the corners into the town's colours."""
    bm, mats = kit.bm, kit.mats
    bm.normal_update()
    bm.verts.index_update()
    tree_ = BVHTree.FromPolygons([v.co for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces if mats[f.material_index] == "town"])
    top, low, dark = Vector(tone("4fa6e8")), Vector(tone("e3f4fa")), Vector(tone("171b24"))
    side = SUN.orthogonal().normalized()
    other = SUN.cross(side)
    suns = [(SUN + side * a + other * b).normalized() for a, b in ((0, 0), (0.03, 0.02), (-0.03, 0.025), (0.0, -0.035))]
    n, reach, golden = 12, 1.3, math.pi * (3 - math.sqrt(5))
    dome = [Vector((math.cos(i * golden) * math.sqrt((i + 0.5) / n), math.sin(i * golden) * math.sqrt((i + 0.5) / n), math.sqrt(1 - (i + 0.5) / n))) for i in range(n)]
    known = {}
    for f in bm.faces:
        kind = mats[f.material_index]
        if kind == "glow":
            continue
        middle, normal = f.calc_center_median(), f.normal
        frame = normal.to_track_quat("Z", "Y")
        for loop in f.loops:
            p = loop.vert.co
            if kind == "sky":
                t = max(0.0, min(1.0, p.y / 75)) ** 0.7
                loop[kit.color] = (*low.lerp(top, t), 1)
                continue
            v = loop.vert.normal if loop.vert.normal.dot(normal) > 0.80 else normal
            away = Vector((max(WEST - p.x, 0.0, p.x - EAST), 0, max(-p.z, 0.0, p.z - SOUTH))).length  # From the corridor.
            key = (round(p.x, 2), round(p.y, 2), round(p.z, 2), round(v.x, 1), round(v.y, 1), round(v.z, 1))
            if key not in known:
                lit, shut = max(0.0, v.dot(SUN)), 0.0
                start = p.lerp(middle, 0.05) + normal * 0.02
                if lit > 0 and away < 50:
                    hits = sum(tree_.ray_cast(start + SUN * 0.22, s, 32)[0] is not None for s in suns)
                    lit *= 1 - 0.85 * hits / len(suns)
                if away < 16:
                    for r in dome:
                        hit = tree_.ray_cast(start, frame @ r, reach)
                        if hit[0] is not None:
                            shut += 1 - (hit[3] / reach) ** 0.8
                known[key] = (lit, max(0.0, 1 - shut / n) ** 1.1)
            lit, open_ = known[key]
            c = loop[kit.color]
            # The sunny side of the street throws some light back on the fronts in the shade.
            bounce = 0.12 * max(0.0, v.z) * max(0.0, 1 - p.y / 9)
            ground = max(0.0, v.y)
            shade = [0.67 - 0.04 * ground + bounce, 0.70 - 0.02 * ground + bounce * 0.9, 0.79 + 0.02 * ground + bounce * 0.6]
            warm = [0.46 + 0.14 * ground, 0.42 + 0.12 * ground, 0.32 + 0.06 * ground]
            soft = [0.42 + 0.58 * open_, 0.38 + 0.62 * open_, 0.42 + 0.58 * open_]
            out = [c[i] * (shade[i] * soft[i] + warm[i] * lit) for i in range(3)]
            # What is far away takes the colour of the air.
            haze = min(0.55, max(0.0, (away - 8) / 115)) if p.y < 21 else 0.0
            out = [min(1.0, out[i] * (1 - haze) + low[i] * haze) for i in range(3)]
            # Under the arches the road goes into the dark.
            deep = max(p.x - EAST, WEST - p.x)
            if 0.02 < deep < DEEP + 0.31 and abs(p.z - AXIS) < 2.18 and p.y < 4.2:
                t = (1 - min(1.0, deep / (DEEP - 0.6))) ** 1.7
                out = [out[i] * t + dark[i] * (1 - t) for i in range(3)]
            loop[kit.color] = (*out, 1)


def check(kit):
    """Nothing may stand where one walks into a place, where its button is or where the truck parks."""
    free = [("road", WEST + 0.75, EAST - 0.75, 4.62, 7.95, 0.0, 3.05)]
    for name, x in PLACES.items():
        free += [(name + " door", x - 1.7, x + 1.7, 3.35, 5.0, 0.0, 2.42), (name + " way", x - 1.38, x + 1.38, 3.0, 5.0, 0.0, 2.42), (name + " button", x + 1.4, x + 2.2, 3.31, 3.7, 0.9, 1.9), (name + " truck", x - 2.3, x + 3.2, 5.0, 7.2, 0.0, 3.0)]
    x = PLACES["warehouse"]
    free.append(("hall inside", x - 12.4, x + 3.5, -19.0, 3.0, 0.0, 5.35))
    bad = []
    for name, x0, x1, z0, z1, y0, y1 in free:
        bad += [(name, s) for s in solids if abs(s["x"] - (x0 + x1) / 2) < (s["w"] + x1 - x0) / 2 and abs(s["z"] - (z0 + z1) / 2) < (s["d"] + z1 - z0) / 2 and abs(s["y"] - (y0 + y1) / 2) < (s["h"] + y1 - y0) / 2]
        found = [v.co for v in kit.bm.verts if x0 < v.co.x < x1 and z0 < v.co.z < z1 and y0 + 0.03 < v.co.y < y1]
        if found:
            bad.append((name, len(found), [tuple(round(c, 2) for c in p) for p in found[:3]]))
    bad += [("out of the block", s) for s in solids if s["x"] - s["w"] / 2 < WEST - 0.01 or s["x"] + s["w"] / 2 > EAST + 0.01]
    print("CHECK", bad or "OK")
    return not bad


def gate_arm(k):
    """Turns about the X of its origin; closed, it goes along +Z to the middle of the road."""
    for i in range(7):
        k.box((0.055, 0.11, 0.30), (0, 0, 0.15 + i * 0.30), "town", ("e2483d", TRIM)[i % 2], 0.006)
    k.rod(0.085, 0.09, at(0.045, 0, 0, 0, 0, 90), "town", "35606c", 16)
    k.box((0.05, 0.10, 0.34), (0, 0, -0.20), "town", "35606c", 0.006)
    k.box((0.10, 0.20, 0.20), (0, -0.02, -0.42), "town", "2b3138", 0.02)
    k.bm.normal_update()
    for f in k.bm.faces:
        for loop in f.loops:
            c = loop[k.color]
            loop[k.color] = (*[min(1.0, c[i] * (0.88 + 0.22 * f.normal.y)) for i in range(3)], 1)


def save(kit):
    """Turned to Blender's axes. Unshaded and without textures: no UV, and one normal per vertex."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit.bm.transform(Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1))))
    kit.bm.normal_update()
    mesh = bpy.data.meshes.new(kit.name)
    kit.bm.to_mesh(mesh)
    for m in kit.mats:
        mesh.materials.append(bpy.data.materials.new(m))
    mesh.color_attributes.active_color_name = mesh.color_attributes.default_color_name = "Color"
    bpy.context.scene.collection.objects.link(bpy.data.objects.new(kit.name, mesh))
    path = OUT / (kit.name.lower() + ".glb")
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True, export_image_format="NONE", export_animations=False, export_apply=True,
                              export_texcoords=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    mesh.calc_loop_triangles()
    print("SAVED %s: %d triangles, %d surfaces, %d KB" % (path.name, len(mesh.loop_triangles), len(kit.mats), path.stat().st_size // 1024))


if __name__ == "__main__":
    town, arm = Kit("Town"), Kit("Gate_Arm")
    for part in (country, road, pavements, garage, workshop, warehouse, gatehouse, viaduct, ends, row, yards, furniture):
        part(town)
    good = check(town)
    daylight(town)
    save(town)
    gate_arm(arm)
    save(arm)
    DATA.write_text(json.dumps({"solids": solids, "gates": gates, "lamps": lamps}, indent="\t") + "\n", encoding="utf-8")
    print("STREET: %d solids, %d gates, %d lamps" % (len(solids), len(gates), len(lamps)))
    sys.exit(0 if good else 1)
