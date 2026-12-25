"""Builds moving day: the courier's big truck with its open side, its wheel, the platform trolley and a box.

blender -b --factory-startup --python tools/blender/build_moving.py [-- truck truck_wheel cart moving_box]

Same pieces, colours and soft shadows as build_station.py's van, in the game's coordinates (metres, Y up).
The truck leads towards -X and is open towards -Z, where the houses are. Whoever pushes the trolley looks towards -Z.
"""
import math, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from mathutils import Matrix, Vector
from build_garage import CORAL, DARK, DEEP, OAK, ORANGE, PINE, STEEL, TEAL, WALNUT, WHITE, Kit, at
from build_station import BLACK, BODY, PAINT, paw, rounded
from build_hall import CHROME, GRAPHITE, ZINC, bend, block, hazard, printed, prism, rounder, sheet, ship

AXLES, RADIUS, TRACK = (-1.86, 1.76), 0.38, 0.90  # The middle of each wheel is at (axle, RADIUS, +-TRACK).
HALF, FLOOR, LOW, HEAD = 1.05, 0.55, 0.50, 2.44    # Outer half width; floor inside; lower and upper edge of the side door.
ARCH = 0.455


def arches(front, back, axles, low):
    """The lower edge from `front` to `back`, with the holes of its wheels."""
    out = [(front, low)]
    a0 = math.asin((low - RADIUS) / ARCH)
    for x in axles:
        out += [(x - math.cos(a0 + (math.pi - 2 * a0) * i / 14) * ARCH, RADIUS + math.sin(a0 + (math.pi - 2 * a0) * i / 14) * ARCH) for i in range(15)]
    return [(front, low + 0.06)] + out + [(back, low), (back, low + 0.06)]  # The upright edges get round from there up.


def away(c, axles, low):
    return c.y > low + 0.03 and not any(math.hypot(c.x - x, c.y - RADIUS) < ARCH + 0.006 for x in axles)


def quilt(k, w, h, where, code, thread, cell=0.20):
    """A quilted blanket on a wall, with its hem."""
    nx, ny = round(w / cell), round(h / cell)

    def point(u, v):
        x, y = u * nx, v * ny
        puff = (abs(math.sin(x * math.pi)) * abs(math.sin(y * math.pi))) ** 0.6
        drop = 0.010 * math.sin(u * math.pi * 3) * (1 - v)
        return Vector(((u - 0.5) * w, (v - 0.5) * h + drop, 0.006 + 0.026 * puff))
    sheet(k, point, nx * 3, ny * 3, "fabric", code, 0, where)
    for s in (-1, 1):
        rounded(k, (w + 0.02, 0.030, 0.020), where @ at(0, s * h / 2, 0.010), "fabric", thread, 0.008, segments=1)
        rounded(k, (0.030, h + 0.02, 0.020), where @ at(s * w / 2, 0, 0.010), "fabric", thread, 0.008, segments=1)
    for i in range(nx + 1): # Eyelets on a rail.
        k.rod(0.011, 0.008, where @ at((i / nx - 0.5) * (w - 0.05), h / 2, 0.018, 0, 90), "metal", CHROME, 8, 0.002)


def strap(k, points, wide, code, side):
    """Webbing through `points`; `side`: the direction of its width."""
    points, side = [Vector(p) for p in points], Vector(side).normalized() * wide / 2
    n = len(points) - 1

    def point(u, v):
        i = min(int(u * n + 1e-6), n)
        return points[i] + side * (2 * v - 1)
    sheet(k, point, n, 1, "fabric", code, 0.004)


def buckle(k, where):
    rounded(k, (0.066, 0.110, 0.022), where @ at(0, 0, 0.012), "metal", ZINC, 0.006, segments=2)
    rounded(k, (0.058, 0.075, 0.016), where @ at(0, 0.012, 0.028, 0, -10), "metal", "d9483b", 0.006, segments=2)
    k.rod(0.011, 0.080, where @ at(0.040, -0.030, 0.026, roll=90), "metal", CHROME, 10)


def hull_cab(k):
    def lean(y):
        return 1 - 0.085 * max(0.0, (y - 1.22) / 0.9) ** 1.3
    half = 0.985
    corners = [(-2.640, 0.36), (-2.665, 1.16), (-2.520, 1.27), (-2.230, 2.125), (-1.200, 2.150), (-1.200, 0.36)]
    top = rounder(corners, (0.0, 0.10, 0.06, 0.17, 0.12, 0.0), 6)
    low = arches(-2.640, -1.200, AXLES[:1], 0.36)
    prism(k, low + top[::-1][1:-1], half * 2, 0.085, [(PAINT, lambda c: c.y < 0.98), (WHITE, lambda c: 0.98 <= c.y < 1.05), (BODY, lambda c: c.y >= 1.05)], cell=0.15, ys=(0.98, 1.05),
          rim=lambda c: away(c, AXLES[:1], 0.36), shape=lambda c: (c.x, c.y, c.z * lean(c.y)))
    # Windscreen between the bonnet and the roof.
    a, b = Vector((-2.503, 1.32, 0)), Vector((-2.268, 2.013, 0))
    middle, tilt, high = (a + b) / 2, math.degrees(math.atan2(b.x - a.x, b.y - a.y)), (b - a).length
    screen = at(middle.x, middle.y, 0, -90) @ Matrix.Rotation(math.radians(-tilt), 4, "X")
    rounded(k, (1.72, high + 0.03, 0.024), screen @ at(0, 0, 0.002), "plain", BLACK, 0.011, segments=3)
    rounded(k, (1.65, high - 0.04, 0.026), screen @ at(0, 0, 0.005), "gloss", "36586a", 0.011, segments=3)
    for x in (-0.55, 0.02):
        k.tube([screen @ Vector((x, -high / 2 + 0.01, 0.026)), screen @ Vector((x + 0.42, -high / 2 + 0.085, 0.029))], 0.007, "plain", BLACK, 6)
    printed(k, [(-0.62, 0.24), (-0.32, 0.24), (-0.52, -0.25), (-0.72, -0.25)], screen @ at(0, 0, 0.0172), "5f8799", "gloss")
    printed(k, [(-0.24, 0.24), (-0.18, 0.24), (-0.38, -0.25), (-0.44, -0.25)], screen @ at(0, 0, 0.0172), "5f8799", "gloss")
    # Its face: lamps, grille, paw and bumper.
    for s in (-1, 1):
        lamp = at(-2.655, 0.860, s * 0.690, -90)
        k.rod(0.140, 0.036, lamp @ at(0, 0, -0.012, 0, 90), "metal", CHROME, 32, 0.012)
        k.ball(0.112, lamp @ at(0, 0, 0.018) @ Matrix.Rotation(math.radians(90), 4, "X"), "glow", "fff6d8", 24, 0.32)
        rounded(k, (0.15, 0.052, 0.03), at(-2.645, 0.645, s * 0.70, -90), "gloss", "ff9f2e", 0.014, segments=2)
    rounded(k, (0.86, 0.20, 0.026), at(-2.655, 0.845, 0, -90), "plain", BLACK, 0.012)
    for i in range(5):
        rounded(k, (0.82, 0.012, 0.014), at(-2.670, 0.777 + i * 0.034, 0, -90), "metal", CHROME, 0.004, segments=1)
    paw(k, 0.170, at(-2.664, 1.060, 0, -90), PAINT, 0.010)
    rounded(k, (1.98, 0.190, 0.120), at(-2.650, 0.475, 0, -90), "plain", GRAPHITE, 0.048, segments=4)
    rounded(k, (0.40, 0.105, 0.006), at(-2.710, 0.480, 0, -90), "plain", WHITE, 0.002)
    rounded(k, (0.26, 0.048, 0.004), at(-2.7125, 0.480, 0, -90), "plain", "2b3f5c", 0.001)
    # Ears on the roof, before the box.
    for s in (-1, 1):
        k.slab([(s * 0.30, 0), (s * 0.72, 0), (s * 0.63, 0.30)], 0.080, at(-2.055, 2.110, 0, -90), "gloss", PAINT, 0.018)
        k.slab([(s * 0.385, 0.035), (s * 0.675, 0.035), (s * 0.612, 0.225)], 0.006, at(-2.1375, 2.110, 0, -90), "plain", "ffd9cf")
    # Sides: window, door, handle, step and mirror.
    for s in (-1, 1):
        def wall(x, y, out=0.0):
            slope = math.degrees(math.atan2(lean(y - 0.05) - lean(y + 0.05), 0.1) * half)
            return at(x, y, s * (half * lean(y) + out), 0 if s > 0 else 180, -slope)
        cab = [(-2.360, 1.330), (-1.400, 1.330), (-1.400, 1.945), (-2.150, 1.945)]
        middle = Vector((-1.86, 1.62))
        for grow, code, out in ((0.034, BLACK, -0.013), (0.0, "36586a", -0.009)):
            shape = [tuple(middle + (Vector(p) - middle) * (1 + grow / 0.34)) for p in cab]
            k.slab([((x) * s, y - 1.64) for x, y in rounder(shape, 0.05, 4)], 0.018, wall(0, 1.64, out), "gloss" if out > -0.012 else "plain", code, 0.004)
        printed(k, [(-1.98 * s, 0.24), (-1.84 * s, 0.24), (-1.98 * s, -0.25), (-2.12 * s, -0.25)][::s], wall(0, 1.64, 0.0092), "5f8799", "gloss", 0.001)
        for y in range(7):
            k.box((0.007, 0.205, 0.006), wall(-1.315, 0.60 + y * 0.205, -0.001), "plain", "4a3b30", 0)
        k.box((0.84, 0.007, 0.006), wall(-1.735, 2.035, -0.001), "plain", "4a3b30", 0)
        rounded(k, (0.140, 0.032, 0.028), wall(-1.420, 1.150, 0.008), "metal", CHROME, 0.012, segments=2)
        k.tube([wall(-2.36, 1.30) @ Vector((0, 0, 0)), wall(-2.42, 1.38, 0.09) @ Vector((0, 0, 0)), wall(-2.43, 1.50, 0.145) @ Vector((0, 0, 0))], 0.014, "plain", BLACK, 8)
        rounded(k, (0.060, 0.330, 0.170), at(-2.430, 1.620, s * (half + 0.105)), "gloss", PAINT, 0.028, segments=4)
        rounded(k, (0.006, 0.285, 0.130), at(-2.398, 1.620, s * (half + 0.105)), "metal", "cfe3ee", 0.002)
        x = AXLES[0]
        k.tube([(x - math.cos(i / 20 * math.pi) * (ARCH - 0.004), RADIUS + math.sin(i / 20 * math.pi) * (ARCH - 0.004), s * (half + 0.004)) for i in range(21)], 0.032, "plain", GRAPHITE, 10)
        rounded(k, (0.085, 0.034, 0.012), wall(-2.49, 1.105, 0.001), "gloss", "ff9f2e", 0.005, segments=2)


def cargo(k):
    """The box: a skin outside, a lining inside and the open side between them."""
    X0, X1, NOSE, TOP = -1.140, 2.690, -1.980, 2.950
    corners = [(X0, 0.36), (X0, 2.215), (NOSE, 2.215), (NOSE, TOP), (X1, TOP), (X1, 0.36)]
    top = rounder(corners, (0.0, 0.16, 0.12, 0.22, 0.14, 0.0), 6)
    low = arches(X0, X1, AXLES[1:], 0.36)
    prism(k, low + top[::-1][1:-1], HALF * 2, 0.075, [(PAINT, lambda c: c.y < 0.98), (WHITE, lambda c: 0.98 <= c.y < 1.05), (BODY, lambda c: c.y >= 1.05)], cell=0.21,
          xs=(-1.0, 1.0), ys=(LOW, 0.98, 1.05, HEAD), rim=lambda c: away(c, AXLES[1:], 0.36),
          hole=lambda c, n: c.z < -HALF + 0.01 and abs(c.x) < 1.0 and LOW < c.y < HEAD or abs(c.z) < 0.65 and math.hypot(c.x - AXLES[1], c.y - RADIUS) < ARCH + 0.01)
    # Lining: floor of planks, ceiling and walls.
    inside, mid, long = "e9dcc3", 0.775, 3.69
    x, w0, w1 = AXLES[1], AXLES[1] - 0.48, AXLES[1] + 0.48  # The rear wheels come up through the floor, into boxes.
    for i in range(10):
        for a, b in ((-1.09, w0), (w1, 2.645)) if i in (0, 1, 8, 9) else ((-1.09, 2.645),):
            block(k, (b - a, 0.030, 0.196), ((a + b) / 2, FLOOR - 0.015, -0.90 + i * 0.2), "wood", OAK if i % 3 else PINE, 0.004, 0.27, 1, 0)
    k.box((3.80, 0.12, 1.18), (mid, 0.465, 0), "plain", BLACK, 0)
    for s in (-1, 1):
        k.box((2.33, 0.12, 0.40), (0.115, 0.465, s * 0.79), "plain", BLACK, 0)
        k.box((0.40, 0.12, 0.40), (2.44, 0.465, s * 0.79), "plain", BLACK, 0)
    block(k, (long, 0.020, 1.98), (mid, 2.800, 0), "plain", "f4ecdb", 0, 0.30)
    for s, a in ((1, -1.10), (-1, 1.0)):
        for x0, x1, y0 in ((a, w0, 0.54), (w0, w1, 0.86), (w1, 2.655, 0.54)):
            block(k, (x1 - x0, 2.80 - y0, 0.020), ((x0 + x1) / 2, (2.80 + y0) / 2, s * 0.995), "plain", inside, 0, 0.20)
    for px in (X0 + 0.055, X1 - 0.050):
        block(k, (0.020, 2.28, 2.03), (px, 1.670, 0), "plain", inside, 0, 0.24)
    block(k, (0.075, 2.26, 0.020), (-1.0375, 1.670, -0.995), "plain", inside, 0, 0.17)
    block(k, (2.0, 0.36, 0.020), (0, 2.62, -0.995), "plain", inside, 0, 0.17)
    # The frame of the opening.
    for s in (-1, 1):
        rounded(k, (0.056, HEAD - LOW + 0.05, 0.110), (s * 1.012, (HEAD + LOW) / 2, -1.012), "metal", CHROME, 0.012, segments=2)
        k.box((0.016, HEAD - LOW, 0.024), (s * 0.978, (HEAD + LOW) / 2, -0.985), "metal", STEEL, 0.003)
    rounded(k, (2.08, 0.046, 0.110), (0, HEAD + 0.012, -1.012), "metal", CHROME, 0.012, segments=2)
    rounded(k, (2.08, 0.052, 0.120), (0, LOW + 0.018, -1.015), "metal", STEEL, 0.012, segments=2)
    hazard(k, 1.90, 0.034, at(0, LOW + 0.018, -1.0755, 180), 0.10)
    # The door, rolled up under the ceiling, with its last slats and a loop to pull it.
    k.lathe([(0, -0.97), (0.105, -0.97), (0.105, 0.97), (0, 0.97)], at(0, 2.640, -0.845, roll=90), "metal", "c4ccd1", 12)
    for i in range(12):
        a = i / 12 * math.tau
        k.box((1.95, 0.008, 0.010), Matrix.Translation((0, 2.640, -0.845)) @ Matrix.Rotation(a, 4, "X") @ at(0, 0, 0.104), "metal", "98a2a9", 0)
    for s in (-1, 1):
        rounded(k, (0.024, 0.250, 0.250), (s * 0.985, 2.645, -0.850), "metal", STEEL, 0.006, segments=1)
    for i in range(2):
        rounded(k, (1.92, 0.074, 0.018), (0, 2.462 - i * 0.076, -0.962), "metal", "d5dbdf", 0.006, segments=2)
    rounded(k, (1.93, 0.030, 0.032), (0, 2.340, -0.962), "plain", BLACK, 0.008, segments=2)
    strap(k, [(0.55 + 0.006 * math.sin(i), 2.330 - 0.024 * i, -0.985 - 0.005 * math.sin(i * 0.8)) for i in range(9)], 0.034, PAINT, (-1, 0, 0))
    k.ball(0.022, (0.552, 2.130, -0.986), "plain", "d9483b", 12)
    # Boxes over the rear wheels.
    for s in (-1, 1):
        for size, p in (((0.98, 0.026, 0.390), (x, 0.874, s * 0.795)), ((0.98, 0.36, 0.026), (x, 0.707, s * 0.606)), ((0.026, 0.36, 0.390), (w0, 0.707, s * 0.795)), ((0.026, 0.36, 0.390), (w1, 0.707, s * 0.795))):
            block(k, size, p, "metal", "8b949c", 0.006, 0.25, 1)
        k.box((0.95, 0.52, 0.02), (x, 0.60, s * 0.630), "plain", "15171b", 0)
        k.box((0.95, 0.02, 0.41), (x, 0.850, s * 0.835), "plain", "15171b", 0)
        for px in (w0 + 0.018, w1 - 0.018):
            k.box((0.02, 0.50, 0.40), (px, 0.61, s * 0.830), "plain", "15171b", 0)
    # Two shelves on the far side.
    for y in (1.26, 1.92):
        block(k, (3.50, 0.028, 0.400), (0.800, y, 0.780), "wood", PINE, 0.006, 0.22, 2, 0)
        rounded(k, (3.50, 0.050, 0.018), (0.800, y + 0.014, 0.572), "metal", TEAL, 0.006, segments=2)
        for px in (-0.93, -0.10, 0.80, 1.70, 2.53):
            k.tube([(px, y - 0.014, 0.600), (px, y - 0.200, 0.975)], 0.011, "metal", STEEL, 6)
    for px in (-0.945, 0.80, 2.545):
        rounded(k, (0.040, 2.22, 0.040), (px, 1.665, 0.968), "metal", TEAL, 0.008, segments=1)
    # Quilted blankets, rails and straps.
    quilt(k, 1.60, 1.60, at(X0 + 0.066, 1.72, -0.12, 90), "4f8c98", CORAL, 0.23)
    quilt(k, 1.60, 1.60, at(X1 - 0.061, 1.72, -0.12, -90), "e8765a", TEAL, 0.23)
    quilt(k, 1.60, 0.58, at(-0.03, 1.585, 0.984, 180), "e8765a", ORANGE)
    quilt(k, 1.60, 0.58, at(1.71, 1.585, 0.984, 180), "4f8c98", ORANGE)
    for y in (1.02, 2.28):
        rounded(k, (3.55, 0.060, 0.014), (0.80, y, 0.978), "metal", ZINC, 0.004, segments=1)
        for i in range(18):
            k.box((0.060, 0.020, 0.004), (-0.90 + i * 0.198, y, 0.9695), "plain", "2b3138", 0)
    for wx, side in ((X0 + 0.110, 1), (X1 - 0.105, -1)): # A strap across each blanket.
        pts = [(wx, 1.30 + 0.04 * math.sin(i / 10 * math.pi) * -1, -0.88 + 1.50 * i / 10) for i in range(11)]
        strap(k, pts, 0.048 * side, PAINT if side < 0 else "f3c63c", (0, 1, 0))
        buckle(k, at(wx + 0.002 * side, 1.265, -0.25, 90 * side) @ at(0, 0, 0, 0, 0, 90))
    for px, code, length in ((0.32, PAINT, 0.62), (1.24, "f3c63c", 0.48)): # Two that hang from the shelf's edge.
        pts = [(px + 0.012 * math.sin(i * 0.9), 1.936 - length * i / 8, 0.556 - 0.014 * math.sin(i * 0.7)) for i in range(9)]
        strap(k, pts, 0.046, code, (1, 0, 0))
        buckle(k, at(px + 0.008, 1.936 - length * 0.55, 0.552, 180))
    # Folded blankets on the upper shelf, and tie hooks on the floor.
    for i, code in enumerate((TEAL, CORAL, "f0dcae", ORANGE)):
        rounded(k, (0.46 - i * 0.012, 0.052, 0.330 - i * 0.008), (2.250 + 0.006 * (i % 2), 1.962 + i * 0.053, 0.785, i * 2.0 - 3), "fabric", code, 0.024, segments=3)
    k.lathe([(0, -0.27), (0.060, -0.265), (0.078, -0.250), (0.078, 0.250), (0.060, 0.265), (0, 0.27)], at(1.72, 2.014, 0.770, roll=90), "fabric", "4f8c98", 18)
    for d in (-0.14, 0.14):
        k.lathe([(0.079, -0.016), (0.082, -0.014), (0.082, 0.014), (0.079, 0.016)], at(1.72 + d, 2.014, 0.770, roll=90), "fabric", CORAL, 18)
    for px in (-0.70, 0.75, 2.20):
        for pz in (-0.35, 0.40):
            start = len(k.bm.faces)
            rounded(k, (0.090, 0.008, 0.060), (px, FLOOR + 0.003, pz), "metal", STEEL, 0.003, segments=1)
            k.tube([(px + math.cos(a) * 0.026, FLOOR + 0.014, pz + math.sin(a) * 0.020) for a in [i / 12 * math.tau for i in range(13)]], 0.005, "metal", CHROME, 6)
            k.printed.append((start, len(k.bm.faces)))
    # Light inside.
    start = len(k.bm.faces)
    for px in (0.0, 1.70):
        rounded(k, (0.90, 0.034, 0.120), (px, 2.776, 0.05), "metal", WHITE, 0.010, segments=2)
        rounded(k, (0.82, 0.012, 0.080), (px, 2.756, 0.05), "glow", "fff3da", 0.005, segments=1)
    k.printed.append((start, len(k.bm.faces)))
    # Outside. The company's round mark behind the door and on the far side, with a trail of paws.
    for s, x, y, r in ((-1, 1.86, 1.660, 0.330), (1, 1.72, 1.660, 0.400)):
        spot = at(x, y, s * HALF, 0 if s > 0 else 180)
        for size, code, out in ((r, PAINT, 0.000), (r * 0.87, WHITE, 0.003)):
            printed(k, [(math.cos(i / 48 * math.tau) * size, math.sin(i / 48 * math.tau) * size) for i in range(48)], spot @ at(0, 0, out), code, depth=0.004)
        paw(k, r * 1.22, spot @ at(0, -0.008, 0.007), PAINT, 0.003)
    for i in range(6):
        paw(k, 0.17, at(-0.86 + i * 0.36, 1.50 + (0.13 if i % 2 else -0.13) + i * 0.02, HALF, 0, 0, -72), [PAINT, TEAL, CORAL][i % 3], 0.003)
    for s in (-1, 1):
        face = 0 if s > 0 else 180
        x = AXLES[1]
        k.tube([(x - math.cos(i / 20 * math.pi) * (ARCH - 0.004), RADIUS + math.sin(i / 20 * math.pi) * (ARCH - 0.004), s * (HALF + 0.002)) for i in range(21)], 0.030, "plain", GRAPHITE, 10)
        for x0, x1 in ((-1.12, 1.29), (2.23, 2.68)):
            rounded(k, (x1 - x0, 0.080, 0.050), ((x0 + x1) / 2, 0.385, s * (HALF - 0.012)), "plain", GRAPHITE, 0.020, segments=2)
        for x in (-0.95 if s > 0 else -1.075, 0.35, 1.18, 2.52):
            if s < 0 and x == 0.35:
                continue
            rounded(k, (0.085, 0.034, 0.012) if x > -1 else (0.05, 0.034, 0.012), at(x, 0.72, s * (HALF + 0.001), face), "gloss", "ff9f2e", 0.005, segments=2)
    for z in (-0.66, -0.22, 0.22, 0.66): # Little lamps on its forehead.
        rounded(k, (0.110, 0.040, 0.030), at(NOSE - 0.004, 2.660, z, -90), "gloss", "ffb347", 0.013, segments=2)
    # Back doors, their bars, lamps and bumper.
    back = at(X1, 0, 0, 90)
    k.box((0.008, 1.98, 0.008), back @ at(0, 1.70, 0), "plain", "4a3b30", 0)
    for s in (-1, 1):
        k.box((0.008, 1.98, 0.008), back @ at(s * 0.930, 1.70, 0), "plain", "4a3b30", 0)
        k.box((0.93, 0.008, 0.008), back @ at(s * 0.465, 2.69, 0), "plain", "4a3b30", 0)
        k.tube([back @ Vector((s * 0.120, 0.76, 0.024)), back @ Vector((s * 0.120, 2.64, 0.024))], 0.014, "metal", CHROME, 8)
        for y in (0.80, 1.36, 2.02, 2.58):
            rounded(k, (0.060, 0.034, 0.036), back @ at(s * 0.120, y, 0.012), "metal", STEEL, 0.006, segments=1)
        rounded(k, (0.210, 0.036, 0.022), back @ at(s * 0.205, 1.20, 0.032), "metal", CHROME, 0.009, segments=2)
        for y in (0.90, 1.70, 2.50):
            rounded(k, (0.120, 0.050, 0.014), back @ at(s * 0.890, y, 0.004), "metal", STEEL, 0.005, segments=1)
        lamp = back @ at(s * 0.905, 0.640, 0.004)
        rounded(k, (0.160, 0.30, 0.030), lamp, "plain", BLACK, 0.012, segments=2)
        for y, code in ((0.085, "ff4a34"), (-0.012, "ffb347"), (-0.096, "fff2dc")):
            rounded(k, (0.132, 0.084 if y > 0 else 0.068, 0.034), lamp @ at(0, y, 0.004), "gloss", code, 0.012, segments=2)
    paw(k, 0.42, back @ at(0.52, 1.92, 0.001), PAINT, 0.003)
    paw(k, 0.26, back @ at(-0.52, 1.60, 0.001), TEAL, 0.003)
    rounded(k, (1.90, 0.130, 0.100), back @ at(0, 0.400, -0.030), "plain", GRAPHITE, 0.036, segments=3)
    rounded(k, (0.40, 0.105, 0.006), back @ at(0, 0.640, 0.003), "plain", WHITE, 0.002)
    rounded(k, (0.26, 0.048, 0.004), back @ at(0, 0.640, 0.007), "plain", "2b3f5c", 0.001)


def ramp(k):
    """Hooked on the sill; it reaches the ground 0.9 m from the side."""
    a, b = Vector((0, FLOOR + 0.004, -1.055)), Vector((0, 0.022, -HALF - 0.900))
    long, tilt = (a - b).length, math.degrees(math.atan2(a.y - b.y, a.z - b.z))
    lie = Matrix.Translation((a + b) / 2) @ Matrix.Rotation(math.radians(-tilt), 4, "X")  # Its -Z goes down to the ground.
    wide = 1.56
    block(k, (wide, 0.022, long), lie @ at(0, -0.012, 0), "metal", ZINC, 0.004, 0.2, 1)
    n = 12
    for i in range(n):
        rounded(k, (wide - 0.14, 0.012, 0.022), lie @ at(0, 0.004, (i + 0.5) / n * long - long / 2), "plain", "59626a", 0.004, segments=1)
    for s in (-1, 1):
        rounded(k, (0.050, 0.060, long + 0.01), lie @ at(s * (wide / 2 - 0.022), 0.010, 0), "gloss", PAINT, 0.016, segments=2)
        rounded(k, (0.040, 0.070, long * 0.82), lie @ at(s * 0.46, -0.050, 0.04), "metal", STEEL, 0.008, segments=1)
        rounded(k, (0.110, 0.030, 0.070), (s * 0.52, FLOOR + 0.006, -1.030), "metal", STEEL, 0.008, segments=1)
        k.rod(0.024, 0.040, at(s * (wide / 2 - 0.055), 0.024, -HALF - 0.830, roll=90) if s > 0 else at(s * (wide / 2 - 0.055) + 0.04, 0.024, -HALF - 0.830, roll=90), "plain", BLACK, 14)
    paw(k, 0.30, lie @ at(0, 0.0105, 0.02, 180, -90), PAINT, 0.002)


def truck():
    k = Kit("Truck")
    hull_cab(k)
    cargo(k)
    ramp(k)
    # Underneath: frame, arches, tank and exhaust.
    for s in (-1, 1):
        k.box((5.0, 0.14, 0.09), (0.05, 0.40, s * 0.40), "plain", BLACK, 0)
        k.box((0.93, 0.02, 0.28), (AXLES[0], 0.842, s * 0.840), "plain", "15171b", 0)
    k.box((1.36, 0.50, 1.42), (-1.90, 0.62, 0), "plain", "15171b", 0)
    for x in AXLES:
        k.tube([(x, RADIUS, -0.80), (x, RADIUS, 0.80)], 0.050, "metal", STEEL, 10)
    k.lathe([(0, -0.34), (0.120, -0.335), (0.140, -0.31), (0.140, 0.31), (0.120, 0.335), (0, 0.34)], at(0.62, 0.310, 0.80, roll=90), "metal", "aab3ba", 22)
    for d in (-0.2, 0.2):
        k.lathe([(0.141, -0.018), (0.147, -0.014), (0.147, 0.014), (0.141, 0.018)], at(0.62 + d, 0.310, 0.80, roll=90), "metal", STEEL, 22)
    rounded(k, (0.46, 0.22, 0.24), (-0.36, 0.300, 0.84), "plain", GRAPHITE, 0.03)
    k.box((0.10, 0.30, 0.55), (-1.17, 0.52, 0), "plain", BLACK, 0)
    k.tube(bend([(1.0, 0.30, -0.20), (2.45, 0.30, -0.20), (2.45, 0.30, -0.55), (2.73, 0.30, -0.55)], 0.08), 0.030, "metal", "8b949c", 12)
    ship(k, [], 0.55)


def truck_wheel():
    """Turns about Z; the outside of both sides is dressed."""
    k = Kit("Truck_Wheel")
    turn, r = Matrix.Rotation(math.radians(90), 4, "X"), RADIUS
    k.lathe([(0.225, -0.108), (r - 0.045, -0.114), (r - 0.012, -0.098), (r - 0.002, -0.062), (r - 0.002, 0.062), (r - 0.012, 0.098), (r - 0.045, 0.114), (0.225, 0.108)], turn, "plain", "1f2226", 44)
    for i in range(40): # Tread, in two slanted rows.
        a = i / 40 * math.tau
        for s in (-1, 1):
            k.box((0.026, 0.007, 0.082), Matrix.Rotation(a + s * 0.039, 4, "Z") @ at(0, r - 0.0035, s * 0.046, s * 14), "plain", "15171a", 0)
    for s in (-1, 1):
        face = Matrix.Rotation(math.radians(90 * s), 4, "X")
        k.lathe([(0.306, 0.1135), (0.292, 0.1170), (0.270, 0.1115)], face, "plain", "f3ecdf", 44)
        k.lathe([(0.232, 0.078), (0.232, 0.110), (0.215, 0.115), (0.192, 0.092), (0.128, 0.074), (0.100, 0.090), (0.088, 0.112), (0.060, 0.124), (0, 0.126)], face, "metal", CHROME, 40)
        for i in range(8):
            a = i / 8 * math.tau
            k.rod(0.020, 0.004, face @ at(math.cos(a) * 0.160, 0.082, math.sin(a) * 0.160), "plain", "2a2e33", 12, 0.001)
        for i in range(6):
            a = i / 6 * math.tau
            k.rod(0.0095, 0.012, face @ at(math.cos(a) * 0.110, 0.080, math.sin(a) * 0.110), "metal", STEEL, 6, 0.002)
        paw(k, 0.064, at(0, 0, 0.1262) if s > 0 else at(0, 0, -0.1262, 180), PAINT, 0.0015)
    ship(k, [], 0.10)


def cart():
    k = Kit("Cart")
    top, near, far, wide = 0.220, -0.170, -1.270, 0.72
    mid, long = (near + far) / 2, near - far
    # The platform: oak boards in a steel frame, a soft orange bumper and two strips of rubber.
    for i in range(6):
        w = (wide - 0.06) / 6
        block(k, (w - 0.003, 0.026, long - 0.02), (-wide / 2 + 0.03 + w * (i + 0.5), top - 0.013, mid), "wood", OAK if i % 2 else PINE, 0.004, 0.14, 1, 2)
    for s in (-1, 1):
        rounded(k, (0.034, 0.052, long - 0.02), (s * (wide / 2 - 0.018), top - 0.028, mid), "metal", TEAL, 0.010, segments=2)
        rounded(k, (0.060, 0.004, long - 0.16), (s * 0.20, top - 0.0008, mid), "plain", "3d444c", 0.0015, segments=1)
        rounded(k, (0.040, 0.036, long - 0.12), (s * 0.20, top - 0.044, mid), "metal", STEEL, 0.006, segments=1)
    for z in (near + 0.016, far - 0.016 + 0.032):
        rounded(k, (wide, 0.052, 0.034), (0, top - 0.028, z if z > mid else far + 0.017), "metal", TEAL, 0.010, segments=2)
    path = rounder([(-wide / 2 - 0.006, near + 0.004), (-wide / 2 - 0.006, far - 0.006), (wide / 2 + 0.006, far - 0.006), (wide / 2 + 0.006, near + 0.004)], 0.05, 5)
    k.tube([(x, top - 0.030, z) for x, z in path + path[:1]], 0.015, "plain", PAINT, 8)
    # Castors: the two under the handle turn and have a brake.
    r = 0.068
    for sx in (-1, 1):
        for z, swivel in ((near - 0.150, 18 * sx), (far + 0.150, 0)):
            where = at(sx * 0.255, 0, z, swivel)
            rounded(k, (0.100, 0.010, 0.090), where @ at(0, top - 0.060, 0), "metal", STEEL, 0.003, segments=1)
            k.rod(0.030, 0.016, where @ at(0, top - 0.080, 0), "metal", CHROME, 16)
            axle = where @ at(0, r + 0.002, 0.018, roll=90)
            k.lathe([(0.030, -0.018), (r - 0.010, -0.019), (r - 0.002, -0.013), (r, 0), (r - 0.002, 0.013), (r - 0.010, 0.019), (0.030, 0.018)], axle, "plain", "2a2e33", 26)
            for s in (-1, 1):
                k.lathe([(r - 0.018, 0.0195), (0.034, 0.0165), (0.018, 0.021), (0, 0.021)], axle @ (Matrix() if s > 0 else Matrix.Rotation(math.pi, 4, "X")), "gloss", PAINT, 22)
                rounded(k, (0.006, 0.096, 0.042), where @ at(s * 0.028, 0.110, 0.012, 0, -8), "metal", CHROME, 0.002, segments=1)
                k.rod(0.011, 0.010, where @ at(s * 0.036, r + 0.002, 0.018, roll=90) @ at(0, -0.005, 0), "metal", STEEL, 6, 0.002)
            if swivel:
                rounded(k, (0.050, 0.010, 0.046), where @ at(0, 0.138, 0.080, 0, 18), "gloss", "d9483b", 0.004, segments=2)
    # The handle: the bar is bare between the hands' limits and bends down out of them.
    bar, side = 1.020, 0.332
    path = bend([(-side, top - 0.02, near - 0.035), (-side, 0.780, near + 0.030), (-side, bar, 0.0), (side, bar, 0.0), (side, 0.780, near + 0.030), (side, top - 0.02, near - 0.035)], 0.060, 7)
    k.tube(path, 0.014, "metal", CHROME, 14)
    for s in (-1, 1):
        rounded(k, (0.064, 0.090, 0.062), (s * side, top + 0.030, near - 0.032), "metal", TEAL, 0.012, segments=2)
        k.rod(0.012, 0.012, at(s * (side + 0.032), top + 0.040, near - 0.032, roll=-90 * s), "metal", STEEL, 6, 0.002)
    k.tube([(-side, 0.560, near + 0.005), (side, 0.560, near + 0.005)], 0.011, "metal", CHROME, 10)
    # A plate with ears between the posts, low enough for the hands.
    plate = at(0, 0.690, near + 0.018, 0, 9)
    k.tube([(-side, 0.800, near + 0.036), (side, 0.800, near + 0.036)], 0.011, "metal", CHROME, 10)
    rounded(k, (0.340, 0.200, 0.014), plate, "gloss", PAINT, 0.006, segments=2)
    for s in (-1, 1):
        k.slab([(s * 0.060, 0), (s * 0.160, 0), (s * 0.140, 0.062)], 0.014, plate @ at(0, 0.096, -0.007), "gloss", PAINT, 0.003)
        paw(k, 0.135, plate @ at(0, -0.006, 0.0070 if s > 0 else -0.0070, 0 if s > 0 else 180), WHITE, 0.002)
        # A coiled strap at each side, on the lower bar.
    for x, code in ((-0.250, "f3c63c"), (0.250, CORAL)):
        for i in range(3):
            k.lathe([(0.030, -0.018), (0.034 + i * 0.007, -0.018), (0.034 + i * 0.007, 0.018), (0.030, 0.018), (0.030, -0.018)], at(x, 0.526 - i * 0.0, near + 0.005, roll=90), "fabric", code, 18)
        strap(k, [(x, 0.500 - 0.022 * i, near + 0.040 + 0.004 * math.sin(i * 1.3)) for i in range(7)], 0.034, code, (1, 0, 0))
        rounded(k, (0.040, 0.026, 0.008), (x, 0.362, near + 0.040), "metal", ZINC, 0.003, segments=1)
    ship(k, [], 0.22, True)


def moving_box():
    """Its middle at the origin, the label at +Z."""
    k = Kit("Moving_Box")
    w, h, d = 0.46, 0.32, 0.36
    card, deep, light = "cfa06a", "b98a55", "dcb27c"
    block(k, (w - 0.002, h - 0.008, d - 0.002), (0, 0, 0), "plain", card, 0.006, 0.08, 2)
    for s in (-1, 1): # Flaps, above and below.
        block(k, (w - 0.003, 0.0045, d / 2 - 0.002), (0, h / 2 - 0.0036, s * d / 4, 0, s * 0.6), "plain", light, 0.001, 0.09, 1)
        k.box((w - 0.003, 0.004, d / 2 - 0.002), (0, -h / 2 + 0.002, s * d / 4), "plain", deep, 0.001)
        for i in range(15): # The waves of the cardboard at the ends.
            k.box((0.0014, 0.0026, 0.0085), (s * (w / 2 - 0.0012), h / 2 - 0.0036, -d / 2 + 0.018 + i * 0.0232), "plain", "8d653a", 0)
        # Hand holes, with the flap folded in.
        end = at(s * (w / 2 - 0.0008), 0.070, 0, s * 90)
        hole = [(math.cos(i / 24 * math.tau) * 0.017 + math.copysign(0.036, math.cos(i / 24 * math.tau)), math.sin(i / 24 * math.tau) * 0.017) for i in range(24)]
        printed(k, [(x * 1.12, y * 1.22) for x, y in hole], end, light, depth=0.0010)
        printed(k, hole, end, "3d2a1a", depth=0.0016)
        rounded(k, (0.086, 0.009, 0.002), end @ at(0, 0.0125, 0.0010), "plain", deep, 0)
        # Tape over the seam and down the ends, cut with teeth.
        tape = at(s * (w / 2 - 0.0002), h / 2 - 0.0360, 0, s * 90)
        k.box((0.056, 0.0560, 0.0012), tape @ at(0, 0.0080, 0), "gloss", "f0dfb4", 0)
        for i in range(8):
            k.box((0.0050, 0.0050, 0.0012), tape @ at(-0.0245 + i * 0.0070, -0.0200, 0, 0, 0, 45), "gloss", "f0dfb4", 0)
        # Which way is up, and a glass.
        for x in (-0.030, 0.030):
            mark = tape @ at(x * 1.0 + 0.105, -0.150, 0)
            printed(k, [(-0.006, -0.032), (0.006, -0.032), (0.006, 0.006), (0.019, 0.006), (0, 0.034), (-0.019, 0.006), (-0.006, 0.006)], mark, "6e4a2a", depth=0.0010)
        printed(k, [(-0.066, -0.002), (0.066, -0.002), (0.066, 0.002), (-0.066, 0.002)], tape @ at(0.105, -0.194, 0), "6e4a2a", depth=0.0010)
        glass = tape @ at(-0.105, -0.152, 0)
        printed(k, [(-0.022, 0.036), (0.022, 0.036), (0.020, 0.012), (0.004, -0.004), (0.004, -0.030), (0.018, -0.036), (0.018, -0.040), (-0.018, -0.040), (-0.018, -0.036), (-0.004, -0.030), (-0.004, -0.004), (-0.020, 0.012)], glass, "6e4a2a", depth=0.0010)
    k.box((w - 0.0004, 0.0012, 0.056), (0, h / 2 - 0.0006, 0), "gloss", "f0dfb4", 0)
    for i in range(5):
        paw(k, 0.030, at(-0.176 + i * 0.088, h / 2 - 0.0002, 0, 0, -90), PAINT, 0.0006)
    # In front: the label, white, with an orange edge round it, and a small paw. Behind: the big stamp.
    front, back = at(0, -0.010, d / 2 - 0.0008), at(0, -0.010, -d / 2 + 0.0008, 180)
    printed(k, rounder([(-0.140, -0.070), (0.140, -0.070), (0.140, 0.070), (-0.140, 0.070)], 0.014, 4), front, PAINT, depth=0.0010)
    printed(k, rounder([(-0.130, -0.060), (0.130, -0.060), (0.130, 0.060), (-0.130, 0.060)], 0.006, 3), front, "fdfbf5", depth=0.0016)
    paw(k, 0.048, front @ at(0.186, 0.108, 0), PAINT, 0.0010)
    paw(k, 0.048, front @ at(-0.186, 0.108, 0), PAINT, 0.0010)
    for r, code, out in ((0.118, PAINT, 0.0), (0.108, card, 0.0004), (0.101, PAINT, 0.0008), (0.096, card, 0.0012)):
        printed(k, [(math.cos(i / 40 * math.tau) * r, math.sin(i / 40 * math.tau) * r) for i in range(40)], back @ at(0, 0, out), code, depth=0.0010)
    paw(k, 0.140, back @ at(0, -0.002, 0.0016), PAINT, 0.0010)
    ship(k, [], 0.10)


if __name__ == "__main__":
    makers = {f.__name__: f for f in (truck, truck_wheel, cart, moving_box)}
    names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for name in names or makers:
        makers[name]()
