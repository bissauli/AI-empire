"""Builds the router, the care kit of the PC, what ends up on the floor and the furniture of the interviews.

blender -b --factory-startup --python tools/blender/build_items.py [-- router air_duster thermal_paste mess_can ...]

Pieces, colours and soft shadows of build_garage.py, in the game's coordinates (metres, Y up). Origins on the ground.
"""
import math, random, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bmesh
from mathutils import Matrix, Vector, noise
from build_garage import CORAL, DARK, OAK, ORANGE, STEEL, TEAL, WHITE, Kit, at, finish
from build_station import BLACK, GOLD, SHELL, paw, ring, rounded


def loft(k, rings, mat, code, closed=True, uv=None):
    """A skin over rings of points, all of the same length. `code`: one colour or one for each gap."""
    codes = [code] * (len(rings) - 1) if isinstance(code, str) else code
    for shade in dict.fromkeys(codes):
        bm = bmesh.new()
        verts = [[bm.verts.new(p) for p in r] for r in rings]
        n = len(rings[0])
        for i, (a, b) in enumerate(zip(verts, verts[1:])):
            if codes[i] == shade:
                for j in range(n if closed else n - 1):
                    bm.faces.new([a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]])
        if closed:
            for r, i in ((verts[0][::-1], 0), (verts[-1], len(codes) - 1)):
                if codes[i] == shade:
                    bm.faces.new(r)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        k.add(bm, mat, shade)


def puddle(k, x, z, rx, rz, code, seed):
    """A spill with an uneven edge and a rounded rim."""
    rnd = random.Random(seed)
    waves = [(rnd.uniform(0.05, 0.13), rnd.uniform(0, 6), n) for n in (2, 3, 5)]
    outline = []
    for i in range(48):
        a = i / 48 * math.tau
        outline.append((a, 1 + sum(s * math.sin(n * a + p) for s, p, n in waves)))
    loft(k, [[(x + math.cos(a) * rx * r * s, y, z + math.sin(a) * rz * r * s) for a, r in outline] for s, y in ((1.0, 0.0004), (0.985, 0.0014), (0.95, 0.0021), (0.6, 0.0023), (0.02, 0.0023))], "gloss", code)
    for i in range(3):
        a = rnd.uniform(0, math.tau)
        k.ball(rnd.uniform(0.004, 0.008), (x + math.cos(a) * rx * 1.45, 0.0006, z + math.sin(a) * rz * 1.45), "gloss", code, 14, 0.2)


def router(k):
    """Pale, with two ears for antennas. Its front, with the lamps, looks to +Z."""
    w, h, d = 0.215, 0.034, 0.135
    rounded(k, (w, h, d), (0, 0.026, 0), "plain", SHELL, 0.015, 0, 8, 5, shape=lambda p: (p.x, p.y + 0.004 * (-p.z / d), p.z))
    rounded(k, (w - 0.016, 0.010, d - 0.016), (0, 0.0095, 0), "plain", DARK, 0.004)
    for x in (-1, 1):
        for z in (-1, 1):
            k.rod(0.009, 0.006, (x * 0.082, 0, z * 0.046), "plain", BLACK, 14)
    # Vents on top, the paw and the band with the lamps.
    top = at(0, 0.0432, 0, 0, -88.3)
    for i in range(9):
        for s in (-1, 1):
            rounded(k, (0.034 - abs(i - 4) * 0.003, 0.0022, 0.0012), top @ at(s * 0.066, 0.036 - i * 0.0085, 0), "plain", "6f6a62", 0)
    paw(k, 0.044, top @ at(0, 0.004, -0.0004), CORAL, 0.0014)
    rounded(k, (w - 0.040, 0.012, 0.004), (0, 0.0235, d / 2 - 0.0002), "gloss", "14191e", 0.0018)
    for i in range(5):
        if i != 2: # The middle one is the game's: it tells whether there is a line.
            k.rod(0.0020, 0.0012, at(-0.050 + i * 0.025, 0.0235, d / 2 + 0.0014, 0, 90), "glow", "9ff5c4", 12, 0.0003)
    # Sockets at the back, two of them with a cable that goes down behind the desk.
    for i in range(5):
        x = -0.066 + i * 0.029
        rounded(k, (0.0185, 0.0165, 0.004), (x, 0.024, -d / 2 - 0.0002), "plain", GOLD if i == 0 else "c4ccd2", 0.001)
        rounded(k, (0.0125, 0.0100, 0.0044), (x, 0.0235, -d / 2 - 0.0004), "plain", BLACK, 0)
    for x, code, away in ((-0.066, "4fa9b8", 0.03), (-0.008, CORAL, 0.01)):
        rounded(k, (0.0115, 0.0090, 0.020), (x, 0.0235, -d / 2 - 0.009), "plain", "dfe9ee", 0.002)
        k.tube([(x, 0.0235, -d / 2 - 0.018), (x, 0.022, -d / 2 - 0.040), (x + away * 0.4, 0.006, -d / 2 - 0.075), (x + away, 0.004, -d / 2 - 0.13), (x + away * 2, 0.004, -d / 2 - 0.25)], 0.0027, "plain", code, 8)
    for s in (-1, 1): # Antennas on hinges, each with an ear at the end.
        foot = at(s * 0.094, 0.036, -0.050, 0, -4, -s * 9)
        k.rod(0.0085, 0.018, foot @ at(-0.009, 0, 0, roll=-90), "plain", DARK, 18, 0.002)
        rounded(k, (0.012, 0.135, 0.0085), foot @ at(0, 0.070, 0), "plain", DARK, 0.0035)
        k.slab([(-0.0125, 0), (0.0125, 0), (s * 0.003, 0.026)], 0.0075, foot @ at(0, 0.134, -0.00375), "plain", SHELL, 0.0015)
        k.slab([(-0.0070, 0.004), (0.0070, 0.004), (s * 0.002, 0.019)], 0.0009, foot @ at(0, 0.134, 0.0036), "plain", "e9a58f")


def air_duster(k):
    """A can of compressed air with its trigger and its straw, which points to +Z."""
    body = [(0, 0.0018), (0.022, 0.0018), (0.026, 0), (0.0315, 0.0005), (0.0330, 0.003), (0.0318, 0.0055), (0.0325, 0.008), (0.0325, 0.146), (0.0318, 0.1485), (0.0335, 0.1505), (0.0335, 0.1530), (0.0315, 0.1548), (0.0290, 0.1610), (0.0225, 0.1690), (0.0160, 0.1735), (0.0165, 0.1755), (0.0165, 0.1785), (0.0120, 0.1800), (0, 0.1800)]
    k.lathe(body, (0, 0, 0), "metal", "cfd6db", 40)
    k.lathe([(0.03265, 0.012), (0.03285, 0.0125), (0.03285, 0.140), (0.03265, 0.1405)], (0, 0, 0), "plain", "2f7fae", 40)
    k.lathe([(0.03290, 0.018), (0.03300, 0.0182), (0.03300, 0.052), (0.03290, 0.0522)], (0, 0, 0), "plain", WHITE, 40)
    k.lathe([(0.03290, 0.127), (0.03300, 0.1272), (0.03300, 0.133), (0.03290, 0.1332)], (0, 0, 0), "plain", ORANGE, 40)
    # A gust and stars, printed on both sides.
    def printed(a, y, out=0.0331):
        return at(math.sin(a) * out, y, math.cos(a) * out, math.degrees(a))
    for turn in (0, math.pi):
        for i in range(3):
            line = []
            for j in range(22):
                t = j / 21
                a, r = turn - 0.80 + t * 1.25, 0.0
                y = 0.078 + i * 0.015 + math.sin(t * 5.2 + i) * 0.0032
                if t > 0.72: # The end curls up.
                    u = (t - 0.72) / 0.28 * 4.4
                    a, y = turn - 0.80 + 0.90 + math.sin(u) * 0.20, y + 0.006 - math.cos(u) * 0.006
                line.append(printed(a, y, 0.0329) @ Vector((0, 0, 0)))
            k.tube(line, 0.0011, "plain", WHITE, 6)
        paw(k, 0.022, printed(turn + 0.05, 0.036), "2f7fae", 0.0004)
        for x in (-0.60, 0.70):
            k.slab([(math.cos(i / 10 * math.tau) * (0.0034 if i % 2 else 0.0075), math.sin(i / 10 * math.tau) * (0.0034 if i % 2 else 0.0075)) for i in range(10)], 0.0004, printed(turn + x, 0.035), "plain", ORANGE)
    # Trigger.
    k.rod(0.0125, 0.016, (0, 0.178, 0), "plain", BLACK, 24)
    rounded(k, (0.021, 0.014, 0.046), (0, 0.1980, 0.002), "plain", BLACK, 0.005, 0, 0, 4)
    k.slab([(-0.022, 0.004), (-0.030, -0.004), (-0.027, -0.012), (-0.020, -0.030), (-0.015, -0.030), (-0.019, -0.010), (-0.012, -0.001)], 0.015, at(-0.0075, 0.200, 0.002, 90), "plain", CORAL, 0.002)
    k.rod(0.0044, 0.008, at(0, 0.199, 0.023, 0, 90), "plain", "c94c33", 14, 0.001)
    k.tube([(0, 0.199, 0.025), (0, 0.199, 0.080), (0, 0.1975, 0.128)], 0.0016, "plain", "ff6a45", 8)


def thermal_paste(k):
    """A syringe lying on its side, its tip towards +Z, and the little spreader."""
    y, lie = 0.0112, lambda z: at(0, 0.0112, z, 0, 90)
    k.lathe([(0, 0), (0.0078, 0), (0.0082, 0.001), (0.0082, 0.066), (0.0070, 0.070), (0.0034, 0.0735), (0.0030, 0.0850), (0.0036, 0.0855), (0.0036, 0.0885), (0, 0.0890)], lie(-0.030), "plain", "dfeaf0", 28)
    k.lathe([(0.0083, 0.010), (0.00845, 0.0103), (0.00845, 0.058), (0.0083, 0.0583)], lie(-0.030), "plain", "39464f", 28)
    k.lathe([(0.0085, 0.014), (0.0086, 0.0142), (0.0086, 0.019), (0.0085, 0.0192)], lie(-0.030), "plain", ORANGE, 28)
    for i in range(8):
        k.box((0.0052 if i % 2 else 0.0085, 0.0005, 0.0008), (0, y + 0.00845, -0.006 + i * 0.0040), "plain", WHITE, 0)
    paw(k, 0.0085, at(0, y + 0.0086, -0.0125, 0, -90), "39464f", 0.0003)
    rounded(k, (0.034, 0.0135, 0.0030), (0, y, -0.0305), "plain", "dfeaf0", 0.0013)
    k.rod(0.0050, 0.034, lie(-0.064), "plain", "b9c6ce", 18)
    k.box((0.0022, 0.0105, 0.032), (0, y, -0.048), "plain", "b9c6ce", 0)
    k.rod(0.0092, 0.0032, lie(-0.0665), "plain", CORAL, 24, 0.001)
    k.lathe([(0.0040, 0), (0.0046, 0.001), (0.0042, 0.012), (0.0028, 0.016), (0, 0.0165)], lie(0.052), "plain", CORAL, 18)
    where = at(0.030, 0.0012, 0.006, 24)
    k.slab([(-0.0055, -0.030), (0.0055, -0.030), (0.0050, 0.012), (0.0095, 0.026), (0.0095, 0.031), (-0.0095, 0.031), (-0.0095, 0.026), (-0.0050, 0.012)], 0.0016, where @ at(0, 0, 0, 0, -90), "plain", TEAL, 0.0004)


def mess_can(k):
    """A crushed soda can in its puddle."""
    r, seg, rings, codes = 0.031, 44, [], []
    profile = [(0.0, 0.020), (0.002, 0.0245), (0.006, 0.0268), (0.011, 0.0305), (0.014, 0.031)] + [(0.014 + i * 0.0045, 0.031) for i in range(1, 19)] + [(0.099, 0.0300), (0.106, 0.0262), (0.108, 0.0268), (0.110, 0.0268), (0.1105, 0.0250), (0.107, 0.0235), (0.1065, 0.0)]
    for i, (s, radius) in enumerate(profile):
        line = []
        for j in range(seg):
            a = j / seg * math.tau
            t = (s - 0.055) / 0.055
            # Somebody stepped on the middle: folds that turn as they go along.
            dent = max(0.0, 1 - (t * 1.35) ** 2)
            crush = radius * (1 - dent * (0.17 + 0.15 * math.sin(a * 3 + s * 90) + 0.05 * math.sin(a * 7 - s * 130)))
            line.append(Vector((s - 0.055 + dent * 0.006 * math.sin(a * 2), r + math.cos(a) * crush * (1 - 0.18 * dent) - 0.003 * dent, math.sin(a) * crush * (1 + 0.10 * dent))))
        rings.append(line)
        codes.append("cfd6db" if s < 0.010 or s >= 0.098 else WHITE if 0.044 < s < 0.066 else "8f2f22" if 0.040 < s <= 0.044 or 0.066 <= s < 0.070 else "e2562f")
    low = min(p.y for ring_ in rings for p in ring_)
    turn = at(0, 0, 0, 14)
    loft(k, [[turn @ Vector((p.x, p.y - low, p.z)) for p in ring_] for ring_ in rings], "gloss", codes[:-1])
    lid = turn @ at(0.0520, r - low, 0, 90)
    k.slab([(math.cos(i / 20 * math.tau) * 0.0065 + 0.0075, math.sin(i / 20 * math.tau) * 0.0092) for i in range(20)], 0.0006, lid, "plain", BLACK)
    rounded(k, (0.022, 0.0125, 0.0010), lid @ at(-0.004, 0, 0.0030, -8), "metal", "e4e9ec", 0.0004)
    k.rod(0.0022, 0.0030, lid @ at(-0.001, 0, 0.0010, 0, 90), "metal", "aeb6bd", 12, 0.0006)
    puddle(k, 0.098, 0.020, 0.046, 0.034, "6b2a12", 3)


def mess_cup(k):
    """A takeaway coffee that fell, with its lid half off."""
    r0, r1, long = 0.029, 0.0405, 0.104
    tilt = math.atan2(r1 - r0, long)
    lie = at(0.048, r0 * math.cos(tilt) + 0.0004, 0, 0, 0, 90 + math.degrees(tilt))
    k.lathe([(0, 0.004), (r0 - 0.003, 0.004), (r0 - 0.0015, 0), (r0, 0.0005), (r1, long - 0.002), (r1 + 0.0014, long - 0.001), (r1 + 0.0014, long + 0.001), (r1 - 0.0008, long + 0.0012), (r0 + 0.004, 0.030), (0, 0.030)], lie, "plain", WHITE, 40)
    def wide(y):
        return r0 + (r1 - r0) * y / long
    for a, b, code, out in ((0.034, 0.072, "4f9a8f", 0.0012), (0.030, 0.0325, "4f9a8f", 0.0004)):
        k.lathe([(wide(a), a), (wide(a) + out, a + 0.0006), (wide(b) + out, b - 0.0006), (wide(b), b)], lie, "fabric" if out > 0.001 else "plain", code, 40)
    paw(k, 0.022, lie @ at(-(wide(0.053) + 0.0009), 0.053, 0, -90, -math.degrees(tilt), 0), WHITE, 0.0008)
    lid = at(-0.0600, r1 + 0.001, 0.007, 14, 0, 84)
    k.lathe([(r1 + 0.0026, -0.004), (r1 + 0.0030, 0.001), (r1 + 0.0022, 0.0045), (r1 - 0.0040, 0.0050), (r1 - 0.0065, 0.0135), (r1 - 0.0090, 0.0145), (r1 - 0.0115, 0.0100), (0, 0.0100)], lid, "plain", "3a3f46", 40)
    rounded(k, (0.0100, 0.0008, 0.0034), lid @ at(0, 0.0148, r1 - 0.0085), "plain", BLACK, 0)
    puddle(k, -0.118, 0.020, 0.050, 0.036, "4a2c17", 8)


def mess_fish(k):
    """A cat's cloth fish, with stitches, a button for an eye and a bell."""
    y, seg = 0.027, 28
    def ring_of(t):
        x = 0.056 - t * 0.116
        wide = 0.034 * math.sin(math.pi * min(1.0, t * 0.92 + 0.045)) ** 0.62 * (1 - 0.35 * t) + 0.003
        flat = 0.72
        return [Vector((x + 0.0015 * math.sin(j * 1.7), y + math.cos(j / seg * math.tau) * wide, math.sin(j / seg * math.tau) * wide * flat)) for j in range(seg)]
    rings = [ring_of(i / 22) for i in range(23)]
    lie = at(0, 0.0205, 0, 22, 78) @ at(0, -y, 0)
    loft(k, [[lie @ p for p in r] for r in rings], "fabric", ["ffd3a8" if i < 6 else ORANGE if (i // 3) % 2 else "ff8f5c" for i in range(22)])
    for s in (-1, 1):
        tail = [(0, -0.004), (0.010, 0.010), (0.034, 0.030), (0.042, 0.024), (0.032, 0.002), (0.030, -0.002), (0.010, -0.007)]
        k.slab([(-px, py * s) for px, py in tail], 0.009, lie @ at(-0.054, y, -0.0045), "fabric", CORAL, 0.003)
        k.slab([(0.014, 0), (-0.016, 0), (-0.022, s * 0.018), (-0.006, s * 0.020)], 0.007, lie @ at(0.000, y + s * 0.025, -0.0035), "fabric", CORAL, 0.0025)
        side = lie @ at(0.034, y + 0.006, s * 0.0195, 0 if s > 0 else 180, 0)
        side = side @ at(0, 0, 0, 18)
        k.rod(0.0062, 0.0030, side @ at(0, 0, -0.0010, 0, 90), "plain", "27344d", 20, 0.001)
        for dx in (-0.0017, 0.0017):
            for dy in (-0.0017, 0.0017):
                k.rod(0.0007, 0.0004, side @ at(dx, dy, 0.0020, 0, 90), "plain", WHITE, 8, 0.0001)
    for i in range(1, 21): # The seam runs along its back and its belly.
        for s in (-1, 1):
            p = rings[i][0 if s > 0 else seg // 2]
            rounded(k, (0.0030, 0.0010, 0.0010), lie @ at(p.x, p.y + s * 0.0002, 0, 0, 0, 24), "plain", WHITE, 0)
    k.tube([lie @ Vector(p) for p in ((0.056, y, 0), (0.066, y + 0.002, 0.004), (0.078, y - 0.004, 0.014), (0.098, y - 0.004, 0.018))], 0.0011, "plain", TEAL, 6)
    k.ball(0.0080, (0.094, 0.0080, -0.030), "metal", GOLD, 20)


def mess_paper(k):
    """Three failed ideas, crumpled, and a flat one."""
    for i, (where, r) in enumerate((((0, 0.030, 0), 0.034), ((0.078, 0.024, 0.030), 0.027), ((-0.034, 0.021, 0.074), 0.024))):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
        cells = [Vector((random.Random(i * 97 + n).gauss(0, 1), random.Random(i * 89 + n * 7).gauss(0, 1), random.Random(i * 83 + n * 13).gauss(0, 1))).normalized() for n in range(34)]
        for v in bm.verts:
            near = sorted(cells, key=lambda c: -c.dot(v.co))[:2]
            # Flat faces that meet in sharp creases, as paper does.
            crease = near[0].dot(v.co) - near[1].dot(v.co)
            v.co *= r * (0.80 + 0.30 * min(1.0, crease * 3.2) + 0.10 * noise.noise(v.co * 2.6 + Vector((i * 5, 0, 0))))
        low = min(v.co.y for v in bm.verts)
        k.add(bm, "plain", ["f6f2e6", "f3e6b8", "f6f2e6"][i], at(where[0], -low, where[2]))
    # The flat one keeps its folds and a drawing.
    where, n = at(-0.080, 0.0012, -0.030, 24), 12
    bm = bmesh.new()
    grid = [[bm.verts.new((x / n * 0.105 - 0.052, 0.0025 + 0.0060 * abs(noise.noise(Vector((x * 0.45, z * 0.45, 2)))) + 0.010 * max(0, (x + z) / n - 1.55) ** 1.2, z / n * 0.140 - 0.070)) for z in range(n + 1)] for x in range(n + 1)]
    for x in range(n):
        for z in range(n):
            bm.faces.new([grid[x][z], grid[x][z + 1], grid[x + 1][z + 1], grid[x + 1][z]])
    top = [[v.co.copy() for v in row] for row in grid]
    under = bmesh.new()
    low = [[under.verts.new(p - Vector((0, 0.0004, 0))) for p in row] for row in top]
    for x in range(n):
        for z in range(n):
            under.faces.new([low[x][z], low[x + 1][z], low[x + 1][z + 1], low[x][z + 1]])
    k.add(bm, "plain", "f6f2e6", where)
    k.add(under, "plain", "e4decd", where)
    def on(x, z):
        i, j = min(n, max(0, round((x + 0.052) / 0.105 * n))), min(n, max(0, round((z + 0.070) / 0.140 * n)))
        return where @ Vector((x, top[i][j].y + 0.0007, z))
    for line in ([(-0.030 + i * 0.006, -0.045 + 0.004 * (i % 2)) for i in range(10)], [(-0.030 + i * 0.006, -0.033 + 0.003 * (i % 3)) for i in range(8)], [(math.cos(i / 14 * math.tau) * 0.021, 0.015 + math.sin(i / 14 * math.tau) * 0.021) for i in range(15)], [(-0.019, 0.004), (-0.018, -0.018), (-0.006, -0.006)], [(0.019, 0.004), (0.018, -0.018), (0.006, -0.006)]):
        k.tube([on(*p) for p in line], 0.0007, "plain", "3c5f8a", 5)


def mess_peel(k):
    """A banana skin: yellow outside, pale inside, its flaps on the floor."""
    k.lathe([(0.0125, 0.040), (0.0120, 0.048), (0.0075, 0.058), (0.0055, 0.070), (0.0060, 0.079), (0.0048, 0.081), (0, 0.0812)], at(0.003, 0, 0, 0, 6, -5), "plain", "e9c23c", 14)
    k.rod(0.0058, 0.005, at(0.003, 0, 0, 0, 6, -5) @ at(0, 0.0785, 0), "plain", "5d4522", 12)
    for i, (turn, long, curl) in enumerate(((20, 0.135, 0.012), (112, 0.118, 0.004), (205, 0.128, 0.016), (292, 0.112, 0.006))):
        where = at(0, 0, 0, turn)
        for skin, code, inset, lift in (("plain", "f0c93f", 0.0, 0.0012), ("plain", "f7edc4", 0.0016, 0.0)):
            rings = []
            for j in range(19):
                t = j / 18
                wide = 0.0185 * math.sin(math.pi * (0.20 + 0.80 * t)) ** 0.75 * (1 if t < 0.97 else 0.4) + 0.0012 - inset
                x = 0.008 + t * long
                y = 0.049 * (1 - t) ** 2.2 + 0.003 + curl * max(0.0, t - 0.72) ** 1.2 * 3
                arch = 0.0075 * (1 - t * 0.6)
                over = [Vector((x, y + arch * (1 - s * s) + (0.0008 if not inset else -0.0006), s * max(wide, 0.0006))) for s in [q / 4 - 1 for q in range(9)]]
                below = [Vector((p.x, p.y - 0.0016, p.z)) for p in over[::-1]]
                rings.append([where @ p for p in (over + below)])
            if inset:
                rings = [[p - Vector((0, 0.0012, 0)) for p in r] for r in rings]
            loft(k, rings, skin, code)
        rnd = random.Random(i)
        for q in range(5): # Ripe spots.
            t = rnd.uniform(0.18, 0.80)
            y = 0.049 * (1 - t) ** 2.2 + 0.003 + curl * max(0.0, t - 0.72) ** 1.2 * 3 + 0.0075 * (1 - t * 0.6)
            slope = math.degrees(math.atan2(-0.049 * 2.2 * (1 - t) ** 1.2, long))
            rounded(k, (rnd.uniform(0.005, 0.013), 0.0008, rnd.uniform(0.0014, 0.003)), where @ at(0.008 + t * long, y + 0.0006, rnd.uniform(-0.003, 0.003), 0, 0, slope), "plain", "7a5524", 0.0003)


def mess_sock(k):
    """An odd sock lying flat, with its ribbed cuff, stripes, heel and toe."""
    path = [Vector(p) for p in ((-0.090, 0, 0.004), (-0.060, 0, 0.000), (-0.030, 0, 0.002), (0.000, 0, 0.000), (0.026, 0, 0.004), (0.044, 0, 0.018), (0.052, 0, 0.040), (0.054, 0, 0.066), (0.053, 0, 0.092), (0.050, 0, 0.112))]
    def spot(t):
        u = t * (len(path) - 1)
        i = min(len(path) - 2, int(u))
        f = u - i
        a, b, c, d = path[max(0, i - 1)], path[i], path[i + 1], path[min(len(path) - 1, i + 2)]
        return 0.5 * ((2 * b) + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3)
    count, seg, rings, codes = 60, 26, [], []
    for i in range(count + 1):
        t = i / count
        p, way = spot(t), (spot(min(1, t + 0.01)) - spot(max(0, t - 0.01))).normalized()
        side = Vector((-way.z, 0, way.x))
        wide = 0.0285 + 0.0055 * math.exp(-((t - 0.52) / 0.09) ** 2) - 0.0015 * math.sin(t * 9)
        if t > 0.86:
            wide *= math.sqrt(max(0.004, 1 - ((t - 0.86) / 0.142) ** 2))
        cuff = t < 0.14
        rib = 0.0010 * math.sin(i * math.pi) if cuff else 0
        high = (0.0105 + 0.0025 * math.sin(t * 13) + (0.002 if cuff else 0)) * (wide / 0.0285)
        ring_ = []
        for j in range(seg):
            a = j / seg * math.tau
            bump = 1 + (0.045 * math.cos(j * math.pi) if cuff else 0) + 0.05 * math.sin(a * 2 + t * 22) * (0 if cuff else 1)
            ring_.append(p + side * math.cos(a) * (wide + (0.002 if cuff else 0) + rib) * bump + Vector((0, high + math.sin(a) * high * bump, 0)))
        rings.append(ring_)
        codes.append("d9534a" if t < 0.14 or t > 0.86 or 0.46 < t < 0.58 else "4fa9b8" if 0.20 < t < 0.24 or 0.28 < t < 0.32 else "f1ece0")
    loft(k, rings, "fabric", codes[:-1])
    first = rings[0]
    middle = sum(first, Vector()) / seg
    k.add(_disc([middle + (p - middle) * 0.80 + Vector((-0.0006, 0, 0)) for p in first]), "plain", "5b2320")


def _disc(points):
    bm = bmesh.new()
    bm.faces.new([bm.verts.new(p) for p in points])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if bm.faces[:][0].normal.x > 0:
        bm.faces[:][0].normal_flip()
    return bm


def stool(k):
    """Without a back, so that a tail hangs free. Its seat is 0.46 m high."""
    for i in range(4):
        a = (i + 0.5) / 4 * math.tau
        x, z = math.cos(a), math.sin(a)
        k.tube([(x * 0.115, 0.415, z * 0.115), (x * 0.165, 0.008, z * 0.165)], 0.0145, "wood", OAK, 12)
        k.rod(0.0185, 0.012, (x * 0.165, 0, z * 0.165), "plain", DARK, 14)
    k.tube([(math.cos(i / 28 * math.tau) * 0.147, 0.17, math.sin(i / 28 * math.tau) * 0.147) for i in range(29)], 0.0075, "metal", STEEL, 8)
    k.rod(0.150, 0.022, (0, 0.402, 0), "wood", OAK, 36, 0.005)
    k.lathe([(0, 0.424), (0.150, 0.424), (0.163, 0.431), (0.166, 0.441), (0.160, 0.452), (0.140, 0.459), (0, 0.461)], (0, 0, 0), "fabric", TEAL, 40)
    k.rod(0.011, 0.004, (0, 0.459, 0), "plain", ORANGE, 16, 0.001)


def side_table(k):
    """A round table for two, with two mugs and the pen for the contract."""
    k.rod(0.255, 0.024, (0, 0.496, 0), "wood", OAK, 48, 0.006)
    k.rod(0.024, 0.47, (0, 0.026, 0), "metal", DARK, 20)
    k.lathe([(0, 0), (0.165, 0), (0.170, 0.006), (0.150, 0.016), (0.045, 0.030), (0.026, 0.050), (0, 0.050)], (0, 0, 0), "metal", DARK, 40)
    for x, z, code, turn in ((-0.135, 0.085, CORAL, 40), (0.140, -0.095, TEAL, 215)):
        k.lathe([(0, 0), (0.031, 0), (0.0345, 0.004), (0.0355, 0.076), (0.0345, 0.079), (0.0325, 0.078), (0.0315, 0.012), (0, 0.010)], (x, 0.520, z), "gloss", code, 32)
        k.rod(0.0318, 0.002, (x, 0.586, z), "gloss", "5a3524", 28, 0.0005)
        where = at(x, 0.560, z, turn)
        k.tube([where @ Vector((0.034 + math.sin(i / 10 * math.pi) * 0.024, math.cos(i / 10 * math.pi) * 0.022, 0)) for i in range(11)], 0.0048, "gloss", code, 8)
    k.box((0.150, 0.0012, 0.212), at(0.010, 0.5207, 0.010, 78), "plain", WHITE, 0)
    k.tube([(0.070, 0.5255, 0.075), (-0.040, 0.5255, 0.112)], 0.0042, "plain", "2f4f9a", 10)


if __name__ == "__main__":
    makers = {f.__name__: f for f in (stool, side_table, router, air_duster, thermal_paste, mess_can, mess_cup, mess_fish, mess_paper, mess_peel, mess_sock)}
    names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for name in names or makers:
        random.seed(5)
        kit = Kit(name)
        makers[name](kit)
        finish([kit], 0.30 if name in ("stool", "side_table") else 0.07)
