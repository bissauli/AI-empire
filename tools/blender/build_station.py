"""Builds the player's computer, the courier's van and her parcel.

blender -b --factory-startup --python tools/blender/build_station.py [-- workstation van van_wheel parcel parcel_ink]

Same pieces, colours and soft shadows as build_garage.py, in the game's coordinates (metres, Y up).
The workstation stands on the desk and looks towards +Z, where the player is. The van leads towards -X.
"""
import math, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bmesh
from mathutils import Matrix, Vector
from build_garage import CORAL, CREAM, DARK, OAK, ORANGE, STEEL, TEAL, WALNUT, WHITE, Kit, at, finish

BLACK, SHELL, GOLD = "1c1f24", "efe7da", "e8c04f"


def rounded(k, size, where, mat, code, bevel, bend=0.0, cols=0, segments=3, region=None, shape=None):
    """A box with round edges. `bend`: radius of a curve about the vertical axis, its ends towards +Z. `shape`: moves each point."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal((*size, 1)))
    if bevel:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(bevel, min(size) * 0.49), segments=segments, profile=0.5, affect="EDGES")
    for i in range(1, cols):
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=((i / cols - 0.5) * size[0], 0, 0), plane_no=(1, 0, 0))
    for v in bm.verts:
        if shape:
            v.co = Vector(shape(v.co))
        if bend:
            a = v.co.x / bend
            v.co = Vector((math.sin(a) * (bend - v.co.z), v.co.y, bend - math.cos(a) * (bend - v.co.z)))
    k.add(bm, mat, code, where if isinstance(where, Matrix) else at(*where), None, region)


def ring(k, radius, thick, where, mat, code, seg=28):
    points = [where @ Vector((math.cos(i / seg * math.tau) * radius, math.sin(i / seg * math.tau) * radius, 0)) for i in range(seg + 1)]
    k.tube(points, thick, mat, code, 8)


def paw(k, size, where, code, depth=0.002):
    start = len(k.bm.faces)

    def spot(x, y, rx, ry):
        k.slab([(x + math.cos(i / 16 * math.tau) * rx, y + math.sin(i / 16 * math.tau) * ry) for i in range(16)], depth, where, "plain", code)
    spot(0, -0.16 * size, 0.30 * size, 0.24 * size)
    for x, y in ((-0.36, 0.12), (-0.13, 0.32), (0.13, 0.32), (0.36, 0.12)):
        spot(x * size, y * size, 0.105 * size, 0.14 * size)
    k.printed.append((start, len(k.bm.faces)))


# The player's computer

def monitor(k):
    """A curved wide screen on an oak and steel stand, with a webcam on top and a sound bar under it."""
    x, z, y, bend = -0.03, -0.20, 0.300, 1.35
    face = at(x, y, z, 0, -3)
    w, h = 0.82, 0.352
    rounded(k, (w, h, 0.016), face @ at(0, 0, -0.010), "metal", BLACK, 0.006, bend, 28)
    rounded(k, (w - 0.05, h - 0.06, 0.022), face @ at(0, 0, -0.026), "plain", DARK, 0.010, bend, 20)
    rounded(k, (w - 0.018, h - 0.030, 0.0012), face @ at(0, 0.006, -0.0012), "screen", "ffffff", 0, bend, 32, region=(0, 0, 1, 1))
    rounded(k, (0.055, 0.005, 0.0012), face @ at(0, -h / 2 + 0.0085, -0.0012), "plain", "aab4bd", 0, bend)
    k.ball(0.0022, face @ at(0.36, -h / 2 + 0.0085, 0.046), "glow", "7fffd0", 8)
    # Light on the wall behind it, and the ribs of its back.
    rounded(k, (0.50, 0.010, 0.004), face @ at(0, 0.10, -0.040), "glow", "ffb36b", 0, bend, 12)
    rounded(k, (0.50, 0.010, 0.004), face @ at(0, -0.10, -0.040), "glow", "ffb36b", 0, bend, 12)
    k.rod(0.058, 0.020, face @ at(0, 0, -0.056, 0, 90), "metal", STEEL, 28, 0.004)
    # The stand.
    rounded(k, (0.050, 0.300, 0.020), (x, 0.168, z - 0.068, 0, 4), "metal", "c9ced2", 0.007)
    rounded(k, (0.030, 0.060, 0.024), (x, 0.055, z - 0.070), "plain", BLACK, 0.006)
    rounded(k, (0.300, 0.016, 0.200), (x, 0.0085, z - 0.030), "wood", OAK, 0.007)
    rounded(k, (0.200, 0.004, 0.110), (x, 0.0180, z - 0.040), "metal", "c9ced2", 0.0018)
    # Webcam.
    top = face @ at(0, h / 2 + 0.018, -0.006)
    rounded(k, (0.078, 0.026, 0.024), top, "plain", BLACK, 0.010)
    k.rod(0.0095, 0.005, top @ at(0, 0, 0.0105, 0, 90), "metal", STEEL, 20, 0.001)
    k.ball(0.0065, top @ at(0, 0, 0.0135), "gloss", "14202c", 14, 0.5)
    k.ball(0.0016, top @ at(0.022, 0, 0.0122), "glow", "7dff9a", 8)
    for s in (-1, 1): # It has ears, like everything here.
        k.slab([(s * 0.012, 0), (s * 0.034, 0), (s * 0.029, 0.018)], 0.008, top @ at(0, 0.011, -0.004), "plain", BLACK, 0.0015)
    # Sound bar.
    rounded(k, (0.440, 0.052, 0.056), (x, 0.045, z + 0.062), "plain", "3d444c", 0.020, 0, 0, 4)
    for s in (-1, 1):
        rounded(k, (0.012, 0.056, 0.060), (x + s * 0.222, 0.045, z + 0.062), "wood", WALNUT, 0.006)
        k.rod(0.008, 0.014, (x + s * 0.16, 0.0, z + 0.062), "plain", BLACK, 12)
    k.rod(0.011, 0.006, (x + 0.17, 0.069, z + 0.062), "metal", GOLD, 18, 0.0015)
    # Its cables go down behind the desk.
    k.tube([(x + 0.03, 0.22, z - 0.075), (x + 0.05, 0.12, z - 0.12), (x + 0.09, 0.012, z - 0.13), (x + 0.24, 0.006, z - 0.17), (x + 0.42, 0.012, z - 0.20)], 0.0032, "plain", BLACK, 8)
    k.tube([(x - 0.03, 0.22, z - 0.075), (x - 0.04, 0.10, z - 0.13), (x - 0.06, 0.006, z - 0.16), (x - 0.10, 0.004, z - 0.25)], 0.0030, "plain", "7a3a2c", 8)


def tower(k):
    """A pale case with a walnut front and a glass side. Its fans are the pack's own; the game puts them in."""
    w, h, d = 0.205, 0.430, 0.400
    where = at(*TOWER)

    def box(size, p, mat, code, bevel=0.003, *turn):
        rounded(k, size, where @ at(*p, *turn), mat, code, bevel, 0, 0, 2)
    foot = 0.014
    for x in (-1, 1):
        for z in (-1, 1):
            k.rod(0.013, foot, where @ at(x * 0.078, 0, z * 0.165), "plain", BLACK, 14)
    y0, y1 = foot, foot + h
    box((w, 0.012, d), (0, y0 + 0.006, 0), "metal", SHELL, 0.004)
    box((w, 0.014, d), (0, y1 - 0.007, 0), "metal", SHELL, 0.005)
    box((0.006, h - 0.02, d - 0.012), (w / 2 - 0.003, y0 + h / 2, 0), "metal", SHELL, 0.002)
    box((w, h - 0.02, 0.006), (0, y0 + h / 2, -d / 2 + 0.003), "metal", SHELL, 0.002)
    for z in (-1, 1): # Pillars on the glass side.
        box((0.010, h - 0.02, 0.014), (-w / 2 + 0.005, y0 + h / 2, z * (d / 2 - 0.007)), "metal", SHELL, 0.003)
    box((0.003, h - 0.030, d - 0.030), (-w / 2 + 0.0035, y0 + h / 2, 0), "glass", "dff3ff", 0)
    for y in (-1, 1):
        for z in (-1, 1):
            k.rod(0.0055, 0.005, where @ at(-w / 2 + 0.002, y0 + h / 2 + y * 0.188, z * 0.172, roll=90), "metal", GOLD, 14, 0.001)
    # Front: a frame with upright slats, and dark mesh behind them.
    front = d / 2
    for x in (-1, 1):
        box((0.012, h, 0.020), (x * (w / 2 - 0.006), y0 + h / 2, front + 0.004), "metal", SHELL, 0.004)
    for y in (y0 + 0.008, y1 - 0.008):
        box((w - 0.012, 0.016, 0.020), (0, y, front + 0.004), "metal", SHELL, 0.004)
    box((w - 0.02, h - 0.03, 0.002), (0, y0 + h / 2, front - 0.008), "pegs", "33302e", 0)
    n = 11
    for i in range(n):
        box((0.0085, h - 0.034, 0.013), ((i - (n - 1) / 2) * 0.0166, y0 + h / 2, front + 0.004), "plain", WALNUT if i % 2 else "94683f", 0.0025)
    # The top: vents, buttons and sockets.
    for i in range(14):
        box((0.130, 0.0016, 0.006), (0, y1 + 0.0004, -0.165 + i * 0.0165), "plain", BLACK, 0)
    k.rod(0.010, 0.004, where @ at(-0.070, y1 - 0.001, 0.165), "metal", GOLD, 22, 0.001)
    ring(k, 0.0122, 0.0011, where @ at(-0.070, y1 + 0.0008, 0.165, 0, 90), "glow", "8fe9ff", 24)
    for i in range(2):
        box((0.0135, 0.002, 0.0062), (-0.034 + i * 0.022, y1 + 0.0002, 0.165), "plain", "2f7fd0", 0)
    box((0.009, 0.002, 0.0034), (0.010, y1 + 0.0002, 0.165), "plain", BLACK, 0)
    k.rod(0.0032, 0.0022, where @ at(0.030, y1 - 0.0012, 0.165), "metal", GOLD, 14, 0.0005)
    for s in (-1, 1): # The ears.
        k.slab([(s * 0.034, 0), (s * 0.092, 0), (s * 0.082, 0.046)], 0.012, where @ at(0, y1 - 0.002, front - 0.012), "metal", SHELL, 0.003)
        k.slab([(s * 0.047, 0.006), (s * 0.086, 0.006), (s * 0.079, 0.035)], 0.002, where @ at(0, y1 - 0.002, front - 0.001), "plain", "e9a58f")
    # What is seen through the glass. The board hangs from the closed side.
    board = w / 2 - 0.018
    box((w - 0.016, 0.085, d - 0.030), (0, y0 + 0.055, 0), "metal", "d9d0c2", 0.003)
    box((0.002, 0.036, 0.090), (-w / 2 + 0.0085, y0 + 0.052, 0.05), "plain", CORAL, 0)
    box((0.003, 0.290, 0.235), (board, y0 + 0.258, -0.055), "plain", "1d2b33", 0)
    box((0.010, 0.120, 0.030), (board - 0.006, y0 + 0.320, -0.150), "metal", "c9ced2", 0.002)
    box((0.010, 0.030, 0.100), (board - 0.006, y0 + 0.385, -0.090), "metal", "c9ced2", 0.002)
    for i in range(4): # Memory with a strip of light.
        box((0.036, 0.120, 0.006), (board - 0.020, y0 + 0.325, 0.010 + i * 0.0105), "metal", "3a4149", 0.0012)
        box((0.004, 0.116, 0.0066), (board - 0.039, y0 + 0.325, 0.010 + i * 0.0105), "glow", ["ffd28a", "ffb48a", "ff9aa0", "e59bff"][i], 0)
    # Pump of the liquid cooler, with a cat's face, and its hoses.
    pump = where @ at(board - 0.004, y0 + 0.325, -0.060, roll=90)
    k.rod(0.036, 0.040, pump, "plain", BLACK, 28, 0.004)
    face = where @ at(board - 0.0455, y0 + 0.325, -0.060, -90)
    ring(k, 0.032, 0.0018, face, "glow", "8fe9ff")
    paw(k, 0.034, face, "ffd9a8", 0.001)
    for s in (-1, 1):
        k.tube([where @ Vector(p) for p in ((board - 0.020, y0 + 0.355, -0.060 + s * 0.012), (board - 0.045, y0 + 0.385, -0.050 + s * 0.016), (board - 0.075, y0 + 0.398, -0.010 + s * 0.016), (board - 0.080, y0 + 0.402, 0.040 + s * 0.016))], 0.0062, "plain", BLACK, 10)
    box((0.120, 0.026, 0.260), (0, y1 - 0.030, 0.005), "metal", "2a2e34", 0.003)
    # Graphics card, two fans down and its name lit on the edge.
    card = y0 + 0.195
    box((0.118, 0.044, 0.285), (board - 0.064, card, -0.028), "metal", "e9e4da", 0.006)
    box((0.118, 0.004, 0.287), (board - 0.064, card + 0.024, -0.028), "metal", "39414a", 0.001)
    box((0.002, 0.010, 0.110), (board - 0.1240, card + 0.006, -0.05), "glow", "ffcf87", 0)
    for z in (-0.095, 0.0, 0.095):
        k.rod(0.040, 0.004, where @ at(board - 0.064, card - 0.0255, z - 0.028), "plain", BLACK, 24, 0.001)
    k.tube([where @ Vector(p) for p in ((board - 0.118, card + 0.006, 0.075), (board - 0.128, card - 0.010, 0.105), (board - 0.110, card - 0.050, 0.120), (board - 0.085, y0 + 0.098, 0.122))], 0.0060, "fabric", CORAL, 10)
    box((0.012, 0.006, 0.300), (-w / 2 + 0.018, y1 - 0.0195, 0), "glow", "ffd9a8", 0)


def keyboard(k):
    """A small mechanical keyboard with a coiled cable."""
    where = at(-0.10, 0.007, 0.215, 0, 0)
    pitch = 0.0190
    rows = [
        [("e", 1), ("", .25)] + [("c", 1)] * 12 + [("", .25), ("m", 1.5)], [("c", 1)] * 13 + [("m", 2), ("m", 1)], [("m", 1.5)] + [("c", 1)] * 12 + [("c", 1.5), ("m", 1)],
        [("m", 1.75)] + [("c", 1)] * 11 + [("e", 2.25), ("m", 1)], [("m", 2.25)] + [("c", 1)] * 10 + [("m", 1.75), ("e", 1), ("m", 1)], [("m", 1.25)] * 3 + [("c", 6.25)] + [("m", 1)] * 3 + [("e", 1)] * 3,
    ]
    wide, deep = 16 * pitch + 0.012, 6 * pitch + 0.012
    rounded(k, (wide, 0.018, deep), where @ at(0, 0.006, 0, 0, 4), "metal", TEAL, 0.006)
    rounded(k, (wide - 0.010, 0.002, deep - 0.010), where @ at(0, 0.0150, 0, 0, 4), "plain", "2a3a42", 0)
    colors = {"c": "f3ecdf", "m": "8fb4bb", "e": CORAL}
    for r, row in enumerate(rows):
        x = -8 * pitch
        lift = [0.0022, 0.0014, 0.0006, 0.0, 0.0004, 0.0008][r]
        for code, units in row:
            if code:
                w, d, t = units * pitch - 0.0014, pitch - 0.0014, 0.0085
                middle = where @ at(0, 0.0205 + lift, 0, 0, 4) @ at(x + units * pitch / 2, 0, (r - 2.5) * pitch)
                # Narrower at the top and hollowed, as a keycap is.
                rounded(k, (w, t, d), middle, "plain", colors[code], 0.0016, 0, 0, 2,
                        shape=lambda p, w=w, d=d, t=t: (p.x - math.copysign(0.0020, p.x) * (p.y / t + 0.5), p.y, p.z - math.copysign(0.0022, p.z) * (p.y / t + 0.5) - 0.0010 * (p.y / t + 0.5)))
            x += units * pitch
    start = where @ Vector((0.07, 0.008, -deep / 2))
    line = [start, start + Vector((0, 0, -0.012))]
    turns, a, b = 13, start + Vector((0.004, 0.004, -0.020)), start + Vector((0.120, 0.004, -0.040))
    for i in range(turns * 12 + 1):
        t = i / (turns * 12)
        angle = t * turns * math.tau
        line.append(a.lerp(b, t) + Vector((0, math.cos(angle) * 0.0065 , 0)) + Vector((0.16, 0, 0.98)) * math.sin(angle) * 0.0065)
    line += [b + Vector((0.02, -0.006, -0.010)), b + Vector((0.05, -0.008, -0.05)), b + Vector((0.09, -0.009, -0.10)), b + Vector((0.13, -0.009, -0.17)), b + Vector((0.15, -0.009, -0.30)), b + Vector((0.15, -0.009, -0.50))]
    k.tube(line, 0.0019, "plain", CORAL, 6)


def mouse(k):
    where = at(0.185, 0.0055, 0.225, -6)
    size = (0.062, 0.038, 0.108)

    def shape(p):
        z = p.z / size[2]
        up = p.y / size[1] + 0.5
        waist = 1 - 0.10 * math.cos(z * math.pi) ** 2 * (1 - up)
        return p.x * waist * (1 - 0.22 * up), (up * (1 - 0.9 * (z - 0.12) ** 2 * 1.6)) * size[1], p.z * (1 - 0.10 * up)
    rounded(k, size, where, "plain", "f3ecdf", 0.018, 0, 6, 6, shape=shape)
    rounded(k, (0.0014, 0.004, 0.044), where @ at(0, 0.0325, -0.026, 0, -11), "plain", BLACK, 0)
    k.rod(0.0088, 0.0075, where @ at(0.00375, 0.0285, -0.028, roll=90), "plain", CORAL, 18, 0.0015)
    for i in range(2):
        rounded(k, (0.004, 0.006, 0.017), where @ at(-0.0272, 0.021, -0.012 + i * 0.020), "plain", TEAL, 0.0015)
    rounded(k, (0.056, 0.003, 0.100), where @ at(0, 0.0012, 0), "glow", "ffcf87", 0.001)


def headset(k):
    """Hung on an oak stand, with ears."""
    where = at(-0.505, 0, -0.06, 22)
    k.rod(0.052, 0.014, where, "wood", OAK, 32, 0.005)
    k.rod(0.008, 0.245, where @ at(0, 0.012, 0), "metal", "c9ced2", 16)
    rounded(k, (0.060, 0.020, 0.030), where @ at(0, 0.262, 0), "wood", OAK, 0.009)
    top, r = 0.186, 0.088
    band = [where @ Vector((math.sin(a) * r, top + math.cos(a) * r * 1.05, 0)) for a in [math.radians(i * 9 - 99) for i in range(23)]]
    for dz in (-0.007, 0, 0.007):
        k.tube([p + (where.to_3x3() @ Vector((0, 0, dz))) for p in band], 0.0052, "plain", SHELL, 10)
    k.tube([where @ Vector((math.sin(a) * (r - 0.010), top + math.cos(a) * (r * 1.05 - 0.010), 0)) for a in [math.radians(i * 8 - 48) for i in range(13)]], 0.0075, "fabric", CORAL, 10)
    for s in (-1, 1):
        cup = where @ at(s * 0.086, 0.150, 0, 0, 0, -s * 6)
        rounded(k, (0.030, 0.082, 0.070), cup, "plain", SHELL, 0.014, 0, 0, 5)
        rounded(k, (0.020, 0.078, 0.066), cup @ at(-s * 0.022, 0, 0), "fabric", "3d444c", 0.0095, 0, 0, 4)
        ring(k, 0.021, 0.0016, cup @ at(s * 0.0152, 0, 0, 90), "glow", "ffcf87", 24)
        k.slab([(-0.024, 0), (0.024, 0), (s * 0.006, 0.036)], 0.010, where @ at(s * 0.050, top + 0.072, -0.005, 0, 0, -s * 30), "plain", SHELL, 0.002)
        k.slab([(-0.014, 0.005), (0.014, 0.005), (s * 0.004, 0.026)], 0.0014, where @ at(s * 0.050, top + 0.072, 0.0052, 0, 0, -s * 30), "plain", "e9a58f")


TOWER = (0.520, 0, -0.165, 28)


def workstation():
    k = Kit("Workstation")
    monitor(k)
    tower(k)
    keyboard(k)
    mouse(k)
    headset(k)
    finish([k], 0.16)


# The courier's van

WHEELS = (-1.05, 0.98)
BODY = "f2e7d2"
PAINT = "e8792b"


def side(points, arches=True):
    """The outline of the van from the side, with the holes of its wheels."""
    low = 0.36
    bottom = []
    for x in WHEELS if arches else ():
        r = 0.405
        start = math.asin((low - 0.32) / r)
        bottom += [(x - math.cos(start + (math.pi - 2 * start) * i / 14) * r, 0.32 + math.sin(start + (math.pi - 2 * start) * i / 14) * r) for i in range(15)]
    return [(points[0][0], low)] + bottom + [(points[-1][0], low)] + points[::-1]


def hull(k, points, width, bevel, pick):
    """The body: its outline made `width` wide, leaning in towards the roof. `pick`: height of a face -> its colour."""
    outline = side(points)
    for code, test in pick:
        bm = bmesh.new()
        face = bm.faces.new([bm.verts.new((x, y, -width / 2)) for x, y in outline])
        face.normal_update()
        if face.normal.z > 0:
            face.normal_flip()
        for v in bmesh.ops.extrude_face_region(bm, geom=[face])["geom"]:
            if isinstance(v, bmesh.types.BMVert):
                v.co.z += width
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        rim = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-6 and min(v.co.y for v in e.verts) > 0.40 and not any(math.hypot(v.co.x - x, v.co.y - 0.32) < 0.41 for v in e.verts for x in WHEELS)]
        bmesh.ops.bevel(bm, geom=rim, offset=bevel, segments=5, profile=0.5, affect="EDGES")
        for y in [0.98, 1.05] + [0.45 + i * 0.09 for i in range(16)]: # Small faces, so that the soft shadows stay by what casts them.
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, y, 0), plane_no=(0, 1, 0))
        for x in [-1.62 + i * 0.09 for i in range(37)]:
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(x, 0, 0), plane_no=(1, 0, 0))
        for v in bm.verts:
            v.co.z *= lean(v.co.y)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if not test(f.calc_center_median().y)], context="FACES")
        k.add(bm, "gloss", code)


def lean(y):
    return 1 - 0.075 * max(0.0, (y - 1.05) / 0.9) ** 1.3


def van():
    k = Kit("Van")
    half = 0.68
    points = [(-1.62, 0.46), (-1.665, 0.62), (-1.660, 0.84), (-1.605, 1.00), (-1.50, 1.08), (-1.20, 1.74), (-1.11, 1.86), (-0.96, 1.92), (0.2, 1.945), (1.44, 1.925), (1.58, 1.87), (1.635, 1.74), (1.665, 1.00), (1.665, 0.46)]
    hull(k, points, half * 2, 0.075, [(PAINT, lambda y: y < 0.98), (WHITE, lambda y: 0.98 <= y < 1.05), (BODY, lambda y: y >= 1.05)])
    # Underneath and inside the arches.
    k.box((3.1, 0.12, 1.10), (0, 0.36, 0), "plain", BLACK)
    for x in WHEELS:
        k.box((0.82, 0.42, 1.10), (x, 0.52, 0), "plain", "15171b", 0)
    # Windscreen, on the slope between the bonnet and the roof.
    a, b = Vector((-1.475, 1.13, 0)), Vector((-1.222, 1.695, 0))
    middle, tilt = (a + b) / 2, math.degrees(math.atan2(b.x - a.x, b.y - a.y))
    screen = at(middle.x, middle.y, 0, -90) @ Matrix.Rotation(math.radians(-tilt), 4, "X")
    high = (b - a).length
    rounded(k, (1.18, high + 0.02, 0.020), screen @ at(0, 0, 0.004), "plain", BLACK, 0.009, 0, 0, 3)
    rounded(k, (1.12, high - 0.03, 0.022), screen @ at(0, 0, 0.006), "gloss", "36586a", 0.009, 0, 0, 3)
    for i, x in enumerate((-0.30, 0.22)):
        k.tube([screen @ Vector((x, -high / 2 + 0.01, 0.022)), screen @ Vector((x + 0.30, -high / 2 + 0.075, 0.024))], 0.006, "plain", BLACK, 6)
    k.slab([(-0.40, 0.18), (-0.16, 0.18), (-0.34, -0.20), (-0.50, -0.20)], 0.001, screen @ at(0, 0, 0.0172), "gloss", "5f8799")
    # The face of the van: lamps with a chrome ring, grille and bumper.
    for s in (-1, 1):
        lamp = at(-1.655, 0.80, s * 0.46, -90)
        k.rod(0.110, 0.030, lamp @ at(0, 0, -0.008, 0, 90), "metal", "dfe4e8", 32, 0.010)
        k.ball(0.088, lamp @ at(0, 0, 0.018) @ Matrix.Rotation(math.radians(90), 4, "X"), "glow", "fff6d8", 24, 0.34)
        rounded(k, (0.10, 0.045, 0.03), at(-1.650, 0.635, s * 0.47, -90), "gloss", "ff9f2e", 0.012)
    rounded(k, (0.52, 0.15, 0.022), at(-1.662, 0.79, 0, -90), "plain", BLACK, 0.010)
    for i in range(4):
        rounded(k, (0.49, 0.010, 0.012), at(-1.676, 0.745 + i * 0.030, 0, -90), "metal", "dfe4e8", 0.004)
    paw(k, 0.10, at(-1.680, 0.90, 0, -90), WHITE, 0.012)
    for x, turn in ((-1.70, -90), (1.70, 90)):
        rounded(k, (1.38, 0.15, 0.13), at(x, 0.475, 0, turn), "plain", "3a4047", 0.045, 0, 0, 4)
        rounded(k, (0.36, 0.095, 0.006), at(x, 0.485, 0, turn) @ at(0, 0, 0.066), "plain", WHITE, 0.002)
        rounded(k, (0.24, 0.045, 0.004), at(x, 0.485, 0, turn) @ at(0, 0, 0.069), "plain", "2b3f5c", 0.001)
    # Both sides.
    for s in (-1, 1):
        def wall(x, y, out=0.0):
            """A spot on this side, following its lean."""
            slope = math.degrees(math.atan2(lean(y - 0.05) - lean(y + 0.05), 0.1) * half)
            return at(x, y, s * (half * lean(y) + out), 0 if s > 0 else 180, -slope)
        # Cab window, door, handle, mirror.
        cab = [(-1.375, 1.11), (-0.70, 1.11), (-0.70, 1.70), (-1.085, 1.70)]
        for grow, code, out in ((0.028, BLACK, -0.012), (0.0, "36586a", -0.009)):
            middle = Vector((-0.98, 1.40))
            shape = [tuple(middle + (Vector(p) - middle) * (1 + grow / 0.30)) for p in cab]
            spot = wall(0, 1.40, out)
            k.slab([(x * s, y - 1.40) for x, y in shape], 0.018, spot, "gloss" if out > -0.012 else "plain", code, 0.004)
        for x0, x1 in ((-0.635, -0.635), (0.62, 0.62)):
            for y in range(6):
                k.box((0.007, 0.215, 0.006), wall(x0, 0.555 + y * 0.21, -0.001), "plain", "4a3b30", 0)
        k.box((1.255, 0.007, 0.006), wall(-0.0075, 1.80, -0.001), "plain", "4a3b30", 0)
        k.box((1.30, 0.016, 0.014), wall(0.62, 1.10, 0.002), "metal", STEEL, 0.004)
        for x in (-0.74, -0.52):
            rounded(k, (0.115, 0.026, 0.024), wall(x, 0.925, 0.008), "metal", "dfe4e8", 0.010)
        k.tube([wall(-1.30, 1.10) @ Vector((0, 0, 0)), wall(-1.34, 1.16, 0.06) @ Vector((0, 0, 0)), wall(-1.35, 1.24, 0.11) @ Vector((0, 0, 0))], 0.011, "plain", BLACK, 8)
        rounded(k, (0.050, 0.215, 0.135), at(-1.35, 1.32, s * (half + 0.13)), "gloss", PAINT, 0.022, 0, 0, 4)
        rounded(k, (0.006, 0.180, 0.105), at(-1.324, 1.32, s * (half + 0.13)), "metal", "cfe3ee", 0.002)
        # The company's mark, on the panel the player sees; the name is written by the game.
        start = len(k.bm.faces)
        for r, code, out in ((0.185, PAINT, 0.0), (0.160, WHITE, 0.003)):
            k.slab([(math.cos(i / 40 * math.tau) * r, math.sin(i / 40 * math.tau) * r) for i in range(40)], 0.006, wall(-0.36, 1.42, out - 0.002), "plain", code)
        k.printed.append((start, len(k.bm.faces)))
        paw(k, 0.22, wall(-0.36, 1.415, 0.007), PAINT, 0.003)
        # Arches, step, reflector, tail lamp.
        for x in WHEELS:
            k.tube([(x - math.cos(i / 20 * math.pi) * 0.405, 0.34 + math.sin(i / 20 * math.pi) * 0.395, s * (half - 0.004)) for i in range(21)], 0.026, "plain", "3a4047", 10)
        rounded(k, (1.16, 0.075, 0.07), at(-0.035, 0.40, s * (half - 0.01)), "plain", "3a4047", 0.024)
        rounded(k, (0.085, 0.030, 0.012), wall(1.50, 0.72, 0.001), "gloss", "ff9f2e", 0.005)
        lamp = at(1.660, 0.88, s * 0.565, 90)
        rounded(k, (0.115, 0.30, 0.034), lamp, "plain", BLACK, 0.012)
        for y, code in ((0.082, "ff4a34"), (-0.012, "ffb347"), (-0.092, "fff2dc")):
            rounded(k, (0.092, 0.080 if y > 0 else 0.066, 0.036), lamp @ at(0, y, 0.004), "gloss", code, 0.010)
        # Roof rails and ears.
        k.tube([(-0.85, 1.93, s * 0.50), (-0.80, 1.985, s * 0.50), (1.32, 1.985, s * 0.50), (1.37, 1.92, s * 0.50)], 0.014, "metal", STEEL, 10)
        k.slab([(s * 0.16, 0), (s * 0.50, 0), (s * 0.44, 0.27)], 0.07, at(-0.99, 1.900, 0, -90), "gloss", PAINT, 0.016)
        k.slab([(s * 0.235, 0.03), (s * 0.465, 0.03), (s * 0.425, 0.20)], 0.006, at(-1.062, 1.900, 0, -90), "plain", "ffd9cf")
    # Back doors.
    for y in (0.62, 0.82, 1.02, 1.22, 1.42, 1.62):
        k.box((0.006, 0.20, 0.008), (1.668 - max(0, y - 1.0) * 0.040, y + 0.06, 0), "plain", "4a3b30", 0)
    for s in (-1, 1):
        rounded(k, (0.42, 0.40, 0.014), at(1.650, 1.44, s * 0.29, 90, -2.4), "gloss", "36586a", 0.006)
    rounded(k, (0.10, 0.035, 0.028), at(1.675, 0.98, 0.11, 90), "metal", "dfe4e8", 0.010)
    # A roof rack with two parcels and a strap.
    for i in range(6):
        k.tube([(-0.55 + i * 0.34, 1.985, -0.50), (-0.55 + i * 0.34, 1.985, 0.50)], 0.010, "metal", STEEL, 8)
    k.tube([(1.45, 0.33, 0.42), (1.74, 0.33, 0.42)], 0.026, "metal", "8b949c", 14)
    finish([k], 0.5)


def van_wheel():
    """Turns about Z; the outside of both sides is dressed."""
    k = Kit("Van_Wheel")
    turn = Matrix.Rotation(math.radians(90), 4, "X")
    k.lathe([(0.195, -0.095), (0.285, -0.100), (0.312, -0.082), (0.320, -0.05), (0.320, 0.05), (0.312, 0.082), (0.285, 0.100), (0.195, 0.095)], turn, "plain", "1f2226", 40)
    for i in range(36): # Tread.
        a = i / 36 * math.tau
        k.box((0.020, 0.006, 0.150), Matrix.Rotation(a, 4, "Z") @ at(0, 0.3205, 0, 12), "plain", "15171a", 0)
    for s in (-1, 1):
        face = Matrix.Rotation(math.radians(90 * s), 4, "X")
        k.lathe([(0.238, 0.0985), (0.252, 0.1015), (0.262, 0.0995)], face, "plain", "f3ecdf", 40)
        k.lathe([(0.200, 0.070), (0.200, 0.096), (0.185, 0.100), (0.165, 0.080), (0.110, 0.066), (0.085, 0.080), (0.075, 0.100), (0.050, 0.110), (0, 0.112)], face, "metal", "dfe4e8", 36)
        for i in range(8):
            a = i / 8 * math.tau
            k.rod(0.017, 0.004, face @ at(math.cos(a) * 0.137, 0.0715, math.sin(a) * 0.137), "plain", "2a2e33", 12, 0.001)
        for i in range(5):
            a = i / 5 * math.tau
            k.rod(0.008, 0.010, face @ at(math.cos(a) * 0.093, 0.072, math.sin(a) * 0.093), "metal", STEEL, 6, 0.002)
        paw(k, 0.052, at(0, 0, 0.1122, 0) if s > 0 else at(0, 0, -0.1122, 180), PAINT, 0.0015)
    finish([k], 0.10)


# The parcel

def parcel():
    """Its middle at the origin, the slip on top."""
    k = Kit("Parcel")
    w, h, d = 0.42, 0.26, 0.28
    card = "c79a63"
    rounded(k, (w, h - 0.004, d), (0, -0.002, 0), "plain", card, 0.005, 0, 0, 2)
    # Flaps of double cardboard, a little open at the seam.
    for s in (-1, 1):
        k.box((w - 0.004, 0.0035, d / 2 - 0.0022), (0, h / 2 - 0.0012, s * d / 4, 0, s * 0.7), "plain", "d3a870", 0.0008)
        k.box((w - 0.004, 0.0035, d / 2 - 0.0022), (0, -h / 2 + 0.0010, s * d / 4), "plain", "b98a55", 0.0008)
        for i in range(11): # The waves inside the cardboard, seen at the ends.
            k.box((0.0012, 0.0022, 0.0075), (s * (w / 2 - 0.0012), h / 2 - 0.0012, -d / 2 + 0.014 + i * 0.025), "plain", "8d653a", 0)
        # Hand hole and printed arrows.
        k.slab([(math.cos(i / 20 * math.tau) * 0.017 + math.copysign(0.026, math.cos(i / 20 * math.tau)), math.sin(i / 20 * math.tau) * 0.013) for i in range(20)], 0.0012, at(s * (w / 2 - 0.0004), 0.055, 0, s * 90), "plain", "4a3322")
        for x in (-0.022, 0.022):
            mark = at(0.150 * s + x, -0.055, s * (d / 2 - 0.0004), 0 if s > 0 else 180)
            k.slab([(-0.004, -0.020), (0.004, -0.020), (0.004, 0.004), (0.012, 0.004), (0, 0.020), (-0.012, 0.004), (-0.004, 0.004)], 0.0009, mark, "plain", "6e4a2a")
        paw(k, 0.085, at(-0.120 * s, -0.010, s * (d / 2 - 0.0004), 0 if s > 0 else 180), PAINT, 0.0010)
    # Printed tape, over the seam and down both ends.
    k.box((w + 0.0012, 0.0010, 0.050), (0, h / 2 + 0.0010, 0), "gloss", "eadcb6", 0)
    for s in (-1, 1):
        k.box((0.0010, 0.075, 0.050), (s * (w / 2 + 0.0004), h / 2 - 0.0365, 0), "gloss", "eadcb6", 0)
        for i in range(7):
            k.box((0.0010, 0.0055, 0.0071), at(s * (w / 2 + 0.0004), h / 2 - 0.0750, -0.0214 + i * 0.00714, 0, 45), "gloss", "eadcb6", 0)
    for i in range(6):
        paw(k, 0.024, at(-0.185 + i * 0.074, h / 2 + 0.0012, 0, 0, -90) if i not in (3, 4, 5) else at(-0.195 + i * 0.0001, h / 2 + 0.0012, 0, 0, -90), PAINT, 0.0006)
    # The delivery slip on a clipboard: this is what the player signs.
    slip = at(0.085, h / 2 + 0.0040, 0, 180, -90)
    rounded(k, (0.180, 0.236, 0.005), slip, "wood", OAK, 0.002)
    rounded(k, (0.162, 0.212, 0.0014), slip @ at(0, -0.006, 0.0032), "plain", "fbf8ef", 0)
    rounded(k, (0.070, 0.022, 0.007), slip @ at(0, 0.108, 0.0055), "metal", "c9ced2", 0.0025)
    k.rod(0.006, 0.050, slip @ at(0.025, 0.114, 0.0085, roll=90), "metal", GOLD, 12, 0.001)
    k.box((0.150, 0.026, 0.0004), slip @ at(0, 0.074, 0.0041), "plain", PAINT, 0)
    paw(k, 0.022, slip @ at(-0.060, 0.074, 0.0042), "ffffff", 0.0004)
    for i in range(3):
        k.box((0.075 - i * 0.012, 0.0045, 0.0004), slip @ at(0.022 - i * 0.006, 0.082 - i * 0.0085, 0.0043), "plain", "ffffff", 0)
    for i in range(6):
        k.box((0.006, 0.006, 0.0004), slip @ at(-0.066, 0.046 - i * 0.0125, 0.0041), "plain", TEAL, 0)
        k.box((0.090 - (i * 37 % 5) * 0.008, 0.0036, 0.0004), slip @ at(-0.008 - (i * 37 % 5) * 0.004, 0.046 - i * 0.0125, 0.0041), "plain", "9aa1a8", 0)
    for i in range(22): # Bar code.
        k.box((0.0011 + (i * 7 % 3) * 0.0009, 0.018, 0.0004), slip @ at(-0.066 + i * 0.0036, -0.050, 0.0041), "plain", "23272c", 0)
    k.box((0.140, 0.0010, 0.0004), slip @ at(0, -0.096, 0.0041), "plain", "23272c", 0)
    for turn in (45, -45):
        k.box((0.010, 0.0016, 0.0004), slip @ at(-0.064, -0.086, 0.0041, roll=turn), "plain", CORAL, 0)
    finish([k], 0.08)


def parcel_ink():
    """The signature, in the parcel's place."""
    k = Kit("Parcel_Ink")
    slip = at(0.085, 0.13 + 0.0082, 0, 180, -90)
    points = []
    for i in range(90):
        t = i / 89
        points.append(slip @ Vector((-0.050 + t * 0.105 + math.sin(t * 34) * 0.0065, -0.082 + math.sin(t * 34 + 1.2) * 0.0115 * (1 - 0.65 * t) + 0.004 * math.sin(t * 7), 0)))
    k.tube(points, 0.0009, "plain", "1f3f9e", 5)
    k.tube([slip @ Vector((-0.054, -0.0945, 0)), slip @ Vector((0.062, -0.0900, 0))], 0.0008, "plain", "1f3f9e", 5)
    finish([k], 0.01)


if __name__ == "__main__":
    makers = {f.__name__: f for f in (workstation, van, van_wheel, parcel, parcel_ink)}
    names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for name in names or makers:
        makers[name]()
