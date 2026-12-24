"""Builds Blubi, the tiny whale maid who floats next to the player.

python tools/blender/make_blubi_face.py
blender -b --factory-startup --python tools/blender/build_blubi.py

She is about 0.4 m tall and faces +Y here (-Z in the game); +X is her left hand, seen on the left of the screen
when she looks at you. Everything is a surface given by a formula, so the shapes are changed here and never by hand.

Objects of blubi.glb: Body, Tail, Hand_L, Hand_R, Foot_L, Foot_R, and under the empty Neck: Head, Hair, Fin_L, Fin_R and what
she wears at each stage: Stage0 (plaster), Stage1 (a memory stick for a hairpin), Stage2 (a gold star), Stage3 (graduation cap).
Moving objects turn about their origins. Materials: `paint` (vertex colours), `hair` (the same, lit as one
round shape), `shine` (without an outline), `cloth` and `face` (pictures).
Vertex colours are plain sRGB values, and their alpha says how firm a point is: 1 stays, 0 sways the most (game/toon.gd).
"""
import math, pathlib, random
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

OUT = pathlib.Path(__file__).resolve().parents[2] / "assets/characters/blubi/blubi.glb"
TAU = math.tau
ROOT, MID, TIP = "5a63a8", "5a68b2", "66a3e0" # Hair, from the crown to the ends.
NAVY, DARK, WHITE, SHADE, SKIN = "2f3368", "24274f", "f8f6fb", "d9d7ea", "fff0e8"
BLUE, GOLD, PALE = "4aa3da", "d9b277", "c4e2f8"


def rgb(code):
    return tuple(int(code[i:i + 2], 16) / 255 for i in (0, 2, 4))


def mix(a, b, t):
    a, b = (rgb(c) if isinstance(c, str) else c for c in (a, b))
    t = min(1.0, max(0.0, t))
    return tuple(p + (q - p) * t for p, q in zip(a, b))


def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def spline(points, t):
    """Catmull-Rom through the points (vectors or numbers), t from 0 to 1."""
    n = len(points) - 1
    i = min(int(t * n), n - 1)
    k = t * n - i
    a, b, c, d = points[max(0, i - 1)], points[i], points[i + 1], points[min(n, i + 2)]
    return (b * 2 + (c - a) * k + (a * 2 - b * 5 + c * 4 - d) * k * k + (b * 3 - a - c * 3 + d) * k ** 3) * 0.5


def material(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


class Maker:
    def __init__(self, name, origin=(0, 0, 0), parent=None):
        self.name, self.origin, self.parent = name, Vector(origin), parent
        self.points, self.colours, self.uvs, self.faces, self.looks = [], [], [], [], []

    def _point(self, p, colour, uv=(0.75, 0.05), firm=1.0):
        self.points.append(Vector(p))
        self.colours.append((*(rgb(colour) if isinstance(colour, str) else colour), firm))
        self.uvs.append(uv)
        return len(self.points) - 1

    def _face(self, corners, look):
        if len(set(corners)) > 2:
            self.faces.append(corners)
            self.looks.append(look)

    def sheet(self, at, nu, nv, colour, look="paint", uv=None, thick=0.0025, wrap=False, firm=None):
        """A cloth-like surface at(u, v), closed all around so that it has an outline. colour, uv and firm may be functions of (u, v)."""
        pick = lambda what, u, v, other: other if what is None else what(u, v) if callable(what) else what
        nodes = {}
        e = 1e-3
        for i in range(nu if wrap else nu + 1):
            for j in range(nv + 1):
                u, v = i / nu, j / nv
                p = Vector(at(u, v))
                u0, u1 = (u - e, u + e) if wrap else (max(0.0, u - e), min(1.0, u + e))
                v0, v1 = max(0.0, v - e), min(1.0, v + e)
                n = (Vector(at(u1, v)) - Vector(at(u0, v))).cross(Vector(at(u, v1)) - Vector(at(u, v0)))
                n = n.normalized() if n.length > 1e-12 else Vector((0, 0, 1))
                for side in (0, 1):
                    nodes[i, j, side] = self._point(p + n * pick(thick, u, v, 0.0) * (side - 0.5), pick(colour, u, v, WHITE), pick(uv, u, v, (0.75, 0.95)), pick(firm, u, v, 1.0))
        turn = lambda i: i % nu if wrap else i
        for i in range(nu):
            for j in range(nv):
                for side in (0, 1):
                    self._face([nodes[turn(a), b, side] for a, b in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))], look)
            for j in (0, nv):
                self._face([nodes[i, j, 0], nodes[turn(i + 1), j, 0], nodes[turn(i + 1), j, 1], nodes[i, j, 1]], look)
        if not wrap:
            for i in (0, nu):
                for j in range(nv):
                    self._face([nodes[i, j, 0], nodes[i, j + 1, 0], nodes[i, j + 1, 1], nodes[i, j, 1]], look)

    def strand(self, path, wide, deep, colour, out=None, rings=12, around=8, firm=None, look="paint"):
        """A lock, a limb or a ribbon along the path. wide and deep are half sizes, numbers or lists; out(p) points away from the body."""
        path = [Vector(p) for p in path]
        size = lambda s, t: s if isinstance(s, (int, float)) else spline([float(x) for x in s], t)
        nodes = []
        for i in range(rings + 1):
            t = i / rings
            p = spline(path, t)
            along = (spline(path, min(1.0, t + 0.01)) - spline(path, max(0.0, t - 0.01))).normalized()
            n = Vector(out(p) if out else (0, 1, 0.001))
            n = (n - along * n.dot(along)).normalized()
            side = along.cross(n)
            w, d = max(2e-4, size(wide, t)), max(2e-4, size(deep, t))
            nodes.append([])
            for k in range(around):
                a = k * TAU / around
                q = p + side * math.cos(a) * w + n * math.sin(a) * d
                nodes[-1].append(self._point(q, colour(t, q, math.sin(a)) if callable(colour) else colour, firm=firm(t) if firm else 1.0))
        for i in range(rings):
            for k in range(around):
                self._face([nodes[i][k], nodes[i][(k + 1) % around], nodes[i + 1][(k + 1) % around], nodes[i + 1][k]], look)
        self._face(nodes[0][::-1], look)
        self._face(nodes[-1], look)

    def ball(self, radius, at, colour, u=16, v=10, firm=1.0, basis=None):
        r = radius if isinstance(radius, tuple) else (radius,) * 3
        x, y, z = basis or (Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)))
        nodes = {}
        for j in range(v + 1):
            for i in range(u if 0 < j < v else 1):
                a, b = i * TAU / u, j * math.pi / v
                p = Vector(at) + x * r[0] * math.sin(b) * math.cos(a) + y * r[1] * math.sin(b) * math.sin(a) + z * r[2] * math.cos(b)
                nodes[i, j] = self._point(p, colour(p) if callable(colour) else colour, firm=firm)
        get = lambda i, j: nodes[i % u if 0 < j < v else 0, j]
        for j in range(v):
            for i in range(u):
                ring = [get(i, j), get(i + 1, j), get(i + 1, j + 1), get(i, j + 1)]
                self._face(list(dict.fromkeys(ring)), "paint")

    def loop(self, at, radius, colour, rings=24, around=6, firm=1.0):
        """A closed cord through at(t)."""
        points = [Vector(at(i / rings)) for i in range(rings)]
        nodes = []
        for i, p in enumerate(points):
            q = (points[(i + 1) % rings] - points[i - 1]).to_track_quat("Z", "Y")
            nodes.append([self._point(p + q @ Vector((math.cos(k * TAU / around) * radius, math.sin(k * TAU / around) * radius, 0)), colour, firm=firm) for k in range(around)])
        for i in range(rings):
            for k in range(around):
                self._face([nodes[i][k], nodes[i][(k + 1) % around], nodes[(i + 1) % rings][(k + 1) % around], nodes[(i + 1) % rings][k]], "paint")

    def box(self, size, at, colour, basis):
        x, y, z = basis
        c = [self._point(Vector(at) + x * size[0] * a / 2 + y * size[1] * b / 2 + z * size[2] * d / 2, colour) for a in (-1, 1) for b in (-1, 1) for d in (-1, 1)]
        for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            self._face([c[k] for k in f], "paint")

    def bow(self, at, size, colour, facing, knot=None, tails=1.0, up=(0, 0, 1), firm=1.0, trim=None):
        """Two loops, a knot and two tails."""
        n = Vector(facing).normalized()
        side = Vector(up).cross(n).normalized()
        up = n.cross(side)
        at = Vector(at)
        dark = mix(colour, "10142e", 0.25)
        for s in (-1, 1):
            if tails:
                self.strand([at, at + (side * s * 0.35 - up * 0.75 * tails) * size + n * 0.1 * size, at + (side * s * 0.62 - up * 1.5 * tails) * size], [0.12 * size, 0.24 * size, 0.33 * size], 0.05 * size,
                    lambda t, p, k: mix(dark, trim, 1.0) if trim and t > 0.86 else mix(dark, colour, t), lambda p: n, 7, 8, lambda t: 1 - (1 - firm) * t)
            self.strand([at + side * s * 0.08 * size, at + (side * s * 0.55 + up * 0.22) * size + n * 0.12 * size, at + (side * s * 1.02 + up * 0.3) * size],
                [0.13 * size, 0.42 * size, 0.46 * size], [0.1 * size, 0.24 * size, 0.09 * size], lambda t, p, k: mix(dark, colour, t * 2.2), lambda p: n, 7, 10)
        self.ball((0.19 * size, 0.17 * size, 0.23 * size), at + n * 0.1 * size, knot or colour, 10, 8, basis=(side, n, up))

    def done(self):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata([p - self.origin for p in self.points], [], self.faces)
        looks = sorted(set(self.looks))
        for look in looks:
            mesh.materials.append(material(look))
        mesh.polygons.foreach_set("material_index", [looks.index(k) for k in self.looks])
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        layer = mesh.uv_layers.new(name="UVMap")
        for corner in mesh.loops:
            layer.data[corner.index].uv = self.uvs[corner.vertex_index]
        paint = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        paint.data.foreach_set("color", [x for c in self.colours for x in c])
        mesh.color_attributes.active_color = paint
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        bm.free()
        o = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(o)
        o.location = self.origin
        if self.parent:
            o.parent = self.parent
            o.location = self.origin - self.parent.location
        return o


bpy.ops.wm.read_factory_settings(use_empty=True)
random.seed(7)
C = Vector((0, 0, 0.285)) # The middle of her head.
neck = bpy.data.objects.new("Neck", None)
neck.location = (0, 0, 0.205)
bpy.context.collection.objects.link(neck)


# --- Head: wide cheeks, a small chin and a flat enough front for the drawing.
# (height, half width, depth in front): a wide soft jaw, cheeks that puff out over it and a flat enough front for the drawing.
FACE = ((0.2050, 0.000, 0.016), (0.2054, 0.019, 0.042), (0.2075, 0.034, 0.061), (0.2115, 0.0465, 0.073), (0.2175, 0.0560, 0.0805), (0.2250, 0.0620, 0.0845), (0.2340, 0.0655, 0.0855),
    (0.2450, 0.0675, 0.0850), (0.2600, 0.0700, 0.0845), (0.2800, 0.0740, 0.0865), (0.3000, 0.0770, 0.0885), (0.3250, 0.0750, 0.0830), (0.3500, 0.0600, 0.0620), (0.3700, 0.000, 0.000))
FACE_SPAN, FACE_Z = 0.16, 0.25


def head(u, v):
    z, wide, deep = (spline([k[i] for k in FACE], v) for i in range(3))
    a = u * TAU
    ring = (abs(math.sin(a)) ** 2.5 + abs(math.cos(a)) ** 2.5) ** (-1 / 2.5) # Flatter in front than a circle.
    x, y = math.sin(a) * ring, math.cos(a) * ring
    return Vector((max(0.0, wide) * x, (max(0.0, deep) if y > 0 else 0.07 * min(1.0, wide / 0.06)) * y, z))


def face_uv(u, v):
    p = head(u, v)
    if p.y < 0.0:
        return 0.005, 0.672
    inside = lambda k: min(0.985, max(0.015, k))
    return inside(0.5 - p.x / FACE_SPAN) / 4, (2 + inside(0.5 + (p.z - FACE_Z) / FACE_SPAN)) / 3


m = Maker("Head", neck.location, neck)
nodes = {(i, j): m._point(head(i / 48, j / 39), "ffffff", face_uv(i / 48, j / 39)) for i in range(49) for j in range(40)}
for i in range(48):
    for j in range(39):
        m._face([nodes[i, j], nodes[i + 1, j], nodes[i + 1, j + 1], nodes[i, j + 1]], "face")
for s in (-1, 1):
    m.ball((0.0055, 0.0095, 0.0130), (0.0610 * s, -0.026, 0.240), SKIN, 10, 8)
m.done()


# --- Hair. One smooth bell from the crown to the skirt that hangs behind the arms, a cap under the bangs, and few, wide pieces
# in front. The front pieces are traced in the units of the design sheet: x to the right of the screen, y down, 372 the middle.
def dome(az, el, off=0.0):
    deep = 0.102 if math.cos(az) > 0 else 0.130
    return C + Vector(((0.115 + off) * math.cos(el) * math.sin(az), -0.006 + (deep + off) * math.cos(el) * math.cos(az), 0.004 + (0.109 + off) * math.sin(el)))


def traced(px, py):
    return Vector((-(px - 372) * 0.00045, 0, 0.205 + (570 - py) * 0.00045))


def front(px, py, off=0.0):
    """The point of the sheet laid on the front of the head."""
    p = traced(px, py)
    x, z = p.x / 0.115, p.z - C.z - 0.004
    n, c = (2.0, 0.109) if z > 0 else (3.2, 0.098)
    ring = max(0.02, 1 - min(0.999, abs(z) / c) ** n) ** (1 / n)
    x = max(-ring * 0.985, min(ring * 0.985, x))
    skin = Vector((x * 0.115, -0.006 + 0.102 * math.sqrt(ring * ring - x * x), p.z))
    # Outwards it follows the head; inwards it only gets closer to the face, so that its edge stays where it was traced.
    return skin + ((skin - C - Vector((0, -0.02, 0))).normalized() * off if off > 0 else Vector((0, off * 1.3, 0)))


def tone(z):
    """The colour of the hair at a height."""
    return mix(mix(ROOT, MID, smooth(0.38, 0.24, z)), TIP, smooth(0.245, 0.085, z) ** 1.1)


INK_HAIR = "262a5e"
WIDE = (0.115, 0.1165, 0.1185, 0.130, 0.143, 0.146) # Half width of the bell on its way down, and its depth.
DEEP = (0.130, 0.1360, 0.1330, 0.143, 0.156, 0.158)
ROUND, FAN = 0.135, 1.0 # Metres of the flat drawing of the hair for each radian around the head, and where its sides open.


def mane(x, z, off=0.0):
    """A point of the hair behind her, from a flat drawing: x in metres around the head from the middle of the back, and the height."""
    az = math.pi - x / ROUND
    if z > 0.289:
        return dome(az, math.asin(min(1.0, (z - C.z - 0.004) / 0.109)), off)
    t = (0.289 - z) / 0.18
    ring = lambda a: Vector((math.sin(a) * (spline(WIDE, t) + off), -0.006 + math.cos(a) * (spline(DEEP, t) + off), z))
    side = 1 if x > 0 else -1
    past = max(0.0, abs(x) / ROUND - FAN)
    # Low down, the sides open like a fan instead of closing around her arms.
    return ring(az).lerp(ring(math.pi - side * FAN) + Vector((side * 0.57, 0.82, 0)) * past * ROUND, smooth(0.25, 0.8, t) if past else 0.0)


def mane_firm(z):
    return 1 - 0.8 * smooth(0.215, 0.10, z) ** 1.4


m = Maker("Hair", neck.location, neck)
bell = lambda u, v: dome(math.pi - (u * 2 - 1) * 1.83, math.pi / 2 * (1 - v / 0.4)) if v <= 0.4 else mane((u * 2 - 1) * (1.83 - 0.42 * smooth(0.45, 0.8, v)) * ROUND, 0.289 - (v - 0.4) / 0.6 * 0.176, 0.006 * smooth(0.80, 1.0, v)) # Its end hides inside the locks.
m.sheet(bell, 48, 20, lambda u, v: mix(tone(bell(u, v).z), "3b4590", 0.35 * smooth(0.45, 0.70, v)), thick=0.004, firm=lambda u, v: mane_firm(bell(u, v).z))
m.sheet(lambda u, v: dome((u - 0.5) * 3.1, math.pi / 2 - v * (0.98 + 0.75 * (2 * u - 1) ** 6), -0.002), 24, 8, ROOT, thick=0.003)


def lock(middle, half, top, low, wave, phase, turn, lift, kick=0.006):
    """A wide lock of the hair behind her, drawn flat and then laid on the bell. It waves and ends in a hook towards `turn`.
    The edge on that side runs over the next lock and the other one goes under, so there is a single line between two."""
    x = middle * ROUND
    path = [Vector((x + wave * math.sin(phase + k * 1.25) * smooth(0, 2.5, k), top + (low + 0.016 - top) * k / 5, 0)) for k in range(6)]
    end = path[-1]
    path += [end + Vector((turn * 0.006, -0.013, 0)), end + Vector((turn * 0.021, -0.022, 0)), end + Vector((turn * 0.041, -0.010, 0))]
    size = [half * k for k in (0.30, 0.70, 0.95, 1.0, 0.92, 0.74, 0.53, 0.29, 0.004)]

    def flat(u, v):
        ahead = (spline(path, min(1.0, v + 0.01)) - spline(path, max(0.0, v - 0.01))).normalized()
        return spline(path, v) + Vector((-ahead.y, ahead.x, 0)) * spline(size, v) * (2 * u - 1)

    over = lambda u: u if turn > 0 else 1 - u

    def at(u, v):
        p = flat(u, v)
        rise = lift * (0.25 + 0.75 * smooth(0.0, 0.8, over(u))) * smooth(0.0, 0.35, v) + 0.0025 * math.sin(math.pi * u) * smooth(0.2, 0.6, v)
        return mane(p.x, p.y, rise + kick * smooth(0.6, 1.0, v) + 0.005 * smooth(0.72, 1.0, v)) # The hook runs over its neighbour.
    m.sheet(at, 10, 34, lambda u, v: mix(tone(at(u, v).z), "3b4590", 0.55 * smooth(0.42, 0.0, over(u)) * smooth(0.3, 0.65, v)), thick=lambda u, v: 0.001 + (0.003 * smooth(0.0, 0.25, v) + 0.006 * math.sin(math.pi * u) * smooth(0.35, 0.65, v)) * smooth(1.0, 0.75, v), firm=lambda u, v: mane_firm(at(u, v).z))


for middle, half, top, low, wave, phase, turn, lift in ((0.10, 0.031, 0.262, 0.092, 0.009, 0.4, 1, 0.0050), (-0.27, 0.031, 0.276, 0.085, 0.010, 2.6, -1, 0.0058), (0.46, 0.032, 0.284, 0.089, 0.011, 1.0, 1, 0.0062),
        (-0.64, 0.032, 0.266, 0.094, 0.011, 3.4, -1, 0.0064), (0.82, 0.032, 0.270, 0.099, 0.012, 0.2, 1, 0.0072), (-0.99, 0.032, 0.284, 0.091, 0.012, 2.9, -1, 0.0070),
        (1.14, 0.030, 0.288, 0.085, 0.013, 1.3, 1, 0.0080), (-1.28, 0.028, 0.284, 0.103, 0.013, 3.7, -1, 0.0078), (1.42, 0.022, 0.292, 0.122, 0.013, 0.6, 1, 0.0090), (-1.50, 0.020, 0.292, 0.128, 0.013, 3.2, -1, 0.0088)):
    lock(middle, half, top, low, wave, phase, turn, lift)


def line(points, width=0.0009):
    """A thin drawn line on the hair, without an outline of its own."""
    m.strand([p for p, _ in points], [0.0001, width, width * 1.1, width * 0.7, 0.0001], 0.0004, INK_HAIR, away, 16, 4, lambda t: spline([f for _, f in points], t), look="shine")


def away(p):
    d = p - (C + Vector((0, -0.006, 0)))
    d.z = max(d.z, 0.0)
    return d + Vector((0, 0.0001, 0))


def piece(left, right, lift, hem=((0, 0), (1, 0)), sink=0.010, hug=(0.0, 0.0), columns=10, bulge=0.003):
    """A piece of the bangs between two traced edges. hem gives how much longer it is along its width, which cuts its points;
    hug brings its left and right edges closer to the face."""
    left, right = ([Vector((x, y, 0)) for x, y in edge] for edge in (left, right))

    def longer(u):
        for (a, x), (b, y) in zip(hem, hem[1:]):
            if u <= b:
                return x + (y - x) * (u - a) / (b - a)

    def at(u, v):
        p = spline(left, v).lerp(spline(right, v), u) + Vector((0, longer(u) * smooth(0.45, 1.0, v), 0))
        low = smooth(0.40, 1.0, v)
        return front(p.x, p.y, lift * (0.6 + 0.4 * smooth(0.2, 0.6, v)) + bulge * math.sin(math.pi * u) * smooth(0.2, 0.6, v) - sink * low - (hug[0] * (1 - u) ** 3 + hug[1] * u ** 3) * smooth(0.25, 0.8, v))
    m.sheet(at, columns, 22, lambda u, v: tone(at(u, v).z + 0.012), thick=lambda u, v: 0.0032 - 0.0022 * smooth(0.75, 1.0, v), firm=lambda u, v: 1 - 0.2 * smooth(0.6, 1, v))


flip = lambda edge, dx=0, dy=0: [(744 - x + dx * k / (len(edge) - 1), y + dy * k / (len(edge) - 1)) for k, (x, y) in enumerate(edge)]
OUTER = ([(330, 158), (235, 186), (165, 250), (131, 322), (120, 395), (128, 462), (162, 522), (232, 556)], [(322, 172), (262, 250), (232, 330), (204, 400), (196, 450), (200, 500), (214, 535), (232, 556)])
INNER = ([(338, 160), (244, 215), (190, 290), (166, 360), (160, 430), (172, 482), (200, 514), (252, 526)], [(362, 166), (322, 215), (282, 262), (246, 306), (216, 352), (202, 420), (208, 486), (252, 526)])
piece(OUTER[0], OUTER[1], 0.0015, hug=(0, 0.006))
piece(flip(OUTER[1], -4, 5), flip(OUTER[0], -4, 5), 0.0015, hug=(0.006, 0))
piece(INNER[0], INNER[1], 0.0045, hug=(0, 0.012))
piece(flip(INNER[1], 5, -4), flip(INNER[0], 5, -4), 0.0045, hug=(0.012, 0))
# In the middle a single piece that ends in three uneven points above the eyes: the player looks at her from above, and
# whatever hangs lower hides her brows and makes her glare.
piece([(338, 157), (306, 212), (290, 258), (290, 292), (300, 320), (318, 344), (342, 362)], [(406, 157), (432, 212), (448, 258), (453, 292), (451, 318), (442, 338), (424, 352)], 0.0050,
    ((0, 0), (0.125, 15), (0.22, -4), (0.475, 40), (0.64, -12), (0.85, 24), (1, 0)), 0.013, columns=40, bulge=0.0022)

# Over the temples, between the bangs and the bell.
for s in (-1, 1):
    def temple(u, v):
        end = smooth(0.30, 1.0, v)
        inside = math.sin(math.pi * u) ** 0.6 * smooth(0.0, 0.35, v) # Its edges run under the pieces next to it.
        return dome(s * (1.00 + 0.72 * u - 0.69 * u * end), 0.55 - 1.12 * v + 0.12 * u * (1 - end), -0.004 + 0.0075 * inside + 0.005 * end)
    m.sheet(temple, 8, 12, lambda u, v: tone(temple(u, v).z + 0.008), thick=0.0032, firm=lambda u, v: 1 - 0.2 * smooth(0.6, 1, v))
hair_colour = lambda t, p, k: mix(tone(p.z), "333a7c", 0.4 * smooth(0.0, -0.9, k))
for s in (-1, 1):
    at = lambda px, py, y: Vector((traced(px, py).x * s, y, traced(px, py).z))
    # The short bright lock on each side of the collar, with its hook towards the bow, and a thin one that parts from it.
    bright = lambda t, p, k: mix(mix(MID, TIP, smooth(0.10, 0.70, t)), "4467b4", 0.35 * smooth(0.2, -0.9, k))
    m.strand([at(192, 490, 0.040), at(178, 548, 0.050), at(170, 598, 0.055), at(178, 640, 0.057), at(203, 657, 0.057), at(230, 642, 0.056)],
        [0.0095, 0.0120, 0.0122, 0.0098, 0.0058, 0.0003], [0.005, 0.0062, 0.0062, 0.0052, 0.0034, 0.0003], bright, lambda p: Vector((0.25 * s, 1, 0)), 26, 10, lambda t: 1 - 0.4 * smooth(0.3, 1, t))
    m.strand([at(176, 520, 0.042), at(158, 575, 0.050), at(152, 622, 0.052), at(162, 662, 0.052), at(182, 680, 0.051)],
        [0.0040, 0.0062, 0.0062, 0.0044, 0.0003], [0.003, 0.0045, 0.0045, 0.0030, 0.0003], bright, lambda p: Vector((0.25 * s, 1, 0)), 20, 8, lambda t: 1 - 0.4 * smooth(0.3, 1, t))
    # A loose thin one in front of the shoulder.
    m.strand([at(128, 455, -0.004), at(100, 520, -0.004), at(66, 590, -0.010), at(58, 650, -0.016), at(84, 700, -0.022)],
        [0.0025, 0.0036, 0.0040, 0.0036, 0.0010], [0.002, 0.0028, 0.0030, 0.0028, 0.0010], hair_colour, lambda p: Vector((0.5 * s, 0.8, 0)), 20, 8, lambda t: 1 - 0.7 * smooth(0.2, 1, t))
# The one hair that never obeys.
top = C + Vector((-0.004, 0.018, 0.106))
m.strand([top, top + Vector((-0.004, 0.006, 0.026)), top + Vector((0.012, 0.013, 0.047)), top + Vector((0.040, 0.021, 0.049)), top + Vector((0.063, 0.026, 0.032)), top + Vector((0.068, 0.028, 0.008))],
    [0.0040, 0.0048, 0.0064, 0.0070, 0.0052, 0.0004], [0.003, 0.0035, 0.004, 0.004, 0.003, 0.0004], lambda t, p, k: mix(ROOT, "5f6dba", t * 1.2), lambda p: p - (top + Vector((0.030, 0.0, 0.0))), 26, 8, lambda t: 1 - 0.55 * t)


# The shine, as blots laid on whatever hair is there.
tree = BVHTree.FromPolygons(m.points, m.faces)
for x, high, low, bend in ((0.020, 0.262, 0.178, 0.010), (-0.010, 0.232, 0.180, -0.007), (-0.078, 0.246, 0.186, 0.006), (0.088, 0.236, 0.176, -0.006)):
    fine = [(mane(x + bend * (k / 10) ** 2, high + (low - high) * k / 10, 0.05), mane_firm(high + (low - high) * k / 10)) for k in range(11)]
    line([(tree.ray_cast(q, Vector((-q.x, -0.006 - q.y, 0)))[0] + Vector((q.x, q.y + 0.006, 0)).normalized() * 0.0008, f) for q, f in fine])
# Lines drawn on the bangs, in the units of the sheet.
for edge in ([(300, 185), (252, 235), (215, 300), (190, 370), (182, 430)], [(452, 185), (490, 240), (522, 310), (546, 380), (554, 440)], [(362, 372), (347, 340), (337, 300), (338, 262)],
        [(400, 348), (410, 318), (411, 285), (402, 248), (380, 212)], [(196, 512), (182, 470), (180, 425)], [(552, 508), (564, 466), (566, 420)]):
    fine = [spline([Vector((x, y, 0)) for x, y in edge], k / 14) for k in range(15)]
    line([((tree.ray_cast(traced(k.x, k.y) + Vector((0, 0.3, 0)), Vector((0, -1, 0)))[0] or front(k.x, k.y)) + Vector((0, 0.0008, 0)), 1.0) for k in fine], 0.0006)
for az, el, wide, tall in ((0.10, 0.76, 0.0125, 0.0150), (-0.06, 0.74, 0.0050, 0.0088), (-0.155, 0.75, 0.0032, 0.0058), (0.60, 0.80, 0.0100, 0.0120), (0.74, 0.72, 0.0040, 0.0075),
        (-0.62, 0.80, 0.0070, 0.0100), (-0.76, 0.74, 0.0038, 0.0062), (2.30, 0.66, 0.0130, 0.0125), (2.50, 0.60, 0.0050, 0.0070), (2.62, 0.58, 0.0028, 0.0040), (-2.30, 0.66, 0.0130, 0.0125), (-2.50, 0.60, 0.0050, 0.0070), (-2.62, 0.58, 0.0028, 0.0040)):
    centre, eye = dome(az, el), C + Vector((0, 0, 0.01))
    out = (centre - eye).normalized()
    right = Vector((0, 0, 1)).cross(out).normalized()
    high = out.cross(right)
    rows = []
    for ring in range(4):
        rows.append([])
        for k in range(16):
            a = k * TAU / 16
            r = ring / 3 * (1 + 0.16 * math.sin(a * 2 + 0.7) + 0.10 * math.sin(a * 3))
            start = centre + out * 0.05 + right * math.cos(a) * wide * r + high * math.sin(a) * tall * r
            hit = tree.ray_cast(start, -out)[0] or centre
            rows[-1].append(m._point(hit + out * 0.0007, "8b90dc"))
    for ring in range(3):
        for k in range(16):
            m._face([rows[ring][k], rows[ring + 1][k], rows[ring + 1][(k + 1) % 16], rows[ring][(k + 1) % 16]], "shine")


m.looks = ["hair" if look == "paint" else look for look in m.looks]


# --- The maid's headdress, from ear to ear, and its bows.
def band(a, off, lean=0.0):
    """Around the head from side to side: a goes from -1 to 1."""
    t = a * 1.62
    return C + Vector((math.sin(t) * (0.1155 + off), 0.024 + lean - 0.020 * abs(a) ** 2, 0.004 + math.cos(t) * (0.109 + off)))


def ruffle(lean, tall, waves, shift):
    def at(u, v):
        a = u * 2 - 1
        puff = abs(math.sin((u * waves + shift) * math.pi)) ** 0.55 # Round scallops, gathered between one and the next.
        edge = math.sin(math.pi * u) ** 0.30
        return band(a, 0.004 + tall * v * edge * (0.66 + 0.34 * puff), (lean + (0.007 if lean > 0 else -0.007) * puff) * v)
    return at


def lace(times):
    """Colour and picture of a ruffle: dim where it is gathered, with lace at the free edge."""
    return {"colour": lambda u, v: mix(SHADE, "ffffff", smooth(0.0, 0.45, v)), "look": "cloth",
        "uv": lambda u, v: (0.5 + 0.5 * min(0.998, max(0.002, (u * times / 16) % 1.0 if times > 16 else u * times / 16)), 0.5 - 0.125 * min(0.98, max(0.02, v)))}


m.sheet(ruffle(0.016, 0.031, 11, 0.0), 121, 3, thick=0.002, **lace(16))
m.sheet(ruffle(-0.018, 0.026, 10, 0.0), 90, 3, thick=0.002, **lace(14))
m.strand([band(a / 6 - 1, 0.0035) for a in range(13)], 0.0062, 0.0042, NAVY, lambda p: p - C, 28, 6)
for s in (-1, 1):
    m.bow(C + Vector((0.124 * s, 0.030, 0.004)), 0.024, BLUE, (0.72 * s, 0.7, 0.1), GOLD, 0.55)
m.done()


# --- Ears: the fins of a whale, dark above and with a white scalloped edge below.
for s, name in ((-1, "Fin_L"), (1, "Fin_R")):
    root = C + Vector((0.112 * s, 0.006, -0.012))
    out, face = Vector((0.76 * s, -0.65, 0)), Vector((0.65 * s, 0.76, 0)) # Turned back, so that they are seen from the front and from the side.
    m = Maker(name, root, neck)

    def fin(drop, length, wide, back, teeth):
        def at(u, v):
            along = u * length
            chord = wide * (0.62 + 0.75 * math.sin(math.pi * min(1.0, u * 0.86 + 0.12))) * (1 - u ** 3.2)
            low = v * chord * (1 + (0.12 * abs(math.sin(u * teeth * math.pi)) if v > 0.9 else 0.0))
            return root + out * (along + 0.10 * low) + face * (back - 0.12 * low) + Vector((0, 0, 0.013 - 0.036 * u ** 1.4 - low - drop + 0.006 * math.sin(u * math.pi)))
        return at
    m.sheet(fin(0.002, 0.080, 0.033, -0.0015, 5), 24, 5, lambda u, v: mix(PALE, WHITE, v * 1.6), thick=0.003, firm=lambda u, v: 1 - 0.4 * u)
    m.sheet(fin(0.0, 0.086, 0.0195, 0.0022, 0), 16, 4, lambda u, v: mix("3d4486", "2a2e60", v * 0.9 + 0.2 * u), thick=0.0062, firm=lambda u, v: 1 - 0.4 * u)
    m.sheet(fin(0.0, 0.084, 0.0195, -0.0050, 0), 16, 4, lambda u, v: mix("3d4486", "2a2e60", v * 0.9 + 0.2 * u), thick=0.0030, firm=lambda u, v: 1 - 0.4 * u)
    m.done()

# --- Body: skirt over two petticoats, apron, bodice and collar.
m = Maker("Body")
WAIST, HEM = 0.150, 0.066


def skirt(az, v, off=0.0):
    """v is 0 at the waist and 1 at the hem; the folds open towards the hem."""
    r = 0.031 + 0.063 * v ** 0.78 + 0.003 * math.sin(az * 10) * v ** 1.5 + off
    return Vector((math.sin(az) * r, math.cos(az) * r * 0.93 - 0.002, WAIST - (WAIST - HEM) * v))


def skirt_firm(v):
    return 1 - 0.3 * min(1.0, v) ** 2


m.sheet(lambda u, v: skirt(u * TAU, v), 80, 8, lambda u, v: mix("c8cbe8", "ffffff", 0.35 + v + 0.35 * math.sin(u * TAU * 10)), "cloth", lambda u, v: (min(0.999, u), 1 - 0.36 * v), 0.0022, False, lambda u, v: skirt_firm(v))


def petticoat(r0, r1, z0, z1, waves, deep):
    def at(u, v):
        az = u * TAU + math.pi # The seam goes behind.
        r = r0 + (r1 - r0) * v ** 1.5 + deep * math.sin(az * waves) * v
        return Vector((math.sin(az) * r, math.cos(az) * r * 0.93 - 0.002, z0 + (z1 - z0) * v - 0.003 * v * abs(math.sin(az * waves / 2))))
    return at


m.sheet(petticoat(0.079, 0.102, 0.072, 0.0470, 20, 0.0040), 140, 3, thick=0.002, firm=lambda u, v: 0.7, **lace(48))
m.sheet(petticoat(0.070, 0.090, 0.066, 0.0385, 19, 0.0036), 95, 2, thick=0.002, firm=lambda u, v: 0.7, **lace(32))
# A dark lining, so that nothing shows from below.
m.sheet(lambda u, v: Vector((math.sin(u * TAU) * 0.078 * v, math.cos(u * TAU) * 0.072 * v, 0.072)), 28, 2, DARK, thick=0.002, wrap=True)


def outline(t):
    """The border of the apron from one end of the waist, around the bottom, to the other: (azimuth, v)."""
    a = math.pi * t
    k = abs(math.cos(a)) ** 0.62 * (1 if math.cos(a) > 0 else -1)
    return k * (0.70 + 0.22 * math.sin(a) ** 0.6), 0.02 + 0.80 * math.sin(a) ** 0.72


def apron_at(u, v):
    az, low = outline(u)
    return skirt(az * v + 0.70 * (1 - 2 * u) * (1 - v), low * v + 0.02 * (1 - v), 0.0045)


def apron_uv(u, v):
    p = apron_at(u, v)
    return min(0.49, max(0.01, 0.25 - p.x / 0.150 * 0.5)), min(0.49, max(0.01, 0.25 + (p.z - 0.116) / 0.150 * 0.5))


m.sheet(apron_at, 36, 8, "ffffff", "cloth", apron_uv, 0.002, firm=lambda u, v: skirt_firm(outline(u)[1] * v + 0.02 * (1 - v)))


def apron_frill(u, v):
    az, low = outline(0.03 + u * 0.94)
    grow = 1 + 0.115 * v
    return skirt(az * grow, min(1.0, 0.02 + (low - 0.02) * grow + 0.045 * v), 0.0052 + 0.0036 * math.sin(u * 26 * TAU) * v + 0.002 * v)


m.sheet(apron_frill, 130, 2, thick=0.0018, firm=lambda u, v: skirt_firm(outline(0.03 + u * 0.94)[1] * (1 + 0.115 * v) + 0.045 * v), **lace(24))
for s in (-1, 1): # Gold bows on the skirt, and the big white one behind.
    sewn = len(m.points)
    m.bow(skirt(0.98 * s, 0.86, 0.007), 0.0105, GOLD, skirt(0.98 * s, 1.0) - skirt(0.98 * s, 0.0) + Vector((0, 0, 0.09)), "f6dca0", 1.3)
    m.colours[sewn:] = [(*c[:3], skirt_firm(0.86)) for c in m.colours[sewn:]] # They sway as much as the cloth they are sewn on.
m.bow((0, -0.040, 0.152), 0.040, WHITE, (0, -1, 0.15), SHADE, 1.25, firm=0.5)
# Bodice.
m.strand([(0, -0.001, 0.146), (0, -0.001, 0.165), (0, -0.002, 0.185), (0, -0.002, 0.204), (0, -0.002, 0.214)], [0.0325, 0.0335, 0.0375, 0.027, 0.014], [0.029, 0.029, 0.0305, 0.024, 0.014], NAVY, None, 12, 24)


def chest(x, z, off=0.0):
    k = (z - 0.146) / 0.058
    wide, deep = 0.0325 + 0.005 * math.sin(math.pi * min(1, k * 0.8)), 0.029 + 0.0025 * math.sin(math.pi * min(1, k * 0.8))
    a = x / wide
    return Vector((math.sin(a) * (wide + off), math.cos(a) * (deep + off) - 0.0015, z))


m.sheet(lambda u, v: chest((u - 0.5) * (0.034 + 0.008 * v), 0.151 + 0.040 * v, 0.0022), 14, 8, lambda u, v: mix(SHADE, WHITE, 0.55 + 0.45 * math.sin(u * 7 * TAU)), thick=0.002)
for z in (0.163, 0.174):
    m.ball(0.0023, chest(0, z, 0.004), DARK, 8, 6)
m.strand([Vector((math.sin(a) * 0.0355, math.cos(a) * 0.0325 - 0.002, 0.1515)) for a in [k * TAU / 16 for k in range(17)]], 0.0062, 0.0022, WHITE, lambda p: Vector((p.x, p.y, 0)), 32, 8)
for s in (-1, 1): # The frills over her shoulders, from the waist in front to the waist behind.
    def strap(u, v):
        a = u * math.pi
        middle = Vector((s * (0.017 + 0.011 * math.sin(a)), 0.033 * math.cos(a) - 0.002, 0.154 + 0.049 * math.sin(a) ** 0.75))
        return middle + Vector((s * (0.001 + 0.0165 * v * (0.35 + 0.65 * math.sin(a))), math.cos(a) * 0.004 * v, (0.0060 * math.sin(a) - 0.002) * v + 0.0030 * math.sin(u * 9 * TAU) * v))
    m.sheet(strap, 54, 4, thick=0.002, **lace(10))
    m.sheet(lambda u, v: Vector((s * (0.0015 + 0.019 * u), 0.0285 - 0.016 * u * u + 0.002 * v, 0.2035 - 0.012 * v * (1 - 0.35 * u))), 6, 3, WHITE, thick=0.002)
m.bow((0, 0.0335, 0.1885), 0.0215, NAVY, (0, 1, 0.12), DARK, 0.85, trim=GOLD)
m.ball((0.0066, 0.0045, 0.0066), (0, 0.0395, 0.189), GOLD, 14, 8)
m.ball((0.0048, 0.0045, 0.0048), (0, 0.0418, 0.189), lambda p: mix("3f7fc4", PALE, smooth(0.186, 0.194, p.z)), 12, 8)
m.done()

# --- Tail: out from under the bow, down and up again on her right.
T = Vector((0, -0.045, 0.135))
m = Maker("Tail", T)
path = [T, T + Vector((-0.012, -0.045, -0.028)), T + Vector((-0.045, -0.072, -0.066)), T + Vector((-0.104, -0.070, -0.076)), T + Vector((-0.146, -0.052, -0.046)), T + Vector((-0.164, -0.047, -0.027))]
tail_colour = lambda t, p, k: mix(mix("343a7a", "4358a8", t), BLUE, smooth(0.6, 1.0, t))
m.strand(path, [0.021, 0.025, 0.021, 0.0125, 0.0080, 0.0015], [0.019, 0.022, 0.018, 0.010, 0.0055, 0.0012], tail_colour, lambda p: (0, 0, 1), 20, 12, lambda t: 1 - 0.7 * t * t)
end, along = path[-2], Vector((-0.66, 0.20, 0.72)).normalized()
flat = Vector((0.30, 0.94, 0.0)).normalized()
across = along.cross(flat).normalized()
for s in (-1, 1):
    def fluke(u, v):
        # From the root to the point; v goes from the leading edge to the trailing one.
        chord = 0.056 * (1 - u) ** 0.72 * (0.72 + 0.5 * math.sin(math.pi * min(1, u + 0.2)))
        lead = across * s * 0.064 * u ** 0.9 + along * (-0.014 + 0.062 * u ** 1.2)
        return end + lead + along * chord * (v - 0.12) - across * s * 0.010 * v * u + flat * 0.006 * math.sin(math.pi * u)
    m.sheet(fluke, 16, 7, lambda u, v: mix(mix("3b56aa", BLUE, u * 0.9 + 0.25 * v), "9ad6f4", smooth(0.55, 1.0, v) * 0.75), thick=0.0058, firm=lambda u, v: 0.30 - 0.25 * u)
m.done()

# --- Arms a little open, and legs that hang.
for s, side in ((-1, "L"), (1, "R")):
    x = lambda a, b, c: Vector((a * s, b, c))
    m = Maker("Hand_" + side, (0.033 * s, -0.002, 0.190))
    m.strand([x(0.028, -0.002, 0.190), x(0.043, 0.000, 0.183), x(0.058, 0.005, 0.166), x(0.070, 0.011, 0.149), x(0.076, 0.014, 0.139)], [0.0120, 0.0170, 0.0175, 0.0150, 0.0135], [0.0120, 0.0165, 0.0170, 0.0145, 0.0130], lambda t, p, k: mix(NAVY, "3a3f7c", 0.5 + 0.5 * k), None, 14, 14)
    way = (x(0.076, 0.014, 0.139) - x(0.066, 0.009, 0.155)).normalized()
    one = way.cross(Vector((0, 1, 0))).normalized()
    two = way.cross(one)
    m.loop(lambda t: x(0.0745, 0.0135, 0.1415) + (one * math.cos(t * TAU) + two * math.sin(t * TAU)) * 0.0146, 0.0011, GOLD, 20, 6)
    m.sheet(lambda u, v: x(0.075, 0.0135, 0.1405) + way * (0.0085 * v + 0.0012 * abs(math.sin(u * TAU * 5)) * v) + (one * math.cos(u * TAU) + two * math.sin(u * TAU)) * (0.0125 + 0.0062 * v + 0.0014 * math.sin(u * TAU * 10) * v), 60, 3, thick=0.0018, **lace(10))
    hand = x(0.0835, 0.0175, 0.1265)
    m.ball((0.0112, 0.0098, 0.0125), hand, SKIN, 14, 10, basis=(one, two, way))
    m.strand([hand + Vector((-0.004 * s, 0.006, 0.004)), hand + Vector((-0.010 * s, 0.011, 0.001)), hand + Vector((-0.0125 * s, 0.0125, -0.003))], [0.0042, 0.0044, 0.0032], [0.0042, 0.0044, 0.0032], SKIN, None, 6, 8)
    m.done()
    m = Maker("Foot_" + side, (0.023 * s, -0.002, 0.078))
    m.strand([x(0.022, -0.002, 0.080), x(0.0225, -0.001, 0.055), x(0.023, -0.002, 0.030), x(0.023, -0.002, 0.014)], [0.0145, 0.0135, 0.0118, 0.0112], [0.0145, 0.0135, 0.0118, 0.0112], lambda t, p, k: mix(SHADE, WHITE, t * 1.6), None, 8, 14)
    shoe = lambda t, p, k: mix("1f2248", "3a3f78", 0.5 + 0.5 * k)
    m.strand([x(0.023, -0.0165, 0.0125), x(0.023, -0.010, 0.0130), x(0.0235, 0.004, 0.0120), x(0.024, 0.017, 0.0105), x(0.024, 0.0265, 0.0090)], [0.0080, 0.0142, 0.0150, 0.0158, 0.0070], [0.0070, 0.0105, 0.0095, 0.0092, 0.0050], shoe, lambda p: (0, 0, 1), 14, 14)
    m.strand([x(0.0095, -0.001, 0.0185), x(0.0145, 0.007, 0.0265), x(0.0235, 0.0105, 0.0285), x(0.0325, 0.007, 0.0265), x(0.0375, -0.001, 0.0185)], 0.0030, 0.0014, shoe, lambda p: p - x(0.0235, -0.002, 0.012), 12, 6)
    m.ball((0.0030, 0.0022, 0.0030), x(0.0325, 0.0085, 0.0262), GOLD, 8, 6)
    for p in m.points:
        p.z -= 0.014 * smooth(0.078, 0.030, p.z)
    m.done()

# --- What she wears as she learns.
def frame_at(p, n, turn):
    """Axes of something flat against the hair at p."""
    n = n.normalized()
    a = Vector((0, 0, 1)).cross(n).normalized()
    b = n.cross(a)
    return a * math.cos(turn) + b * math.sin(turn), n, b * math.cos(turn) - a * math.sin(turn)


m = Maker("Stage0", neck.location, neck)
spot = dome(-0.62, 0.52, 0.0125)
for turn in (0.75, -0.75):
    axes = frame_at(spot, spot - C, turn)
    m.sheet(lambda u, v: spot + axes[0] * (u - 0.5) * 0.036 + axes[2] * (v - 0.5) * 0.0115 - axes[1] * ((u - 0.5) ** 2 * 0.011), 8, 2, lambda u, v: mix("f7dcae", "e9bf86", 1.0 if 0.33 < u < 0.67 else 0.0), thick=0.0028)
m.done()
m = Maker("Stage1", neck.location, neck)
spot = dome(-0.72, 0.42, 0.0135)
axes = frame_at(spot, spot - C, 0.5)
m.box((0.044, 0.0035, 0.0145), spot, "2f9a68", axes)
m.box((0.040, 0.0038, 0.0030), spot - axes[2] * 0.0068, GOLD, axes)
for k in range(4):
    m.box((0.0066, 0.0050, 0.0072), spot + axes[0] * (k - 1.5) * 0.0098 + axes[2] * 0.0012, "20253f", axes)
m.done()


m = Maker("Stage2", neck.location, neck)
spot = dome(-0.72, 0.44, 0.0135)
axes = frame_at(spot, spot - C, 0.2)
tips = [spot + (axes[0] * math.sin(k * math.pi / 5) + axes[2] * math.cos(k * math.pi / 5)) * (0.0165 if k % 2 == 0 else 0.0080) for k in range(10)]
front_mid, back_mid = m._point(spot + axes[1] * 0.0050, "fbe7b0"), m._point(spot - axes[1] * 0.0030, GOLD)
rim = [m._point(p, GOLD) for p in tips]
for k in range(10):
    m._face([front_mid, rim[k], rim[(k + 1) % 10]], "paint")
    m._face([back_mid, rim[(k + 1) % 10], rim[k]], "paint")
m.done()
m = Maker("Stage3", neck.location, neck)
base = C + Vector((-0.046, 0.004, 0.128))
up = Vector((-0.42, 0.10, 1)).normalized()
one = up.cross(Vector((0, 1, 0))).normalized()
two = up.cross(one)
m.strand([base - up * 0.012, base, base + up * 0.016], [0.045, 0.044, 0.041], [0.045, 0.044, 0.041], "24274f", lambda p: one, 4, 24)
a, b = (one + two).normalized(), (two - one).normalized()
m.box((0.100, 0.100, 0.0055), base + up * 0.0185, "2f3368", (a, b, up))
m.ball((0.0045, 0.0045, 0.003), base + up * 0.0225, GOLD, 10, 6)
corner = max((base + up * 0.0225 + a * i * 0.049 + b * j * 0.049 for i in (-1, 1) for j in (-1, 1)), key=lambda p: p.y - p.x)
m.strand([base + up * 0.0235, base.lerp(corner, 0.55) + up * 0.0125, corner + up * 0.001, corner - up * 0.026], 0.0014, 0.0014, GOLD, lambda p: up + Vector((0, 0.01, 0)), 14, 6, lambda t: 1 - 0.3 * t)
m.strand([corner - up * 0.024, corner - up * 0.032, corner - up * 0.046], [0.0030, 0.0042, 0.0058], [0.0030, 0.0042, 0.0058], "f3cf7a", lambda p: Vector((0, 1, 0)), 5, 10, lambda t: 0.7 - 0.3 * t)
m.done()

OUT.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True, export_image_format="NONE", export_apply=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
print("SAVED", OUT.name, OUT.stat().st_size // 1024, "KB", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH"},
    sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" for p in o.data.polygons), "triangles")
