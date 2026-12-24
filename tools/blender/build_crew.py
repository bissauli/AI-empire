"""Builds assets/characters/crew/crew.glb: one body with a hairstyle and tools for each member of the crew.

blender -b --factory-startup --python tools/blender/build_crew.py -- <akane.glb>

The body is Akane (CC0, by minto_akayama). Objects are named after what the game does with them:
Face, Skin, Shirt, Cloth, Pants are shared; Hair_<role> and Gear_<role> belong to one of them.
The front is +Y here, which is -Z in the game. Rest pose: arms out to the sides.
"""
import sys, math, pathlib
import bpy, bmesh
from mathutils import Vector, Matrix

SRC = sys.argv[sys.argv.index("--") + 1]
OUT = pathlib.Path(__file__).resolve().parents[2] / "assets/characters/crew/crew.glb"
SHAPES = {"あ": "open", "お": "oh", "まばたき": "blink", "EYE_Narrowed2": "smile_eye", "EYE_Angry": "angry", "ω_normal": "smile", "∧_normal": "frown", "eyebrows_Sorrow": "sad"}
PARTS = {"E4_body1_mtoon": "Face", "E4_hair_mtoon": "Hair", "E4_body2_mtoon": "Skin", "E4_cos_mtoon": "Cloth", "E4_Regulation_mtoon": "Shirt"}

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
for o in list(bpy.data.objects):
    if o.name.startswith("Icosphere"):
        bpy.data.objects.remove(o)
rig = bpy.data.objects["Armature"]
body = bpy.data.objects["Body"]
for block in body.data.shape_keys.key_blocks[1:]:
    if block.name not in SHAPES:
        body.shape_key_remove(block)
for block in body.data.shape_keys.key_blocks[1:]:
    block.name = SHAPES[block.name]


def activate(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


activate(body)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.separate(type="MATERIAL")
bpy.ops.object.mode_set(mode="OBJECT")
parts = {}
for o in [o for o in bpy.data.objects if o.type == "MESH"]:
    name = PARTS[o.data.materials[0].name.split(".")[0]]
    o.name = o.data.name = name
    parts[name] = o
    if name != "Face" and o.data.shape_keys:
        o.shape_key_clear()


def plain(name, code=None):
    """Materials only carry a name and a colour; the game makes the real ones."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    if code:
        value = [int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)]
        linear = [((c + 0.055) / 1.055) ** 2.4 if c > 0.04045 else c / 12.92 for c in value]
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*linear, 1)
    return m


for name, o in parts.items():
    o.data.materials.clear()
    o.data.materials.append(plain(name.lower()))


def weights(o, vertex):
    return {o.vertex_groups[g.group].name: g.weight for g in o.data.vertices[vertex].groups if g.weight > 0.01}


def delete(o, test):
    """Removes the faces whose every vertex passes `test(vertex index, position)`."""
    marked = {v.index for v in o.data.vertices if test(v.index, v.co)}
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(v.index in marked for v in f.verts)], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()


def copy(o, name):
    twin = o.copy()
    twin.data = o.data.copy()
    twin.name = twin.data.name = name
    bpy.context.collection.objects.link(twin)
    return twin


def reduce(o, ratio):
    activate(o)
    m = o.modifiers.new("less", "DECIMATE")
    m.ratio = ratio
    bpy.ops.object.modifier_move_to_index(modifier="less", index=0)
    bpy.ops.object.modifier_apply(modifier="less")


# --- Work clothes: loose trousers from the legs, no hanging straps, tag or thigh band.
pants = copy(parts["Skin"], "Pants")
delete(pants, lambda i, p: not (0.30 < p.z < 1.0 and abs(p.x) < 0.24))
bm = bmesh.new()
bm.from_mesh(pants.data)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0004)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.normal_update()
for _ in range(2):
    bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
bm.normal_update()
for v in bm.verts:
    loose = 0.014 + 0.012 * max(0.0, min(1.0, (0.86 - v.co.z) / 0.35))
    v.co += v.normal * loose
bm.to_mesh(pants.data)
bm.free()
pants.data.materials.clear()
pants.data.materials.append(plain("pants"))

STRAPS = ("cloth_string", "Metal_fittings", "name_Metal", "Name_tag", "zipper_fittings")
cloth = parts["Cloth"]
hanging = {v.index for v in cloth.data.vertices if sum(w for g, w in weights(cloth, v.index).items() if g.startswith(STRAPS)) > 0.4}
delete(cloth, lambda i, p: i in hanging)
delete(cloth, lambda i, p: 0.68 < p.z < 0.86 and abs(p.x) < 0.185 and (Vector((abs(p.x) - 0.073, p.y + 0.006)).length < 0.108) and i not in hanging and "Hips" not in weights(cloth, i))
clips = copy(cloth, "Clips")
delete(clips, lambda i, p: p.z < 1.42)
delete(cloth, lambda i, p: p.z > 1.42)
delete(parts["Skin"], lambda i, p: p.z < 0.94 and p.z > 0.2 and abs(p.x) < 0.3)
delete(parts["Skin"], lambda i, p: 0.9 < p.z < 1.3 and abs(p.x) < 0.2)
delete(parts["Skin"], lambda i, p: abs(p.x) > 0.2 and abs(p.x) < 0.52)
# A plain work shirt up to the collar instead of a bodice.
shirt = parts["Shirt"]
delete(shirt, lambda i, p: abs(p.x) > 0.24)
for v in shirt.data.vertices:
    v.co += v.normal * 0.009

for name, ratio in (("Skin", 0.55), ("Cloth", 0.72), ("Shirt", 0.6), ("Pants", 0.7)):
    reduce(bpy.data.objects[name], ratio)

# --- Hair. Every style starts from the same head of hair.
hair = parts["Hair"]
ears = {v.index for v in hair.data.vertices if sum(w for g, w in weights(hair, v.index).items() if g.startswith("dog_ear")) > 0.3}


def style(role, move=None, keep_ears=False, mirror=False):
    o = copy(hair, "Hair_" + role)
    if not keep_ears:
        delete(o, lambda i, p: i in ears)
    if mirror:
        for v in o.data.vertices:
            v.co.x = -v.co.x
        o.data.flip_normals()
        for g in o.vertex_groups:
            if ".L" in g.name:
                g.name = g.name.replace(".L", ".tmp")
        for g in o.vertex_groups:
            if ".R" in g.name:
                g.name = g.name.replace(".R", ".L")
        for g in o.vertex_groups:
            if ".tmp" in g.name:
                g.name = g.name.replace(".tmp", ".R")
    if move:
        for v in o.data.vertices:
            v.co = move(v.co.copy())
    reduce(o, 0.62)
    return o


def short(p):
    if p.z < 1.50 and p.y < 0.07:
        depth = 1.50 - p.z
        p.z = 1.50 - depth * 0.42
        p.x *= 1.0 + depth * 0.35
    return p


def long(p):
    if p.z < 1.52 and p.y < 0.03:
        depth = 1.52 - p.z
        p.z = 1.52 - depth * 2.5
        p.y -= 0.05 * min(1.0, depth / 0.1)
        p.x *= 1.0 - min(0.22, depth * 0.9)
    return p


def tied(p):
    # Gathered back into a tail: nothing below the nape.
    if p.z < 1.52 and p.y < 0.04:
        depth = 1.52 - p.z
        p.z = 1.52 - depth * 0.25
        p.x *= 1.0 - min(0.12, depth)
        p.y *= 0.92
    return p


style("engineer", keep_ears=True)
style("electrician", short, mirror=True)
style("cleaner", tied, mirror=True)
style("curator", long)
style("network", tied)


class Maker:
    """Collects simple shapes, each tied to one bone, into one object."""

    def __init__(self, name):
        self.mesh = bpy.data.meshes.new(name)
        self.o = bpy.data.objects.new(name, self.mesh)
        bpy.context.collection.objects.link(self.o)
        self.bm = bmesh.new()
        self.layer = self.bm.verts.layers.deform.verify()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.colors = {}

    def _finish(self, verts, code, bone, smooth=True):
        if code not in self.colors:
            self.colors[code] = len(self.mesh.materials)
            self.mesh.materials.append(plain(code if code == "hair" else "gear_" + code, None if code == "hair" else code))
        faces = {f for v in verts for f in v.link_faces}
        for f in faces:
            f.material_index = self.colors[code]
            f.smooth = smooth
        names = bone if callable(bone) else lambda p: {bone: 1.0}
        for v in verts:
            for name, weight in names(v.co).items():
                group = self.o.vertex_groups.get(name) or self.o.vertex_groups.new(name=name)
                v[self.layer][group.index] = weight
        return faces

    def box(self, size, at, code, bone, turn=(0, 0, 0), bevel=0.0):
        m = Matrix.Translation(at) @ Matrix.Rotation(turn[2], 4, "Z") @ Matrix.Rotation(turn[1], 4, "Y") @ Matrix.Rotation(turn[0], 4, "X") @ Matrix.Diagonal((*size, 1))
        verts = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)["verts"]
        if bevel:
            made = bmesh.ops.bevel(self.bm, geom=list({e for v in verts for e in v.link_edges}), offset=bevel, segments=2, affect="EDGES")
            verts = list({v for f in made["faces"] for v in f.verts} | {v for v in verts if v.is_valid})
        self._finish(verts, code, bone, bevel > 0)

    def ball(self, radius, at, code, bone, keep=None, segments=20):
        m = Matrix.Translation(at) @ Matrix.Diagonal((*(radius if isinstance(radius, tuple) else (radius,) * 3), 1))
        verts = bmesh.ops.create_uvsphere(self.bm, u_segments=segments, v_segments=segments // 2, radius=1.0, matrix=m)["verts"]
        if keep:
            gone = [v for v in verts if not keep(v.co)]
            bmesh.ops.delete(self.bm, geom=gone, context="VERTS")
            verts = [v for v in verts if v.is_valid]
        self._finish(verts, code, bone)

    def rod(self, a, b, r1, r2, code, bone, segments=12):
        a, b = Vector(a), Vector(b)
        m = Matrix.Translation((a + b) / 2) @ (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()
        verts = bmesh.ops.create_cone(self.bm, cap_ends=True, segments=segments, radius1=r1, radius2=r2, depth=(b - a).length, matrix=m)["verts"]
        self._finish(verts, code, bone)

    def tube(self, points, radii, code, bone, segments=10, flat=1.0, closed=False):
        """A swept tube. `flat` squashes it, as a lock of hair."""
        points = [Vector(p) for p in points]
        rings = []
        for i, p in enumerate(points):
            before = points[i - 1] if i or closed else p
            after = points[(i + 1) % len(points)] if i < len(points) - 1 or closed else p
            along = (after - before).normalized()
            side = along.cross(Vector((0, 1, 0)))
            side = side.normalized() if side.length > 0.05 else Vector((1, 0, 0))
            up = side.cross(along).normalized()
            r = radii if isinstance(radii, float) else radii[i]
            rings.append([self.bm.verts.new(p + (side * math.cos(t) + up * math.sin(t) * flat) * r) for t in [k * math.tau / segments for k in range(segments)]])
        count = len(rings)
        for i in range(count if closed else count - 1):
            for k in range(segments):
                self.bm.faces.new([rings[i][k], rings[i][(k + 1) % segments], rings[(i + 1) % count][(k + 1) % segments], rings[(i + 1) % count][k]])
        if not closed:
            self.bm.faces.new(rings[0][::-1])
            self.bm.faces.new(rings[-1])
        verts = [v for ring in rings for v in ring]
        faces = self._finish(verts, code, bone)
        if code == "hair":
            # A lock of the hair texture, root at the top.
            for i, ring in enumerate(rings):
                for k, v in enumerate(ring):
                    for loop in v.link_loops:
                        across = abs(k / segments * 2 - 1)
                        loop[self.uv].uv = (0.055 + across * 0.045, 1.0 - (0.30 + 0.18 * i / (count - 1)))

    def done(self):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        self.bm.to_mesh(self.mesh)
        self.bm.free()
        self.o.parent = rig
        self.o.modifiers.new("Armature", "ARMATURE").object = rig
        return self.o


def ring(center, rx, ry, count=28, tilt=0.0, start=0.0, sweep=math.tau):
    return [(center[0] + math.cos(start + sweep * i / count) * rx, center[1] + math.sin(start + sweep * i / count) * ry, center[2] + tilt * math.sin(start + sweep * i / count)) for i in range(count)]


def chain(names, tops):
    """Weights for hair that hangs from a chain of bones, by height."""
    def pick(p):
        for i, z in enumerate(tops):
            if p.z > z:
                if i == 0:
                    return {names[0]: 1.0}
                t = max(0.0, min(1.0, (tops[i - 1] - p.z) / (tops[i - 1] - z)))
                return {names[i - 1]: 1.0 - t, names[i]: t}
        return {names[-1]: 1.0}
    return pick


HEAD = "Head"
# Akane, engineer: tool belt, goggles pushed up, screwdrivers.
g = Maker("Gear_engineer")
g.tube(ring((0, 0.01, 0.985), 0.176, 0.142, 32), 0.022, "6b4426", "Hips", 8, 1.0, True)
g.box((0.05, 0.02, 0.05), (0, 0.158, 0.985), "c9a227", "Hips", bevel=0.006)
for side in (-1, 1):
    g.box((0.055, 0.1, 0.13), (0.193 * side, 0.02, 0.92), "7c5230", "Hips", bevel=0.012)
    g.box((0.06, 0.106, 0.03), (0.193 * side, 0.02, 0.975), "5a3a1f", "Hips", bevel=0.008)
g.rod((0.2, 0.0, 0.93), (0.2, 0.0, 1.03), 0.013, 0.013, "d8352a", "Hips")
g.rod((0.2, 0.04, 0.93), (0.2, 0.04, 1.02), 0.011, 0.011, "f2c230", "Hips")
g.box((0.012, 0.03, 0.16), (-0.2, 0.02, 0.98), "aab2ba", "Hips", bevel=0.004)
g.box((0.014, 0.055, 0.04), (-0.2, 0.02, 1.065), "aab2ba", "Hips", bevel=0.006)
g.tube(ring((0, -0.005, 1.35), 0.1, 0.1, 24, 0.028), 0.007, "2a2d31", "Neck", 6, 1.0, True)
for side in (-1, 1):
    g.rod((0.036 * side, 0.088, 1.372), (0.036 * side, 0.122, 1.38), 0.034, 0.032, "33373c", "Neck", 18)
    g.rod((0.036 * side, 0.12, 1.379), (0.036 * side, 0.125, 1.381), 0.027, 0.027, "ff9a3c", "Neck", 18)
g.done()

# Hikari, electrician: hard hat and reflective stripes.
g = Maker("Gear_electrician")
g.ball((0.142, 0.158, 0.135), (0, -0.018, 1.615), "ffd21f", HEAD, lambda p: p.z > 1.622, 32)
g.tube(ring((0, -0.012, 1.624), 0.146, 0.164, 36), 0.009, "f2b90f", HEAD, 8, 1.0, True)
g.ball((0.115, 0.075, 0.014), (0, 0.142, 1.622), "ffd21f", HEAD, None, 20)
g.tube([(0, 0.135, 1.65), (0, 0.09, 1.725), (0, -0.018, 1.757), (0, -0.12, 1.725), (0, -0.165, 1.65)], 0.013, "f2b90f", HEAD, 8)
g.box((0.05, 0.008, 0.04), (0, 0.143, 1.672), "2f4668", HEAD, (0.35, 0, 0), 0.003)
for z, rx, ry in ((1.12, 0.158, 0.132), (1.02, 0.176, 0.146)):
    g.tube(ring((0, 0.004, z), rx, ry, 32), 0.012, "eef1d8", "Spine", 6, 1.0, True)
g.box((0.04, 0.02, 0.09), (0.19, 0.06, 0.94), "ffd21f", "Hips", bevel=0.008)
g.box((0.028, 0.004, 0.03), (0.19, 0.071, 0.958), "24362a", "Hips")
for side in (-1, 1):
    g.tube(ring((0, 0, 0), 0.05, 0.05, 16), 0.0, "eef1d8", "Hips", 4, 1.0, True) if False else None
g.done()

# Sora, cleaner: kerchief, apron, tail and a broom.
g = Maker("Gear_cleaner")
g.ball((0.137, 0.145, 0.128), (0, -0.022, 1.625), "ffffff", HEAD, lambda p: p.z > 1.60 + (p.y + 0.02) * 0.62 and p.y < 0.11, 32)
g.tube([(-0.137, -0.02, 1.61), (-0.115, 0.07, 1.675), (0, 0.108, 1.712), (0.115, 0.07, 1.675), (0.137, -0.02, 1.61)], 0.009, "7fc4b0", HEAD, 8)
tail = chain(["hair_back_root", "back.001", "back.002", "back.003"], [1.58, 1.48, 1.36, 1.2])
g.tube([(0, -0.12, 1.62), (0, -0.19, 1.63), (0.008, -0.235, 1.56), (0.014, -0.245, 1.44), (0.004, -0.225, 1.3), (-0.012, -0.205, 1.17), (0, -0.2, 1.08)], [0.022, 0.045, 0.062, 0.064, 0.052, 0.034, 0.004], "hair", tail, 12, 0.75)
g.tube(ring((0, -0.15, 1.628), 0.024, 0.012, 14), 0.01, "7fc4b0", "hair_back_root", 6, 1.0, True)
g.box((0.21, 0.006, 0.2), (0, 0.142, 1.13), "ffffff", "Chest", (-0.05, 0, 0), 0.002)
apron = lambda p: {"Hips": 1.0}
for i in range(7):
    x = -0.135 + i * 0.045
    y = 0.172 - abs(x) ** 2 * 1.6
    g.box((0.047, 0.006, 0.29), (x, y, 0.885), "ffffff", "Hips", (0.05, 0, -x * 2.4), 0.002)
g.box((0.1, 0.008, 0.075), (0, 0.181, 0.9), "bfe6d6", "Hips", (0.05, 0, 0), 0.004)
g.tube(ring((0, 0.008, 1.025), 0.172, 0.152, 32), 0.013, "7fc4b0", "Hips", 6, 1.0, True)
g.rod((0.12, 0.012, 1.29), (1.24, 0.012, 1.29), 0.011, 0.011, "c98d4e", "Hand_R", 10)
g.rod((1.22, 0.012, 1.29), (1.27, 0.012, 1.29), 0.02, 0.05, "3f8f86", "Hand_R", 14)
g.rod((1.27, 0.012, 1.29), (1.43, 0.012, 1.29), 0.055, 0.095, "e8c26a", "Hand_R", 14)
g.done()

# Yuki, curator: glasses, a long coat and a clipboard.
g = Maker("Gear_curator")
for side in (-1, 1):
    g.tube([(0.049 * side + math.cos(t) * 0.036, 0.121, 1.468 + math.sin(t) * 0.031) for t in [k * math.tau / 20 for k in range(20)]], 0.0028, "2b2f45", HEAD, 6, 1.0, True)
    g.tube([(0.084 * side, 0.118, 1.475), (0.108 * side, 0.07, 1.478), (0.118 * side, -0.01, 1.476)], 0.0025, "2b2f45", HEAD, 6)
g.tube([(-0.014, 0.121, 1.472), (0, 0.124, 1.476), (0.014, 0.121, 1.472)], 0.0025, "2b2f45", HEAD, 6)
g.box((0.012, 0.17, 0.235), (-0.7, 0.05, 1.262), "3f63b5", "Hand_L", bevel=0.004)
g.box((0.004, 0.15, 0.205), (-0.708, 0.05, 1.255), "ffffff", "Hand_L")
g.box((0.014, 0.06, 0.022), (-0.706, 0.05, 1.372), "aab2ba", "Hand_L", bevel=0.003)
g.box((0.052, 0.006, 0.034), (0.085, 0.146, 1.18), "3f63b5", "Chest", (-0.05, 0, -0.35), 0.002)
g.tube([(-0.055, 0.075, 1.345), (-0.028, 0.118, 1.27), (0, 0.13, 1.19), (0.028, 0.118, 1.27), (0.055, 0.075, 1.345)], 0.004, "3f63b5", "Chest", 6)
g.done()

# Rin, network technician: twin tails, headset and a coil of cable.
g = Maker("Gear_network")
for side in (-1, 1):
    letter = "R" if side > 0 else "L"
    bones = chain(["hair_back_root", f"back_.{letter}.001", f"back_.{letter}.002", f"back_.{letter}.003"], [1.6, 1.5, 1.34, 1.16])
    g.tube([(0.105 * side, -0.04, 1.665), (0.165 * side, -0.06, 1.69), (0.215 * side, -0.075, 1.63), (0.235 * side, -0.085, 1.49), (0.225 * side, -0.09, 1.33), (0.205 * side, -0.085, 1.18), (0.2 * side, -0.08, 1.04)], [0.02, 0.04, 0.055, 0.058, 0.047, 0.03, 0.004], "hair", bones, 12, 0.75)
    g.tube([(0.128 * side + math.cos(t) * 0.008, -0.048 + math.sin(t) * 0.028, 1.678 + math.sin(t) * 0.004 + math.cos(t) * 0.028) for t in [k * math.tau / 14 for k in range(14)]], 0.009, "2fe0d0", "hair_back_root", 6, 1.0, True)
    g.rod((0.128 * side, 0.0, 1.5), (0.158 * side, 0.0, 1.5), 0.042, 0.036, "23263a", HEAD, 20)
    g.rod((0.157 * side, 0.0, 1.5), (0.161 * side, 0.0, 1.5), 0.024, 0.022, "2fe0d0", HEAD, 20)
g.tube([(math.sin(t) * 0.147, -0.004, 1.51 + math.cos(t) * 0.262) for t in [-1.35 + k * 2.7 / 18 for k in range(19)]], 0.01, "23263a", HEAD, 8)
g.tube([(-0.145, 0.02, 1.485), (-0.135, 0.09, 1.43), (-0.07, 0.128, 1.412)], 0.004, "23263a", HEAD, 6)
g.ball(0.011, (-0.064, 0.13, 1.412), "2fe0d0", HEAD, None, 10)
for k in range(4):
    g.tube([(0.2 + 0.005 * k, 0.02 + math.cos(t) * (0.075 - 0.004 * k), 0.9 + math.sin(t) * (0.075 - 0.004 * k)) for t in [j * math.tau / 24 for j in range(24)]], 0.0065, "2fe0d0" if k % 2 else "f2c230", "Hips", 6, 1.0, True)
g.done()
clips.name = clips.data.name = "Extra_engineer"

for role, side in (("engineer", 1),):
    pass
bpy.data.objects.remove(hair)
total = 0
for o in bpy.data.objects:
    if o.type == "MESH":
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
        print("PART", o.name, len(o.data.loop_triangles), [m.name for m in o.data.materials])
print("TRIANGLES", total)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True, export_image_format="NONE", export_animations=False, export_morph_normal=False, export_apply=False)
print("SAVED", OUT.stat().st_size // 1024, "KB")
