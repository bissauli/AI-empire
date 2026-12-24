"""Builds the garage: the room with its furniture, the sectional door and the main switch's lever.

blender -b --factory-startup --python tools/blender/build_garage.py

Everything is written in the game's own coordinates (metres, Y up, the bench at -Z) and turned at the end.
The colours are per vertex and carry the soft shadows of the corners; paint_garage.py makes the grey detail they tint.
"""
import math
import random
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

OUT = Path(__file__).resolve().parents[2] / "assets/models/garage"
TILE = {"concrete": 2.0, "plaster": 2.0, "wood": 1.0, "metal": 1.0, "fabric": 0.5, "pegs": 0.5}
CREAM, TEAL, DEEP, ORANGE, CORAL = "efe2ca", "4f8c98", "2c5866", "f0a24a", "e8765a"
STEEL, DARK, WHITE, OAK, PINE, WALNUT = "5a6570", "2b3138", "f4f1ea", "c99a62", "e0b981", "8a5f3f"
PANES = (-1.15, -0.05) # The middle of each window along the right wall.
LOW, HIGH = 1.64, 2.40 # Their sill and their top.
SUN = Vector((-0.45, 0.80, -0.55)).normalized()
random.seed(4)


def tone(code, gain=1.0):
    c = [int(code[i:i + 2], 16) / 255 * gain for i in (0, 2, 4)]
    # Halfway to the display's curve: the game's tone mapping darkens the middle tones.
    return [x ** 1.45 for x in c]


def at(x, y, z, yaw=0.0, pitch=0.0, roll=0.0):
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(yaw), 4, "Y") @ Matrix.Rotation(math.radians(pitch), 4, "X") @ Matrix.Rotation(math.radians(roll), 4, "Z")


class Kit:
    """Collects pieces into one mesh with a surface per material."""

    def __init__(self, name):
        self.name, self.bm, self.mats = name, bmesh.new(), []
        self.printed = []  # Ranges of faces that lie on a surface and cast no shadow on it.
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.color = self.bm.loops.layers.float_color.new("Color")

    def add(self, piece, mat, code, where=None, grain=None, region=None):
        """`piece`: a bmesh in its own space. `grain`: axis the texture's U follows. `region`: cell of the atlas."""
        if mat not in self.mats:
            self.mats.append(mat)
        slot, tint, where = self.mats.index(mat), tone(code) + [1.0], where or Matrix()
        piece.normal_update()
        spans = [max(v.co[i] for v in piece.verts) - min(v.co[i] for v in piece.verts) for i in range(3)]
        low = [min(v.co[i] for v in piece.verts) for i in range(3)]
        shift = (random.random(), random.random()) if mat in ("wood", "metal", "fabric") else (0, 0)
        verts = {v: self.bm.verts.new(where @ v.co) for v in piece.verts}
        for f in piece.faces:
            try:
                new = self.bm.faces.new([verts[v] for v in f.verts])
            except ValueError:
                continue
            new.material_index, new.smooth = slot, True
            n = [abs(x) for x in f.normal]
            axis = n.index(max(n))
            across = [i for i in range(3) if i != axis]
            if region is not None:
                u, v = (0, 1) if axis == 2 else (2, 1) if axis == 0 else (0, 2)
            elif grain is not None and grain in across:
                u, v = grain, [i for i in across if i != grain][0]
            else:
                u, v = (0, 1) if axis == 2 else (2, 1) if axis == 0 else (0, 2)
            for old, loop in zip(f.loops, new.loops):
                p = old.vert.co
                if region is not None:
                    a, b = (p[u] - low[u]) / max(spans[u], 1e-6), (p[v] - low[v]) / max(spans[v], 1e-6)
                    if f.normal[axis] < 0:
                        a = 1 - a
                    if axis == 1:
                        b = 1 - b
                    x0, y0, x1, y1 = region
                    loop[self.uv].uv = (x0 + (x1 - x0) * a, y0 + (y1 - y0) * b)
                else:
                    t = TILE.get(mat, 1.0)
                    loop[self.uv].uv = (p[u] / t + shift[0], p[v] / t + shift[1])
                loop[self.color] = tint
        piece.free()

    # Shapes
    def box(self, size, where, mat, code, bevel=0.004, grain=None, cells=0.0, region=None):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal((*size, 1)))
        if cells:
            for axis in range(3):
                n = int(size[axis] / cells)
                for i in range(1, n):
                    p = Vector((0, 0, 0))
                    p[axis] = (i / n - 0.5) * size[axis]
                    no = Vector((0, 0, 0))
                    no[axis] = 1
                    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=p, plane_no=no)
        elif bevel:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(bevel, min(size) * 0.45), segments=2, profile=0.6, affect="EDGES")
        if grain is None and mat == "wood":
            grain = list(size).index(max(size))
        self.add(bm, mat, code, where if isinstance(where, Matrix) else at(*where), grain, region)

    def lathe(self, profile, where, mat, code, seg=20):
        """`profile`: [(radius, height), ...] from the bottom up, turned about Y."""
        bm = bmesh.new()
        rings = []
        for r, y in profile:
            rings.append([bm.verts.new((0, y, 0))] if r < 1e-5 else [bm.verts.new((math.cos(i / seg * math.tau) * r, y, -math.sin(i / seg * math.tau) * r)) for i in range(seg)])
        for a, b in zip(rings, rings[1:]):
            for i in range(seg):
                j = (i + 1) % seg
                f = [a[0], b[j], b[i]] if len(a) == 1 else [a[i], a[j], b[0]] if len(b) == 1 else [a[i], a[j], b[j], b[i]]
                bm.faces.new(f)
        self.add(bm, mat, code, where if isinstance(where, Matrix) else at(*where))

    def rod(self, r, h, where, mat, code, seg=16, edge=0.003):
        e = min(edge, r * 0.5, h * 0.3)
        self.lathe([(0, 0), (r - e, 0), (r, e), (r, h - e), (r - e, h), (0, h)], where, mat, code, seg)

    def ball(self, r, where, mat, code, seg=16, squash=1.0):
        n = seg // 2
        self.lathe([(math.sin(i / n * math.pi) * r if 0 < i < n else 0, -math.cos(i / n * math.pi) * r * squash) for i in range(n + 1)], where, mat, code, seg)

    def tube(self, points, r, mat, code, seg=8):
        bm = bmesh.new()
        points = [Vector(p) for p in points]
        rings, side = [], None
        for i, p in enumerate(points):
            way = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
            side = way.orthogonal() if side is None else (side - way * side.dot(way))
            side.normalize()
            up = way.cross(side)
            rings.append([bm.verts.new(p + (side * math.cos(k / seg * math.tau) + up * math.sin(k / seg * math.tau)) * r) for k in range(seg)])
        for a, b in zip(rings, rings[1:]):
            for k in range(seg):
                bm.faces.new([a[k], a[(k + 1) % seg], b[(k + 1) % seg], b[k]])
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
        self.add(bm, mat, code)

    def slab(self, outline, depth, where, mat, code, bevel=0.0):
        """A flat shape in XY, `depth` thick towards +Z."""
        bm = bmesh.new()
        face = bm.faces.new([bm.verts.new((x, y, 0)) for x, y in outline])
        face.normal_update()
        if face.normal.z > 0:
            face.normal_flip()
        out = bmesh.ops.extrude_face_region(bm, geom=[face])
        for v in out["geom"]:
            if isinstance(v, bmesh.types.BMVert):
                v.co.z += depth
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        if bevel:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES")
        self.add(bm, mat, code, where)

    def picture(self, w, h, where, cell, frame="8a5f3f"):
        """A framed cell of the atlas, facing the +Z of `where`."""
        x, y = cell
        e = 0.002
        region = (x / 4 + e, 1 - (y + 1) / 2 + e, (x + 1) / 4 - e, 1 - y / 2 - e)
        self.box((w, h, 0.004), where @ at(0, 0, 0.008), "art", "ffffff", 0, region=region)
        if frame:
            for s in (-1, 1):
                self.box((0.022, h + 0.044, 0.022), where @ at(s * (w / 2 + 0.011), 0, 0.011), "wood", frame)
                self.box((w, 0.022, 0.022), where @ at(0, s * (h / 2 + 0.011), 0.011), "wood", frame)


# The room

def shell(k):
    k.box((7.2, 0.2, 6.2), (0, -0.1, 0), "concrete", "b9aea0", cells=0.16)
    k.box((7.2, 0.2, 6.2), (0, 3.1, 0), "wood", "c9b08c", cells=0.24, grain=0)
    for i in range(6):
        k.box((7.0, 0.14, 0.07), (0, 2.93, -2.5 + i), "wood", "a98558", 0.006)
    door = 1.4
    walls = [((7.2, 0.2), (0, -3.1), 0), ((0.2, 6.2), (-3.6, 0), 1), ((0.2, 6.2), (3.6, 0), 2)]
    for size, (x, z), side in walls:
        if side == 2:
            for y0, y1, z0, z1 in ((1.0, LOW, -3.1, 3.1), (HIGH, 3.0, -3.1, 3.1), (LOW, HIGH, -3.1, PANES[0] - 0.44), (LOW, HIGH, PANES[0] + 0.44, PANES[1] - 0.44), (LOW, HIGH, PANES[1] + 0.44, 3.1)):
                k.box((0.2, y1 - y0, z1 - z0), (x, (y0 + y1) / 2, (z0 + z1) / 2), "plaster", CREAM, cells=0.17)
        else:
            k.box((size[0], 2.0, size[1]), (x, 2.0, z), "plaster", CREAM, cells=0.17)
        k.box((size[0], 1.0, size[1]), (x, 0.5, z), "plaster", TEAL, cells=0.15)
    for s in (-1, 1):
        k.box((2.2, 2.0, 0.2), (2.5 * s, 2.0, 3.1), "plaster", CREAM, cells=0.17)
        k.box((2.2, 1.0, 0.2), (2.5 * s, 0.5, 3.1), "plaster", TEAL, cells=0.15)
    k.box((2.8, 0.6, 0.2), (0, 2.7, 3.1), "plaster", CREAM, cells=0.17)

    # Wainscot: battens, a rail with an orange stripe and a skirting board. `free`: spans along the wall.
    def dress(a, b, wall):
        length, mid = b - a, (a + b) / 2
        place = {"back": lambda t, y, d: at(t, y, -3.0 + d), "front": lambda t, y, d: at(t, y, 3.0 - d, 180), "left": lambda t, y, d: at(-3.5 + d, y, t, 90), "right": lambda t, y, d: at(3.5 - d, y, t, -90)}[wall]
        k.box((length, 0.10, 0.022), place(mid, 0.05, 0.011), "plain", "f6f0e2", 0.005)
        k.box((length, 0.050, 0.036), place(mid, 1.0, 0.018), "plain", "f6f0e2", 0.008)
        k.box((length, 0.022, 0.008), place(mid, 1.055, 0.004), "plain", ORANGE, 0)
        n = max(1, round(length / 0.42))
        for i in range(n + 1):
            k.box((0.045, 0.88, 0.014), place(a + 0.0225 + (length - 0.045) * i / n, 0.54, 0.007), "plaster", "457f8b", 0.004)
        k.box((length, 0.07, 0.03), place(mid, 2.965, 0.015), "plain", "f6f0e2", 0.006)

    dress(-3.5, 3.5, "back")
    dress(-3.0, 3.0, "left")
    dress(-3.0, 3.0, "right")
    dress(-3.5, -door - 0.09, "front")
    dress(door + 0.09, 3.5, "front")
    # The door's frame.
    for s in (-1, 1):
        k.box((0.09, 2.44, 0.24), (s * (door + 0.045), 1.22, 3.1), "plain", "f6f0e2", 0.006)
    k.box((2.98, 0.09, 0.24), (0, 2.440, 3.1), "plain", "f6f0e2", 0.006)
    # Rails, spring shaft and opener.
    for s in (-1, 1):
        x = s * (door + 0.055)
        track = [(x, 0.05, 2.945), (x, 2.42, 2.945)] + [(x, 2.42 + 0.30 * math.sin(a), 2.645 + 0.30 * math.cos(a)) for a in np.linspace(0.2, math.pi / 2, 7)] + [(x, 2.72, 0.12)]
        k.tube(track, 0.014, "metal", "aeb6bd")
        for z in (0.2, 1.5):
            k.box((0.02, 0.26, 0.03), (x, 2.86, z), "metal", STEEL)
    k.tube([(-1.5, 2.86, 2.90), (1.5, 2.86, 2.90)], 0.013, "metal", STEEL)
    k.lathe([(0.030, -0.75), (0.034, -0.74), (0.034, 0.74), (0.030, 0.75)], at(0, 2.86, 2.90, roll=90), "metal", DARK)
    k.box((0.17, 0.27, 0.05), (1.75, 1.30, 2.978, 180), "metal", ORANGE, 0.012)
    for y, c in ((1.36, "3fae72"), (1.24, "d9483b")):
        k.rod(0.028, 0.022, at(1.75, y, 2.955, pitch=-90), "metal", c)
    k.tube([(1.75, 1.43, 2.985), (1.75, 2.86, 2.985)], 0.010, "metal", "aeb6bd")


def windows(k):
    """Two panes high over the computer."""
    for z in PANES:
        w = at(3.5, 2.02, z, -90)
        for s in (-1, 1):
            k.box((0.07, 0.90, 0.05), w @ at(s * 0.475, 0, 0.025), "plain", "f6f0e2", 0.008)
            k.box((0.88, 0.07, 0.05), w @ at(0, s * 0.415, 0.025), "plain", "f6f0e2", 0.008)
            k.box((0.02, 0.76, 0.20), w @ at(s * 0.432, 0, -0.10), "plain", "f6f0e2", 0.004)
            k.box((0.88, 0.02, 0.20), w @ at(0, s * 0.372, -0.10), "plain", "f6f0e2", 0.004)
        k.box((0.035, 0.76, 0.03), w @ at(0, 0, -0.09), "plain", "f6f0e2", 0.005)
        k.box((0.88, 0.035, 0.03), w @ at(0, 0.06, -0.09), "plain", "f6f0e2", 0.005)
        k.box((1.10, 0.035, 0.11), w @ at(0, -0.465, 0.055), "plain", "f6f0e2", 0.008)
    plant(k, 3.42, 1.572, -0.35, 0.55)
    k.ball(0.028, (3.42, 1.60, 0.24), "plain", CORAL)


def plant(k, x, y, z, size=1.0):
    k.lathe([(0, 0), (0.070 * size, 0), (0.095 * size, 0.15 * size), (0.104 * size, 0.15 * size), (0.104 * size, 0.18 * size), (0.086 * size, 0.18 * size), (0.080 * size, 0.155 * size), (0, 0.155 * size)], (x, y, z), "plain", CORAL)
    for i in range(int(13 + 6 * size)):
        a, lean, length = i * 2.4, 0.25 + 0.75 * random.random(), (0.24 + 0.20 * random.random()) * size
        bm = bmesh.new()
        n = 6
        rows = []
        for j in range(n + 1):
            t = j / n
            r = length * (t * lean * 0.9)
            h = length * (t * (1.25 - lean * 0.5) - 0.55 * lean * t * t)
            half = 0.036 * size * math.sin(math.pi * min(1, 0.10 + 0.90 * t)) ** 0.8
            rows.append([bm.verts.new((s * half, h - 0.012 * size * (abs(s) < 1) * math.sin(math.pi * t), r)) for s in (-1, 0, 1)])
        for p, q in zip(rows, rows[1:]):
            for m in range(2):
                bm.faces.new([p[m], p[m + 1], q[m + 1], q[m]])
        back = [bm.faces.new([bm.verts.new(v.co - Vector((0, 0.0012, 0))) for v in reversed(f.verts)]) for f in bm.faces[:]]
        k.add(bm, "plain", random.choice(["4f9a5a", "64ae62", "3f8556"]), at(x, y + 0.155 * size, z, math.degrees(a)))


def lamps(k):
    for z in (-1.45, -0.15):
        k.box((1.56, 0.05, 0.20), (0, 2.66, z), "metal", WHITE, 0.012)
        k.box((1.46, 0.02, 0.13), (0, 2.632, z), "glow", "fff3da", 0.006)
        for x in (-0.6, 0.6):
            k.tube([(x, 2.68, z), (x, 2.99, z)], 0.004, "metal", STEEL, 6)
    # A string of bulbs over the bench and along the shelf.
    line = [(-3.42 + 6.84 * i / 60, 2.62 - 0.10 * abs(math.sin(i / 60 * math.pi * 5)), -2.955) for i in range(61)]
    k.tube(line, 0.0045, "plain", DARK, 5)
    for i in range(2, 60, 4):
        x, y, z = line[i]
        k.rod(0.010, 0.024, (x, y - 0.026, z), "plain", DARK, 8)
        k.ball(0.021, (x, y - 0.044, z), "glow", ["ffd98a", "ffb38a", "fff0c8"][i // 4 % 3], 10)


# Furniture

def table(k, x, z, w, d, drawers=0):
    top = 0.8
    k.box((w, 0.045, d), (x, top - 0.0225, z), "wood", OAK, 0.008)
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.box((0.055, top - 0.045, 0.055), (x + sx * (w / 2 - 0.06), (top - 0.045) / 2, z + sz * (d / 2 - 0.06)), "metal", DEEP, 0.006)
            k.rod(0.034, 0.012, (x + sx * (w / 2 - 0.06), 0, z + sz * (d / 2 - 0.06)), "metal", DARK)
    for sz in (-1, 1):
        k.box((w - 0.16, 0.07, 0.025), (x, top - 0.085, z + sz * (d / 2 - 0.06)), "metal", DEEP)
    for sx in (-1, 1):
        k.box((0.025, 0.07, d - 0.16), (x + sx * (w / 2 - 0.06), top - 0.085, z), "metal", DEEP)
    k.box((w - 0.10, 0.028, d - 0.10), (x, 0.19, z), "wood", PINE, 0.005)


def crate(k, where, size, code):
    w, h, d = size
    k.box((w, 0.012, d), where @ at(0, 0.006, 0), "plain", code)
    for s in (-1, 1):
        k.box((0.012, h, d), where @ at(s * (w / 2 - 0.006), h / 2, 0), "plain", code)
        k.box((w, h, 0.012), where @ at(0, h / 2, s * (d / 2 - 0.006)), "plain", code)
        k.box((0.022, 0.016, d + 0.012), where @ at(s * (w / 2), h - 0.008, 0), "plain", code)
        k.box((w + 0.03, 0.016, 0.022), where @ at(0, h - 0.008, s * d / 2), "plain", code)
    k.box((w * 0.42, h * 0.34, 0.004), where @ at(0, h * 0.45, d / 2 + 0.002), "plain", WHITE, 0.001)


def carton(k, where, size, open_=False):
    w, h, d = size
    k.box((w, h, d), where @ at(0, h / 2, 0), "plain", "c99c68", 0.004)
    k.box((0.05, 0.002, d + 0.002), where @ at(0, h + 0.0005, 0), "plain", "e5cf9d", 0)
    k.box((0.05, h * 0.3, 0.002), where @ at(0, h * 0.85, d / 2 + 0.001), "plain", "e5cf9d", 0)


def bench(k):
    table(k, 0, -2.4, 2.0, 0.9)
    k.box((1.88, 0.01, 0.82), (0, 0.7955, -2.38), "fabric", "44707c", 0.004)
    # A vice, a tray of screws and what is stored underneath.
    crate(k, at(-0.62, 0.204, -2.36, 6), (0.40, 0.20, 0.30), CORAL)
    crate(k, at(-0.12, 0.204, -2.40, -4), (0.40, 0.20, 0.30), ORANGE)
    carton(k, at(0.46, 0.204, -2.38, 9), (0.42, 0.28, 0.34))
    k.tube([(0.98, 0.62, -1.985), (1.02, 0.60, -1.985), (1.02, 0.56, -1.985), (0.98, 0.55, -1.985)], 0.005, "metal", STEEL)
    # The board with the tools.
    w = at(0.03, 1.64, -2.985)
    k.box((1.72, 0.80, 0.016), w @ at(0, 0, 0.008), "pegs", "d9b27c", 0)
    for s in (-1, 1):
        k.box((0.03, 0.86, 0.03), w @ at(s * 0.875, 0, 0.015), "wood", WALNUT)
        k.box((1.72, 0.03, 0.03), w @ at(0, s * 0.415, 0.015), "wood", WALNUT)
    tools(k, w)


def tools(k, w):
    z = 0.030
    # Screwdrivers.
    for i, (c, n) in enumerate([(CORAL, 0.13), (ORANGE, 0.11), ("4fa9b8", 0.15), ("6a5fa8", 0.09)]):
        x = -0.74 + i * 0.075
        k.lathe([(0, 0), (0.013, 0.003), (0.016, 0.03), (0.012, 0.075), (0.014, 0.095), (0.008, 0.105), (0, 0.105)], w @ at(x, 0.20, z, roll=180) @ at(0, 0, 0), "plain", c, 10)
        k.rod(0.004, n, w @ at(x, 0.20 - 0.105, z, roll=180), "metal", "c9d0d6", 8)
        k.rod(0.004, 0.03, w @ at(x + 0.02, 0.15, 0.012, pitch=90), "metal", STEEL, 6)
    # Spanners.
    for i, n in enumerate([0.24, 0.20, 0.165]):
        x, r = -0.36 + i * 0.075, 0.021 - i * 0.002
        k.slab([(-0.008, -n / 2), (0.008, -n / 2), (0.007, n / 2 - r * 0.8), (-0.007, n / 2 - r * 0.8)], 0.006, w @ at(x, 0.10, z), "metal", "b8c1c8", 0.001)
        k.slab([(r * math.cos(a) * (0.42 if j in (3, 4, 5) else 1), n / 2 + r * math.sin(a) * (0.1 if j in (3, 4, 5) else 1)) for j, a in enumerate(np.linspace(0, math.tau, 16, endpoint=False))], 0.007, w @ at(x, 0.10, z), "metal", "b8c1c8")
        k.lathe([(r * 0.5, 0), (r, 0), (r, 0.007), (r * 0.5, 0.007), (r * 0.5, 0)], w @ at(x, 0.10 - n / 2, z, pitch=90), "metal", "b8c1c8", 14)
    # Pliers and cutters.
    for x, c in ((-0.06, "4fa9b8"), (0.07, CORAL)):
        for s in (-1, 1):
            k.tube([w @ Vector((x + s * p, y, z)) for p, y in ((0.004, 0.10), (0.018, 0.07), (0.028, 0.02), (0.024, -0.05))], 0.008, "plain", c)
            k.slab([(0, 0.10), (s * 0.016, 0.105), (s * 0.014, 0.14), (s * 0.003, 0.175), (0, 0.175)], 0.012, w @ at(x, 0, z - 0.006), "metal", STEEL)
        k.rod(0.010, 0.018, w @ at(x, 0.108, z - 0.009, pitch=90), "metal", "c9d0d6", 12)
    # Hammer.
    k.box((0.022, 0.25, 0.018), w @ at(0.215, 0.06, z), "wood", WALNUT, 0.006)
    k.box((0.10, 0.034, 0.030), w @ at(0.215, 0.20, z), "metal", STEEL, 0.006)
    # Rolls of tape and a coil of cable.
    for i, c in enumerate(["f3d25a", "3a4650", CORAL]):
        k.lathe([(0.026, 0), (0.046, 0), (0.046, 0.022), (0.026, 0.022), (0.026, 0)], w @ at(0.36 + i * 0.11, 0.24, 0.018, pitch=90), "plain", c, 22)
    coil = [w @ Vector((0.44 + math.cos(a) * (0.085 + 0.006 * math.sin(a * 0.37)), 0.05 + math.sin(a) * 0.085, 0.024 + 0.012 * math.sin(a * 0.21))) for a in np.linspace(0, math.tau * 4.6, 110)]
    k.tube(coil, 0.0055, "plain", "3f8794", 6)
    coil = [w @ Vector((0.68 + math.cos(a) * (0.070 + 0.005 * math.sin(a * 0.4)), 0.06 + math.sin(a) * 0.070, 0.024 + 0.010 * math.sin(a * 0.3))) for a in np.linspace(0, math.tau * 3.6, 90)]
    k.tube(coil, 0.0055, "plain", ORANGE, 6)
    # Small drawers along the bottom.
    for i in range(9):
        x = -0.72 + i * 0.18
        k.box((0.165, 0.10, 0.10), w @ at(x, -0.31, 0.068), "plain", ["55a9b5", ORANGE, CORAL][i % 3], 0.006)
        k.box((0.09, 0.028, 0.004), w @ at(x, -0.30, 0.120), "plain", WHITE, 0.001)


def shelf(k):
    x, z, length = -3.2, -0.9, 2.4
    for y in (0.5, 0.84, 1.17, 1.5, 1.95):
        k.box((0.45, 0.028, length), (x, y - 0.014, z), "wood", PINE, 0.005)
        k.box((0.012, 0.040, length), (x + 0.2215, y - 0.018, z), "metal", TEAL, 0.003)
    for s in (-1, 1):
        for q in (-1, 1):
            k.box((0.04, 2.02, 0.04), (x + q * 0.205, 1.01, z + s * (length / 2 + 0.02)), "metal", DEEP, 0.005)
            for i in range(18):
                k.box((0.010, 0.022, 0.002), (x + q * 0.205, 0.16 + i * 0.10, z + s * (length / 2 + 0.0405)), "plain", "14252c", 0)
        k.tube([(x - 0.19, 0.55, z + s * (length / 2 + 0.02)), (x + 0.19, 1.45, z + s * (length / 2 + 0.02))], 0.007, "metal", STEEL)
        k.tube([(x + 0.19, 0.55, z + s * (length / 2 + 0.02)), (x - 0.19, 1.45, z + s * (length / 2 + 0.02))], 0.007, "metal", STEEL)
    side = [(-1.92, crate, (0.40, 0.22, 0.30), "4fa9b8"), (-1.46, carton, (0.38, 0.30, 0.32), None), (-1.02, crate, (0.36, 0.20, 0.30), ORANGE), (-0.58, carton, (0.34, 0.22, 0.30), None), (-0.14, crate, (0.40, 0.22, 0.30), CORAL)]
    for zz, make, size, c in side:
        where = at(x, 1.95, zz, 90 + random.uniform(-5, 5))
        make(k, where, size, c) if c else make(k, where, size)


def desk(k):
    table(k, 3.0, -0.6, 0.9, 2.0)
    k.box((0.42, 0.006, 0.92), (2.80, 0.803, -0.62), "fabric", "35606c", 0.002)
    # A pedestal with drawers at the far end.
    k.box((0.50, 0.52, 0.42), (3.10, 0.465, -1.30), "metal", "e9e4d8", 0.010)
    for i in range(3):
        k.box((0.012, 0.15, 0.38), (2.846, 0.30 + i * 0.165, -1.30), "metal", [CORAL, WHITE, WHITE][i], 0.004)
        k.box((0.018, 0.012, 0.12), (2.832, 0.345 + i * 0.165, -1.30), "metal", STEEL)
    # Lamp.
    k.rod(0.075, 0.018, (3.32, 0.80, -1.46), "metal", CORAL)
    k.tube([(3.32, 0.815, -1.46), (3.40, 1.08, -1.46), (3.29, 1.33, -1.30)], 0.008, "metal", CORAL)
    k.lathe([(0.075, 0), (0.066, 0.03), (0.030, 0.10), (0.012, 0.115), (0, 0.115)], at(3.24, 1.25, -1.24, 0, -24, -20), "metal", CORAL)
    k.ball(0.028, (3.25, 1.27, -1.235), "glow", "fff0c8", 10)
    # Mug with ears, books and a figure of a cat.
    k.lathe([(0, 0), (0.036, 0), (0.040, 0.008), (0.040, 0.088), (0.034, 0.088), (0.034, 0.012), (0, 0.012)], (3.20, 0.80, -1.02), "plain", WHITE)
    k.tube([(3.20, 0.872, -0.982), (3.20, 0.87, -0.952), (3.20, 0.83, -0.952), (3.20, 0.825, -0.982)], 0.005, "plain", WHITE, 6)
    for s in (-1, 1):
        k.slab([(-0.013, 0), (0.013, 0), (0, 0.022)], 0.006, at(3.164, 0.886, -1.02 + s * 0.022, -90), "plain", WHITE)
    y = 0.8
    for c, h, w in ((CORAL, 0.030, 0.16), ("4fa9b8", 0.024, 0.15), (ORANGE, 0.035, 0.145)):
        k.box((w, h, 0.22), (3.28, y + h / 2, 0.14, 8 + w * 90), "plain", c, 0.003)
        k.box((w - 0.004, h - 0.010, 0.215), (3.284, y + h / 2, 0.14, 8 + w * 90), "plain", "f6eedc", 0)
        y += h


def chair(k):
    """With ears on its back. A model of its own, so that it rolls and turns; whoever sits looks towards -Z."""
    where = at(0, 0, 0)
    for i in range(5):
        a = i / 5 * math.tau
        k.tube([where @ Vector((0, 0.10, 0)), where @ Vector((math.sin(a) * 0.25, 0.065, math.cos(a) * 0.25))], 0.014, "metal", DARK)
        k.ball(0.026, where @ at(math.sin(a) * 0.255, 0.027, math.cos(a) * 0.255), "plain", DARK, 10)
    k.rod(0.024, 0.34, where @ at(0, 0.09, 0), "metal", STEEL)
    k.box((0.46, 0.075, 0.44), where @ at(0, 0.455, 0), "fabric", CORAL, 0.030)
    # The back leans away from the desk.
    back = where @ at(0, 0.80, 0.235, pitch=8)
    k.box((0.43, 0.46, 0.060), back, "fabric", CORAL, 0.028)
    for s in (-1, 1):
        k.slab([(s * 0.05, 0.215), (s * 0.20, 0.215), (s * 0.185, 0.315)], 0.042, back @ at(0, 0, -0.021), "fabric", CORAL, 0.008)
        k.slab([(s * 0.085, 0.225), (s * 0.182, 0.225), (s * 0.174, 0.285)], 0.004, back @ at(0, 0, 0.0215), "fabric", "ffd9cf")
    k.tube([where @ Vector((0, 0.43, 0.05)), where @ Vector((0, 0.45, 0.26)), where @ Vector((0, 0.66, 0.29))], 0.016, "metal", DARK)


def counter(k):
    """Where the users' questions are answered."""
    x, z = 2.74, 2.79
    k.box((1.36, 0.88, 0.32), (x, 0.44, z), "plaster", "3f7f8c", 0.012)
    for i in range(9):
        k.box((0.022, 0.76, 0.012), (x - 0.60 + i * 0.15, 0.46, z - 0.164), "wood", PINE, 0.004)
    k.box((1.42, 0.04, 0.40), (x, 0.90, z - 0.01), "wood", OAK, 0.010)
    k.picture(0.34, 0.51, at(2.45, 1.75, 2.998, 180), (1, 1), None)
    k.picture(0.34, 0.51, at(3.02, 1.75, 2.998, 180), (3, 0))
    # Screen, bell and a box of letters.
    k.box((0.40, 0.26, 0.022), (2.98, 1.14, 2.84, 192, -6), "plain", DARK, 0.008)
    k.box((0.37, 0.23, 0.002), at(2.98, 1.14, 2.84, 192, -6) @ at(0, 0, 0.012), "glow", "59c7bb", 0)
    for i in range(3):
        k.box((0.20 - i * 0.03, 0.020, 0.002), at(2.98, 1.14, 2.84, 192, -6) @ at(-0.06 + i * 0.03, 0.06 - i * 0.055, 0.0135), "glow", "ffffff", 0)
    k.rod(0.055, 0.012, (2.98, 0.92, 2.86), "metal", DARK)
    k.rod(0.012, 0.10, (2.98, 0.92, 2.86), "metal", DARK)
    k.rod(0.036, 0.010, (2.40, 0.92, 2.74), "metal", DARK)
    k.lathe([(0.032, 0.010), (0.031, 0.024), (0.022, 0.038), (0.006, 0.044), (0.005, 0.054), (0, 0.055)], (2.40, 0.92, 2.74), "metal", "e8c04f")
    k.box((0.14, 0.09, 0.19), (3.28, 0.965, 2.74), "plain", CORAL, 0.008)
    k.box((0.006, 0.12, 0.15), (3.26, 1.00, 2.74, 0, 0, 6), "plain", WHITE, 0)
    k.box((0.006, 0.13, 0.14), (3.29, 1.00, 2.745, 0, 0, -4), "plain", "ffe7a8", 0)


def breaker(k):
    """The panel. Its lever is a model of its own, so that it moves."""
    x, y, z = 1.75, 1.30, -2.94
    k.box((0.46, 0.66, 0.12), (x, y, z), "metal", "7d8b95", 0.014)
    k.box((0.40, 0.60, 0.012), (x, y, z + 0.062), "metal", "98a6b0", 0.006)
    k.box((0.17, 0.34, 0.010), (x - 0.10, y - 0.04, z + 0.069), "metal", DARK, 0.004)
    for i in range(5):
        for s in (-1, 1):
            k.box((0.060, 0.042, 0.012), (x - 0.10 + s * 0.037, y + 0.085 - i * 0.062, z + 0.076), "plain", "3f474f", 0.003)
            k.box((0.024, 0.016, 0.014), (x - 0.10 + s * 0.052, y + 0.085 - i * 0.062, z + 0.082), "plain", [ORANGE, WHITE][(i + (s > 0)) % 2], 0.003)
    k.box((0.10, 0.25, 0.020), (1.90, 1.24, z + 0.070), "metal", DARK, 0.006)
    k.picture(0.075, 0.1125, at(x - 0.10, y + 0.215, z + 0.062), (2, 1), None)
    for i, sx in enumerate((-0.15, -0.05, 0.05)):
        k.tube([(x + sx, y + 0.32, z), (x + sx, 2.55 + i * 0.05, z), (x + sx + 0.05, 2.60 + i * 0.05, z), (3.45, 2.60 + i * 0.05, z)], 0.013, "metal", "aeb6bd")
    # Hazard stripes on the floor in front of it.
    for i in range(9):
        k.box((0.05, 0.003, 0.09), at(1.43 + i * 0.08, 0.001, -2.62, 32), "plain", [ORANGE, DARK][i % 2], 0)


def cabinet(k):
    """The rolling tool cabinet in the corner."""
    x, z = 3.16, -2.36
    k.box((0.50, 0.70, 0.62), (x, 0.47, z), "metal", CORAL, 0.014)
    k.box((0.52, 0.025, 0.64), (x, 0.835, z), "plain", DARK, 0.008)
    for i, h in enumerate((0.16, 0.12, 0.12, 0.09, 0.07)):
        y = [0.225, 0.375, 0.505, 0.620, 0.710][i] + 0.02
        k.box((0.012, h, 0.56), (x - 0.254, y, z), "metal", "f08a6e", 0.004)
        k.box((0.016, 0.012, 0.44), (x - 0.264, y + h * 0.30, z), "metal", "d5dade", 0.004)
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.rod(0.045, 0.03, at(x + sx * 0.18 + 0.015, 0.045, z + sz * 0.24, roll=90), "plain", DARK)
    k.box((0.30, 0.13, 0.17), (x, 0.915, z - 0.10, 82), "metal", "4fa9b8", 0.012)
    k.tube([(x, 0.98, z - 0.19), (x, 1.03, z - 0.17), (x, 1.03, z - 0.03), (x, 0.98, z - 0.01)], 0.008, "metal", DARK)
    k.picture(0.46, 0.69, at(2.72, 1.78, -2.998), (1, 0))


def lockers(k):
    """One for each of three shifts, with ears on top."""
    for i, c in enumerate(["6cc4d2", "f2b35a", "b7a2e0"]):
        z = 0.72 + i * 0.27
        k.box((0.40, 1.72, 0.262), (3.29, 0.94, z), "metal", c, 0.008)
        k.box((0.010, 1.62, 0.232), (3.087, 0.94, z), "metal", c, 0.005)
        for j in range(4):
            k.box((0.004, 0.010, 0.12), (3.0805, 1.62 - j * 0.028, z), "plain", DARK, 0)
        k.box((0.022, 0.09, 0.016), (3.074, 0.98, z + 0.085), "metal", "e8ebee", 0.004)
        k.picture(0.085, 0.1275, at(3.083, 1.36, z, -90), (0, 1), None)
        for s in (-1, 1):
            k.slab([(-0.050, 0), (0.050, 0), (s * 0.018, 0.095)], 0.030, at(3.16, 1.798, z + s * 0.070, -90), "metal", c, 0.004)
        for sx in (-0.15, 0.15):
            k.box((0.04, 0.08, 0.20), (3.29 + sx, 0.04, z), "plain", DARK)


def corners(k):
    # The big plant between the shelf and the rack, and the picture over it.
    plant(k, -3.24, 0, 0.78, 1.75)
    k.picture(0.46, 0.69, at(-3.498, 1.72, 0.86, 90), (2, 0))
    k.picture(0.46, 0.69, at(-2.42, 1.72, 2.998, 180), (0, 0))
    # The cat bed under it.
    k.lathe([(0, 0.0), (0.26, 0.0), (0.31, 0.03), (0.32, 0.09), (0.29, 0.135), (0.235, 0.12), (0.21, 0.07), (0, 0.055)], (-2.42, 0, 2.62), "fabric", "f2c9a0", 28)
    k.lathe([(0, 0.055), (0.18, 0.062), (0.205, 0.082), (0.16, 0.105), (0, 0.112)], (-2.42, 0, 2.62), "fabric", CORAL, 28)
    k.ball(0.040, (-2.02, 0.040, 2.74), "fabric", "4fa9b8")
    k.tube([(-2.02 + math.cos(a) * 0.041, 0.040 + math.sin(a) * 0.041 * math.cos(a * 0.21), 2.74 + math.sin(a) * 0.041 * math.sin(a * 0.21)) for a in np.linspace(0, math.tau * 6, 90)] + [(-1.93, 0.005, 2.72), (-1.86, 0.005, 2.78), (-1.80, 0.005, 2.70)], 0.0035, "fabric", "3a8d9c", 5)
    # Bucket and mop.
    k.lathe([(0, 0), (0.105, 0), (0.135, 0.24), (0.143, 0.24), (0.143, 0.25), (0.130, 0.25), (0.102, 0.012), (0, 0.012)], (-3.28, 0, 2.78), "plain", "4fa9b8", 24)
    k.tube([(-3.28, 0.02, 2.78), (-3.40, 1.30, 2.93)], 0.011, "wood", PINE)
    # The whiteboard.
    w = at(-1.95, 1.50, -2.985)
    k.box((1.16, 0.74, 0.012), w @ at(0, 0, 0.006), "plain", "fbfbf8", 0)
    for s in (-1, 1):
        k.box((0.026, 0.79, 0.026), w @ at(s * 0.59, 0, 0.013), "metal", "c4ccd2")
        k.box((1.16, 0.026, 0.026), w @ at(0, s * 0.382, 0.013), "metal", "c4ccd2")
    k.box((0.50, 0.012, 0.055), w @ at(0, -0.40, 0.035), "metal", "c4ccd2")
    for i, c in enumerate([CORAL, "4fa9b8", DARK]):
        k.rod(0.008, 0.11, w @ at(-0.14 + i * 0.13, -0.386, 0.035 + i * 0.004, roll=90), "plain", c, 8)
    # Rug.
    e = 0.002
    k.box((1.75, 0.008, 2.45), (0.05, 0.004, 0.95), "rug", "ffffff", 0, cells=0.2, region=(0.75 + e, e, 1 - e, 0.5 - e))
    # Mat in front of the bench.
    k.box((1.30, 0.010, 0.46), (0.05, 0.005, -1.62), "fabric", "4a5560", 0.004)


# The town outside, seen through the windows (+X) and the open door (+Z). It carries its own daylight.

def house(k, x, z, yaw, w=6.0, d=5.0, h=4.6, wall="f3e3cb", roof="c8614a", trim="ffffff", shop=None, near=True):
    w0 = at(x, 0, z, yaw)
    k.box((w, h, d), w0 @ at(0, h / 2, 0), "town", wall, 0)
    k.box((w + 0.12, 0.35, d + 0.12), w0 @ at(0, 0.17, 0), "town", "a9a39a", 0)
    # A gable towards the street or along it.
    rise, over = w * 0.34, 0.35
    k.slab([(-w / 2, h), (w / 2, h), (0, h + rise)], d, w0 @ at(0, 0, -d / 2), "town", wall)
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


def fence(k, x0, z0, x1, z1):
    length = math.hypot(x1 - x0, z1 - z0)
    turn = math.degrees(math.atan2(-(z1 - z0), x1 - x0))
    w = at((x0 + x1) / 2, 0, (z0 + z1) / 2, turn)
    n = int(length / 0.26)
    for i in range(n):
        k.box((0.10, 0.75, 0.03), w @ at((i + 0.5) * 0.26 - length / 2, 0.42, 0), "town", "fbf8f0", 0)
    for y in (0.24, 0.60):
        k.box((length, 0.07, 0.04), w @ at(0, y, -0.03), "town", "fbf8f0", 0)


def town(k):
    # The sky: a dome that pales towards the horizon.
    seg, rows = 40, 12
    bm = bmesh.new()
    grid = [[bm.verts.new((math.cos(i / seg * math.tau) * math.cos(j / rows * 1.5) * 120, math.sin(j / rows * 1.5) * 120 - 6, math.sin(i / seg * math.tau) * math.cos(j / rows * 1.5) * 120)) for i in range(seg)] for j in range(rows + 1)]
    for a, b in zip(grid, grid[1:]):
        for i in range(seg):
            bm.faces.new([a[i], a[(i + 1) % seg], b[(i + 1) % seg], b[i]])
    k.add(bm, "sky", "ffffff")
    # All round the garage, which is left as a hole.
    ground = [((60, 0.2, 60), (0, -0.16, 33.3)), ((56.3, 0.2, 40), (31.8, -0.16, -16.8)), ((26.35, 0.2, 40.1), (-16.825, -0.16, -16.75)), ((7.3, 0.2, 33.6), (0, -0.16, -20.0))]
    for size, where in ground:
        k.box(size, where, "town", "8cc06f", 0, cells=4.0)
    # The street in front, with its pavements, and one that goes up between the houses.
    k.box((60, 0.05, 4.0), (0, -0.035, 6.3), "town", "7d8086", 0, cells=1.5)
    k.box((2.9, 0.05, 1.3), (0, -0.032, 3.75), "town", "b9b4ab", 0)
    for z in (4.15, 8.45):
        k.box((60, 0.10, 0.5), (0, -0.03, z), "town", "cfc9bf", 0, cells=1.5) if z > 5 else [k.box((27, 0.10, 0.5), (s * 15.1, -0.03, z), "town", "cfc9bf", 0) for s in (-1, 1)]
    k.box((3.4, 0.05, 34), (3.2, -0.034, 25.5), "town", "7d8086", 0, cells=1.5)
    for i in range(14):
        k.box((1.3, 0.004, 0.13), (-18 + i * 2.8, -0.008, 6.3), "town", "f7f3e6", 0)
        k.box((0.13, 0.004, 1.3), (3.2, -0.007, 10.5 + i * 2.4), "town", "f7f3e6", 0)
    # Across the street.
    fence(k, -13, 8.95, 1.2, 8.95)
    fence(k, 5.2, 8.95, 16, 8.95)
    house(k, -3.4, 14.0, 180, 6.4, 5.4, 5.0, "f3e3cb", "c8614a")
    house(k, 9.4, 14.2, 180, 6.6, 5.4, 5.0, "dfe9ea", "4f7285", shop="e8765a")
    house(k, -11.6, 14.4, 172, 6.0, 5.0, 3.0, "f0cfa6", "7d5a4a")
    house(k, 17.6, 14.6, 186, 6.2, 5.0, 5.0, "ead9ef", "6a5a96")
    house(k, -1.9, 23.5, 90, 6.0, 5.2, 5.0, "cfe3d6", "a8574a", near=False)
    house(k, 8.6, 23.5, -90, 6.0, 5.2, 5.0, "f6dfae", "4f7285", near=False)
    house(k, -2.2, 31.5, 90, 6.0, 5.2, 5.0, "f0c9bf", "5c5a86", near=False)
    house(k, 9.0, 31.5, -90, 6.0, 5.2, 5.0, "e8e1d2", "c8614a", near=False)
    # The clock tower closes the street.
    k.box((3.4, 11.0, 3.4), (3.2, 5.5, 44), "town", "efe0c2", 0)
    k.box((3.9, 0.4, 3.9), (3.2, 11.0, 44), "town", "fffaf0", 0)
    k.lathe([(2.9, 0), (0, 4.4)], at(3.2, 11.2, 44, 45), "town", "4f7285", 4)
    for m in (at(3.2, 8.9, 42.25, 180), at(1.45, 8.9, 44, -90)):
        k.lathe([(0, 0), (1.15, 0), (1.15, 0.08), (0, 0.08)], m @ at(0, 0, 0, 0, 90), "town", "ffffff", 24)
        k.box((0.12, 0.85, 0.06), m @ at(0, 0.36, 0.12), "town", DARK, 0)
        k.box((0.60, 0.12, 0.06), m @ at(0.24, 0, 0.12), "town", DARK, 0)
    # Beside the garage, where the windows look.
    fence(k, 7.6, -14, 7.6, 3.4)
    house(k, 14.5, -1.6, -90, 6.4, 5.4, 5.0, "f6dfae", "c8614a")
    house(k, 14.8, -10.6, -90, 6.4, 5.4, 5.0, "dfe9ea", "4f7285", shop="4fa9b8")
    house(k, 14.8, -19.6, -90, 5.6, 5.0, 3.0, "f0c9bf", "6a5a96")
    # And on the other side, seen from the street.
    house(k, -12.4, -9.4, 90, 6.4, 5.4, 5.0, "f0cfa6", "4f7285", shop="e8765a")
    house(k, 25.0, -5.8, -90, 6.4, 5.4, 7.4, "ead9ef", "a8574a", near=False)
    house(k, 26.0, 3.6, -90, 6.4, 5.4, 7.4, "cfe3d6", "5c5a86", near=False)
    house(k, 25.5, -15.5, -90, 6.4, 5.4, 7.4, "f3e3cb", "4f7285", near=False)
    for x, z, size, pine in ((-7.6, 11.4, 1.1, 0), (-15.8, 12.0, 1.3, 0), (13.6, 11.2, 1.0, 0), (6.6, 10.6, 0.9, 0), (0.2, 19.4, 1.1, 0), (6.4, 28, 1.2, 0), (0.0, 37, 1.3, 0), (6.6, 38, 1.4, 1), (-8.5, 21, 1.6, 1), (-12.5, 23, 1.8, 1), (14.5, 22, 1.7, 1), (18, 25, 1.5, 1),
                             (10.2, -5.9, 1.15, 0), (9.8, 2.4, 1.0, 0), (10.4, -13.5, 1.2, 0), (19.8, -1.2, 1.6, 1), (20.2, -10.6, 1.7, 1), (19.6, 6.0, 1.5, 1), (31, -1, 2.0, 1), (32, -11, 2.2, 1), (31, 9, 2.0, 1), (-20, 16, 1.6, 1), (23, 13, 1.7, 1)):
        tree(k, x, z, size, bool(pine))
    for i in range(16):
        k.ball(0.42 + random.random() * 0.20, (8.3 + random.random() * 0.4, 0.22, -13 + i * 1.03), "town", random.choice(["5f9f5c", "6fae62", "f2a7b5"]), 10)
        k.ball(0.40 + random.random() * 0.20, (-12.6 + i * 0.86, 0.20, 9.6 + random.random() * 0.4), "town", random.choice(["5f9f5c", "6fae62", "f3d25a"]), 10)
    # Street lamps.
    for x, z in ((-6.0, 8.6), (6.0, 8.6), (13.0, 8.6), (9.2, -8.6)):
        k.tube([(x, 0, z), (x, 3.3, z), (x, 3.6, z - 0.25), (x, 3.6, z - 0.6)], 0.045, "town", "3f5560", 6)
        k.ball(0.15, (x, 3.5, z - 0.62), "town", "fff3c4", 8)
    # Hills in two rows, and clouds.
    for far, high, code, seed in ((58, 9.0, "8fc49a", 1.0), (82, 17.0, "a9cfd0", 2.6)):
        bm = bmesh.new()
        n = 90
        rows = []
        for j, (r, t) in enumerate(((far - 14, 0), (far - 7, 0.55), (far, 1), (far + 12, 0))):
            rows.append([bm.verts.new((math.cos(i / n * math.tau) * r, -0.3 + t * high * (0.55 + 0.28 * math.sin(i / n * math.tau * 5 + seed) + 0.17 * math.sin(i / n * math.tau * 11 + seed * 3)), math.sin(i / n * math.tau) * r)) for i in range(n)])
        for a, b in zip(rows, rows[1:]):
            for i in range(n):
                bm.faces.new([a[i], b[i], b[(i + 1) % n], a[(i + 1) % n]])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        if sum(f.normal.y for f in bm.faces) < 0:
            bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        k.add(bm, "town", code)
    for i in range(15):
        a = -0.9 + i * 0.21 + random.random() * 0.1
        r, y = 88 + random.random() * 8, 24 + random.random() * 24
        for j in range(6):
            t = a + (j - 2.5) * 0.030
            size = (3.6 - abs(j - 2.5) * 0.8) * (0.8 + random.random() * 0.5)
            k.ball(size, (math.cos(t) * r, y + random.random() * 1.2, math.sin(t) * r), "town", "ffffff", 10, 0.62)


def facade(k, at_x=0.0, wall="f6e7c9", base="4f8c98", roof="c8614a"):
    """A place seen from the street: siding over the room's walls, the trim of its openings, a floor and a gable roof."""
    trim, far, start = "fffaf0", 3.215, len(k.bm.verts)
    # Its floor lies under the room's, for when one does not live here.
    k.box((7.44, 0.10, 6.44), (0, -0.07, 0), "town", "b9aea0", 0, cells=0.25)
    # (size, centre) of each stretch of wall: the front around the door, the back, the plain side and the one with windows.
    spans = [((2.21, 3.2, 0.03), (s * 2.605, 1.6, far)) for s in (-1, 1)]
    spans += [((3.0, 0.72, 0.03), (0, 2.84, far)), ((7.46, 3.2, 0.03), (0, 1.6, -far)), ((0.03, 3.2, 6.4), (-3.715, 1.6, 0))]
    for y0, y1, z0, z1 in ((0.0, LOW, -3.2, 3.2), (HIGH, 3.2, -3.2, 3.2), (LOW, HIGH, -3.2, PANES[0] - 0.44), (LOW, HIGH, PANES[0] + 0.44, PANES[1] - 0.44), (LOW, HIGH, PANES[1] + 0.44, 3.2)):
        spans.append(((0.03, y1 - y0, z1 - z0), (3.715, (y0 + y1) / 2, (z0 + z1) / 2)))
    for size, where in spans:
        k.box(size, where, "town", wall, 0, cells=0.25)
    # A painted base, broken only by the door.
    for s in (-1, 1):
        k.box((2.21, 0.5, 0.02), (s * 2.605, 0.25, far + 0.025), "town", base, 0, cells=0.25)
        k.box((0.02, 0.5, 6.4), (s * 3.74, 0.25, 0), "town", base, 0, cells=0.25)
        k.box((0.10, 2.5, 0.06), (s * 1.50, 1.25, far + 0.025), "town", trim, 0)
        for z in (-3.2, 3.2):
            k.box((0.12, 3.2, 0.12), (s * 3.71, 1.6, z), "town", trim, 0)
    k.box((3.1, 0.12, 0.06), (0, 2.52, far + 0.025), "town", trim, 0)
    for z in PANES:
        for y in (LOW - 0.04, HIGH + 0.04):
            k.box((0.05, 0.08, 0.96), (3.755, y, z), "town", trim, 0)
        for s in (-1, 1):
            k.box((0.05, HIGH - LOW, 0.08), (3.755, (LOW + HIGH) / 2, z + s * 0.44), "town", trim, 0)
    # The roof, its ridge running back from the street.
    w, d, h, rise, over = 7.46, 6.46, 3.2, 1.5, 0.35
    for z in (-3.23, 3.19):
        k.slab([(-w / 2, h), (w / 2, h), (0, h + rise)], 0.04, at(0, 0, z), "town", wall)
    slope = math.degrees(math.atan2(rise, w / 2))
    for s in (-1, 1):
        long = math.hypot(w / 2, rise) + over
        k.box((long, 0.14, d + 2 * over), at(s * (w / 4 + over * 0.42), h + rise / 2 - over * 0.12 + 0.07, 0, 0, 0, -s * slope), "town", roof, 0)
    k.bm.verts.ensure_lookup_table()
    for v in k.bm.verts[start:]:
        v.co.x += at_x


def daylight(kit):
    """Paints sun, shade and cast shadows into the town's colours."""
    bm = kit.bm
    bm.normal_update()
    bm.verts.index_update()
    solid = [f for f in bm.faces if kit.mats[f.material_index] == "town"]
    tree_ = BVHTree.FromPolygons([v.co for v in bm.verts], [[v.index for v in f.verts] for f in solid])
    top, low = Vector(tone("4fa6e8")), Vector(tone("e3f4fa"))
    for f in bm.faces:
        sky = kit.mats[f.material_index] == "sky"
        middle = f.calc_center_median()
        for loop in f.loops:
            p = loop.vert.co
            if sky:
                t = max(0.0, min(1.0, p.y / 75)) ** 0.7
                loop[kit.color] = (*low.lerp(top, t), 1)
                continue
            n = loop.vert.normal if loop.vert.normal.dot(f.normal) > 0.80 else f.normal
            lit = max(0.0, n.dot(SUN))
            if lit > 0 and tree_.ray_cast(p.lerp(middle, 0.05) + f.normal * 0.03 + SUN * 0.9, SUN, 30)[0] is not None:
                lit *= 0.15
            c = loop[kit.color]
            shade = [0.66 + 0.06 * n.y, 0.70 + 0.07 * n.y, 0.80 + 0.08 * n.y]
            warm = [0.46, 0.42, 0.32]
            out = [c[i] * (shade[i] + warm[i] * lit) for i in range(3)]
            # What is far away takes the colour of the air.
            haze = min(0.55, max(0.0, (p.length - 14) / 120)) if p.y < 21 else 0.0
            loop[kit.color] = (*[min(1.0, out[i] * (1 - haze) + low[i] * haze) for i in range(3)], 1)


def door(k):
    """One of the five equal sections, its middle at the origin and its outside towards +Z."""
    w, h = 2.80, 0.48
    k.box((w, h - 0.006, 0.040), (0, 0, 0), "metal", "f1e3c8", 0.006)
    for i in range(4):
        x = (i - 1.5) * 0.675
        for s in (-1, 1):
            k.box((0.56, 0.018, 0.010), (x, s * 0.155, -0.023), "metal", "e2d0ae", 0.004)
            k.box((0.018, 0.328, 0.010), (x + s * 0.28, 0, -0.023), "metal", "e2d0ae", 0.004)
    for s in (-1, 1):
        k.box((0.05, h - 0.03, 0.012), (s * 1.345, 0, -0.025), "metal", "aeb6bd", 0.003)
        k.rod(0.020, 0.05, at(s * 1.39 + 0.025, h / 2 - 0.05, -0.02, roll=90), "metal", STEEL, 12)


def lever(k):
    """Turns about its foot; the grip is 10 cm above it."""
    k.rod(0.018, 0.075, at(-0.0375, 0, 0, roll=-90), "metal", STEEL, 14)
    k.box((0.018, 0.10, 0.014), (0, 0.05, 0.030, 0, 28), "metal", "c9d0d6", 0.003)
    k.rod(0.0145, 0.085, at(-0.0425, 0.10, 0.070, roll=-90), "plain", "d9483b", 14, 0.006)


# Shading and export

def finish(kits, reach=0.75):
    """The first one gets soft shadows, from what is nearer than `reach`. Turns to Blender's axes, joins the soft shadows into the colours and saves each model."""
    turn = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    room = kits[0].bm
    room.normal_update()
    room.verts.ensure_lookup_table()
    room.verts.index_update()
    room.faces.index_update()
    flat = {i for a, b in kits[0].printed for i in range(a, b)}
    keep = [f for f in room.faces if f.index not in flat and kits[0].mats[f.material_index] not in ("glow", "glass", "screen")]
    tree = BVHTree.FromPolygons([v.co for v in room.verts], [[v.index for v in f.verts] for f in keep])
    golden = math.pi * (3 - math.sqrt(5))
    rays = [Vector((math.cos(i * golden) * math.sqrt((i + 0.5) / 28), math.sin(i * golden) * math.sqrt((i + 0.5) / 28), math.sqrt(1 - (i + 0.5) / 28))) for i in range(28)]
    known = {}
    for f in room.faces:
        if kits[0].mats[f.material_index] in ("glow", "glass", "screen") or f.calc_center_median().z > 3.3:
            continue
        frame = f.normal.to_track_quat("Z", "Y")
        for loop in f.loops:
            p = loop.vert.co
            key = (round(p.x, 3), round(p.y, 3), round(p.z, 3), round(f.normal.x, 1), round(f.normal.y, 1), round(f.normal.z, 1))
            if key not in known:
                start = p.lerp(f.calc_center_median(), 0.06) + f.normal * min(0.004, reach * 0.01)
                shut = 0.0
                for r in rays:
                    hit = tree.ray_cast(start, frame @ r, reach)
                    if hit[0] is not None:
                        shut += 1 - (hit[3] / reach) ** 0.7
                known[key] = 1 - shut / len(rays)
            a = max(0.0, min(1.0, known[key])) ** 1.15
            c = loop[kits[0].color]
            # Shadows keep some warmth, as light bounces from the floor.
            loop[kits[0].color] = (c[0] * (0.30 + 0.70 * a), c[1] * (0.25 + 0.75 * a), c[2] * (0.27 + 0.73 * a), 1)
    for kit in kits:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        kit.bm.transform(turn)
        kit.bm.normal_update()
        mesh = bpy.data.meshes.new(kit.name)
        kit.bm.to_mesh(mesh)
        for m in kit.mats:
            mesh.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
        mesh.set_sharp_from_angle(angle=math.radians(38))
        mesh.color_attributes.active_color_name = mesh.color_attributes.default_color_name = "Color"
        o = bpy.data.objects.new(kit.name, mesh)
        bpy.context.scene.collection.objects.link(o)
        bpy.context.view_layer.objects.active = o
        o.modifiers.new("Normals", "WEIGHTED_NORMAL").keep_sharp = True
        bpy.ops.object.modifier_apply(modifier="Normals")
        path = OUT / (kit.name.lower() + ".glb")
        bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True, export_image_format="NONE", export_animations=False, export_apply=True,
                                  export_vertex_color="ACTIVE", export_all_vertex_colors=False)
        mesh.calc_loop_triangles()
        print("SAVED %s: %d triangles, %d surfaces, %d KB" % (path.name, len(mesh.loop_triangles), len(kit.mats), path.stat().st_size // 1024))


if __name__ == "__main__":
    room, out, panel, handle = Kit("Room"), Kit("Town"), Kit("Door"), Kit("Lever")
    for part in (shell, windows, lamps, bench, shelf, desk, counter, breaker, cabinet, lockers, corners):
        part(room)
    town(out)
    facade(out)
    facade(out, -11.0, "c4745a", "7a4336", "4f7285")  # The brick workshop, where sim/places.gd says.
    daylight(out)
    door(panel)
    lever(handle)
    finish([room, out, panel, handle])
    seat = Kit("Chair")
    chair(seat)
    finish([seat])
