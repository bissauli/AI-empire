"""Builds the inside of the server warehouse and the boxes that stop whoever walks in it.

blender -b --factory-startup --python tools/blender/build_warehouse.py

Same way as build_garage.py, whose Kit and furniture it uses: the game's coordinates, turned at the end.
Three meshes in one model, so that each takes its own lights: Work (the garage's stations), Hall and Roof.
"""
import json
import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_garage as g
from build_garage import CORAL, CREAM, DARK, DEEP, OAK, ORANGE, PINE, STEEL, TEAL, WHITE, Kit, at, tone

DATA = Path(__file__).resolve().parents[2] / "data/warehouse.json"
LEFT, RIGHT, BACK, FRONT = -12.4, 3.5, -19.0, 3.0
TEETH, RISE = (-12.6, -8.525, -4.45, -0.375, 3.7), 2.0 # The roof's saw teeth along X, as the outside in the town has them.
EAVE, FOOT = 5.2, 5.24 # Under the ties, and where each slope starts: the outside is 0.16 m over it.
FRAMES = (-0.8, -4.3, -7.7, -11.05, -14.8) # Z of the ties and the pilasters: between the places of the wall units.
SILL, LINTEL = 3.6, 4.8
COLUMNS = (-0.8, -4.3, -14.8) # At x = -3.6. The first one stands inside the partition.
TRIM, GALVA, BRICK, SLAB = "f6f0e2", "cdd5d9", (0.42, 1 / 7), "d6d2c6"
COPPER = ("d9843b", "e0914a", "d9843b")
CABLES = ["4fa9b8", CORAL, "f4c63c", "3a4650", "6cc48a", WHITE, "b7a2e0", ORANGE]
RACKS = [(-7.25 + 0.8 * (i % 8), -11.6 if i < 8 else -8.4, 0 if i < 8 else 180) for i in range(16)]
WALL_AC = [(RIGHT, -9.0, -90), (LEFT, -10.0, 90), (RIGHT, -12.0, -90), (LEFT, -6.5, 90), (RIGHT, -6.0, -90), (LEFT, -13.5, 90)]
CRAC, BATTERY, GENERATOR = [(x, -18.45) for x in (-7.4, -5.0, -9.8, -2.6)], [(-11.9, -15.6), (-11.9, -17.2)], (1.6, -16.6)
LAMPS = [(-10.6, 0.9), (-6.2, 0.9)] + [(x, z) for z in (-2.6, -6.0, -9.4, -12.9, -16.9) for x in (-10.6, -6.2, -1.6) if (x, z) != (-1.6, -2.6)]
solids = []
painted = {} # Mesh -> its faces of bricks and panels, which never get dark: what hangs on them would stain the whole brick.
rng = random.Random(11)


def solid(x, y, z, w, h, d):
    solids.append({key: round(v, 3) for key, v in zip("xyzwhd", (x, y, z, w, h, d))})


def tooth(x):
    return next((a, b) for a, b in zip(TEETH, TEETH[1:]) if x < b)


def roof_y(x):
    """Under the boards of the roof."""
    a, b = tooth(x)
    return FOOT if x > b - 0.16 else FOOT + RISE * (x - a) / (b - a)


# Pieces of my own

def raw(k, mat, faces, where=None, axes=(0, 1)):
    """Loose faces: [(points, code, gain)] in the space of `where`. The texture follows `axes`."""
    if mat not in k.mats:
        k.mats.append(mat)
    slot, tile, where = k.mats.index(mat), g.TILE.get(mat, 1.0), where or Matrix()
    known, tints = {}, {}
    for points, code, gain in faces:
        verts = []
        for p in points:
            key = (round(p[0], 4), round(p[1], 4), round(p[2], 4))
            if key not in known:
                known[key] = k.bm.verts.new(where @ Vector(p))
            verts.append(known[key])
        f = k.bm.faces.new(verts)
        f.material_index, f.smooth = slot, True
        if (code, gain) not in tints:
            tints[code, gain] = [min(1.0, c) for c in tone(code, gain)] + [1.0]
        for loop, p in zip(f.loops, points):
            loop[k.uv].uv = (p[axes[0]] / tile, p[axes[1]] / tile)
            loop[k.color] = tints[code, gain]


def flat(k, where, points, code, mat="plain"):
    """Paint on a surface: a shape in the XY of `where`, looking to its +Z. It casts no shadow."""
    turn = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(points, points[1:] + points[:1]))
    start = len(k.bm.faces)
    raw(k, mat, [([(x, y, 0) for x, y in (points if turn > 0 else points[::-1])], code, 1.0)], where)
    k.printed.append((start, start + 1))


def rect(x0, y0, x1, y1):
    x0, x1, y0, y1 = min(x0, x1), max(x0, x1), min(y0, y1), max(y0, y1)
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def oval(x, y, rx, ry, seg=16):
    return [(x + math.cos(i / seg * math.tau) * rx, y + math.sin(i / seg * math.tau) * ry) for i in range(seg)]


def ground(x, z, yaw=0.0, lift=0.004):
    """The floor as a sheet: +Y away from whoever reads it looking to -Z."""
    return at(x, lift, z, yaw, -90)


def paw(k, where, r, code):
    flat(k, where, oval(0, -0.30 * r, 0.62 * r, 0.48 * r, 18), code)
    for x, y in ((-0.78, 0.28), (-0.30, 0.72), (0.30, 0.72), (0.78, 0.28)):
        flat(k, where, oval(x * r, y * r, 0.21 * r, 0.28 * r, 12), code)


def digits(k, where, text, h, code):
    """Stencilled numbers made of bars."""
    lit = {"0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "5": "afgcd", "6": "afgedc", "7": "abc", "8": "abcdefg", "9": "abcdfg"}
    w, t = h * 0.52, h * 0.15
    bars = {"a": (0, h - t, w, h), "g": (0, h / 2 - t / 2, w, h / 2 + t / 2), "d": (0, 0, w, t), "f": (0, h / 2, t, h), "e": (0, 0, t, h / 2), "b": (w - t, h / 2, w, h), "c": (w - t, 0, w, h / 2)}
    x, gap = -(len(text) * w + (len(text) - 1) * t) / 2, 0.02 * h
    for c in text:
        for bar in lit[c]:
            x0, y0, x1, y1 = bars[bar]
            if x1 - x0 > y1 - y0:
                x0, x1, e = x0 + t + gap, x1 - t - gap, t * 0.4
                points = [(x0 - e, (y0 + y1) / 2), (x0, y0), (x1, y0), (x1 + e, (y0 + y1) / 2), (x1, y1), (x0, y1)]
            else:
                points = rect(x0, y0 + gap, x1, y1 - gap)
            flat(k, where, [(x + a, b - h / 2) for a, b in points], code)
        x += w + t


def corners(k, where, w, h, code, long=0.22, t=0.05):
    """Marks on the four corners of a place."""
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * w / 2, sy * h / 2
            flat(k, where, rect(x, y, x - sx * long, y - sy * t), code)
            flat(k, where, rect(x, y - sy * t, x - sx * t, y - sy * long), code)


def outline(k, where, w, h, code, t=0.03):
    for s in (-1, 1):
        flat(k, where, rect(-w / 2, s * h / 2, w / 2, s * (h / 2 - t)), code)
        flat(k, where, rect(s * w / 2, -h / 2 + t, s * (w / 2 - t), h / 2 - t), code)


def hazard(k, where, length, wide, step=0.16):
    """Slanted stripes along X."""
    n = round(length / step)
    step = length / n
    lean = min(step, wide * 0.8)
    flat(k, where, rect(-length / 2, -wide / 2, length / 2, wide / 2), ORANGE)
    for i in range(0, n, 2):
        x = -length / 2 + i * step
        flat(k, where @ at(0, 0, 0.002), [(x, -wide / 2), (x + step, -wide / 2), (min(length / 2, x + step + lean), wide / 2), (min(length / 2, x + lean), wide / 2)], DARK)


def snow(k, w, r, code):
    """A snowflake: cold air goes here."""
    for i in range(3):
        a = w @ at(0, 0, 0.0005 * i, roll=60 * i)
        flat(k, a, rect(-r, -r * 0.08, r, r * 0.08), code)
        for s in (0, 180):
            for q in (-45, 45):
                flat(k, a @ at(0, 0, 0, roll=s) @ at(r * 0.58, 0, 0, roll=q), rect(0, -r * 0.06, r * 0.36, r * 0.06), code)


def bolt(k, w, r, code):
    flat(k, w, [(0.25 * r, r), (-0.55 * r, -0.12 * r), (0.06 * r, -0.12 * r), (0.10 * r, 0.12 * r)], code)
    flat(k, w, [(-0.25 * r, -r), (0.55 * r, 0.12 * r), (0.10 * r, 0.12 * r), (0.06 * r, -0.12 * r)], code)


def pipe(k, points, r, mat, code, seg=12, bend=0.0):
    """A tube whose corners are rounded."""
    points = [Vector(p) for p in points]
    out = [points[0]]
    for a, b, c in zip(points, points[1:], points[2:]):
        if not bend:
            out.append(b)
            continue
        p, q = b + (a - b).normalized() * bend, b + (c - b).normalized() * bend
        out += [p.lerp(b, t).lerp(b.lerp(q, t), t) for t in np.linspace(0, 1, 7)]
    k.tube(out + [points[-1]], r, mat, code, seg)


def hang(k, x, y, z, r=0.007):
    """A rod from the roof."""
    k.tube([(x, y, z), (x, roof_y(x) - 0.01, z)], r, "metal", STEEL, 6)


# Shell

def wall(k, where, length, top, holes=()):
    """Painted bricks from 0 to `length` along X, in front of their mortar. `holes`: (x0, y0, x1, y1)."""
    long, tall = BRICK
    e = 0.0065
    edges = sorted({0.0, 1.0, top} | {y for h in holes for y in (h[1], h[3]) if 0 < y < top})
    rows = sorted(set(edges) | {i * tall for i in range(int(top / tall) + 1)})
    rows = [y for i, y in enumerate(rows) if i == 0 or y - rows[i - 1] > 1e-4]

    def spans(y0, y1):
        x, out = 0.0, []
        for a, b in sorted((h[0], h[2]) for h in holes if h[1] < y1 - 1e-4 and h[3] > y0 + 1e-4):
            if a > x:
                out.append((x, a))
            x = max(x, b)
        return out + ([(x, length)] if x < length - 1e-4 else [])

    bricks, mortar = [], []
    for y0, y1 in zip(rows, rows[1:]):
        if y1 - y0 < e * 3:
            continue
        code, shift = TEAL if y1 <= 1.001 else CREAM, (int(y0 / tall + 0.01) % 2) * long / 2
        for a, b in spans(y0, y1):
            cuts = [a] + [i * long - shift for i in range(int(length / long) + 2) if a + 0.05 < i * long - shift < b - 0.05] + [b]
            for x0, x1 in zip(cuts, cuts[1:]):
                bricks.append(([(x0 + e, y0 + e, 0), (x1 - e, y0 + e, 0), (x1 - e, y1 - e, 0), (x0 + e, y1 - e, 0)], code, round(rng.uniform(0.955, 1.03), 2)))
    steps = sorted(set(edges) | {i * 0.5 for i in range(int(top / 0.5) + 1)})
    for y0, y1 in zip(steps, steps[1:]):
        for a, b in spans(y0, y1):
            n = max(1, round((b - a) / 0.3))
            for i in range(n):
                x0, x1 = a + (b - a) * i / n, a + (b - a) * (i + 1) / n
                mortar.append(([(x0, y0, -0.008), (x1, y0, -0.008), (x1, y1, -0.008), (x0, y1, -0.008)], TEAL if y1 <= 1.001 else CREAM, 0.89))
    start = len(k.bm.faces)
    painted.setdefault(k.name, set()).update(range(start, start + len(bricks) + len(mortar)))
    raw(k, "plaster", bricks, where)
    k.printed.append((start, len(k.bm.faces))) # Or they would leave the mortar black.
    raw(k, "plaster", mortar, where)


def rail(k, where, a, b):
    """The skirting board and the orange stripe, all around the building."""
    mid, length = (a + b) / 2, b - a
    k.box((length, 0.12, 0.024), where @ at(mid, 0.06, 0.012), "plain", TRIM, 0.005)
    k.box((length, 0.050, 0.036), where @ at(mid, 1.0, 0.018), "plain", TRIM, 0.008)
    k.box((length, 0.030, 0.012), where @ at(mid, 1.062, 0.006), "plain", ORANGE, 0)


def wainscot(k, where, a, b):
    """The garage's battens."""
    rail(k, where, a, b)
    n = max(1, round((b - a) / 0.42))
    for i in range(n + 1):
        k.box((0.045, 0.86, 0.014), where @ at(a + 0.0225 + (b - a - 0.045) * i / n, 0.55, 0.007), "plaster", "457f8b", 0.004)


def window(k, where, w):
    """Steel panes, high up, with the day behind. Its middle is at the origin of `where`."""
    h = LINTEL - SILL
    for i, c in enumerate(("f3fafc", "dcf0fa", "c4e5f7", "b0dbf4")):
        y0, y1 = -h / 2 + h * i / 4, -h / 2 + h * (i + 1) / 4
        raw(k, "sky", [([(-w / 2, y0, -0.14), (w / 2, y0, -0.14), (w / 2, y1, -0.14), (-w / 2, y1, -0.14)], c, 1.0)], where)
    for s in (-1, 1):
        k.box((0.07, h + 0.14, 0.20), where @ at(s * (w / 2 + 0.035), 0, -0.06), "metal", DEEP, 0.006)
        k.box((w, 0.07, 0.20), where @ at(0, s * (h / 2 + 0.035), -0.06), "metal", DEEP, 0.006)
        k.box((w, 0.035, 0.05), where @ at(0, s * h / 6, -0.10), "metal", DEEP, 0.004)
    n = round(w / 0.55)
    for i in range(1, n):
        k.box((0.035, h, 0.05), where @ at(-w / 2 + w * i / n, 0, -0.10), "metal", DEEP, 0.004)
    k.box((w + 0.26, 0.05, 0.16), where @ at(0, -h / 2 - 0.09, 0.05), "plain", TRIM, 0.008)


def walls(work, hall):
    panes = [(1.1, 2.2), (-2.55, 2.2), (-5.95, 2.2), (-9.35, 2.2), (-12.9, 2.2), (-16.9, 2.4)]
    middle = (SILL + LINTEL) / 2
    hole = lambda t, w: (t - w / 2, SILL, t + w / 2, LINTEL)
    left, back, front = at(LEFT, 0, FRONT, 90), at(LEFT, 0, BACK), at(RIGHT, 0, FRONT, 180)
    wall(hall, left, FRONT - BACK, EAVE, [hole(FRONT - z, w) for z, w in panes])
    rail(hall, left, 0, FRONT - BACK)
    # The right wall belongs to the hall up to the partition, and to the work zone from there on.
    wall(hall, at(RIGHT, 0, BACK, -90), 15.8, EAVE, [hole(z - BACK, w) for z, w in panes if z < -4])
    rail(hall, at(RIGHT, 0, BACK, -90), 0, 15.8)
    wall(work, at(RIGHT, 0, -3.2, -90), 6.2, EAVE, [hole(z + 3.2, w) for z, w in panes if z > -4])
    wainscot(work, at(RIGHT, 0, -3.0, -90), 0, 6.0)
    for z, w in panes:
        window(hall, at(LEFT, middle, z, 90), w)
        window(hall if z < -4 else work, at(RIGHT, middle, z, -90), w)
    wall(hall, back, RIGHT - LEFT, EAVE)
    rail(hall, back, 0, RIGHT - LEFT)
    # The front, seen from inside: from the right wall to the left one.
    door = 1.4
    wall(work, front, 7.1, EAVE, [(RIGHT - door, 0, RIGHT + door, 2.44), hole(RIGHT, 2.2)])
    window(work, at(0, middle, FRONT, 180), 2.2)
    wainscot(work, front, 0, RIGHT - door - 0.09)
    wainscot(work, front, RIGHT + door + 0.09, 7.0)
    rest = at(-3.6, 0, FRONT, 180)
    docks_at = [-3.6 - x for x in (-6.6, -10.2)]
    wall(hall, rest, 8.8, EAVE, [(t - 1.4, 0, t + 1.4, 3.2) for t in docks_at] + [(t - 1.1, SILL + 0.1, t + 1.1, LINTEL + 0.1) for t in docks_at])
    for t in docks_at:
        window(hall, rest @ at(t, middle + 0.1, 0), 2.2)
    for a, b in ((0.1, 1.5), (4.5, 5.1), (8.1, 8.8)):
        rail(hall, rest, a, b)
    solid(LEFT - 0.1, 2.5, -8.0, 0.2, 5.0, 22.4)
    solid(RIGHT + 0.1, 2.5, -8.0, 0.2, 5.0, 22.4)
    solid(-4.45, 2.5, BACK - 0.1, 16.3, 5.0, 0.2)
    solid(-7.0, 2.5, FRONT + 0.1, 11.2, 5.0, 0.2)
    solid(2.55, 2.5, FRONT + 0.1, 2.3, 5.0, 0.2)
    solid(0, 3.75, FRONT + 0.1, 2.8, 2.5, 0.2)
    # Pilasters under the ties.
    for z in FRAMES:
        for x, s in ((LEFT, 1), (RIGHT, -1)):
            foot = 2.6 if x == RIGHT and z > -3 else 0.0
            k = work if foot else hall
            k.box((0.10, EAVE - foot, 0.36), (x + s * 0.05, (EAVE + foot) / 2, z), "plaster", "f7ecd6", 0, cells=0.24)
            if foot:
                k.box((0.16, 0.10, 0.42), (x + s * 0.08, foot, z), "plain", TRIM, 0.01)
            else:
                k.box((0.112, 1.0, 0.372), (x + s * 0.056, 0.5, z), "plaster", DEEP, 0.004)
                k.box((0.13, 0.05, 0.39), (x + s * 0.065, 1.0, z), "plain", TRIM, 0.006)
            k.box((0.20, 0.14, 0.44), (x + s * 0.10, EAVE - 0.08, z), "metal", DEEP, 0.008)


def doorway(k):
    """The frame, the rails and the opener of the garage: the same sectional door runs here."""
    door = 1.4
    for s in (-1, 1):
        k.box((0.09, 2.44, 0.24), (s * (door + 0.045), 1.22, 3.1), "plain", TRIM, 0.006)
        x = s * (door + 0.055)
        track = [(x, 0.05, 2.945), (x, 2.42, 2.945)] + [(x, 2.42 + 0.30 * math.sin(a), 2.645 + 0.30 * math.cos(a)) for a in np.linspace(0.2, math.pi / 2, 7)] + [(x, 2.72, 0.12)]
        k.tube(track, 0.014, "metal", "aeb6bd")
        # There is no ceiling to hang the rails from: a beam comes out of the wall over them.
        k.box((0.06, 0.09, 2.95), (x, 3.02, 1.52), "metal", DEEP, 0.006)
        k.rod(0.012, EAVE - 3.05, (x, 3.05, 0.1), "metal", STEEL, 8)
        for z in (0.2, 1.5):
            k.box((0.02, 0.28, 0.03), (x, 2.85, z), "metal", STEEL)
    k.box((2.98, 0.09, 0.24), (0, 2.440, 3.1), "plain", TRIM, 0.006)
    k.tube([(-1.5, 2.86, 2.90), (1.5, 2.86, 2.90)], 0.013, "metal", STEEL)
    k.lathe([(0.030, -0.75), (0.034, -0.74), (0.034, 0.74), (0.030, 0.75)], at(0, 2.86, 2.90, roll=90), "metal", DARK)
    k.box((0.17, 0.27, 0.05), (1.75, 1.30, 2.978, 180), "metal", ORANGE, 0.012)
    for y, c in ((1.36, "3fae72"), (1.24, "d9483b")):
        k.rod(0.028, 0.022, at(1.75, y, 2.955, pitch=-90), "metal", c)
    k.tube([(1.75, 1.43, 2.985), (1.75, 2.86, 2.985)], 0.010, "metal", "aeb6bd")


def docks(k):
    """Two shutters that stay closed."""
    for x in (-10.2, -6.6):
        w = at(x, 0, FRONT, 180)
        n = 24
        for i in range(n):
            y = 3.2 * (i + 0.5) / n
            k.box((2.74, 3.2 / n - 0.012, 0.045), w @ at(0, y, -0.07), "metal", ORANGE if 0.95 < y < 1.25 else "e9e1cf", 0.012)
        k.box((2.74, 3.2, 0.01), w @ at(0, 1.6, -0.10), "metal", "b9b2a2", 0)
        k.box((2.74, 0.12, 0.08), w @ at(0, 0.06, -0.05), "plain", DARK, 0.01)
        paw(k, w @ at(0, 2.12, -0.043), 0.42, TEAL)
        for s in (-1, 1):
            k.box((0.13, 3.30, 0.16), w @ at(s * 1.445, 1.65, 0.0), "metal", DEEP, 0.01)
            k.box((0.05, 3.2, 0.05), w @ at(s * 1.40, 1.6, 0.095), "metal", "aeb6bd", 0.006)
            k.box((0.17, 0.42, 0.12), w @ at(s * 1.60, 0.30, 0.06), "plain", DARK, 0.03)
            hazard(k, w @ at(s * 1.455, 0.95, 0.084, 0, 0, 90), 1.3, 0.055, 0.13)
            # Posts that guard the rails.
            k.rod(0.055, 0.92, w @ at(s * 1.62, 0, 0.26), "metal", ORANGE, 14, 0.02)
            for y in (0.42, 0.68):
                k.lathe([(0.0565, 0), (0.0565, 0.09)], w @ at(s * 1.62, y, 0.26), "plain", DARK, 14)
            solid(x + s * 1.62, 0.46, FRONT - 0.26, 0.12, 0.92, 0.12)
        k.box((3.06, 0.32, 0.34), w @ at(0, 3.36, 0.10), "metal", TEAL, 0.03)
        k.box((3.08, 0.05, 0.36), w @ at(0, 3.30, 0.10), "metal", ORANGE, 0.008)
        # The chain that lifts it, beside the rail.
        k.lathe([(0, 0), (0.10, 0), (0.12, 0.01), (0.12, 0.045), (0.10, 0.055), (0, 0.055)], w @ at(-1.55, 3.36, 0.14, roll=90), "metal", STEEL, 18)
        for d in (0.03, 0.25):
            k.tube([w @ Vector((-1.58, 3.36, d)), w @ Vector((-1.58, 1.15, 0.11 + d * 0.2))], 0.008, "metal", "c9b45c", 6)
        hazard(k, ground(x, 2.62), 2.8, 0.24, 0.2)
        k.box((0.16, 0.24, 0.07), w @ at(1.76, 1.36, 0.035), "metal", "7d8b95", 0.012)
        for y, c in ((1.42, "3fae72"), (1.34, "f2c53d"), (1.26, "d9483b")):
            k.rod(0.022, 0.02, w @ at(1.76, y, 0.068, pitch=90), "plain", c, 12)
    # The hoist on its rail, between the two.
    for y, size in ((5.02, 0.10), (5.18, 0.10), (5.10, 0.02)):
        k.box((size, 0.02 if size > 0.05 else 0.16, 3.7), (-8.4, y, 1.1), "metal", ORANGE, 0)
    k.box((0.20, 0.20, 0.34), (-8.4, 4.86, 1.3), "metal", CORAL, 0.03)
    k.rod(0.09, 0.40, at(-8.4, 4.80, 1.10, pitch=90), "metal", STEEL, 16, 0.02)
    k.tube([(-8.4, 4.76, 1.3), (-8.4, 3.55, 1.3)], 0.009, "metal", "c9b45c", 6)
    k.box((0.10, 0.16, 0.08), (-8.4, 3.50, 1.3), "metal", ORANGE, 0.02)
    k.tube([(-8.4 + math.sin(a) * 0.065, 3.35 - math.cos(a) * 0.065, 1.3) for a in np.linspace(math.pi, -1.6, 12)], 0.013, "metal", STEEL, 8)


def floor(work, hall):
    """One sheet cut along every line that is painted on it."""
    n, m = 36, 32
    quad = lambda x0, x1, z0, z1: [(x0, 0, z0), (x0, 0, z1), (x1, 0, z1), (x1, 0, z0)]
    raw(work, "concrete", [(quad(-3.6 + 7.1 * i / n, -3.6 + 7.1 * (i + 1) / n, -3.1 + 6.3 * j / m, -3.1 + 6.3 * (j + 1) / m), "b9aea0", 1.0) for i in range(n) for j in range(m)], axes=(0, 2))
    joints_x, joints_z = (-8.35, -3.9), (-3.3, -7.1, -13.0, -17.0)
    lanes = [(-10.0, 1.0, -3.9, 2.4), (-10.0, -16.5, -8.6, 2.4), (-10.0, -16.5, 0.0, -15.3)] # Inside of the lines: x0, z0, x1, z1.
    cold, warm = (-8.05, -11.1, -0.85, -8.9), [(-8.05, -12.85, -0.85, -12.1), (-8.05, -7.9, -0.85, -7.15)]
    arrivals, t = (-8.3, -2.9, -4.1, 0.6), 0.09
    inside = lambda r, x, z, e=0.0: r[0] - e < x < r[2] + e and r[1] - e < z < r[3] + e
    xs, zs = {LEFT, RIGHT, -3.6}, {BACK, FRONT, -3.1}
    for r in lanes:
        xs |= {r[0], r[0] - t, r[2], r[2] + t}
        zs |= {r[1], r[1] - t, r[3], r[3] + t}
    for r in [cold, arrivals] + warm:
        xs |= {r[0], r[2]}
        zs |= {r[1], r[3]}
    xs |= {arrivals[0] + 0.08, arrivals[2] - 0.08} | {v + s for v in joints_x for s in (-0.008, 0.008)}
    zs |= {arrivals[1] + 0.08, arrivals[3] - 0.08} | {v + s for v in joints_z for s in (-0.008, 0.008)}

    def dense(cuts, step=0.34):
        cuts = sorted(cuts)
        out = [cuts[0]]
        for a, b in zip(cuts, cuts[1:]):
            many = max(1, round((b - a) / step))
            out += [a + (b - a) * i / many for i in range(1, many + 1)]
        return out

    def code(x, z):
        if any(abs(x - j) < 0.008 for j in joints_x) or any(abs(z - j) < 0.008 for j in joints_z):
            return "8f8c86"
        if any(inside(r, x, z) for r in lanes):
            return "e6e0cd"
        if any(inside(r, x, z, t) for r in lanes):
            return "f4c63c"
        if inside(arrivals, x, z):
            return "efd3a2" if inside(arrivals, x, z, -0.08) else ORANGE
        if inside(cold, x, z):
            return "86c8e4"
        return "f2ae88" if any(inside(r, x, z) for r in warm) else SLAB

    xs, zs, cells = dense(xs), dense(zs), []
    for x0, x1 in zip(xs, xs[1:]):
        for z0, z1 in zip(zs, zs[1:]):
            x, z = (x0 + x1) / 2, (z0 + z1) / 2
            if x < -3.6 or z < -3.1:
                cells.append((quad(x0, x1, z0, z1), code(x, z), 1.0))
    raw(hall, "concrete", cells, axes=(0, 2))

    for i, (x, z, yaw) in enumerate(RACKS):
        w = ground(x, z, yaw)
        outline(hall, w, 0.60, 1.0, "ffffff", 0.018)
        corners(hall, w @ at(0, 0, 0.002), 0.66, 1.06, "f4c63c", 0.16, 0.045)
        digits(hall, w @ at(0, 0.02, 0), "%02d" % (i + 1), 0.30, DEEP)
        flat(hall, w @ at(0, -0.36, 0), [(-0.07, 0.03), (0.07, 0.03), (0, -0.04)], CORAL)
    # The places of what is bought later: a sign tells what goes in each one.
    for x, z in CRAC:
        corners(hall, ground(x, z), 1.30, 1.00, "2f86ad", 0.26)
        snow(hall, ground(x, z), 0.24, "2f86ad")
    for x, z in BATTERY:
        corners(hall, ground(x, z, 90), 1.20, 0.90, "4aa66a", 0.24)
        bolt(hall, ground(x, z, 90), 0.27, "4aa66a")
    corners(hall, ground(*GENERATOR), 2.50, 1.30, CORAL, 0.34, 0.07)
    bolt(hall, ground(*GENERATOR), 0.36, CORAL)
    corners(hall, ground(-4.45, -10.0), 6.90, 1.90, "ffffff", 0.40, 0.05)
    for i in range(4):
        snow(hall, ground(-6.85 + 1.6 * i, -10.0), 0.15, "f2fbff")
    # Arrivals: corners, and an arrow that leaves a box.
    w = ground(-6.2, -1.15)
    corners(hall, w, 3.7, 3.0, ORANGE, 0.45, 0.07)
    flat(hall, w, rect(-0.16, -1.05, 0.16, -0.35), ORANGE)
    flat(hall, w, [(0.40, -0.35), (0, 0.12), (-0.40, -0.35)], ORANGE)
    outline(hall, w @ at(0, 0.62, 0), 0.80, 0.62, ORANGE, 0.07)
    flat(hall, w @ at(0, 0.62, 0), rect(-0.05, 0.02, 0.05, 0.24), ORANGE)
    # Paw prints show the way.
    walk = [(-4.4 - 0.75 * i, 1.7, 90) for i in range(6)] + [(-9.3, 0.5 - 0.85 * i, 0) for i in range(17)] + [(-8.0 + 0.85 * i, -15.9, -90) for i in range(9)]
    for i, (x, z, yaw) in enumerate(walk):
        paw(hall, ground(x, z, yaw) @ at((i % 2 - 0.5) * 0.22, 0, 0), 0.12, ORANGE)
    flat(hall, ground(-3.6, 1.725, 90), rect(-1.22, -0.05, 1.22, 0.05), ORANGE)


# The work zone

def partitions(work, hall):
    h = 2.6
    for size, where in (((7.2, h, 0.2), at(-0.1, 0, -3.1)), ((0.2, h, 3.45), at(-3.6, 0, -1.275))):
        for y0, y1, c in ((0, 1.0, TEAL), (1.0, h, CREAM)):
            work.box((size[0], y1 - y0, size[2]), where @ at(0, (y0 + y1) / 2, 0), "plaster", c, cells=0.17)
    wainscot(work, at(-3.5, 0, -3.0), 0, 7.0)
    wainscot(work, at(-3.5, 0, 0, 90), -0.45, 3.0)
    # The top, and the frame of the opening with ears.
    work.box((7.24, 0.06, 0.27), (-0.12, h + 0.03, -3.1), "wood", OAK, 0.008)
    work.box((0.27, 0.06, 3.60), (-3.6, h + 0.03, -1.26), "wood", OAK, 0.008)
    work.box((0.24, h, 0.12), (-3.6, h / 2, 0.41), "metal", DEEP, 0.010)
    work.box((0.24, h, 0.08), (-3.6, h / 2, 2.96), "metal", DEEP, 0.010)
    work.box((0.22, 0.20, 2.60), (-3.6, h - 0.04, 1.70), "metal", DEEP, 0.012)
    for s in (-1, 1):
        flat(work, at(-3.6 + s * 0.113, h - 0.04, 1.70, s * 90), rect(-1.2, -0.025, 1.2, 0.025), ORANGE)
        work.slab([(-0.21, 0), (0.21, 0), (s * 0.07, 0.36)], 0.12, at(-3.66, h + 0.055, 1.70 - s * 0.72, 90), "metal", DEEP, 0.012)
        for x, yaw, q in ((-3.538, 90, s), (-3.662, -90, -s)):
            flat(work, at(x, h + 0.055, 1.70 - s * 0.72, yaw), [(-0.12, 0.04), (0.12, 0.04), (q * 0.045, 0.25)], CORAL)

    # Its back, seen from the hall: painted panels between steel posts.
    def cover(where, length):
        n = round(length / 1.2)
        step = length / n
        for i in range(n):
            x = step * (i + 0.5)
            start = len(hall.bm.faces)
            hall.box((step - 0.075, 1.45, 0.018), where @ at(x, 1.81, 0.009), "metal", "f1e3c8", 0, cells=0.3)
            hall.box((step - 0.075, 0.87, 0.018), where @ at(x, 0.55, 0.009), "metal", TEAL, 0, cells=0.3)
            painted.setdefault(hall.name, set()).update(range(start, len(hall.bm.faces)))
            for sx in (-1, 1):
                for y in (0.18, 0.94, 1.12, 2.48):
                    hall.rod(0.012, 0.006, where @ at(x + sx * (step / 2 - 0.07), y, 0.018, pitch=90), "metal", STEEL, 8)
        for i in range(n + 1):
            hall.box((0.07, 2.58, 0.05), where @ at(min(length - 0.035, max(0.035, step * i)), 1.29, 0.025), "metal", DEEP, 0.006)
        hall.box((length, 0.10, 0.035), where @ at(length / 2, 0.05, 0.0175), "plain", TRIM, 0.005)
        hall.box((length, 0.07, 0.032), where @ at(length / 2, 1.03, 0.016), "plain", ORANGE, 0.005)

    cover(at(3.5, 0, -3.2, 180), 7.2)
    cover(at(-3.7, 0, -3.2, -90), 3.55)
    hall.picture(0.62, 0.93, at(-3.722, 1.82, -0.25, -90), (1, 0))
    hall.picture(0.40, 0.60, at(-3.722, 1.80, -2.60, -90), (0, 1))
    # Little posts carry a string of bulbs around the top.
    posts = [(3.35, -3.1), (1.62, -3.1), (-0.11, -3.1), (-1.84, -3.1), (-3.6, -3.1), (-3.6, -1.40), (-3.6, 0.36)]
    for x, z in posts:
        work.rod(0.016, 0.36, (x, h + 0.05, z), "wood", g.WALNUT, 10)
        work.ball(0.030, (x, h + 0.42, z), "plain", CORAL, 10)
    count = 0
    for a, b in zip(posts, posts[1:]):
        points = [(a[0] + (b[0] - a[0]) * t, h + 0.38 - 0.60 * t * (1 - t), a[1] + (b[1] - a[1]) * t) for t in np.linspace(0, 1, 17)]
        work.tube(points, 0.006, "plain", DARK, 5)
        for x, y, z in points[2:16:3]:
            work.rod(0.011, 0.026, (x, y - 0.028, z), "plain", DARK, 8)
            work.ball(0.027, (x, y - 0.050, z), "glow", ["ffd98a", "ffb38a", "fff0c8"][count % 3], 10)
            count += 1
    solid(-0.1, 1.3, -3.1, 7.2, 2.6, 0.24)
    solid(-3.6, 1.3, -1.36, 0.24, 2.6, 3.66)


def station(k):
    """The garage's furniture, where every station of the game expects it."""
    g.bench(k)
    g.shelf(k)
    g.desk(k)
    g.counter(k)
    start = len(k.bm.verts)
    g.breaker(k)
    k.bm.verts.ensure_lookup_table()
    for v in k.bm.verts[start:]:
        if v.co.y > 2.3:
            v.co.y -= 0.21 # The conduits stay under the top of the partition.
    g.cabinet(k)
    g.lockers(k)
    # From corners(), only what is not by the opening.
    k.picture(0.46, 0.69, at(-2.42, 1.72, 2.998, 180), (0, 0))
    w = at(-1.95, 1.50, -2.985)
    k.box((1.16, 0.74, 0.012), w @ at(0, 0, 0.006), "plain", "fbfbf8", 0)
    for s in (-1, 1):
        k.box((0.026, 0.79, 0.026), w @ at(s * 0.59, 0, 0.013), "metal", "c4ccd2")
        k.box((1.16, 0.026, 0.026), w @ at(0, s * 0.382, 0.013), "metal", "c4ccd2")
    k.box((0.50, 0.012, 0.055), w @ at(0, -0.40, 0.035), "metal", "c4ccd2")
    for i, c in enumerate([CORAL, "4fa9b8", DARK]):
        k.rod(0.008, 0.11, w @ at(-0.14 + i * 0.13, -0.386, 0.035 + i * 0.004, roll=90), "plain", c, 8)
    e = 0.002
    k.box((1.75, 0.008, 2.45), (0.05, 0.004, 0.95), "rug", "ffffff", 0, cells=0.2, region=(0.75 + e, e, 1 - e, 0.5 - e))
    k.box((1.30, 0.010, 0.46), (0.05, 0.005, -1.62), "fabric", "4a5560", 0.004)


def comforts(k):
    """What only this work zone has: its lamps on long cables, a cork board and a clock."""
    for z in (-1.45, -0.15):
        k.box((1.56, 0.05, 0.20), (0, 2.66, z), "metal", WHITE, 0.012)
        k.box((1.46, 0.02, 0.13), (0, 2.632, z), "glow", "fff3da", 0.006)
        for x in (-0.6, 0.6):
            k.tube([(x, 2.68, z), (x, 5.21, z)], 0.005, "metal", STEEL, 6)
        k.tube([(0.70, 2.68, z), (0.74, 3.4, z), (0.62, 4.6, z), (0.60, 5.21, z)], 0.007, "plain", ORANGE, 6)
    w = at(3.5, 1.86, -0.92, -90)
    k.box((1.30, 0.78, 0.014), w @ at(0, 0, 0.007), "fabric", "d3a56c", 0)
    for s in (-1, 1):
        k.box((0.035, 0.85, 0.030), w @ at(s * 0.665, 0, 0.015), "wood", OAK)
        k.box((1.30, 0.035, 0.030), w @ at(0, s * 0.405, 0.015), "wood", OAK)
    notes = [(-0.50, 0.20, 0.17, 0.17, "ffe27a", 4), (-0.30, 0.18, 0.15, 0.20, "ffffff", -3), (-0.48, -0.06, 0.20, 0.15, "bfe6ee", -5), (0.50, 0.20, 0.17, 0.17, "ffc2ad", -6), (0.50, -0.04, 0.16, 0.21, "ffffff", 3), (0.27, -0.22, 0.17, 0.17, "ffe27a", 7), (-0.24, -0.22, 0.24, 0.17, "ffffff", 2)]
    for x, y, a, b, c, r in notes:
        n = w @ at(x, y, 0.017, roll=r)
        k.box((a, b, 0.002), n, "plain", c, 0)
        k.ball(0.010, n @ at(0, b / 2 - 0.018, 0.004), "plain", CORAL, 8)
        for i in range(3 if c == "ffffff" else 0):
            flat(k, n @ at(0, 0, 0.002), rect(-a * 0.36, b * (0.12 - 0.2 * i), a * (0.36 - 0.12 * i), b * (0.12 - 0.2 * i) + 0.008), "8fa3ad")
    k.picture(0.20, 0.30, w @ at(0.02, 0.06, 0.010, roll=-2), (2, 0), None)
    k.picture(0.15, 0.225, w @ at(0.27, 0.12, 0.010, roll=4), (3, 0), None)
    paw(k, w @ at(-0.48, -0.06, 0.0195, roll=-5), 0.045, TEAL)
    w = at(3.5, 2.05, 0.18, -90)
    k.lathe([(0, 0), (0.17, 0), (0.18, 0.01), (0.18, 0.04), (0.165, 0.05), (0.155, 0.035), (0, 0.035)], w @ at(0, 0, 0, pitch=90), "plain", CORAL, 28)
    flat(k, w @ at(0, 0, 0.0365), oval(0, 0, 0.154, 0.154, 28), "fffaf0")
    for s in (-1, 1):
        k.slab([(s * 0.04, 0.165), (s * 0.155, 0.10), (s * 0.145, 0.24)], 0.03, w @ at(0, 0, 0.005), "plain", CORAL, 0.004)
    for i in range(12):
        a = i / 12 * math.tau
        flat(k, w @ at(math.sin(a) * 0.128, math.cos(a) * 0.128, 0.0385), oval(0, 0, 0.008, 0.008, 8), DARK)
    flat(k, w @ at(0, 0, 0.040, roll=55), rect(-0.007, -0.01, 0.007, 0.075), DARK)
    flat(k, w @ at(0, 0, 0.042, roll=-60), rect(-0.005, -0.01, 0.005, 0.112), DARK)


# What hangs and stands in the hall

def pallet(k, where, w=1.1, d=0.9):
    for i in range(6):
        k.box((w / 6 - 0.03, 0.022, d), where @ at(-w / 2 + w * (i + 0.5) / 6, 0.129, 0), "wood", PINE, 0.003)
    for z in (-1, 0, 1):
        k.box((w, 0.118, 0.09), where @ at(0, 0.059, z * (d / 2 - 0.045)), "wood", "cfa06a", 0.004)


def storage(k):
    """Pallet racking along the left wall, almost empty."""
    x, rear, front = -11.85, -12.26, -11.40
    bays, levels = (1.70, -1.60, -4.90), (1.30, 2.40)
    for z in bays:
        for px in (rear, front):
            k.box((0.09, 3.10, 0.075), (px, 1.55, z), "metal", TEAL, 0.008)
            k.box((0.14, 0.012, 0.13), (px, 0.006, z), "metal", STEEL, 0)
            for i in range(20):
                k.box((0.002, 0.045, 0.018), (px + 0.0455, 0.25 + i * 0.14, z), "plain", "1d3a44", 0)
        for i in range(4):
            a, b = (rear, front) if i % 2 else (front, rear)
            k.tube([(a, 0.25 + i * 0.68, z), (b, 0.93 + i * 0.68, z)], 0.014, "metal", TEAL, 6)
        k.box((0.12, 0.40, 0.14), (front + 0.03, 0.20, z), "metal", "f4c63c", 0.012)
        solid(x, 1.55, z, 1.02, 3.1, 0.14)
    for a, b in zip(bays, bays[1:]):
        for y in levels:
            for px in (rear, front):
                k.box((0.05, 0.12, a - b - 0.07), (px, y - 0.06, (a + b) / 2), "metal", ORANGE, 0.008)
            k.box((0.86, 0.02, a - b - 0.10), (x, y - 0.012, (a + b) / 2), "wood", PINE, 0, grain=2, cells=0.45)
    # What there is: a few pallets, crates, a drum of cable and the cat's bed.
    sizes = (0.30, 0.26, 0.24)
    for y, z, many in ((0.0, 0.75, 3), (0.0, -3.0, 2), (levels[0], -0.72, 2), (levels[1], 0.78, 2), (levels[1], -4.05, 1)):
        w, high = at(x, y, z, 90), 0.14
        pallet(k, w)
        for row in range(many):
            for i in range(1 if row == many - 1 else 2):
                g.carton(k, w @ at(-0.26 + i * 0.52, high, 0.02 * (row % 2), rng.uniform(-3, 3)), (0.48, sizes[row], 0.62))
                if (row + i) % 2 == 0:
                    paw(k, w @ at(-0.26 + i * 0.52, high + sizes[row] * 0.42, 0.36), 0.075, "8a5f3f")
            high += sizes[row]
        if y == 0:
            solid(x, 0.45, z, 0.98, 0.9, 1.15)
    for y, z, c in ((levels[0], 1.15, "4fa9b8"), (levels[0], 0.60, ORANGE), (levels[0], -4.35, CORAL), (0.0, -4.35, ORANGE)):
        g.crate(k, at(x + 0.12, y, z, 90 + rng.uniform(-4, 4)), (0.46, 0.28, 0.42), c)
    solid(x, 0.45, -4.35, 0.8, 0.9, 0.6)
    w = at(x, 0.42, -0.62, roll=90)
    for y in (0.27, -0.32):
        k.rod(0.40, 0.05, w @ at(0, y, 0), "wood", PINE, 26, 0.004)
    k.lathe([(0.12, -0.28)] + [(0.27 + 0.012 * (i % 2), -0.27 + i * 0.022) for i in range(25)] + [(0.12, 0.27)], w, "plain", CORAL, 26)
    solid(x, 0.42, -0.62, 0.68, 0.84, 0.82)
    bed = at(x + 0.14, levels[0], -2.75)
    k.lathe([(0, 0.0), (0.26, 0.0), (0.31, 0.03), (0.32, 0.09), (0.29, 0.135), (0.235, 0.12), (0.21, 0.07), (0, 0.055)], bed, "fabric", "f2c9a0", 28)
    k.lathe([(0, 0.055), (0.18, 0.062), (0.205, 0.082), (0.16, 0.105), (0, 0.112)], bed, "fabric", CORAL, 28)


def jack(k, x, z):
    """A hand pallet jack, its forks towards +Z."""
    w = at(x, 0, z)
    for s in (-1, 1):
        k.box((0.16, 0.055, 1.12), w @ at(s * 0.19, 0.10, 0.16), "metal", ORANGE, 0.012)
        k.rod(0.038, 0.09, w @ at(s * 0.19 + 0.045, 0.040, 0.60, roll=90), "plain", DARK, 12)
        k.rod(0.085, 0.05, w @ at(s * 0.06 + 0.025, 0.086, -0.58, roll=90), "plain", DARK, 18)
    k.box((0.54, 0.30, 0.14), w @ at(0, 0.24, -0.43), "metal", ORANGE, 0.03)
    k.rod(0.05, 0.26, w @ at(0, 0.18, -0.58), "metal", STEEL, 14)
    k.tube([w @ Vector((0, 0.40, -0.60)), w @ Vector((0, 1.12, -0.76))], 0.019, "metal", DARK, 10)
    k.tube([w @ Vector(p) for p in ((0, 1.10, -0.755), (-0.15, 1.18, -0.775), (-0.15, 1.30, -0.80), (0.15, 1.30, -0.80), (0.15, 1.18, -0.775), (0, 1.10, -0.755))], 0.016, "plain", CORAL, 10)
    solid(x, 0.65, z - 0.05, 0.6, 1.3, 1.6)


def steps(k, x, z, yaw):
    """A folding ladder."""
    w = at(x, 0, z, yaw)
    h, half = 1.75, 0.42
    for s in (-1, 1):
        for q, r in ((1, 0.020), (-1, 0.015)):
            k.tube([w @ Vector((s * 0.27, 0.02, q * half)), w @ Vector((s * 0.20, h, q * 0.04))], r, "metal", "f4c63c" if q > 0 else "aeb6bd", 8)
            k.ball(0.028, w @ at(s * 0.27, 0.026, q * half), "plain", DARK, 10)
    for i in range(6):
        t = (i + 1) / 7
        k.box((0.52 - 0.13 * t, 0.028, 0.10), w @ at(0, h * t, half - (half - 0.04) * t), "metal", GALVA, 0.006)
    k.box((0.44, 0.04, 0.24), w @ at(0, h + 0.01, 0), "plain", CORAL, 0.012)
    k.tube([w @ Vector((-0.24, 0.80, 0.25)), w @ Vector((-0.24, 0.80, -0.25))], 0.007, "metal", STEEL, 6)
    solid(x, 0.9, z, 0.92, 1.8, 0.92)


def switchboard(k):
    """The big one, on the back of the partition. The cables of the hall come down to it."""
    w = at(1.30, 0, -3.25, 180)
    k.box((2.36, 0.10, 0.44), w @ at(0, 0.05, 0.22), "metal", DARK, 0.006)
    for i in range(3):
        x = -0.76 + i * 0.76
        k.box((0.75, 2.05, 0.42), w @ at(x, 1.125, 0.21), "metal", "e8e4da", 0.012)
        k.box((0.68, 1.42, 0.016), w @ at(x, 0.86, 0.428), "metal", "f5f1e7", 0.008)
        k.box((0.68, 0.44, 0.016), w @ at(x, 1.85, 0.428), "metal", TEAL, 0.008)
        k.box((0.025, 0.16, 0.03), w @ at(x + 0.28, 0.95, 0.445), "metal", STEEL, 0.006)
        for j in range(5):
            k.box((0.34, 0.012, 0.006), w @ at(x, 0.26 + j * 0.035, 0.438), "plain", STEEL, 0)
        k.picture(0.15, 0.225, w @ at(x, 1.28, 0.430), (2, 1), None)
        for s in (-1, 1): # Dials.
            k.lathe([(0, 0), (0.085, 0), (0.085, 0.02), (0.072, 0.022), (0.070, 0.012), (0, 0.012)], w @ at(x + s * 0.17, 1.90, 0.436, pitch=90), "plain", DARK, 20)
            flat(k, w @ at(x + s * 0.17, 1.90, 0.4495), oval(0, 0, 0.069, 0.069, 20), "fffaf0")
            flat(k, w @ at(x + s * 0.17, 1.885, 0.4515, roll=-35 + 30 * i * s), rect(-0.004, 0, 0.004, 0.055), "d9483b")
        for j, c in enumerate(("6fe09a", "6fe09a", "ffc45a")):
            k.ball(0.016, w @ at(x - 0.10 + j * 0.10, 1.71, 0.440), "glow", c, 10)
    k.box((0.12, 0.30, 0.03), w @ at(0, 0.72, 0.45), "plain", DARK, 0.008)
    k.box((0.05, 0.26, 0.05), w @ at(0, 0.76, 0.485), "plain", "d9483b", 0.014)
    k.box((2.36, 0.06, 0.46), w @ at(0, 2.18, 0.22), "metal", DEEP, 0.010)
    hazard(k, ground(1.30, -4.05), 2.5, 0.16, 0.18)
    solid(1.30, 1.10, -3.46, 2.4, 2.2, 0.50)


def tray(k, a, b, rods):
    """A ladder of cables between two points at the same height, along X or Z."""
    a, b = Vector(a), Vector(b)
    way = (b - a).normalized()
    side = Vector((-way.z, 0, way.x))
    length, mid, yaw = (b - a).length, (a + b) / 2, 0 if abs(way.x) > 0.5 else 90
    for s in (-1, 1):
        k.box((length, 0.09, 0.022), at(*(mid + side * s * 0.22), yaw), "metal", GALVA, 0.004)
    n = int(length / 0.30)
    for i in range(n + 1):
        p = a + way * (length * (i + 0.5) / (n + 1))
        k.box((0.030, 0.018, 0.42), at(p.x, p.y - 0.025, p.z, yaw), "metal", GALVA, 0)
    for i, c in enumerate(CABLES):
        off, r = -0.165 + 0.33 * i / 7, 0.013 + 0.007 * ((i * 5) % 3)
        k.tube([a + way * (length * t) + side * (off + 0.012 * math.sin(t * length * 1.7 + i * 2)) + Vector((0, r - 0.012, 0)) for t in np.linspace(0, 1, max(4, int(length / 0.45)))], r, "plain", c, 6)
    for i in range(rods):
        p = a + way * (length * (i + 0.5) / rods)
        for s in (-1, 1):
            q = p + side * s * 0.25
            hang(k, q.x, q.y - 0.07, q.z)
        k.box((0.04, 0.03, 0.56), at(p.x, p.y - 0.06, p.z, yaw), "metal", STEEL, 0.003)


def power(k):
    """Cables and bus bars from the switchboard to the place of every rack."""
    y, trunk = 2.65, 1.30
    for z, s in ((-11.6, -1), (-8.4, 1)):
        tray(k, (-8.0, y, z), (trunk + 0.22, y, z), 5)
        out = z + s * 0.34 # The bars, with a socket for each rack.
        for i, c in enumerate(COPPER):
            k.box((8.9 + 0.09, 0.055, 0.014), (-3.50, 3.02, out + (i - 1) * 0.045), "metal", c, 0.003)
        for i in range(8):
            x = -7.25 + 0.8 * i
            k.box((0.07, 0.13, 0.20), (x - 0.40, 3.02, out), "metal", STEEL, 0.006)
            k.box((0.20, 0.20, 0.17), (x, 2.99, out), "metal", ORANGE, 0.014)
            k.box((0.09, 0.06, 0.006), (x, 3.02, out - s * 0.088), "glow", "7fe6a0", 0)
            # A cable that waits, its plug in the air.
            pipe(k, [(x + 0.05, 2.90, out), (x + 0.05, 2.70, out), (x + 0.02, 2.46, out), (x - 0.03, 2.40, out), (x - 0.06, 2.46, out)], 0.012, "plain", DARK, 6, 0.03)
            k.box((0.05, 0.075, 0.04), (x - 0.062, 2.49, out), "plain", CORAL, 0.008)
        for i in range(5):
            hang(k, -7.65 + 1.6 * i, 3.05, out)
    tray(k, (trunk, y + 0.13, -11.9), (trunk, y + 0.13, -3.62), 4)
    for i, c in enumerate(COPPER):
        x = trunk + 0.34 + i * 0.045
        pipe(k, [(x, 3.02, -11.98), (x, 3.02, -3.42), (x, 2.20, -3.42)], 0.016, "metal", c, 8, 0.1)
    for i, c in enumerate(CABLES[::-1]):
        x = trunk - 0.165 + 0.33 * i / 7
        pipe(k, [(x, y + 0.14, -3.70), (x, y + 0.14, -3.47), (x, 2.20, -3.47)], 0.014 + 0.006 * (i % 3 == 0), "plain", c, 6, 0.12)


def air(k):
    """The duct: along the back wall, and a branch over the cold aisle."""
    y, z0, turn = 4.32, -18.45, 0.55

    def duct(a, b, r):
        a, b = Vector(a), Vector(b)
        length = (b - a).length
        n = max(1, round(length / 1.15))
        rings = [(r, 0)]
        for i in range(1, 2 * n): # A flange, a seam, a flange...
            t = length * i / (2 * n)
            wide, high = (0.03, 0.025) if i % 2 == 0 else (0.012, 0.007)
            rings += [(r, t - wide), (r + high, t - wide * 0.8), (r + high, t + wide * 0.8), (r, t + wide)]
        k.lathe(rings + [(r, length)], Matrix.Translation(a) @ (b - a).to_track_quat("Y", "Z").to_matrix().to_4x4(), "metal", GALVA, 24)

    duct((-11.7, y, z0), (2.6, y, z0), 0.36)
    for x, s in ((-11.7, 1), (2.6, -1)):
        k.lathe([(0.36, 0), (0.385, 0.01), (0.385, 0.05), (0.33, 0.07), (0, 0.07)], at(x, y, z0, roll=90 * s), "metal", GALVA, 24)
    k.lathe([(0.40, 0.30), (0.40, 0.38), (0.28, 0.52)], at(0.2, y, z0, pitch=90), "metal", GALVA, 24)
    duct((0.2, y, z0 + 0.3), (0.2, y, -10.0 - turn), 0.28)
    pipe(k, [(0.2, y, -10.02 - turn), (0.2, y, -10.0), (0.18 - turn, y, -10.0)], 0.281, "metal", GALVA, 24, turn)
    duct((0.2 - turn, y, -10.0), (-7.9, y, -10.0), 0.28)
    k.lathe([(0.28, 0), (0.305, 0.01), (0.305, 0.04), (0.25, 0.06), (0, 0.06)], at(-7.9, y, -10.0, roll=90), "metal", GALVA, 24)
    for i in range(5):
        x = -1.65 - 1.4 * i
        k.lathe([(0.13, 0), (0.13, 0.36)], at(x, 3.80, -10.0), "metal", GALVA, 18)
        k.lathe([(0.25, -0.02), (0.30, -0.02), (0.30, 0.02), (0.13, 0.16)], at(x, 3.70, -10.0), "metal", WHITE, 22)
        for r in (0.24, 0.17, 0.10):
            k.lathe([(r - 0.045, 0.045), (r, -0.005), (r + 0.004, 0.0), (r - 0.040, 0.05)], at(x, 3.70, -10.0), "metal", "a9dcec", 22)
        k.lathe([(0, 0.055), (0.27, 0.055)], at(x, 3.70, -10.0), "plain", "33505c", 22)
    for x in (-9.8, -7.4, -5.0, -2.6): # Grilles over the places of the coolers.
        w = at(x, y - 0.10, z0 + 0.35, 0, 18)
        k.box((0.66, 0.26, 0.05), w, "metal", WHITE, 0.008)
        for j in range(4):
            k.box((0.58, 0.012, 0.02), w @ at(0, -0.085 + j * 0.057, 0.026, 0, 30), "plain", "7fa6b3", 0)
    for x in (-11.0, -9.2, -6.2, -3.8, -1.4, 1.6):
        k.lathe([(0.366, -0.025), (0.374, -0.025), (0.374, 0.025), (0.366, 0.025)], at(x, y, z0, roll=-90), "metal", STEEL, 24)
        for s in (-1, 1):
            hang(k, x, y, z0 + s * 0.37)
    for x, z, dx, dz in [(-0.95 - 1.75 * i, -10.0, 0, 0.29) for i in range(4)] + [(0.2, z, 0.29, 0) for z in (-17.2, -15.4, -13.6, -11.8)]:
        for s in (-1, 1):
            hang(k, x + s * dx, y, z + s * dz)
    for x in (-7.3, -4.4, -2.0): # Arrows of cold air.
        w = at(x, y, -10.0 + 0.292)
        flat(k, w, rect(0.02, -0.04, 0.30, 0.04), "3f9fc0")
        flat(k, w, [(0.02, 0.10), (-0.16, 0), (0.02, -0.10)], "3f9fc0")


def sprinklers(hall, roof):
    red, main, y = "d9483b", -8.95, 5.06
    hall.tube([(-12.25, 0.02, -18.72), (-12.25, 4.95, -18.72)], 0.055, "metal", red, 14)
    for yv in (0.75, 1.45):
        hall.rod(0.085, 0.12, (-12.25, yv, -18.72), "metal", red, 16, 0.02)
    hall.tube([(-12.25, 1.1, -18.72), (-12.05, 1.1, -18.72)], 0.03, "metal", red, 10)
    rim = [(-12.04, 1.1 + math.cos(a) * 0.12, -18.72 + math.sin(a) * 0.12) for a in np.linspace(0, math.tau, 21)]
    hall.tube(rim, 0.014, "metal", "f4c63c", 8)
    for i in (0, 5):
        hall.tube([rim[i], rim[i + 10]], 0.010, "metal", "f4c63c", 6)
    solid(-12.2, 1.2, -18.75, 0.4, 2.4, 0.5)
    pipe(roof, [(-12.25, 4.90, -18.72), (-12.25, y, -18.72), (main, y, -18.72), (main, y, 2.2)], 0.055, "metal", red, 14, 0.12)
    for z in (1.1, -2.4, -5.8, -9.1, -12.7, -16.4):
        roof.tube([(-11.9, y, z), (3.1, y, z)], 0.028, "metal", red, 10)
        roof.lathe([(0.075, -0.05), (0.075, 0.05)], at(main, y, z, roll=90), "metal", "b83a30", 12)
        for i in range(5):
            x = -11.4 + 3.5 * i
            roof.rod(0.012, 0.10, (x, y - 0.11, z), "metal", "d5b45a", 8)
            roof.rod(0.034, 0.008, (x, y - 0.115, z), "metal", "d5b45a", 12)
        for x in (-10.0, -5.4, 2.4):
            hang(roof, x, y, z, 0.005)


def lights(k):
    """High lamps with an enamel shade."""
    y = 4.55
    for x, z in LAMPS:
        k.lathe([(0.345, 0.0), (0.355, 0.0), (0.350, 0.02), (0.30, 0.13), (0.16, 0.25), (0.10, 0.30), (0.10, 0.40), (0.07, 0.43), (0, 0.43)], (x, y, z), "gloss", TEAL, 28)
        k.lathe([(0.335, 0.03), (0.335, -0.018), (0.358, -0.018), (0.358, 0.012)], (x, y, z), "gloss", ORANGE, 28)
        k.lathe([(0, 0.02), (0.336, 0.02)], (x, y, z), "plain", WHITE, 28)
        k.lathe([(0, -0.012), (0.27, -0.012), (0.30, 0.01), (0.30, 0.03)], (x, y, z), "glow", "fffbee", 28)
        hang(k, x, y + 0.42, z, 0.010)


def way_out(k, w, s=1):
    """The way out, without words: somebody running to a door."""
    k.box((0.62, 0.27, 0.06), w, "metal", TRIM, 0.012)
    k.box((0.57, 0.22, 0.012), w @ at(0, 0, 0.030), "glow", "2fa866", 0)
    for shape in (rect(0.17, -0.09, 0.25, 0.09), oval(-0.01, 0.068, 0.018, 0.018, 12),
                  [(-0.045, 0.040), (0.000, 0.045), (-0.018, -0.022), (-0.055, -0.022)],
                  [(-0.050, -0.018), (-0.022, -0.022), (0.012, -0.046), (-0.010, -0.050)], [(0.012, -0.046), (-0.010, -0.050), (0.000, -0.095), (0.020, -0.092)],
                  [(-0.055, -0.022), (-0.030, -0.018), (-0.062, -0.070), (-0.072, -0.055)], [(-0.062, -0.070), (-0.110, -0.070), (-0.110, -0.055), (-0.072, -0.055)],
                  [(-0.005, 0.044), (0.045, 0.012), (0.036, 0.000), (-0.015, 0.026)], [(-0.040, 0.040), (-0.090, 0.018), (-0.084, 0.004), (-0.035, 0.022)],
                  rect(0.06, -0.010, 0.11, 0.010), [(0.11, 0.032), (0.15, 0), (0.11, -0.032)]):
        flat(k, w @ at(0, 0, 0.0375), [(x * s, y) for x, y in shape], "ffffff", "glow")


def safety(k):
    """Extinguishers, signs, cameras and the marks of the wall units."""
    for x, z, yaw in ((RIGHT, -15.6, -90), (LEFT, -8.55, 90), (-3.6, -4.39, 180), (-3.6, -14.71, 0)):
        w, thin = at(x, 0, z, yaw), abs(x + 3.6) < 0.1
        k.box((0.17 if thin else 0.40, 0.90, 0.012), w @ at(0, 1.45 if thin else 1.62, 0.008), "plain", "d9483b" if thin else WHITE, 0.004)
        b = w @ at(0, 1.10 if thin else 1.22, 0.095)
        k.lathe([(0, 0), (0.066, 0), (0.075, 0.015), (0.075, 0.36), (0.055, 0.42), (0.024, 0.45), (0.024, 0.49), (0, 0.49)], b, "gloss", "e04a3c", 20)
        k.lathe([(0.0758, 0.16), (0.0758, 0.28)], b, "plain", WHITE, 20)
        k.box((0.03, 0.035, 0.13), b @ at(0, 0.51, 0.02), "plain", DARK, 0.006)
        k.tube([b @ Vector(p) for p in ((0.02, 0.48, 0.0), (0.085, 0.44, 0.03), (0.100, 0.28, 0.03), (0.092, 0.12, 0.03))], 0.011, "plain", DARK, 8)
        if not thin:
            for lift, size, c in ((0.016, 1.0, "e04a3c"), (0.018, 0.5, "ffd98a")):
                flat(k, w @ at(0, 1.93 - 0.05 * (1 - size), lift), [(px * size, py * size) for px, py in ((0, 0.11), (-0.09, -0.02), (-0.06, -0.10), (0.06, -0.10), (0.09, -0.02))], c)
    way_out(k, at(-3.98, 3.02, 1.70, -90), 1)
    for z in (1.45, 1.95):
        hang(k, -3.98, 3.15, z)
    way_out(k, at(0, 3.24, FRONT - 0.035, 180))
    way_out(k, at(-9.3, 3.2, -6.0))
    way_out(k, at(-9.3, 3.2, -6.07, 180), -1)
    for x in (-9.5, -9.1):
        hang(k, x, 3.33, -6.035)
    # Cameras, with ears.
    for x, z, yaw in ((LEFT + 0.16, BACK + 0.40, 40), (RIGHT - 0.16, -3.75, 215)):
        w = at(x, 3.35, z, yaw)
        k.rod(0.05, 0.03, w @ at(0, 0.24, 0), "plain", WHITE, 14)
        k.rod(0.014, 0.20, w @ at(0, 0.05, 0), "plain", WHITE, 10)
        k.box((0.05, 0.03, 0.40), w @ at(0, 0.27, -0.12), "metal", STEEL)
        c = w @ at(0, 0, 0.06, 0, 22)
        k.box((0.11, 0.11, 0.26), c, "plain", WHITE, 0.028)
        k.lathe([(0, 0), (0.042, 0), (0.042, 0.02), (0.034, 0.02), (0.030, 0.008), (0, 0.008)], c @ at(0, 0, 0.128, pitch=90), "plain", DARK, 16)
        k.ball(0.008, c @ at(0.036, 0.036, 0.132), "glow", "ff6a5a", 8)
        for s in (-1, 1):
            k.slab([(s * 0.012, 0), (s * 0.052, 0), (s * 0.044, 0.055)], 0.02, c @ at(0, 0.05, 0.05), "plain", WHITE, 0.003)
    # Where the wall units go: four marks, two hooks and the pipes that wait.
    for x, z, yaw in WALL_AC:
        w = at(x, 3.0, z, yaw)
        corners(k, w @ at(0, 0.19, 0.004), 1.16, 0.44, "2f86ad", 0.14, 0.035)
        snow(k, w @ at(0, 0.19, 0.004), 0.10, "2f86ad")
        for s in (-1, 1):
            k.box((0.05, 0.22, 0.012), w @ at(s * 0.32, 0.19, 0.006), "metal", STEEL, 0.003)
        for i, c in enumerate((COPPER[0], "e9eef0")):
            k.tube([w @ Vector((0.47 + i * 0.05, 0.10, 0.018)), w @ Vector((0.47 + i * 0.05, -1.90, 0.018))], 0.013, "metal", c, 8)
            k.ball(0.020, w @ at(0.47 + i * 0.05, 0.11, 0.018), "plain", DARK, 8)


def steel(k):
    """Columns under the ties."""
    for z in COLUMNS:
        foot = 2.6 if z > -3 else 0.0
        for s in (-1, 1):
            k.box((0.18, EAVE - foot, 0.018), (-3.6, (EAVE + foot) / 2, z + s * 0.081), "metal", TEAL, 0, cells=0.5)
        k.box((0.016, EAVE - foot, 0.150), (-3.6, (EAVE + foot) / 2, z), "metal", TEAL, 0, cells=0.5)
        k.box((0.34, 0.03, 0.34), (-3.6, EAVE - 0.015, z), "metal", DEEP, 0.004)
        if not foot:
            k.box((0.36, 0.03, 0.36), (-3.6, 0.015, z), "metal", DEEP, 0.004)
            for i in range(7): # A guard with stripes around its foot.
                k.box((0.212, 0.11, 0.212), (-3.6, 0.085 + i * 0.11, z), "plain", ["f4c63c", DARK][i % 2], 0)
            solid(-3.6, 2.5, z, 0.24, 5.0, 0.24)


def mural(k):
    """A cat over the coolers and a paw on the left wall, painted on the bricks."""
    w, s = at(-6.2, 2.95, BACK + 0.006), 0.66
    layer = lambda n: w @ at(0, 0, 0.002 * n)
    for i, c in enumerate((ORANGE, CORAL)):
        for q in (-1, 1):
            y = 0.02 - i * 0.26
            flat(k, w, rect(q * 0.5, y - 0.09, q * 3.4, y + 0.09), c)
            flat(k, w @ at(q * 3.4, y, 0.001), oval(0, 0, 0.17, 0.17, 18), c)
    flat(k, layer(2), oval(0, -0.12 * s, 1.0 * s, 0.78 * s, 40), DEEP)
    for q in (-1, 1):
        flat(k, layer(1), [(q * 0.92 * s, 0.98 * s), (q * 0.95 * s, -0.05 * s), (q * 0.18 * s, 0.55 * s)], DEEP)
        flat(k, layer(3), [(q * 0.80 * s, 0.76 * s), (q * 0.82 * s, 0.42 * s), (q * 0.46 * s, 0.56 * s)], CORAL)
        flat(k, layer(3), oval(q * 0.40 * s, -0.06 * s, 0.13 * s, 0.20 * s, 20), "ffd56a")
        flat(k, layer(4), oval(q * 0.40 * s, -0.06 * s, 0.045 * s, 0.17 * s, 14), DARK)
        for j in (-1, 1):
            flat(k, layer(3) @ at(q * 0.70 * s, (-0.38 + j * 0.06) * s, 0, roll=j * q * 9), rect(-0.18 * s, -0.012, 0.18 * s, 0.012), TRIM)
        arc = [[(q * 0.10 * s + math.cos(a) * r * s, -0.40 * s + math.sin(a) * r * 0.9 * s) for a in np.linspace(math.pi, math.tau, 9)] for r in (0.10, 0.07)]
        for i in range(8):
            flat(k, layer(3), [arc[0][i], arc[0][i + 1], arc[1][i + 1], arc[1][i]], TRIM)
    flat(k, layer(3), [(-0.08 * s, -0.27 * s), (0.08 * s, -0.27 * s), (0, -0.37 * s)], CORAL)
    paw(k, at(LEFT + 0.006, 2.05, -12.40, 90), 0.75, "f3b98a")


# Above

def roof(k):
    """Saw teeth: each one climbs towards +X and ends in a row of panes that light the hall."""
    deep, mid = FRONT - BACK, (FRONT + BACK) / 2
    lean = math.degrees(math.atan2(RISE, TEETH[1] - TEETH[0]))
    raw(k, "plaster", [([(LEFT, EAVE, FRONT - 0.5 * i), (LEFT, EAVE, FRONT - 0.5 * (i + 1)), (LEFT, roof_y(LEFT), FRONT - 0.5 * (i + 1)), (LEFT, roof_y(LEFT), FRONT - 0.5 * i)], "f3e3c4", 1.0) for i in range(44)], axes=(2, 1))
    k.box((0.14, 0.12, deep), (LEFT + 0.07, EAVE, mid), "metal", DEEP, 0)
    for z, s in ((BACK, 1), (FRONT, -1)):
        k.box((RIGHT - LEFT, 0.12, 0.14), ((LEFT + RIGHT) / 2, EAVE - 0.01, z + s * 0.07), "metal", DEEP, 0)
    for x0, border in zip(TEETH, TEETH[1:]):
        x0, x1 = max(x0, LEFT), min(border - 0.12, RIGHT)
        y = lambda x, a=tooth(x1)[0]: FOOT + RISE * (x - a) / (TEETH[1] - TEETH[0])
        n, m = 11, 58
        cut = [x0 + (x1 - x0) * i / n for i in range(n + 1)]
        # What the front and the back walls have under each slope.
        for z in (BACK, FRONT):
            faces = []
            for a, b in zip(cut, cut[1:]):
                rows = max(1, round((y(b) - EAVE) / 0.45))
                for i in range(rows):
                    q = [(a, EAVE + (y(a) - EAVE) * i / rows, z), (b, EAVE + (y(b) - EAVE) * i / rows, z), (b, EAVE + (y(b) - EAVE) * (i + 1) / rows, z), (a, EAVE + (y(a) - EAVE) * (i + 1) / rows, z)]
                    faces.append((q if z == BACK else q[::-1], "f3e3c4", 1.0))
            raw(k, "plaster", faces)
        # The slope, of pale boards, with its rafters and purlins.
        faces = []
        for a, b in zip(cut, cut[1:]):
            for j in range(m):
                za, zb = BACK + deep * j / m, BACK + deep * (j + 1) / m
                faces.append(([(a, y(a), za), (b, y(b), za), (b, y(b), zb), (a, y(a), zb)], "f2dcb2", 1.0))
        raw(k, "wood", faces, axes=(2, 0))
        a, b = x0 + 0.25, x1 - 0.10
        for j in range(13):
            z = BACK + 0.06 + (deep - 0.12) * j / 12
            k.box(((b - a) / math.cos(math.radians(lean)), 0.13, 0.07), at((a + b) / 2, y((a + b) / 2) - 0.085, z, 0, 0, lean), "metal", "7fb3bd", 0.004)
        for t in (0.25, 0.5, 0.75):
            x = x0 + (x1 - x0) * t
            k.box((0.07, 0.045, deep), at(x, y(x) - 0.035, mid, 0, 0, lean), "metal", "a9ccd2", 0)
        # The panes, and the truss that carries them: the whole height of the glass.
        low, top = FOOT + 0.05, y(x1) - 0.10
        for i, c in enumerate(("f8fdff", "e9f6fc", "d8eefa", "c8e7f8")):
            ya, yb = low + (top - low) * i / 4, low + (top - low) * (i + 1) / 4
            raw(k, "sky", [([(x1, ya, BACK), (x1, ya, FRONT), (x1, yb, FRONT), (x1, yb, BACK)], c, 1.0)])
        for j in range(23):
            k.box((0.05, top - low, 0.04), (x1 - 0.025, (low + top) / 2, BACK + deep * j / 22), "metal", TRIM, 0)
        for t in (1 / 3, 2 / 3):
            k.box((0.04, 0.03, deep), (x1 - 0.02, low + (top - low) * t, mid), "metal", TRIM, 0)
        wide = 0.24 if border != TEETH[-1] else 0.12
        k.box((wide, 0.11, deep), (min(border + 0.02 - 0.12, x1 - 0.06), EAVE + 0.01, mid), "metal", TEAL, 0.006)
        k.box((0.10, 0.10, deep), (x1 - 0.06, top + 0.01, mid), "metal", TEAL, 0.006)
        if border == TEETH[-1]:
            continue
        n = 12
        for i in range(n):
            za, zb = BACK + deep * i / n, BACK + deep * (i + 1) / n
            ya, yb = (low, top) if i % 2 == 0 else (top, low)
            k.box((math.hypot(zb - za, top - low), 0.05, 0.05), at(x1 - 0.085, (low + top) / 2, (za + zb) / 2, -90) @ at(0, 0, 0, roll=math.degrees(math.atan2(yb - ya, zb - za))), "metal", TEAL, 0)
    # Ties from wall to wall, each tooth with a post and two struts.
    for z in FRAMES:
        k.box((RIGHT - LEFT, 0.065, 0.13), ((LEFT + RIGHT) / 2, EAVE + 0.0325, z), "metal", TEAL, 0.006)
        for a, b in zip(TEETH, TEETH[1:]):
            for t in (0.36, 0.68):
                x = a + (b - a) * t
                k.box((0.055, roof_y(x) - EAVE - 0.10, 0.055), (x, (EAVE + roof_y(x)) / 2, z), "metal", TEAL, 0)
            p, q = (a + (b - a) * 0.36, EAVE + 0.05), (a + (b - a) * 0.68, roof_y(a + (b - a) * 0.68) - 0.09)
            k.box((math.hypot(q[0] - p[0], q[1] - p[1]), 0.045, 0.045), at((p[0] + q[0]) / 2, (p[1] + q[1]) / 2, z, 0, 0, math.degrees(math.atan2(q[1] - p[1], q[0] - p[0]))), "metal", TEAL, 0)
    # Joists over the work zone: its lamps and the rails of the door hang from them.
    for z in (-1.45, -0.15, 0.1):
        k.box((3.4, 0.06, 0.07), (0, EAVE + 0.03, z), "metal", "7fb3bd", 0.006)
    for x in (-1.6, 1.6):
        k.box((0.08, 0.09, FRONT + 4.3), (x, EAVE + 0.11, (FRONT - 4.3) / 2), "metal", "7fb3bd", 0.006)


# Shading and export

def shade(kits, reaches):
    """Soft shadows from everything that is near, whichever mesh it belongs to."""
    points, faces = [], []
    for k in kits:
        k.bm.normal_update()
        k.bm.verts.index_update()
        k.bm.faces.index_update()
        printed, base = {i for a, b in k.printed for i in range(a, b)}, len(points)
        points += [v.co.copy() for v in k.bm.verts]
        faces += [[v.index + base for v in f.verts] for f in k.bm.faces if f.index not in printed and k.mats[f.material_index] not in ("glow", "glass", "sky")]
    cast = BVHTree.FromPolygons(points, faces).ray_cast
    many, golden = 26, math.pi * (3 - math.sqrt(5))
    rays = [Vector((math.cos(i * golden) * math.sqrt((i + 0.5) / many), math.sin(i * golden) * math.sqrt((i + 0.5) / many), math.sqrt(1 - (i + 0.5) / many))) for i in range(many)]
    for k, reach in zip(kits, reaches):
        known, frames, wide = {}, {}, painted.get(k.name, ())
        for i, f in enumerate(k.bm.faces):
            if k.mats[f.material_index] in ("glow", "glass", "sky"):
                continue
            n, middle = f.normal, f.calc_center_median()
            turn = (round(n.x, 1), round(n.y, 1), round(n.z, 1))
            if turn not in frames:
                q = Vector(turn).to_track_quat("Z", "Y")
                frames[turn] = [q @ r for r in rays]
            for loop in f.loops:
                p = loop.vert.co
                key = (round(p.x, 2), round(p.y, 2), round(p.z, 2), turn)
                a = known.get(key)
                if a is None:
                    start, shut = p.lerp(middle, 0.06) + n * 0.005, 0.0
                    for r in frames[turn]:
                        d = cast(start, r, reach)[3]
                        if d is not None:
                            shut += 1 - (d / reach) ** 0.7
                    a = known[key] = max(0.0, 1 - shut / many) ** 1.15
                if i in wide:
                    a = max(a, 0.62)
                c = loop[k.color]
                loop[k.color] = (c[0] * (0.30 + 0.70 * a), c[1] * (0.25 + 0.75 * a), c[2] * (0.27 + 0.73 * a), 1)


def save(kits, path):
    turn = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    total = 0
    for k in kits:
        k.bm.transform(turn)
        k.bm.normal_update()
        mesh = bpy.data.meshes.new(k.name)
        k.bm.to_mesh(mesh)
        for m in k.mats:
            mesh.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
        mesh.set_sharp_from_angle(angle=math.radians(38))
        mesh.color_attributes.active_color_name = mesh.color_attributes.default_color_name = "Color"
        o = bpy.data.objects.new(k.name, mesh)
        bpy.context.scene.collection.objects.link(o)
        bpy.context.view_layer.objects.active = o
        o.modifiers.new("Normals", "WEIGHTED_NORMAL").keep_sharp = True
        bpy.ops.object.modifier_apply(modifier="Normals")
        mesh.calc_loop_triangles()
        total += len(mesh.loop_triangles)
        print("MESH %s: %d triangles, %s" % (k.name, len(mesh.loop_triangles), k.mats))
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True, export_image_format="NONE", export_animations=False, export_apply=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    print("SAVED %s: %d triangles, %d KB" % (path.name, total, path.stat().st_size // 1024))


def crowded(kits, furniture):
    """What is, under 2.2 m, inside the places that have to be free. `furniture`: the faces of Work that the garage already has."""
    areas = {"racks": (-8.55, -13.1, -0.35, -6.9), "opening": (-3.95, 0.48, -3.25, 2.90), "arrivals": (-8.3, -2.9, -4.1, 0.6), "aisle": (-7.75, -11.2, -1.15, -8.8), "generator": (0.2, -17.4, 3.0, -15.8)}
    areas.update({"crac %d" % i: (x - 0.65, z - 0.50, x + 0.65, z + 1.2) for i, (x, z) in enumerate(CRAC)})
    areas.update({"battery %d" % i: (x - 0.45, z - 0.6, x + 1.2, z + 0.6) for i, (x, z) in enumerate(BATTERY)})
    path, found = [(0, 3.1), (-2.9, 1.7), (-9.3, 1.7), (-9.3, -10), (-1, -10)], {}

    def test(x0, z0, x1, z1, what):
        spot = (round(x0, 2), round(z0, 2), round(x1, 2), round(z1, 2))
        for name, (a, b, c, d) in areas.items():
            if x1 > a and x0 < c and z1 > b and z0 < d:
                found.setdefault((name, what), spot)
        for (ax, az), (bx, bz) in zip(path, path[1:]):
            for i in range(41):
                x, z = ax + (bx - ax) * i / 40, az + (bz - az) * i / 40
                if z < 2.9 and math.hypot(max(x0 - x, 0, x - x1), max(z0 - z, 0, z - z1)) < 0.70:
                    found.setdefault(("path", what), spot)

    for k in kits:
        for i, f in enumerate(k.bm.faces):
            ys = [v.co.y for v in f.verts]
            if (k.name == "Work" and i in furniture) or max(ys) < 0.02 or min(ys) > 2.2:
                continue
            xs, zs = [v.co.x for v in f.verts], [v.co.z for v in f.verts]
            test(min(xs), min(zs), max(xs), max(zs), k.name + " " + k.mats[f.material_index])
    for i, s in enumerate(solids):
        if s["y"] - s["h"] / 2 < 2.2:
            test(s["x"] - s["w"] / 2, s["z"] - s["d"] / 2, s["x"] + s["w"] / 2, s["z"] + s["d"] / 2, "solid %d" % i)
    return found


def poking(kits):
    """Vertices less than 0.12 m under the roof of the outside, or less than 0.1 m from its panes."""
    out = []
    for k in kits:
        for v in k.bm.verts:
            x, y, z = v.co
            if y < 5.2:
                continue
            a, b = tooth(x) if TEETH[0] <= x < TEETH[-1] else (x, x)
            if a == b or y >= 5.28 + RISE * (x - a) / (b - a) or (x > b - 0.1 and y >= 5.28) or not -19.1 <= z <= 3.1:
                out.append((k.name, round(x, 3), round(y, 3), round(z, 3)))
    return out


if __name__ == "__main__":
    work, hall, top = Kit("Work"), Kit("Hall"), Kit("Roof")
    walls(work, hall)
    doorway(work)
    floor(work, hall)
    partitions(work, hall)
    first = len(work.bm.faces)
    station(work)
    furniture = range(first, len(work.bm.faces))
    comforts(work)
    docks(hall)
    storage(hall)
    jack(hall, -11.62, -6.35)
    steps(hall, 2.75, -5.0, 20)
    switchboard(hall)
    power(hall)
    safety(hall)
    steel(hall)
    mural(hall)
    sprinklers(hall, top)
    air(top)
    lights(top)
    roof(top)
    for key, value in crowded((work, hall, top), furniture).items():
        print("IN THE WAY", key, value)
    out = poking((work, hall, top))
    print("THROUGH THE ROOF", len(out), out[:12])
    shade((work, hall, top), (0.75, 1.5, 1.5))
    save((work, hall, top), g.OUT / "warehouse.glb")
    DATA.write_text(json.dumps({"solids": solids}, indent="\t") + "\n", encoding="utf-8")
    print("SOLIDS", len(solids))
