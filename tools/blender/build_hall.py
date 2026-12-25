"""Builds what is bought for the warehouse: air conditioners, precision coolers, batteries, a generator and the cold aisle.

blender -b --factory-startup --python tools/blender/build_hall.py [-- hall_wall_ac hall_crac hall_battery hall_generator hall_aisle hall_outlet hall_plug hall_beacon]

Same pieces, colours and soft shadows as build_garage.py, in the game's coordinates (metres, Y up, the front at +Z).
Each file has its body and its fans apart: `FanRotor<n>` turns about its own Y, with its origin in the middle of the fan.
"""
import math, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bmesh, bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from build_garage import CORAL, CREAM, DARK, DEEP, ORANGE, OUT, STEEL, TEAL, WHITE, Kit, at
from build_station import BLACK, BODY, PAINT, SHELL, paw, ring, rounded

ZINC, CHROME, GRAPHITE, YELLOW, GREEN, ICE = "b4bcc2", "dfe4e8", "3a4047", "f3c63c", "7dff9a", "9fe4ff"
UNLIT = ("glow", "glass", "screen")
TURN = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


# Shapes

def cut(bm, axis, spots):
    for p in spots:
        co, no = Vector(), Vector()
        co[axis], no[axis] = p, 1
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=no)


def block(k, size, where, mat, code, bevel=0.01, cell=0.15, segments=3, grain=None):
    """A box with round edges and small faces, so that the soft shadows stay by what casts them."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal((*size, 1)))
    if bevel:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(bevel, min(size) * 0.49), segments=segments, profile=0.5, affect="EDGES")
    for axis in range(3):
        n = round(size[axis] / cell)
        cut(bm, axis, [(i / n - 0.5) * size[axis] for i in range(1, n)])
    k.add(bm, mat, code, where if isinstance(where, Matrix) else at(*where), grain)


def prism(k, outline, width, bevel, picks, mat="gloss", cell=0.12, xs=(), ys=(), rim=None, shape=None, hole=None):
    """An outline in XY made `width` wide along Z. `picks`: [(colour, test of a face's middle)]. `rim`: which edges get round."""
    bm = bmesh.new()
    bm.faces.new([bm.verts.new((x, y, -width / 2)) for x, y in outline])
    for v in bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])["geom"]:
        if isinstance(v, bmesh.types.BMVert):
            v.co.z += width
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    edges = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-6 and (rim is None or all(rim(v.co) for v in e.verts))]
    if bevel:
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=4, profile=0.5, affect="EDGES")
    lo = [min(v.co[i] for v in bm.verts) for i in range(3)]
    hi = [max(v.co[i] for v in bm.verts) for i in range(3)]
    for axis, exact in ((0, xs), (1, ys), (2, ())):
        n = round((hi[axis] - lo[axis]) / cell)
        even = [lo[axis] + (hi[axis] - lo[axis]) * i / n for i in range(1, n)]
        cut(bm, axis, list(exact) + [p for p in even if all(abs(p - q) > cell * 0.35 for q in exact)])
    if hole:
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if hole(f.calc_center_median(), f.normal)], context="FACES")
    for code, test in picks:
        part = bm.copy()
        bmesh.ops.delete(part, geom=[f for f in part.faces if not test(f.calc_center_median())], context="FACES")
        if shape:
            for v in part.verts:
                v.co = Vector(shape(v.co))
        k.add(part, mat, code)
    bm.free()


def sheet(k, point, nu, nv, mat, code, thick=0.0, where=None):
    """A curved sheet: `point(u, v)` for u, v in 0..1. With `thick` it has a back too."""
    bm = bmesh.new()
    grid = [[bm.verts.new(point(i / nu, j / nv)) for j in range(nv + 1)] for i in range(nu + 1)]
    for a, b in zip(grid, grid[1:]):
        for j in range(nv):
            bm.faces.new([a[j], b[j], b[j + 1], a[j + 1]])
    if thick:
        bm.normal_update()
        back = [[bm.verts.new(v.co - v.normal * thick) for v in row] for row in grid]
        for a, b in zip(back, back[1:]):
            for j in range(nv):
                bm.faces.new([a[j + 1], b[j + 1], b[j], a[j]])
        loop = [(i, 0) for i in range(nu)] + [(nu, j) for j in range(nv)] + [(i, nv) for i in range(nu, 0, -1)] + [(0, j) for j in range(nv, 0, -1)]
        for (i, j), (m, n) in zip(loop, loop[1:] + loop[:1]):
            bm.faces.new([grid[m][n], grid[i][j], back[i][j], back[m][n]])
    k.add(bm, mat, code, where)


def dots(k, w, h, pitch, r, where, code, seg=6):
    """The holes of a perforated plate, printed on it."""
    start = len(k.bm.faces)
    bm = bmesh.new()
    rows, cols = int(h / (pitch * 0.866)), int(w / pitch)
    for j in range(rows):
        for i in range(cols - j % 2):
            x, y = (i - (cols - 1 - j % 2) / 2) * pitch, (j - (rows - 1) / 2) * pitch * 0.866
            bm.faces.new([bm.verts.new((x + math.cos(a / seg * math.tau) * r, y + math.sin(a / seg * math.tau) * r, 0)) for a in range(seg)])
    k.add(bm, "plain", code, where)
    k.printed.append((start, len(k.bm.faces)))


def printed(k, outline, where, code, mat="plain", depth=0.002):
    start = len(k.bm.faces)
    k.slab(outline, depth, where, mat, code)
    k.printed.append((start, len(k.bm.faces)))


def bend(points, r=0.05, n=5):
    """A path with its corners made round."""
    points = [Vector(p) for p in points]
    out = [points[0]]
    for a, b, c in zip(points, points[1:], points[2:]):
        m = min(r, (a - b).length * 0.49, (c - b).length * 0.49)
        p, q = b + (a - b).normalized() * m, b + (c - b).normalized() * m
        out += [p.lerp(b, t).lerp(b.lerp(q, t), t) for t in [i / n for i in range(n + 1)]]
    return out + [points[-1]]


def rounder(points, radii, n=6):
    """A closed outline with its corners made round."""
    points, out = [Vector(p) for p in points], []
    for i, b in enumerate(points):
        a, c, r = points[i - 1], points[(i + 1) % len(points)], radii if isinstance(radii, float) else radii[i]
        if r <= 0:
            out.append(tuple(b))
            continue
        p, q = b + (a - b).normalized() * r, b + (c - b).normalized() * r
        out += [tuple(p.lerp(b, t).lerp(b.lerp(q, t), t)) for t in [j / n for j in range(n + 1)]]
    return out


def bolt(k, size, where):
    """The sign of danger: a yellow triangle with a lightning."""
    def tri(s):
        pts = []
        for i in range(3):
            a = math.pi / 2 + i * math.tau / 3
            c = Vector((math.cos(a), math.sin(a))) * s * 0.82
            pts += [tuple(c + Vector((math.cos(a + d), math.sin(a + d))) * s * 0.18) for d in (-0.9, -0.45, 0, 0.45, 0.9)]
        return pts
    printed(k, tri(size), where, "23272c")
    printed(k, tri(size * 0.86), where @ at(0, 0, 0.0015), YELLOW)
    printed(k, [(x * size, y * size) for x, y in ((0.10, 0.50), (-0.20, -0.02), (-0.02, -0.02), (-0.10, -0.38), (0.20, 0.12), (0.03, 0.12))], where @ at(0, 0, 0.003), "23272c")


def hazard(k, w, h, where, step=0.10):
    """Slanted stripes along a band."""
    printed(k, [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)], where, YELLOW)
    n = int((w - h) / step)
    for i in range(n):
        x = -w / 2 + (w - h) * (i + 0.25) / n
        printed(k, [(x, -h / 2), (x + step * 0.5, -h / 2), (x + step * 0.5 + h, h / 2), (x + h, h / 2)], where @ at(0, 0, 0.0012), "23272c")


def valve(k, where, code=CORAL):
    """A hand wheel on a pipe, looking towards +Z."""
    k.rod(0.034, 0.075, where @ at(0, -0.0375, 0), "metal", "c9a24a", 14, 0.008)
    k.rod(0.009, 0.075, where @ at(0, 0, 0.02, 0, 90), "metal", STEEL, 8)
    ring(k, 0.040, 0.0075, where @ at(0, 0, 0.09), "gloss", code, 18)
    for a in (0, 60, 120):
        k.box((0.078, 0.009, 0.007), where @ at(0, 0, 0.09, 0, 0, a), "gloss", code, 0)


# Fans

def rotor(r, hub, blades, code, depth=0.05):
    """Its axis is Y and blows towards +Y."""
    k = Kit("Rotor")
    k.lathe([(0, -depth * 0.5), (hub * 0.94, -depth * 0.5), (hub, -depth * 0.4), (hub, depth * 0.35), (hub * 0.80, depth * 0.62), (hub * 0.4, depth * 0.76), (0, depth * 0.80)], Matrix(), "plain", GRAPHITE, 24)
    span = math.tau / blades * 0.80
    for i in range(blades):
        def point(u, v, i=i):
            rad = hub * 0.94 + (r - hub * 0.94) * u
            wide = span * (0.70 + 0.30 * math.sin(math.pi * min(1, u * 0.85 + 0.15))) * (1 - 0.10 * u ** 6)
            a = i / blades * math.tau + (v - 0.5) * wide + 0.42 * u * u
            return Vector((math.cos(a) * rad, (v - 0.5) * depth * (1.05 - 0.45 * u) + 0.10 * depth * math.sin(v * math.pi), -math.sin(a) * rad))
        sheet(k, point, 5, 4, "plain", code, 0.0025)
    paw(k, hub * 0.95, at(0, depth * 0.80, 0, 0, -90), WHITE, 0.0015)
    return k


def wire(k, radius, thick, where, code, seg=26):
    k.tube([where @ Vector((math.cos(i / seg * math.tau) * radius, math.sin(i / seg * math.tau) * radius, 0)) for i in range(seg + 1)], thick, "metal", code, 5)


def cowl(k, r, deep, where, code, spokes=8, rings=4):
    """The round mouth of a fan, out of a flat wall at +Z, with its wire guard. Its fan turns at `deep` * 0.45."""
    lie = where @ at(0, 0, 0, 0, 90)
    k.lathe([(r + 0.040, 0), (r + 0.040, deep * 0.55), (r + 0.030, deep * 0.86), (r + 0.014, deep), (r + 0.003, deep * 0.94), (r, deep * 0.80), (r, 0.004)], lie, "gloss", code, 44)
    k.lathe([(r, 0.004), (r * 0.5, 0.004), (0, 0.004)], lie, "plain", "20252b", 32)
    front = where @ at(0, 0, deep * 0.93)
    for i in range(rings):
        wire(k, r * (0.24 + 0.76 * i / rings), 0.0038, front, CHROME)
    for i in range(spokes):
        a = i / spokes * math.tau
        k.tube([front @ Vector((math.cos(a) * r * 0.22, math.sin(a) * r * 0.22, 0.003)), front @ Vector((math.cos(a) * (r + 0.008), math.sin(a) * (r + 0.008), 0.001))], 0.0040, "metal", CHROME, 6)
    k.rod(r * 0.25, 0.010, front @ at(0, 0, -0.002, 0, 90), "gloss", code, 28, 0.004)
    return where @ at(0, 0, deep * 0.45, 0, 90)


# Shading and export

def shade(kit, reach, floor=False):
    """The soft shadows of build_garage.finish, for a kit on its own; `floor`: it stands on one."""
    bm = kit.bm
    bm.normal_update()
    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    bm.faces.index_update()
    flat = {i for a, b in kit.printed for i in range(a, b)}
    points = [v.co.copy() for v in bm.verts]
    faces = [[v.index for v in f.verts] for f in bm.faces if f.index not in flat and kit.mats[f.material_index] not in UNLIT]
    if floor:
        n = len(points)
        points += [Vector((x, -0.004, z)) for x, z in ((-9, -9), (-9, 9), (9, 9), (9, -9))]
        faces.append([n, n + 1, n + 2, n + 3])
    tree = BVHTree.FromPolygons(points, faces)
    golden = math.pi * (3 - math.sqrt(5))
    rays = [Vector((math.cos(i * golden) * math.sqrt((i + 0.5) / 28), math.sin(i * golden) * math.sqrt((i + 0.5) / 28), math.sqrt(1 - (i + 0.5) / 28))) for i in range(28)]
    known = {}
    for f in bm.faces:
        if kit.mats[f.material_index] in UNLIT:
            continue
        frame, middle = f.normal.to_track_quat("Z", "Y"), f.calc_center_median()
        for loop in f.loops:
            p = loop.vert.co
            key = (round(p.x, 3), round(p.y, 3), round(p.z, 3), round(f.normal.x, 1), round(f.normal.y, 1), round(f.normal.z, 1))
            if key not in known:
                start, shut = p.lerp(middle, 0.06) + f.normal * min(0.004, reach * 0.01), 0.0
                for r in rays:
                    hit = tree.ray_cast(start, frame @ r, reach)
                    if hit[0] is not None:
                        shut += 1 - (hit[3] / reach) ** 0.7
                known[key] = 1 - shut / len(rays)
            a = max(0.0, min(1.0, known[key])) ** 1.15
            c = loop[kit.color]
            loop[kit.color] = (c[0] * (0.30 + 0.70 * a), c[1] * (0.25 + 0.75 * a), c[2] * (0.27 + 0.73 * a), 1)


def ship(body, rotors=(), reach=0.4, floor=False):
    """Saves a model with several nodes. `rotors`: [(kit, its place)], named FanRotor0, FanRotor1... or [(kit, its place, its name)]."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    total = 0
    for i, (kit, place, *label) in enumerate([(body, Matrix())] + list(rotors)):
        name = label[0] if label else "FanRotor%d" % (i - 1) if i else body.name
        shade(kit, reach if i == 0 else 0.10, floor and i == 0)
        kit.bm.transform(TURN)
        kit.bm.normal_update()
        mesh = bpy.data.meshes.new(name)
        kit.bm.to_mesh(mesh)
        for m in kit.mats:
            mesh.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
        mesh.set_sharp_from_angle(angle=math.radians(38))
        mesh.color_attributes.active_color_name = mesh.color_attributes.default_color_name = "Color"
        o = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(o)
        bpy.context.view_layer.objects.active = o
        o.modifiers.new("Normals", "WEIGHTED_NORMAL").keep_sharp = True
        bpy.ops.object.modifier_apply(modifier="Normals")
        o.matrix_world = TURN @ place @ TURN.inverted()
        mesh.calc_loop_triangles()
        total += len(mesh.loop_triangles)
    path = OUT / (body.name.lower() + ".glb")
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True, export_image_format="NONE", export_animations=False, export_apply=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    print("SAVED %s: %d triangles, %d surfaces, %d fans, %d KB" % (path.name, total, len(body.mats), len(rotors), path.stat().st_size // 1024))


# A split air conditioner. Its origin is on the wall, at the middle of its lower edge.

def hall_wall_ac():
    k = Kit("Hall_Wall_AC")
    # The body from its side (Z, Y), with the mouth where the air comes out, low and in front.
    outline = [(0.012, 0.0), (0.012, 0.365), (0.03, 0.378), (0.185, 0.380), (0.225, 0.370), (0.254, 0.345), (0.268, 0.305), (0.272, 0.250), (0.270, 0.185), (0.262, 0.168), (0.248, 0.166),
               (0.205, 0.190), (0.155, 0.192), (0.115, 0.170), (0.095, 0.130), (0.095, 0.085), (0.115, 0.040), (0.130, 0.014), (0.120, 0.0)]
    for part, code in ((range(10, 17), "39424a"), ([*range(10), 17, 18], SHELL)):
        bm = bmesh.new()
        for i in range(8):
            x0, x1 = -0.48 + 0.12 * i, -0.36 + 0.12 * i
            for j in part:
                p, q = outline[j], outline[(j + 1) % len(outline)]
                bm.faces.new([bm.verts.new((x, y, z)) for x, (z, y) in ((x0, q), (x1, q), (x1, p), (x0, p))])
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
        k.add(bm, "gloss" if code == SHELL else "plain", code)
    for s in (-1, 1): # The cheeks.
        bm = bmesh.new()
        shape = rounder([(0.004, 0.0), (0.004, 0.388), (0.284, 0.388), (0.286, 0.170), (0.215, 0.0)], (0.012, 0.03, 0.110, 0.09, 0.06), 7)
        bm.faces.new([bm.verts.new((s * 0.475, y, z)) for z, y in shape])
        for v in bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])["geom"]:
            if isinstance(v, bmesh.types.BMVert):
                v.co.x += s * 0.075
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bmesh.ops.bevel(bm, geom=[e for e in bm.edges if all(abs(v.co.x) > 0.54 for v in e.verts)], offset=0.022, segments=4, profile=0.5, affect="EDGES")
        k.add(bm, "gloss", SHELL)
        k.box((0.004, 0.13, 0.004), (s * 0.4745, 0.240, 0.2705), "plain", "b9ad98", 0)
        for i in range(5):
            rounded(k, (0.003, 0.010, 0.120), (s * 0.5505, 0.250 + i * 0.020, 0.135), "plain", "8f8674", 0.0014, segments=1)
    # The louvre, open, and the small vanes behind it.
    def flap(u, v):
        a = 0.35 + v * 1.0
        return Vector(((u - 0.5) * 0.935, 0.052 - 0.105 * math.sin(a) + 0.028, 0.165 + 0.150 * (1 - math.cos(a)) + 0.075 * v))
    sheet(k, flap, 12, 6, "gloss", WHITE, 0.007)
    k.tube([(-0.468, flap(0, 1).y, flap(0, 1).z), (0.468, flap(1, 1).y, flap(1, 1).z)], 0.0065, "gloss", PAINT, 8)
    for i in range(12):
        rounded(k, (0.004, 0.072, 0.045), (-0.43 + i * 0.0782, 0.128, 0.218, 14, 24), "plain", "dcd3c2", 0.0015, segments=1)
    # Intake slots on top, the seam of the front lid and the orange line.
    for i in range(9):
        rounded(k, (0.92, 0.004, 0.008), (0, 0.3815, 0.045 + i * 0.017), "plain", "6d675c", 0.0015, segments=1)
    k.box((0.945, 0.004, 0.004), (0, 0.318, 0.2665), "plain", "b9ad98", 0)
    rounded(k, (0.945, 0.016, 0.006), (0, 0.196, 0.2715), "gloss", PAINT, 0.0025)
    # The display: a snowflake and three bars. A lamp and a paw.
    face = at(0.330, 0.258, 0.2725)
    rounded(k, (0.190, 0.062, 0.010), face, "gloss", BLACK, 0.004)
    for a in (0, 60, 120):
        k.box((0.036, 0.0042, 0.002), face @ at(-0.060, 0, 0.0055, 0, 0, a), "glow", ICE, 0)
    for i in range(4):
        k.box((0.013, 0.010 + i * 0.009, 0.002), face @ at(-0.010 + i * 0.021, -0.016 + i * 0.0045, 0.0055), "glow", ICE if i < 3 else "3f6b7a", 0)
    k.ball(0.0085, face @ at(0.076, 0, 0.004), "glow", GREEN, 12)
    paw(k, 0.085, at(-0.345, 0.258, 0.2712), PAINT, 0.004)
    # The plate on the wall and the pipes, that go into it under the windows: two with foam, one thin for the water.
    rounded(k, (1.02, 0.34, 0.012), (0, 0.19, 0.006), "metal", ZINC, 0.003)
    for i, (x, r, code) in enumerate(((0.36, 0.024, "eef0ec"), (0.425, 0.019, "eef0ec"), (0.480, 0.010, "7fa9b4"))):
        z = 0.052
        k.tube(bend([(x, 0.30, z), (x, 0.48, z), (x, 0.48, -0.02)], 0.035, 4), r, "fabric" if i < 2 else "plain", code, 14)
        if i < 2:
            k.lathe([(r + 0.0005, -0.011), (r + 0.003, -0.009), (r + 0.003, 0.009), (r + 0.0005, 0.011)], (x, 0.41, z), "plain", "c9c4b6", 14)
    rounded(k, (0.215, 0.085, 0.010), (0.42, 0.48, 0.005), "metal", STEEL, 0.004)
    # The barrel that blows.
    drum = Kit("Drum")
    n, half, r = 22, 0.462, 0.050
    for i in range(n):
        a = i / n * math.tau
        def vane(u, v, a=a):
            b, rad = a + 0.30 * v * v, r * (0.68 + 0.32 * v)
            return Vector((math.cos(b) * rad, (u - 0.5) * half * 2, math.sin(b) * rad))
        sheet(drum, vane, 1, 3, "plain", "a9d3de" if i % 11 else ORANGE, 0.0015)
    for i in range(7):
        k_y = -half + i * half / 3
        drum.lathe([(0.012, k_y - 0.002), (r, k_y - 0.002), (r + 0.001, k_y), (r, k_y + 0.002), (0.012, k_y + 0.002)], Matrix(), "plain", "7fb3c1", 22)
    drum.rod(0.012, half * 2 + 0.02, (0, -half - 0.01, 0), "metal", STEEL, 10)
    ship(k, [(drum, at(0, 0.112, 0.160, 0, 0, -90))], 0.22)


# A precision cooler

def hall_crac():
    k = Kit("Hall_CRAC")
    front = 0.370
    for x in (-0.55, 0.55):
        for z in (-0.36, 0.28):
            k.rod(0.045, 0.02, (x, 0, z), "plain", DARK, 18, 0.006)
            k.rod(0.016, 0.07, (x, 0.02, z), "metal", CHROME, 10)
    block(k, (1.24, 0.09, 0.78), (0, 0.115, -0.045), "plain", GRAPHITE, 0.015, 0.16, 2)
    block(k, (1.30, 1.80, 0.82), (0, 1.05, -0.04), "gloss", SHELL, 0.045, 0.16, 3)
    rounded(k, (1.306, 0.030, 0.826), (0, 1.080, -0.04), "gloss", PAINT, 0.012)
    # Two perforated doors.
    for s in (-1, 1):
        door = at(s * 0.312, 0.600, front)
        block(k, (0.600, 0.86, 0.040), door @ at(0, 0, 0.018), "metal", TEAL, 0.014, 0.2, 2)
        block(k, (0.520, 0.76, 0.010), door @ at(0, 0, 0.038), "metal", DEEP, 0.004, 0.2, 1)
        dots(k, 0.505, 0.745, 0.0345, 0.0112, door @ at(0, 0, 0.0435), "161d22")
        rounded(k, (0.024, 0.200, 0.022), door @ at(-s * 0.272, 0.02, 0.058), "metal", CHROME, 0.009)
        for y in (-0.06, 0.10):
            rounded(k, (0.018, 0.022, 0.030), door @ at(-s * 0.272, y, 0.044), "metal", STEEL, 0.004, segments=1)
        for y in (-0.32, 0.32):
            k.rod(0.011, 0.075, door @ at(s * 0.300, y - 0.037, 0.034), "metal", CHROME, 10)
    # The control panel, over the doors.
    desk = at(0, 1.180, front)
    rounded(k, (0.92, 0.130, 0.050), desk @ at(0, 0, 0.018), "plain", GRAPHITE, 0.020, segments=4)
    rounded(k, (0.250, 0.094, 0.010), desk @ at(-0.02, 0, 0.044), "gloss", BLACK, 0.004)
    k.box((0.228, 0.076, 0.002), desk @ at(-0.02, 0, 0.0498), "glow", "1f6f86", 0)
    for i in range(12): # The curve of the temperature.
        x, h = -0.105 + i * 0.0112, 0.012 + 0.020 * (0.5 + 0.5 * math.sin(i * 0.9))
        k.box((0.0072, h, 0.002), desk @ at(x - 0.02, -0.030 + h / 2, 0.0512), "glow", ICE, 0)
    for a in (0, 60, 120):
        k.box((0.046, 0.0050, 0.002), desk @ at(0.055, 0.004, 0.0512, 0, 0, a), "glow", "e9fbff", 0)
    for i, c in enumerate((GREEN, "ffd45c", "ff6a4d", ICE)):
        k.rod(0.0150, 0.008, desk @ at(-0.385 + i * 0.054, 0, 0.040, 0, 90), "metal", CHROME, 16, 0.002)
        k.ball(0.0115, desk @ at(-0.385 + i * 0.054, 0, 0.048), "glow", c, 12)
    k.rod(0.030, 0.012, desk @ at(0.210, 0, 0.041, 0, 90), "metal", CHROME, 22, 0.003)
    k.rod(0.022, 0.022, desk @ at(0.210, 0, 0.044, 0, 90), "plain", PAINT, 18, 0.005)
    k.box((0.005, 0.017, 0.002), desk @ at(0.210, 0.011, 0.067), "plain", WHITE, 0)
    for i in range(6):
        rounded(k, (0.026, 0.026, 0.008), desk @ at(0.285 + i % 3 * 0.040, 0.020 - i // 3 * 0.040, 0.044), "plain", [WHITE, TEAL, CORAL][i % 3], 0.003, segments=1)
    # The fans.
    rotors = []
    for s in (-1, 1):
        lie = cowl(k, 0.245, 0.080, at(s * 0.315, 1.575, front), PAINT)
        rotors.append((rotor(0.236, 0.062, 7, "bfe3ec", 0.045), lie))
    paw(k, 0.10, at(0, 1.835, front), PAINT, 0.004)
    # Sides: a slatted panel and a lifting handle.
    for s in (-1, 1):
        wall = at(s * 0.650, 1.05, -0.04, s * 90)
        if s < 0:
            for i in range(9):
                rounded(k, (0.52, 0.022, 0.016), wall @ at(0, 0.60 - i * 0.045, 0.002, 0, 28), "metal", "cfc6b6", 0.005, segments=1)
            bolt(k, 0.075, wall @ at(0, -0.42, 0.001))
    # The galvanised duct up to the ceiling, with its mouth towards the hall.
    def tin(size, p, code=ZINC, b=0.006, cell=0.2):
        block(k, size, p, "metal", code, b, cell, 1)
    duct_z = -0.10
    tin((0.98, 0.050, 0.60), (0, 1.970, duct_z), "98a2a9")
    tin((0.90, 0.110, 0.52), (0, 2.040, duct_z), GRAPHITE)
    for i in range(3):
        block(k, (0.930, 0.020, 0.55), (0, 2.012 + i * 0.030, duct_z), "fabric", "4a525a", 0.008, 0.2, 2)
    tin((0.90, 1.96, 0.52), (0, 3.080, duct_z))
    for y in (2.105, 2.765, 3.400, 4.085):
        tin((0.965, 0.030, 0.585), (0, y, duct_z), "98a2a9")
        for x in (-0.44, -0.15, 0.15, 0.44):
            k.rod(0.008, 0.006, (x, y, duct_z + 0.292, 0, 90), "metal", CHROME, 6, 0.001)
    for y0, y1 in ((2.13, 2.74), (2.79, 3.375)): # The crossed folds that keep tin stiff.
        for s in (-1, 1):
            a, b = Vector((-0.42 * s, y0 + 0.02, duct_z + 0.2605)), Vector((0.42 * s, y1 - 0.02, duct_z + 0.2605))
            start = len(k.bm.faces)
            k.tube([a, b], 0.0040, "metal", "9aa4ab", 5)
            k.printed.append((start, len(k.bm.faces)))
    rounded(k, (0.80, 0.56, 0.030), (0, 3.740, duct_z + 0.268), "metal", "98a2a9", 0.008)
    k.box((0.72, 0.48, 0.008), (0, 3.740, duct_z + 0.284), "plain", "1b2126", 0)
    for i in range(7):
        rounded(k, (0.72, 0.066, 0.008), (0, 3.545 + i * 0.065, duct_z + 0.302, 0, 40), "metal", "d5dbdf", 0.003, segments=1)
    for i, x in enumerate((-0.26, -0.06, 0.18)): # Ribbons that tell that it blows.
        def ribbon(u, v, x=x, i=i):
            return Vector((x + (v - 0.5) * 0.026 + 0.012 * math.sin(u * 5 + i), 3.60 - 0.22 * u ** 1.3 - i * 0.01, duct_z + 0.325 + 0.17 * u ** 0.7 + 0.018 * math.sin(u * 8 + i * 2)))
        sheet(k, ribbon, 8, 1, "fabric", [CORAL, ORANGE, TEAL][i], 0.002)
    # Cold water in and out, by the right side.
    for i, (z, code) in enumerate(((-0.27, "5fb0c4"), (-0.10, CORAL))):
        x = 0.735
        k.tube(bend([(0.64, 0.42 + i * 0.16, z), (x, 0.42 + i * 0.16, z), (x, 2.62, z), (0.44, 2.62, z)], 0.06), 0.026, "metal", code, 14)
        for y in (0.62 + i * 0.16, 1.62, 2.40):
            k.lathe([(0.027, -0.014), (0.036, -0.012), (0.036, 0.012), (0.027, 0.014)], (x, y, z), "metal", CHROME, 14)
        k.rod(0.040, 0.018, (0.648, 0.42 + i * 0.16, z, 0, 0, -90), "metal", CHROME, 16)
        valve(k, at(x, 1.00 + i * 0.22, z, 90), PAINT if i else TEAL)
        k.rod(0.040, 0.018, at(x + 0.020, 1.48, z, 90, 90), "metal", CHROME, 20, 0.004)
        k.rod(0.033, 0.002, at(x + 0.038, 1.48, z, 90, 90), "plain", WHITE, 20, 0.0005)
        k.box((0.004, 0.026, 0.002), at(x + 0.041, 1.48, z, 90) @ at(0.004, 0.008, 0, 0, 0, -35), "plain", "d9483b", 0)
    for y in (0.84, 2.05):
        rounded(k, (0.016, 0.026, 0.27), (0.705 if y < 1.9 else 0.700, y, -0.185), "metal", STEEL, 0.004)
        rounded(k, (0.075, 0.026, 0.016), (0.670, y, -0.185), "metal", STEEL, 0.004) if y < 1.9 else None
    ship(k, rotors, 0.35, True)


# A bank of batteries

def hall_battery():
    k = Kit("Hall_Battery")
    w, h, d = 1.30, 2.00, 0.80
    for x in (-0.56, 0.56):
        for z in (-0.32, 0.32):
            k.rod(0.042, 0.05, (x, 0, z), "plain", DARK, 16, 0.006)
    block(k, (1.26, 0.11, 0.76), (0, 0.105, 0), "plain", GRAPHITE, 0.014, 0.16, 2)
    # The cabinet, hollow in front.
    code, y0, y1 = SHELL, 0.16, 1.66
    block(k, (w, h - 0.16, 0.10), (0, (h + 0.16) / 2, -0.35), "gloss", code, 0.03, 0.22, 2)
    for s in (-1, 1):
        block(k, (0.060, h - 0.16, d), (s * 0.620, (h + 0.16) / 2, 0), "gloss", code, 0.026, 0.16)
    block(k, (w, h - y1, d), (0, (h + y1) / 2, 0), "gloss", code, 0.040, 0.16, 3)
    block(k, (1.22, 0.05, 0.74), (0, 0.185, 0), "metal", STEEL, 0.006, 0.15, 1)
    block(k, (0.045, y1 - y0, 0.70), (0, (y0 + y1) / 2, 0), "metal", STEEL, 0.006, 0.14, 1)
    k.box((1.20, y1 - y0, 0.01), (0, (y0 + y1) / 2, -0.295), "plain", "2c343b", 0, cells=0.15)
    # Five shelves with four batteries on each side.
    rows, step = 5, 0.288
    for r in range(rows):
        y = 0.212 + r * step
        for s in (-1, 1):
            if r:
                block(k, (0.565, 0.014, 0.60), (s * 0.306, y - 0.007, 0.0), "metal", STEEL, 0.003, 0.15, 1)
                k.box((0.565, 0.028, 0.010), (s * 0.306, y - 0.012, 0.300), "metal", TEAL, 0.002)
            tops = []
            for i in range(4):
                x = s * 0.306 + (i - 1.5) * 0.136
                rounded(k, (0.122, 0.150, 0.34), (x, y + 0.075, 0.095), "plain", "3b464f", 0.006, segments=1)
                rounded(k, (0.124, 0.030, 0.342), (x, y + 0.152, 0.095), "plain", PAINT if (i + r) % 4 else ORANGE, 0.006, segments=1)
                rounded(k, (0.094, 0.066, 0.004), (x, y + 0.066, 0.266), "plain", "e9e2d2", 0)
                for j in range(3):
                    k.box((0.017, 0.030, 0.002), (x - 0.024 + j * 0.024, y + 0.062, 0.2685), "plain", "5fb07a", 0)
                k.ball(0.0070, (x + 0.043, y + 0.118, 0.265), "glow", "8dffa0" if (i, r, s) != (2, 3, 1) else "ffd45c", 6)
                for t, c in ((-0.030, "d9483b"), (0.030, "23272c")):
                    k.lathe([(0.0125, 0), (0.0125, 0.012), (0.008, 0.018), (0, 0.018)], (x + t, y + 0.166, 0.205), "plain", c, 7)
                    tops.append(Vector((x + t, y + 0.180, 0.205)))
            for a, b in zip(tops[1::2], tops[2::2]): # Each one to the next.
                k.tube([a, a.lerp(b, 0.5) + Vector((0, 0.020, 0.004)), b], 0.0058, "plain", "d9483b", 5)
            k.tube(bend([tops[0], tops[0] + Vector((0, 0.03, -0.05)), (s * 0.306 - 0.262, y + 0.20, 0.10), (s * 0.306 - 0.262, y + 0.20, -0.28)], 0.03, 2), 0.0065, "plain", "23272c", 5)
    # A strip of light inside each side, so that the rows are seen.
    for s in (-1, 1):
        rounded(k, (0.50, 0.012, 0.022), (s * 0.306, y1 - 0.012, 0.315), "glow", "eaf6ff", 0.004)
    # The glass doors.
    for s in (-1, 1):
        x, z, high = s * 0.302, 0.372, y1 - y0 - 0.02
        door = at(x, (y0 + y1) / 2, z)
        for t in (-1, 1):
            rounded(k, (0.050, high, 0.034), door @ at(t * 0.270, 0, 0), "metal", TEAL, 0.010, segments=2)
            rounded(k, (0.590, 0.050, 0.034), door @ at(0, t * (high / 2 - 0.025), 0), "metal", TEAL, 0.010, segments=2)
        k.box((0.500, high - 0.09, 0.006), door, "glass", "dff3f7", 0)
        for t in (0.0, 0.055): # Two slanted shines.
            k.slab([(-0.10 + t, -0.34), (-0.085 + t * 1.1, -0.34), (0.105 + t * 1.1, 0.10), (0.09 + t, 0.10)], 0.0008, door @ at(0.08, 0.28, 0.0035), "glass", "ffffff")
        rounded(k, (0.022, 0.170, 0.022), door @ at(-s * 0.270, 0.02, 0.040), "metal", CHROME, 0.009)
        for y in (-0.045, 0.085):
            rounded(k, (0.016, 0.020, 0.030), door @ at(-s * 0.270, y, 0.026), "metal", STEEL, 0.004, segments=1)
        for y in (-0.55, 0.0, 0.55):
            k.rod(0.010, 0.080, door @ at(s * 0.300, y - 0.04, 0.012), "metal", CHROME, 10)
    # Over them: display, bypass switch, lamps and the sign.
    band = at(0, 1.835, 0.400)
    rounded(k, (1.302, 0.022, 0.804), (0, 1.690, 0), "gloss", PAINT, 0.009)
    rounded(k, (0.330, 0.170, 0.020), band @ at(-0.360, 0, 0.004), "gloss", BLACK, 0.012)
    rounded(k, (0.215, 0.090, 0.004), band @ at(-0.380, 0.004, 0.015), "glow", "d8ffe0", 0.001)
    k.box((0.016, 0.040, 0.004), band @ at(-0.264, 0.004, 0.015), "glow", "d8ffe0", 0)
    k.box((0.199, 0.074, 0.004), band @ at(-0.380, 0.004, 0.0165), "gloss", BLACK, 0)
    for i in range(5):
        k.box((0.031, 0.060, 0.004), band @ at(-0.457 + i * 0.0385, 0.004, 0.018), "glow", "7dff9a" if i < 4 else "2f6b42", 0)
    for i, c in enumerate((GREEN, GREEN, "ffd45c")):
        k.ball(0.009, band @ at(-0.225, 0.040 - i * 0.038, 0.012), "glow", c, 10)
    rounded(k, (0.190, 0.190, 0.014), band @ at(0.035, 0, 0.004), "plain", YELLOW, 0.012)
    k.rod(0.068, 0.018, band @ at(0.035, 0, 0.010, 0, 90), "plain", GRAPHITE, 30, 0.005)
    rounded(k, (0.034, 0.128, 0.034), band @ at(0.035, 0, 0.040, 0, 0, -38), "gloss", "d9483b", 0.012, segments=3)
    k.box((0.006, 0.040, 0.002), band @ at(0.035, 0, 0.058, 0, 0, -38) @ at(0, 0.036, 0), "plain", WHITE, 0)
    for a, c in ((-38, GREEN), (38, "ff6a4d")):
        t = math.radians(a)
        k.ball(0.0065, band @ at(0.035 + math.sin(-t) * -0.082, math.cos(t) * 0.082, 0.010), "glow", c, 8)
    bolt(k, 0.095, band @ at(0.270, -0.014, 0.001))
    paw(k, 0.11, band @ at(0.500, 0, 0.0), PAINT, 0.004)
    # Vents by the sides and the conduits that go up.
    for s in (-1, 1):
        wall = at(s * 0.650, 0.46, 0, s * 90)
        for y in (0, 1.02):
            for i in range(7):
                rounded(k, (0.42, 0.018, 0.012), wall @ at(0, y + i * 0.036, 0.001, 0, 25), "metal", "cfc6b6", 0.004, segments=1)
    block(k, (0.62, 0.05, 0.30), (0, 2.020, -0.16), "metal", STEEL, 0.012, 0.15, 2)
    for i, c in enumerate(("d9483b", "23272c", TEAL)):
        x = -0.18 + i * 0.18
        k.rod(0.036, 0.040, (x, 2.040, -0.16), "metal", CHROME, 16)
        k.tube(bend([(x, 2.06, -0.16), (x, 2.20 + i * 0.03, -0.16), (x, 2.20 + i * 0.03, -0.375), (x, 2.42, -0.375)], 0.07, 5), 0.019, "plain", c, 10)
    rounded(k, (0.52, 0.030, 0.020), (0, 2.36, -0.385), "metal", STEEL, 0.006)
    ship(k, [], 0.32, True)


# A diesel generator. Its radiator is at -X.

def hall_generator():
    k = Kit("Hall_Generator")
    # Drip tray, feet and skid.
    block(k, (2.60, 0.014, 1.20), (0, 0.009, 0), "metal", STEEL, 0, 0.2, 1)
    for s in (-1, 1):
        rounded(k, (2.60, 0.060, 0.018), (0, 0.030, s * 0.591), "metal", ZINC, 0.006)
        rounded(k, (0.018, 0.060, 1.20), (s * 1.291, 0.030, 0), "metal", ZINC, 0.006)
        for x in (-0.95, 0, 0.95):
            k.lathe([(0, 0.016), (0.062, 0.016), (0.062, 0.028), (0.040, 0.034), (0.054, 0.052), (0.040, 0.068), (0.054, 0.086), (0.040, 0.100), (0.050, 0.108), (0, 0.108)], (x, 0, s * 0.42), "plain", BLACK, 12)
        block(k, (2.46, 0.150, 0.090), (0, 0.183, s * 0.450), "metal", GRAPHITE, 0.014, 0.2, 1)
        for x in (-0.55, 0.55):
            rounded(k, (0.230, 0.070, 0.006), (x, 0.183, s * 0.4965), "plain", "15181b", 0.002)
        hazard(k, 0.34, 0.110, at(-1.03, 0.183, s * 0.4955, 0 if s > 0 else 180), 0.075)
        hazard(k, 0.34, 0.110, at(1.03, 0.183, s * 0.4955, 0 if s > 0 else 180), 0.075)
    for s in (-1, 1):
        block(k, (0.070, 0.150, 0.90), (s * 1.200, 0.183, 0), "metal", GRAPHITE, 0.014, 0.13, 2)
        hazard(k, 0.86, 0.110, at(s * 1.2355, 0.183, 0, s * 90), 0.09)
    # The canopy.
    width, front = 1.06, 0.53
    outline = rounder([(-1.20, 0.26), (-1.20, 1.58), (1.20, 1.58), (1.20, 0.26)], (0.03, 0.24, 0.24, 0.03), 7)
    prism(k, outline, width, 0.075, [(PAINT, lambda c: c.y < 0.66), (WHITE, lambda c: 0.66 <= c.y < 0.72), (BODY, lambda c: c.y >= 0.72)], cell=0.15, ys=(0.66, 0.72), rim=lambda c: c.y > 0.295)
    # The radiator end: its fan behind a guard.
    lie = cowl(k, 0.400, 0.090, at(-1.198, 0.930, 0, -90), GRAPHITE, 10, 6)
    # The other end: the air comes in through deep slats.
    end = at(1.200, 0.930, 0, 90)
    rounded(k, (0.78, 0.78, 0.030), end, "plain", GRAPHITE, 0.012)
    for i in range(9):
        rounded(k, (0.70, 0.070, 0.010), end @ at(0, -0.31 + i * 0.077, 0.018, 0, 35), "metal", "d8ccb4", 0.004, segments=1)
    # Doors along both sides: a seam, slats, hinges and latches.
    for s in (-1, 1):
        wall = at(0, 0, s * front, 0 if s > 0 else 180)
        for i, x in enumerate((-0.62, 0.02, 0.66)):
            if s > 0 and i == 2:
                continue
            for t in (-1, 1):
                k.box((0.007, 1.00, 0.006), wall @ at(x * s + t * 0.300, 0.880, 0.0), "plain", "5a4a3a", 0)
                k.box((0.607, 0.007, 0.006), wall @ at(x * s, 0.880 + t * 0.50, 0.0), "plain", "5a4a3a", 0)
                k.rod(0.012, 0.080, wall @ at(x * s - 0.300, 0.840 + t * 0.32, 0.010), "metal", CHROME, 8)
            rounded(k, (0.440, 0.360, 0.008), wall @ at(x * s, 1.110, 0.001), "plain", "3b3f43", 0.004, segments=1)
            for j in range(7):
                rounded(k, (0.420, 0.040, 0.008), wall @ at(x * s, 0.965 + j * 0.049, 0.012, 0, 32), "metal", "e0d4bd", 0.003, segments=1)
            rounded(k, (0.034, 0.110, 0.020), wall @ at(x * s + 0.250, 0.820, 0.008), "metal", CHROME, 0.008, segments=2)
            rounded(k, (0.018, 0.060, 0.020), wall @ at(x * s + 0.250, 0.828, 0.020), "plain", BLACK, 0.006, segments=2)
        for x in (-0.99, 0.99):
            rounded(k, (0.090, 0.034, 0.012), wall @ at(x * s, 0.500, 0.001), "gloss", "ff9f2e", 0.005)
    paw(k, 0.26, at(-0.62, 0.500, front), WHITE, 0.004)
    bolt(k, 0.090, at(0.02, 0.485, front + 0.001))
    # The control panel under a visor.
    desk = at(0.700, 1.080, front)
    rounded(k, (0.480, 0.560, 0.030), desk @ at(0, 0, 0.004), "plain", GRAPHITE, 0.014, segments=4)
    rounded(k, (0.500, 0.026, 0.110), desk @ at(0, 0.290, 0.045, 0, 10), "gloss", PAINT, 0.010)
    rounded(k, (0.300, 0.150, 0.010), desk @ at(-0.060, 0.170, 0.020), "gloss", BLACK, 0.004)
    k.box((0.274, 0.124, 0.002), desk @ at(-0.060, 0.170, 0.026), "glow", "1c5c4a", 0)
    for i in range(28):
        x = i / 27
        k.box((0.0085, 0.0050, 0.002), desk @ at(-0.185 + x * 0.250, 0.170 + 0.036 * math.sin(x * math.tau * 2), 0.0275), "glow", "a8ffcb", 0)
    for i in range(2): # Two dials.
        dial = desk @ at(-0.130 + i * 0.140, 0.010, 0.018, 0, 90)
        k.rod(0.056, 0.014, dial, "metal", CHROME, 26, 0.004)
        k.rod(0.046, 0.0155, dial, "plain", "fbf8ef", 26, 0.0005)
        flat = desk @ at(-0.130 + i * 0.140, 0.010, 0.0340)
        for j in range(7):
            a = math.radians(210 - j * 40)
            k.box((0.009, 0.0032, 0.0012), flat @ at(math.cos(a) * 0.036, math.sin(a) * 0.036, 0, 0, 0, math.degrees(a)), "plain", "23272c" if j < 5 else "d9483b", 0)
        k.box((0.0045, 0.040, 0.002), flat @ at(0, 0, 0.001, 0, 0, 35 - i * 50) @ at(0, 0.014, 0), "plain", "d9483b", 0)
        k.rod(0.006, 0.004, flat @ at(0, 0, 0, 0, 90), "plain", "23272c", 10)
    rounded(k, (0.090, 0.090, 0.008), desk @ at(0.165, 0.010, 0.020), "plain", YELLOW, 0.003, segments=1)
    k.rod(0.020, 0.018, desk @ at(0.165, 0.010, 0.020, 0, 90), "plain", STEEL, 16)
    k.lathe([(0, 0.0), (0.034, 0.0), (0.036, 0.008), (0.026, 0.018), (0, 0.020)], desk @ at(0.165, 0.010, 0.038, 0, 90), "gloss", "d9483b", 22)
    for i, c in enumerate((GREEN, "ffd45c", "ff6a4d")):
        k.ball(0.011, desk @ at(0.165, 0.225 - i * 0.048, 0.018), "glow", c, 10)
    for i in range(5):
        rounded(k, (0.052, 0.040, 0.014), desk @ at(-0.160 + i * 0.070, -0.110, 0.020), "plain", ["4fa37a", "f4f1ea", "f4f1ea", TEAL, CORAL][i], 0.005, segments=2)
    for i in range(3): # Where the cables of the building come out.
        x = -0.140 + i * 0.120
        k.rod(0.034, 0.024, desk @ at(x, -0.205, 0.016, 0, 90), "plain", ["23272c", "d9483b", TEAL][i], 18, 0.005)
        k.tube([desk @ Vector(p) for p in bend([(x, -0.205, 0.03), (x, -0.205, 0.075), (x, -0.42, 0.075), (x + 0.02, -0.84, 0.045)], 0.05, 4)], 0.014, "plain", ["23272c", "d9483b", TEAL][i], 8)
    rounded(k, (0.400, 0.110, 0.080), (0.700, 0.200, front + 0.010), "metal", GRAPHITE, 0.016)
    for i in range(3):
        k.rod(0.024, 0.022, (0.580 + i * 0.120, 0.252, front + 0.045), "metal", CHROME, 14, 0.004)
    # On the roof: fuel cap with its gauge, rings to lift it, and the exhaust.
    top = 1.580
    k.rod(0.085, 0.016, (-0.72, top - 0.004, 0.24), "metal", STEEL, 26, 0.004)
    k.lathe([(0, 0.0), (0.058, 0), (0.062, 0.010), (0.062, 0.034), (0.052, 0.044), (0, 0.046)], (-0.72, top + 0.010, 0.24), "gloss", "d9483b", 12)
    rounded(k, (0.110, 0.020, 0.022), (-0.72, top + 0.060, 0.24, 25), "gloss", "d9483b", 0.008)
    for x in (-0.36, 0.30):
        for s in (-1, 1):
            wire(k, 0.038, 0.010, at(x, top + 0.030, s * 0.36), CHROME, 14)
            rounded(k, (0.100, 0.014, 0.050), (x, top + 0.002, s * 0.36), "metal", STEEL, 0.005, segments=1)
    px, pz = 0.72, -0.10
    k.rod(0.120, 0.022, (px, top - 0.006, pz), "metal", STEEL, 28, 0.005)
    for i in range(6):
        a = i / 6 * math.tau
        k.rod(0.010, 0.014, (px + math.cos(a) * 0.096, top + 0.014, pz + math.sin(a) * 0.096), "metal", CHROME, 6, 0.002)
    for i in range(6): # The bellows.
        k.lathe([(0.054, 0), (0.070, 0.012), (0.054, 0.024)], (px, top + 0.014 + i * 0.024, pz), "metal", "a8a49c", 20)
    y = top + 0.158
    k.lathe([(0.056, 0), (0.060, 0.030), (0.130, 0.110), (0.142, 0.140), *[(0.142, 0.14 + i * 0.076) for i in range(1, 11)], (0.130, 0.930), (0.060, 1.010), (0.056, 1.040)], (px, y, pz), "metal", "c3c9cc", 30)
    for t in (0.17, 0.52, 0.87):
        k.lathe([(0.143, -0.014), (0.149, -0.011), (0.149, 0.011), (0.143, 0.014)], (px, y + t, pz), "metal", STEEL, 30)
    start = len(k.bm.faces)
    for j in range(5): # A guard with slots, because it burns.
        for i in range(12):
            a = i * math.tau / 12 + j % 2 * math.tau / 24
            rounded(k, (0.040, 0.016, 0.003), at(px, y + 0.262 + j * 0.042, pz) @ Matrix.Rotation(a, 4, "Y") @ at(0, 0, 0.1405), "plain", "4a4f52", 0)
    k.printed.append((start, len(k.bm.faces)))
    k.tube([(px, y + 1.02 + (4.94 - y - 1.02) * i / 12, pz) for i in range(13)], 0.056, "metal", "c3c9cc", 18)
    for t in (2.86, 3.90):
        k.lathe([(0.057, -0.020), (0.068, -0.016), (0.068, 0.016), (0.057, 0.020)], (px, t, pz), "metal", STEEL, 20)
    k.lathe([(0.057, 0), (0.063, 0.004), (0.063, 0.020), (0.050, 0.024), (0.050, -0.10)], (px, 4.930, pz), "metal", STEEL, 20)
    k.rod(0.066, 0.008, at(px - 0.055, 4.956, pz, 0, 0, 22) @ at(0.06, 0, 0), "metal", CHROME, 22, 0.002)
    ship(k, [(rotor(0.388, 0.085, 8, YELLOW, 0.060), lie)], 0.38, True)


# The cold aisle: a clear roof over both rows and a curtain at each end

def hall_aisle():
    k = Kit("Hall_Aisle")
    end, side, top = 3.22, 1.150, 2.300
    ALU = "d3dade"
    for sx in (-1, 1):
        for sz in (-1, 1):
            rounded(k, (0.060, top - 0.02, 0.060), (sx * end, (top + 0.02) / 2, sz * side), "metal", ALU, 0.010, segments=2)
            rounded(k, (0.130, 0.014, 0.130), (sx * end, 0.009, sz * side), "metal", STEEL, 0.005, segments=2)
            for t in (-1, 1):
                k.rod(0.009, 0.010, (sx * end + t * 0.048, 0.015, sz * side + t * 0.048), "metal", CHROME, 6, 0.002)
            rounded(k, (0.064, 0.20, 0.064), (sx * end, 0.12, sz * side), "plain", PAINT, 0.011, segments=2)
        # The head of the doorway, with its light and a paw.
        for y, high in ((top - 0.150, 0.180),):
            block(k, (0.050, high, 2 * side - 0.05), (sx * end, y, 0), "gloss", SHELL, 0.014, 0.16, 2)
            rounded(k, (0.012, 0.024, 1.90), (sx * (end + 0.026), y - 0.052, 0), "glow", "6cc7ff", 0.004)
            rounded(k, (0.012, 0.012, 1.90), (sx * (end - 0.026), y - 0.052, 0), "glow", "6cc7ff", 0.004)
            paw(k, 0.13, at(sx * (end + 0.025), y + 0.020, 0, sx * 90), PAINT, 0.004)
            for z in (-0.62, 0.62):
                for a in (0, 60, 120):
                    k.box((0.090, 0.009, 0.003), at(sx * (end + 0.0255), y + 0.022, z, sx * 90) @ at(0, 0, 0, 0, 0, a), "plain", "5fb0c4", 0)
        k.tube([(sx * (end - 0.040), top - 0.262, -side + 0.03), (sx * (end - 0.040), top - 0.262, side - 0.03)], 0.012, "metal", CHROME, 10)
        # Clear strips, drawn to both sides: one walks through the middle.
        for sz in (-1, 1):
            for i in range(6):
                hang, low = sz * (1.055 - i * 0.128), sz * (1.075 - i * 0.092)
                x = sx * (end - 0.040 + (0.008 if i % 2 else -0.008))
                def strip(u, v, hang=hang, low=low, x=x, i=i):
                    y = top - 0.268 - u * (top - 0.268 - 0.045)
                    s = u * u * (3 - 2 * u)
                    fold = 0.014 * math.sin(v * math.pi + i) * (0.4 + u) + 0.016 * math.sin(u * 5 + i * 1.7) * u
                    return Vector((x + fold, y, hang + (low - hang) * s + (v - 0.5) * 0.150))
                sheet(k, strip, 12, 3, "glass", "cfeef8", 0.004)
                for v in (0, 1): # The edges catch the light.
                    k.tube([strip(j / 12, v) for j in range(13)], 0.0042, "plain", PAINT if i == 5 and (v == 0) == (sz > 0) else "e6f8fd", 4)
                k.tube([strip(1, v / 3) for v in range(4)], 0.0030, "plain", "d9f3fa", 4)
                rounded(k, (0.020, 0.034, 0.130), (x, top - 0.268, hang), "metal", CHROME, 0.005, segments=1)
    # The roof: an aluminium frame with panels of polycarbonate, on feet over the racks.
    for sz in (-1, 1):
        rounded(k, (2 * end + 0.06, 0.050, 0.050), (0, top, sz * side), "metal", ALU, 0.010, segments=2)
        rounded(k, (2 * end - 0.10, 0.032, 0.036), (0, 2.024, sz * side), "metal", ALU, 0.008, segments=2)
        k.box((2 * end - 0.08, 0.250, 0.005), (0, 2.158, sz * side), "glass", "cfeef8", 0)
        rounded(k, (6.10, 0.016, 0.016), (0, top - 0.034, sz * (side - 0.030)), "glow", "6cc7ff", 0.005)
        for i in range(9):
            x = -3.20 + i * 0.80
            if abs(x) < 3.0:
                rounded(k, (0.034, 0.260, 0.034), (x, 2.155, sz * side), "metal", ALU, 0.007, segments=1)
            if i < 8:
                rounded(k, (0.090, 0.012, 0.080), (x + 0.4, 2.008, sz * (side + 0.005)), "plain", DARK, 0.004, segments=1)
    for i in range(9):
        x = -3.20 + i * 0.80
        rounded(k, (0.044, 0.044, 2 * side), (x, top, 0), "metal", ALU, 0.009, segments=2)
        if i < 8:
            k.box((0.756, 0.010, 2 * side - 0.05), (x + 0.4, top + 0.012, 0), "glass", "cfeef8", 0)
            for j in range(1, 6): # The ribs of the polycarbonate.
                k.box((0.004, 0.006, 2 * side - 0.05), (x + 0.8 * j / 6, top + 0.018, 0), "plain", "d9f3fa", 0)
            rounded(k, (0.140, 0.020, 0.030), (x + 0.4, top + 0.026, -side + 0.05), "metal", STEEL, 0.006, segments=1)
            rounded(k, (0.140, 0.020, 0.030), (x + 0.4, top + 0.026, side - 0.05), "metal", STEEL, 0.006, segments=1)
    # A thermometer that hangs in the middle.
    k.tube([(0, top - 0.02, 0), (0, top - 0.10, 0)], 0.005, "metal", STEEL, 6)
    rounded(k, (0.200, 0.080, 0.040), (0, top - 0.135, 0), "gloss", BLACK, 0.014)
    for s in (-1, 1):
        face = at(0, top - 0.135, s * 0.0205, 0 if s > 0 else 180)
        for a in (0, 60, 120):
            k.box((0.042, 0.005, 0.002), face @ at(-0.056, 0, 0, 0, 0, a), "glow", ICE, 0)
        for i in range(4):
            k.box((0.014, 0.014 + i * 0.010, 0.002), face @ at(-0.004 + i * 0.024, -0.017 + i * 0.005, 0), "glow", ICE if i < 2 else "2f5866", 0)
    ship(k, [], 0.30)


# A power outlet with its isolator, the plug that goes in it, and a warning light. All three hang from a wall.

PINS = [(math.sin(i / 5 * math.tau) * 0.020, math.cos(i / 5 * math.tau) * 0.020) for i in range(5)]  # X and Z, the same in both.


def lamp(name, code):
    k = Kit(name)
    k.lathe([(0.0125, 0), (0.0125, 0.004), (0.0105, 0.0095), (0.006, 0.0125), (0, 0.0135)], at(0, 0, 0, 0, 90), "glow", code, 16)
    return k


def hall_outlet():
    """Its origin is behind, in the middle. The mouth of the socket is at (0, -0.18, 0.07) and looks down."""
    k = Kit("Hall_Outlet")
    block(k, (0.244, 0.318, 0.066), (0, 0.021, 0.035), "metal", TEAL, 0.014, 0.08, 3)
    rounded(k, (0.248, 0.318, 0.005), (0, 0.021, 0.0695), "plain", BLACK, 0.002, segments=1)
    block(k, (0.244, 0.318, 0.034), (0, 0.021, 0.088), "metal", TEAL, 0.013, 0.08, 3)
    for x in (-1, 1): # Ears on the wall and the screws of the lid.
        for y in (-0.100, 0.142):
            rounded(k, (0.030, 0.034, 0.007), (x * 0.115, y, 0.0035), "metal", STEEL, 0.003, segments=2)
        for y in (-0.120, 0.162):
            k.rod(0.0070, 0.004, (x * 0.104, y, 0.1035, 0, 90), "metal", CHROME, 10, 0.001)
            k.box((0.0095, 0.0016, 0.0006), at(x * 0.104, y, 0.1077, 0, 0, 35), "plain", "4a535b", 0)
    # The dial of the handle: red above, where it is off, and green by its right.
    dial = at(0, 0.030, 0.105)
    k.rod(0.062, 0.004, dial @ at(0, 0, -0.001, 0, 90), "plain", "f3ecdf", 32, 0.001)
    for a, code in ((0, "d9483b"), (-90, "3fae72")):
        printed(k, [(math.cos(math.radians(t)) * r, math.sin(math.radians(t)) * r) for r, ts in ((0.058, range(68, 113, 11)), (0.050, range(112, 67, -11))) for t in ts], dial @ at(0, 0, 0.003, 0, 0, a), code, depth=0.0006)
    # Rings of the lamps.
    for s in (-1, 1):
        k.lathe([(0.0175, 0), (0.0175, 0.004), (0.0155, 0.006), (0.0130, 0.006), (0.0130, 0.001)], at(s * 0.045, 0.135, 0.1045, 0, 90), "metal", CHROME, 18)
    bolt(k, 0.032, at(-0.066, -0.086, 0.1045))
    paw(k, 0.050, at(0.066, -0.084, 0.1045), PAINT, 0.0014)
    # The pipe of the cables, up the wall.
    k.rod(0.020, 0.012, (0, 0.166, 0.040), "metal", CHROME, 14)
    # The socket.
    mouth = at(0, -0.18, 0.07, 0, 180)
    k.lathe([(0.032, -0.064), (0.046, -0.050), (0.046, -0.034), (0.042, -0.031), (0.042, -0.002), (0.040, 0), (0.0335, 0), (0.032, -0.0015), (0.032, -0.030), (0, -0.030)], mouth, "gloss", PAINT, 28)
    k.lathe([(0.0318, -0.0290), (0, -0.0290)], mouth, "plain", "23272c", 24)
    for i, (x, z) in enumerate(PINS):
        k.lathe([(0.0058 if i else 0.0070, -0.0285), (0, -0.0285)], mouth @ at(x, 0, -z), "plain", "050607", 10)
        k.lathe([(0.0074 if i else 0.0086, -0.0287), (0.0058 if i else 0.0070, -0.0287)], mouth @ at(x, 0, -z), "metal", "c9a24a", 10)
    # The handle: upright when it is off.
    turn = Kit("Handle")
    turn.rod(0.041, 0.010, at(0, 0, 0.001, 0, 90), "gloss", PAINT, 30, 0.003)
    rounded(turn, (0.026, 0.094, 0.016), (0, 0, 0.0165), "gloss", PAINT, 0.0075, segments=3)
    turn.box((0.0045, 0.026, 0.0010), (0, 0.030, 0.0248), "plain", WHITE, 0)
    ship(k, [(turn, at(0, 0.030, 0.1075), "Handle"), (lamp("LampOn", "3dff74"), at(0.045, 0.135, 0.1050), "LampOn"), (lamp("LampOff", "ff3a28"), at(-0.045, 0.135, 0.1050), "LampOff")], 0.10)


def hall_plug():
    """Its origin is where it meets the socket. The cable leaves at (0, -0.150, 0), 0.014 thick from its middle."""
    k = Kit("Hall_Plug")
    k.lathe([(0.0300, -0.004), (0.0300, 0.0245), (0.0285, 0.026), (0.0265, 0.026), (0.0255, 0.0245), (0.0255, 0.004), (0, 0.004)], Matrix(), "plain", BLACK, 26)
    for i, (x, z) in enumerate(PINS):
        k.rod(0.0042 if i else 0.0054, 0.022, (x, 0.003, z), "metal", "d9b25a", 10, 0.0015)
    k.lathe([(0.030, -0.106), (0.034, -0.100), (0.0365, -0.086), (0.0365, -0.022), (0.0385, -0.020), (0.0445, -0.018), (0.0460, -0.015), (0.0460, -0.003), (0.0440, 0), (0.0290, 0)], Matrix(), "gloss", PAINT, 32)
    for i in range(2, 13): # Ribs, for the grip; none under the paw.
        a = i / 14 * math.tau
        rounded(k, (0.0070, 0.052, 0.0060), Matrix.Rotation(a, 4, "Y") @ at(0, -0.055, 0.0365), "gloss", "d5691f", 0.0025, segments=1)
    k.lathe([(0.0464, -0.0125), (0.0470, -0.0115), (0.0470, -0.0065), (0.0464, -0.0055)], Matrix(), "plain", WHITE, 32)
    # The gland: a nut with six sides and a soft sleeve that lets the cable bend.
    k.lathe([(0.0300, -0.124), (0.0315, -0.122), (0.0315, -0.107), (0.0290, -0.105)], Matrix(), "plain", GRAPHITE, 6)
    k.lathe([(0.0145, -0.150), (0.0185, -0.150), (0.0195, -0.146), (0.0180, -0.143), (0.0205, -0.139), (0.0190, -0.136), (0.0220, -0.131), (0.0205, -0.128), (0.0240, -0.123)], Matrix(), "plain", BLACK, 20)
    k.lathe([(0, -0.149), (0.0145, -0.149)], Matrix(), "plain", "15181b", 20)
    paw(k, 0.030, at(0, -0.055, 0.0392), WHITE, 0.0012)
    ship(k, [], 0.05)


def hall_beacon():
    """Its origin is behind, in the middle; the light stands on an arm and its mirror turns about Y."""
    k = Kit("Hall_Beacon")
    z = 0.086
    rounded(k, (0.160, 0.200, 0.012), (0, 0, 0.006), "metal", TEAL, 0.0055, segments=3)
    for x in (-1, 1):
        for y in (-1, 1):
            k.rod(0.0065, 0.004, (x * 0.064, y * 0.084, 0.0115, 0, 90), "metal", CHROME, 6, 0.001)
    rounded(k, (0.070, 0.036, 0.080), (0, -0.072, 0.045), "metal", TEAL, 0.010, segments=2)
    k.lathe([(0, -0.094), (0.048, -0.094), (0.056, -0.088), (0.058, -0.078), (0.058, -0.052), (0.062, -0.050), (0.062, -0.042), (0.054, -0.040), (0, -0.040)], (0, 0, z), "plain", GRAPHITE, 32)
    k.lathe([(0.0585, -0.071), (0.0592, -0.070), (0.0592, -0.063), (0.0585, -0.062)], (0, 0, z), "gloss", PAINT, 32)
    # The dome. Its thick rings are opaque, so that it reads as amber although the glass is nearly clear.
    dome = [(0.0510, -0.040)] + [(0.0510, -0.040 + 0.0135 * i) for i in range(1, 6)] + [(0.0510 * math.cos(a), 0.0275 + 0.044 * math.sin(a)) for a in [i / 6 * math.pi / 2 for i in range(1, 6)]] + [(0, 0.0715)]
    k.lathe(dome, (0, 0, z), "glass", "ffa51f", 28)
    for y, r in ((-0.036, 0.0515), (-0.008, 0.0512), (0.020, 0.0512), (0.0495, 0.0445), (0.0665, 0.0240)):
        wire(k, r, 0.0016, at(0, y, z, 0, 90), "ff9a1a", 24)
    k.rod(0.0090, 0.004, (0, 0.0705, z), "gloss", "ff9a1a", 12, 0.0015)
    # The cage.
    for y in (-0.020, 0.022):
        wire(k, 0.0640, 0.0026, at(0, y, z, 0, 90), CHROME, 28)
    for i in range(3):
        a = math.radians(i * 60 + 30)
        path = bend([(-0.0640, -0.044, 0), (-0.0640, 0.085, 0), (0.0640, 0.085, 0), (0.0640, -0.044, 0)], 0.045, 5)
        k.tube([at(0, 0, z, math.degrees(a)) @ p for p in path], 0.0026, "metal", CHROME, 6)
    # The mirror, half a tube round the bulb; its bright side is +Z.
    m = Kit("Reflector")
    m.rod(0.0270, 0.006, (0, -0.037, 0), "metal", STEEL, 20, 0.0015)
    m.rod(0.0060, 0.010, (0, -0.031, 0), "plain", GRAPHITE, 10)
    m.lathe([(0, -0.022), (0.0065, -0.020), (0.0095, -0.010), (0.0095, 0.012), (0.0060, 0.021), (0, 0.023)], (0, 0, 0.002), "glow", "fff2b8", 14)

    def shell(r, flip):
        def point(u, v):
            a = math.radians(-100 + 200 * (1 - u if flip else u))
            pinch = 1 - 0.20 * (2 * v - 1) ** 2
            return Vector((math.sin(a) * r * pinch, -0.031 + v * 0.066, -math.cos(a) * r * pinch * 0.95))
        return point
    sheet(m, shell(0.0300, False), 12, 5, "glow", "ffb52e")
    sheet(m, shell(0.0318, True), 12, 5, "metal", "8b949c")
    ship(k, [(m, at(0, 0, z), "Reflector")], 0.08)


if __name__ == "__main__":
    makers = {f.__name__: f for f in (hall_wall_ac, hall_crac, hall_battery, hall_generator, hall_aisle, hall_outlet, hall_plug, hall_beacon)}
    names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for name in names or makers:
        makers[name]()
