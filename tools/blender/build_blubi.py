"""Turns the chibi whale maid by maha0525 (CC BY-NC-SA 4.0) into Blubi, and improves her for the game.

blender -b --factory-startup --python tools/blender/build_blubi.py -- path\\to\\DeepSeek-chan-Chibi.vrm

The model: https://github.com/maha0525/deepseek-chan-chibi-vrm (credits in assets/characters/blubi/CREDITS.md).
What changes: a third of the triangles and small pictures; a chip with a heart instead of the logo on her apron; bloomers
under the skirt; winks, one eye at a time; eyes with stars; and what she wears at each stage: Stage0 (plaster),
Stage1 (a memory stick for a hairpin), Stage2 (a gold star), Stage3 (graduation cap).

She faces +Y here (-Z in the game) with her left hand at -X, and is 0.5 m tall. The meshes of blubi.glb share one skeleton.
Materials, which game/blubi.gd dresses: `body`, `skin` and `hair` (blubi_head.webp), `eye` (blubi_eye.webp: both irises, and the
same with stars half a picture to the right), `bits` (lashes, lids, mouth, neck and ahoge), `headset`, `tail`, `paint` (vertex colours).
"""
import math, pathlib, sys
import bpy, bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

SOURCE = sys.argv[sys.argv.index("--") + 1]
OUT = pathlib.Path(__file__).resolve().parents[2] / "assets/characters/blubi"
TAU = math.tau
WHITE, SHADE, GOLD = "f8f6fb", "d9d7ea", "d9b277"
# Share of the triangles that stays. The face keeps all of them: its expressions move them one by one.
KEEP = {"DeepSeek_Body": 0.34, "DeepSeek_Hair": 0.42, "DeepSeek_WhaleTail": 0.16, "DeepSeek_Ahoge": 0.2, "Headset_Headband": 0.32,
    "Headset_EarFin_L": 0.25, "Headset_EarFin_R": 0.25, "Headset_Ribbon_L": 0.25, "Headset_Ribbon_R": 0.25}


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
    def __init__(self, name):
        self.name = name
        self.points, self.colours, self.uvs, self.faces, self.looks = [], [], [], [], []

    def _point(self, p, colour, uv=(0.5, 0.5), firm=1.0):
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
                    nodes[i, j, side] = self._point(p + n * pick(thick, u, v, 0.0) * (side - 0.5), pick(colour, u, v, WHITE), pick(uv, u, v, (0.5, 0.5)), pick(firm, u, v, 1.0))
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

    def box(self, size, at, colour, basis):
        x, y, z = basis
        c = [self._point(Vector(at) + x * size[0] * a / 2 + y * size[1] * b / 2 + z * size[2] * d / 2, colour) for a in (-1, 1) for b in (-1, 1) for d in (-1, 1)]
        for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            self._face([c[k] for k in f], "paint")

    def done(self):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.points, [], self.faces)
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
        return o


def pixels(image):
    """The picture as rows from the bottom up, sRGB from 0 to 1."""
    a = np.empty(image.size[0] * image.size[1] * 4, dtype=np.float32)
    image.pixels.foreach_get(a)
    return a.reshape(image.size[1], image.size[0], 4)[..., :3].copy()


def shrink(a, wide, high=None):
    """Averages whole blocks: every size here divides the original."""
    high = high or wide
    k, j = a.shape[0] // high, a.shape[1] // wide
    return a[:high * k, :wide * j].reshape(high, k, wide, j, 3).mean((1, 3))


def resize(a, wide, high):
    """Bilinear, for the small pictures that grow."""
    y = np.clip((np.arange(high) + 0.5) * a.shape[0] / high - 0.5, 0, a.shape[0] - 1)
    x = np.clip((np.arange(wide) + 0.5) * a.shape[1] / wide - 0.5, 0, a.shape[1] - 1)
    y0, x0 = y.astype(int), x.astype(int)
    y1, x1 = np.minimum(y0 + 1, a.shape[0] - 1), np.minimum(x0 + 1, a.shape[1] - 1)
    fy, fx = (y - y0)[:, None, None], (x - x0)[None, :, None]
    return (a[y0][:, x0] * (1 - fx) + a[y0][:, x1] * fx) * (1 - fy) + (a[y1][:, x0] * (1 - fx) + a[y1][:, x1] * fx) * fy


def save(name, a, quality=92):
    image = bpy.data.images.new(name, a.shape[1], a.shape[0])
    image.pixels.foreach_set(np.dstack([a, np.ones(a.shape[:2])]).astype(np.float32).ravel())
    image.file_format = "WEBP"
    image.save(filepath=str(OUT / (name + ".webp")), quality=quality)


def picture(o, slot=0):
    """The picture and the plain colour (sRGB) of a material of the source."""
    nodes = o.material_slots[slot].material.node_tree.nodes
    images = [n.image for n in nodes if n.type == "TEX_IMAGE" and n.image]
    if images:
        return images[0], None
    for n in nodes:
        for name in ("Base Color", "Color"):
            if n.type in ("BSDF_PRINCIPLED", "EMISSION", "BACKGROUND", "RGB") and name in n.inputs and not n.inputs[name].is_linked:
                return None, [12.92 * c if c < 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055 for c in n.inputs[name].default_value[:3]]
    raise SystemExit("no colour in " + o.material_slots[slot].name)


OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SOURCE, bone_heuristic="TEMPERANCE", merge_vertices=True)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
her = {o.name: o for o in bpy.data.objects if o.type == "MESH" and o.name in (*KEEP, "DeepSeek_Face", "Neck_Bridge")}
for o in [o for o in bpy.data.objects if o.type == "MESH" and o.name not in her]:
    bpy.data.objects.remove(o) # The shapes the importer draws bones with.
about = Matrix.Rotation(math.pi, 4, "Z")
arm.data.transform(about)
for o in her.values():
    o.data.transform(about, shape_keys=True)
face, body, hair = her["DeepSeek_Face"], her["DeepSeek_Body"], her["DeepSeek_Hair"]


# --- Pictures.
def spot_map(o, low, high):
    """Where each point of a corner of the picture is on her: (x, z) from (u, v), fitted to the faces inside it."""
    uv = o.data.uv_layers.active.data
    rows = [(*uv[k].uv, o.data.vertices[o.data.loops[k].vertex_index].co.x, o.data.vertices[o.data.loops[k].vertex_index].co.z)
        for p in o.data.polygons for k in p.loop_indices if low[0] < uv[k].uv.x < high[0] and low[1] < uv[k].uv.y < high[1]]
    a = np.array(rows)
    return np.linalg.lstsq(np.c_[a[:, :2], np.ones(len(a))], a[:, 2:], rcond=None)[0], a


cloth = pixels(picture(body)[0])
SIDE = cloth.shape[0]


def wipe(x0, y0, x1, y1):
    """Takes a blue drawing off a white cloth. The box is in pixels from the top."""
    part = cloth[SIDE - y1:SIDE - y0, x0:x1]
    blue = part[..., 2] - part[..., 0] > 0.05
    for _ in range(5): # And its soft edge.
        blue[1:] |= blue[:-1]; blue[:-1] |= blue[1:]; blue[:, 1:] |= blue[:, :-1]; blue[:, :-1] |= blue[:, 1:]
    part[blue] = np.median(part[~blue], axis=0)


wipe(285, 1165, 470, 1410)
wipe(3560, 2950, 3750, 3190)
# In its place, a chip with a heart, twice as fine as it will be saved.
x0, x1, y0, y1 = 230, 500, SIDE - 1430, SIDE - 1140
fit, seen = spot_map(body, (x0 / SIDE, y0 / SIDE), (x1 / SIDE, y1 / SIDE))
v, u = np.mgrid[y0:y1, x0:x1]
at = np.stack([(u + 0.5) / SIDE, (v + 0.5) / SIDE, np.ones(u.shape)], -1) @ fit
middle = np.array([(377 + 0.5) / SIDE, (SIDE - 1288) / SIDE, 1]) @ fit
x, z = -(at[..., 0] - middle[0]) / 0.0125, (at[..., 1] - middle[1]) / 0.0125 # x to the right of who looks at her.
print("EMBLEM", middle, "faces", len(seen) // 3)
pixel = abs(fit[:2]).max() / SIDE / 0.0125
cover = lambda d: np.clip(0.5 - d / pixel / 1.5, 0, 1)[..., None] # From a distance to how much of the pixel is inside.
box = lambda x, z, a, b, r: np.hypot(np.maximum(abs(x) - a + r, 0), np.maximum(abs(z) - b + r, 0)) + np.minimum(np.maximum(abs(x) - a + r, abs(z) - b + r), 0) - r
pins = np.minimum.reduce([box(x - k, z, 0.085, 0.92, 0.06) for k in (-0.38, 0.0, 0.38)] + [box(x, z - k, 0.92, 0.085, 0.06) for k in (-0.38, 0.0, 0.38)])
hx, hz = abs(x) / 0.62, (z + 0.36) / 0.62
heart = np.where(hx + hz > 1, np.hypot(hx - 0.25, hz - 0.75) - 0.3535, np.minimum(np.hypot(hx, hz - 1), np.hypot(hx - 0.5 * np.maximum(hx + hz, 0), hz - 0.5 * np.maximum(hx + hz, 0))) * np.sign(hx - hz)) * 0.62
part = cloth[y0:y1, x0:x1]
for d, code in ((pins, GOLD), (box(x, z, 0.68, 0.68, 0.16), "2f3f9c"), (box(x, z, 0.58, 0.58, 0.10), "3f6fd8"), (heart, "ffffff")):
    part += (np.array(rgb(code), dtype=np.float32) - part) * cover(d)
save("blubi_body", shrink(cloth, 2048))
skull = pixels(picture(face)[0])
save("blubi_head", shrink(skull, 2048))
save("blubi_tail", shrink(pixels(picture(her["DeepSeek_WhaleTail"])[0]), 512))
save("blubi_headset", shrink(pixels(picture(her["Headset_Headband"])[0]), 1024))

# --- Eyes: each iris gets a cell of its own, and a second one with stars.
CELL = 256
eyes = np.zeros((CELL, CELL * 4, 3), dtype=np.float32)
uv = face.data.uv_layers.active.data
iris = bpy.data.materials.new("eye")
face.data.materials.append(iris)
for i, name in enumerate(("Eye_L", "Eye_R")):
    group = face.vertex_groups[name].index
    mine = {q.index for q in face.data.vertices if any(g.group == group and g.weight > 0.5 for g in q.groups)}
    faces = [p for p in face.data.polygons if all(q in mine for q in p.vertices)]
    loops = [k for p in faces for k in p.loop_indices]
    a = np.array([uv[k].uv for k in loops])
    wide = max(np.ptp(a, axis=0)) * 1.12
    low = (a.min(0) + a.max(0)) / 2 - wide / 2
    v, u = np.mgrid[0:CELL, 0:CELL]
    su, sv = low[0] + (u + 0.5) / CELL * wide, low[1] + (v + 0.5) / CELL * wide
    px = np.clip(su * skull.shape[1] - 0.5, 0, skull.shape[1] - 1.001), np.clip(sv * skull.shape[0] - 0.5, 0, skull.shape[0] - 1.001)
    ix, iy = px[0].astype(int), px[1].astype(int)
    fx, fy = (px[0] - ix)[..., None], (px[1] - iy)[..., None]
    cell = (skull[iy, ix] * (1 - fx) + skull[iy, ix + 1] * fx) * (1 - fy) + (skull[iy + 1, ix] * (1 - fx) + skull[iy + 1, ix + 1] * fx) * fy
    eyes[:, i * CELL:(i + 1) * CELL] = cell
    # The front of the iris, to know which way is up in its picture.
    points = np.array([face.data.vertices[face.data.loops[k].vertex_index].co for k in loops])
    front = points[:, 1] > points[:, 1].max() - 0.010
    fit = np.linalg.lstsq(np.c_[a[front], np.ones(front.sum())], points[front][:, (0, 2)], rcond=None)[0]
    at = np.stack([su, sv, np.ones(su.shape)], -1) @ fit
    centre = (points[front][:, (0, 2)].min(0) + points[front][:, (0, 2)].max(0)) / 2
    x, z = -(at[..., 0] - centre[0]) / 0.017, (at[..., 1] - centre[1]) / 0.020
    pixel = 1.5 / CELL * 2.2
    star = cell.copy()
    for cx, cz, size, points5 in ((0.02, -0.10, 0.58, True), (-0.46, 0.52, 0.22, False), (0.50, 0.40, 0.15, False)):
        r, turn = np.hypot(x - cx, z - cz) / size, np.arctan2(x - cx, z - cz)
        if points5: # A star of five points, with straight sides.
            t = abs((turn + math.pi / 5) % (TAU / 5) - math.pi / 5)
            d = r * np.cos(t - 0.0) * math.sin(0.62) + r * np.sin(t) * math.cos(0.62) - math.sin(0.62)
        else: # A glint.
            d = np.sqrt(abs(x - cx) / size) + np.sqrt(abs(z - cz) / size) - 1
        star += (np.array(rgb("fff3b8" if points5 else "ffffff"), dtype=np.float32) - star) * np.clip(0.5 - d * size / pixel, 0, 1)[..., None]
    eyes[:, (i + 2) * CELL:(i + 3) * CELL] = star
    for k, (s, t) in zip(loops, a):
        uv[k].uv = ((i + min(0.98, max(0.02, (s - low[0]) / wide))) / 4, (t - low[1]) / wide)
    for p in faces:
        p.material_index = len(face.data.materials) - 1
save("blubi_eye", eyes, 96)

# --- One picture for the small things of the face.
BITS = 1024
bits = np.full((BITS, BITS, 3), 0.5, dtype=np.float32)
shelf = {"DeepSeek_Lips_1K": (0, 0, 512, 512), "DeepSeek_Ahoge_1K": (512, 0, 512, 512), "LidSingle": (0, 512, 640, 384), "Lash_swatch": (640, 512, 256, 64), "acc_neck_skin": (640, 640, 256, 256)}
swatches, done = 0, set()
for o in (face, her["DeepSeek_Ahoge"], her["Neck_Bridge"]):
    layer = o.data.uv_layers.active.data
    moves = {}
    for i, slot in enumerate(o.material_slots):
        if slot.name == "eye":
            continue
        image, plain = picture(o, i)
        key = next((k for k in shelf if image and image.name.startswith(k)), None)
        if image and key is None: # Painted on the picture of the head.
            slot.material["look"] = "sclera" if "Sclera" in slot.name else "skin"
            continue
        slot.material["look"] = "bits"
        if key:
            left, low, wide, high = shelf[key]
            if key not in done:
                done.add(key)
                a = pixels(image)
                bits[low:low + high, left:left + wide] = shrink(a, wide, high) if a.shape[0] >= high and a.shape[0] % high == 0 and a.shape[1] % wide == 0 else resize(a, wide, high)
            moves[i] = lambda s, t, left=left, low=low, wide=wide, high=high: ((left + min(wide - 1.5, max(1.5, s * wide))) / BITS, (low + min(high - 1.5, max(1.5, t * high))) / BITS)
        else:
            left = 32 * swatches
            swatches += 1
            bits[960:992, left:left + 32] = plain
            moves[i] = lambda s, t, left=left: ((left + 16) / BITS, 976 / BITS)
    for p in o.data.polygons:
        if p.material_index in moves:
            for k in p.loop_indices:
                layer[k].uv = moves[p.material_index](*layer[k].uv)
save("blubi_bits", bits)


def dress(o, looks):
    """Gives the mesh the few materials of the game. looks[i] is the one of slot i."""
    names = sorted(set(looks))
    index = [names.index(looks[p.material_index]) for p in o.data.polygons]
    o.data.materials.clear()
    for name in names:
        o.data.materials.append(material(name))
    o.data.polygons.foreach_set("material_index", index)


dress(face, ["eye" if s.name == "eye" else s.material["look"] for s in face.material_slots])
for name, look in {"DeepSeek_Body": "body", "DeepSeek_Hair": "hair", "DeepSeek_WhaleTail": "tail", "DeepSeek_Ahoge": "bits", "Neck_Bridge": "bits"}.items():
    dress(her[name], [look] * len(her[name].material_slots))
for name, o in her.items():
    if name.startswith("Headset"):
        dress(o, ["headset"] * len(o.material_slots))

# --- Expressions: each blink and smile, also for one eye.
keys = face.data.shape_keys.key_blocks
base = np.empty(len(face.data.vertices) * 3)
keys[0].data.foreach_get("co", base)
base = base.reshape(-1, 3)
for name in ("blink", "blink_smile"):
    moved = np.empty(base.size)
    keys[name].data.foreach_get("co", moved)
    moved = moved.reshape(-1, 3)
    for side, half in (("L", base[:, 0] < 0), ("R", base[:, 0] >= 0)):
        one = face.shape_key_add(name="%s_%s" % (name, side), from_mix=False)
        one.data.foreach_set("co", np.where(half[:, None], moved, base).ravel())
        one.value = 0.0 # New ones are born switched on.
    face.shape_key_remove(keys[name])

# --- Fewer triangles.
for name, keep in KEEP.items():
    o = her[name]
    bpy.context.view_layer.objects.active = o
    less = o.modifiers.new("less", "DECIMATE")
    less.ratio = keep
    less.use_collapse_triangulate = True
    o.modifiers.move(len(o.modifiers) - 1, 0)
    bpy.ops.object.modifier_apply(modifier="less")
    o.data.validate()
    o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))


def bind(o, weights):
    """Hangs a mesh from her bones. weights(point) gives {bone: weight}."""
    for q in o.data.vertices:
        for bone, w in weights(q.co).items():
            if w > 0:
                (o.vertex_groups.get(bone) or o.vertex_groups.new(name=bone)).add([q.index], w, "REPLACE")
    o.parent = arm
    o.modifiers.new("Armature", "ARMATURE").object = arm


# --- Bloomers: she flies, and is often seen from below.
m = Maker("Bloomers")
m.ball((0.070, 0.050, 0.036), (0, -0.004, 0.150), SHADE, 24, 12)
for s in (-1, 1):
    def leg(u, v):
        a = u * TAU
        puff = 0.0365 + 0.006 * math.sin(math.pi * min(1, v / 0.8)) if v < 0.8 else 0.0365 + 0.009 * (v - 0.8) / 0.2 + 0.0016 * math.sin(a * 9) * (v - 0.8) / 0.2
        return Vector((s * 0.037 + math.sin(a) * puff, 0.003 + math.cos(a) * puff, 0.152 - 0.068 * v))
    m.sheet(leg, 36, 10, lambda u, v: mix(SHADE, "ffffff", 0.2 + 0.8 * v if v < 0.78 else 1.0) if abs(v - 0.8) > 0.02 else "b9b8d8", thick=0.002, wrap=True)
bind(m.done(), lambda p: {"Hips": 1 - smooth(0.158, 0.128, p.z), "UpperLeg_L" if p.x < 0 else "UpperLeg_R": smooth(0.158, 0.128, p.z)})

# --- What she wears as she learns.
trees = [BVHTree.FromPolygons([q.co for q in o.data.vertices], [p.vertices for p in o.data.polygons]) for o in (hair, her["Headset_Headband"])]
MIDDLE = Vector((0, 0.0, 0.385)) # Of her head.


def on_hair(az, el, off):
    """The outermost point of her hair or headdress that way from the middle of her head, and the middle."""
    way = Vector((math.cos(el) * math.sin(az), math.cos(el) * math.cos(az), math.sin(el)))
    hits = [t.ray_cast(MIDDLE + way * 0.4, -way)[0] for t in trees[:1 if el < 1 else 2]]
    return max((h for h in hits if h), key=lambda h: (h - MIDDLE).length) + way * off, MIDDLE


def frame_at(p, n, turn):
    """Axes of something flat against the hair at p."""
    n = n.normalized()
    a = Vector((0, 0, 1)).cross(n).normalized()
    b = n.cross(a)
    return a * math.cos(turn) + b * math.sin(turn), n, b * math.cos(turn) - a * math.sin(turn)


m = Maker("Stage0")
spot, C = on_hair(-0.62, 0.52, 0.004)
for turn in (0.75, -0.75):
    axes = frame_at(spot, spot - C, turn)
    m.sheet(lambda u, v: spot + axes[0] * (u - 0.5) * 0.036 + axes[2] * (v - 0.5) * 0.0115 - axes[1] * ((u - 0.5) ** 2 * 0.011), 8, 2, lambda u, v: mix("f7dcae", "e9bf86", 1.0 if 0.33 < u < 0.67 else 0.0), thick=0.0028)
m.done()
m = Maker("Stage1")
spot, C = on_hair(-0.72, 0.42, 0.005)
axes = frame_at(spot, spot - C, 0.5)
m.box((0.044, 0.0035, 0.0145), spot, "2f9a68", axes)
m.box((0.040, 0.0038, 0.0030), spot - axes[2] * 0.0068, GOLD, axes)
for k in range(4):
    m.box((0.0066, 0.0050, 0.0072), spot + axes[0] * (k - 1.5) * 0.0098 + axes[2] * 0.0012, "20253f", axes)
m.done()


m = Maker("Stage2")
spot, C = on_hair(-0.72, 0.44, 0.005)
axes = frame_at(spot, spot - C, 0.2)
tips = [spot + (axes[0] * math.sin(k * math.pi / 5) + axes[2] * math.cos(k * math.pi / 5)) * (0.0165 if k % 2 == 0 else 0.0080) for k in range(10)]
front_mid, back_mid = m._point(spot + axes[1] * 0.0050, "fbe7b0"), m._point(spot - axes[1] * 0.0030, GOLD)
rim = [m._point(p, GOLD) for p in tips]
for k in range(10):
    m._face([front_mid, rim[k], rim[(k + 1) % 10]], "paint")
    m._face([back_mid, rim[(k + 1) % 10], rim[k]], "paint")
m.done()
m = Maker("Stage3")
base = on_hair(-1.2, 1.12, 0.012)[0]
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
for k in range(4):
    bind(bpy.data.objects["Stage%d" % k], lambda p: {"Head": 1.0})

# --- Out.
for bone in [b.name for b in arm.data.bones if b.name.endswith("_End") or b.name == "Tail_End"]:
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    arm.data.edit_bones.remove(arm.data.edit_bones[bone])
    bpy.ops.object.mode_set(mode="OBJECT")
arm.name = "Skeleton"
for name, o in her.items():
    o.name = {"DeepSeek_WhaleTail": "Tail", "Neck_Bridge": "Neck"}.get(name, name.replace("DeepSeek_", "").replace("Headset_", ""))
path = OUT / "blubi.glb"
bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True, export_image_format="NONE", export_animations=False, export_morph_normal=False,
    export_vertex_color="ACTIVE", export_all_vertex_colors=False)
count = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH"}
print("SAVED", path.stat().st_size // 1024, "KB", count, sum(count.values()), "triangles")
