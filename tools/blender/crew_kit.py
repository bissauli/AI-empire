"""Tools shared by the crew's models: fitting faces to one measure, irises, lashes, ears, tails, garments, gear.

Space: metres, Z up, the front is +Y (-Z in the game) and +X is her right. Arms out to the sides.
"""
import math, pathlib, random
import bpy, bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

ROOT = pathlib.Path(__file__).resolve().parents[2] / "assets/characters"
# The face every girl shares, measured on Akane: metres from the middle of the face.
EYE_X, EYE_Z, IRIS_W, IRIS_H = 0.0475, 1.4855, 0.031, 0.041
CHEEK, CHIN = 0.0775, 0.0843


JAW = 0.056  # Half the width of the face 66 mm below the eyes.


def activate(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def plain(name, code=None):
    """Materials only carry a name and a colour; the game makes the real ones."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    if code:
        value = [int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)]
        linear = [((c + 0.055) / 1.055) ** 2.4 if c > 0.04045 else c / 12.92 for c in value]
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*linear, 1)
    return m


def reset(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    (bpy.ops.import_scene.fbx if str(path).lower().endswith(".fbx") else bpy.ops.import_scene.gltf)(filepath=str(path))
    return next(o for o in bpy.data.objects if o.type == "ARMATURE")


def meshes():
    return [o for o in bpy.data.objects if o.type == "MESH"]


def layers(o):
    """The rest shape and every face shape, as lists of points."""
    return [b.data for b in o.data.shape_keys.key_blocks] if o.data.shape_keys else [o.data.vertices]


def settle(rig, matrix):
    """Bakes every object's own transform, and `matrix` on top, into the data."""
    bpy.context.view_layer.update()
    worlds = {o: o.matrix_world.copy() for o in meshes() + [rig]}
    for o, world in worlds.items():
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
        total = matrix @ world
        if o.type == "MESH" and o.data.shape_keys:
            o.data.transform(total, shape_keys=True)
        else:
            o.data.transform(total)
        if o.type == "MESH" and total.determinant() < 0:
            o.data.flip_normals()
        for m in list(o.modifiers):
            o.modifiers.remove(m)


def keep_shapes(o, table):
    """`table`: name in the game -> [(source shape, weight), ...]. Everything else goes."""
    if not o.data.shape_keys:
        return
    blocks = o.data.shape_keys.key_blocks
    base = np.array([p.co[:] for p in blocks[0].data])
    made = {}
    for new, recipe in table.items():
        total = np.zeros_like(base)
        for old, weight in recipe:
            assert old in blocks, (o.name, old)
            total += (np.array([p.co[:] for p in blocks[old].data]) - base) * weight
        made[new] = total
    o.shape_key_clear()
    o.data.vertices.foreach_set("co", base.ravel().astype(np.float32))
    o.shape_key_add(name="Basis")
    for new, delta in made.items():
        block = o.shape_key_add(name=new, from_mix=False)
        block.data.foreach_set("co", (base + delta).ravel().astype(np.float32))


def islands(o):
    """Faces joined both in the mesh and in the picture: [(face indices, (u0, v0, u1, v1))]. V counts from the top."""
    me = o.data
    uv = me.uv_layers.active.data
    parent = {}

    def find(a):
        parent.setdefault(a, a)
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    def key(loop):
        co = me.vertices[me.loops[loop].vertex_index].co
        return (round(co.x, 5), round(co.y, 5), round(co.z, 5), round(uv[loop].uv.x, 4), round(uv[loop].uv.y, 4))
    for p in me.polygons:
        first = find(p.vertices[0])
        for i in p.loop_indices:
            parent[find(key(i))] = find(first)
            parent[find(me.loops[i].vertex_index)] = find(first)
    groups = {}
    for p in me.polygons:
        groups.setdefault(find(key(p.loop_start)), []).append(p.index)
    result = []
    for faces in groups.values():
        us = [uv[i].uv.x for f in faces for i in me.polygons[f].loop_indices]
        vs = [1 - uv[i].uv.y for f in faces for i in me.polygons[f].loop_indices]
        result.append((faces, (min(us), min(vs), max(us), max(vs))))
    return result


def inside(box, rects):
    return any(r[0] <= box[0] and box[2] <= r[2] and r[1] <= box[1] and box[3] <= r[3] for r in rects)


def delete_faces(o, faces):
    doomed = set(faces)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.faces[i] for i in doomed], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()


def delete(o, test):
    """Removes the faces whose every vertex passes `test(vertex index, position)`."""
    marked = {v.index for v in o.data.vertices if test(v.index, v.co)}
    delete_faces(o, [p.index for p in o.data.polygons if all(v in marked for v in p.vertices)])


def weights(o, vertex):
    return {o.vertex_groups[g.group].name: g.weight for g in o.data.vertices[vertex].groups if g.weight > 0.01}


def copy(o, name):
    twin = o.copy()
    twin.data = o.data.copy()
    twin.name = twin.data.name = name
    bpy.context.collection.objects.link(twin)
    return twin


def reduce(o, ratio):
    if ratio >= 1.0:
        return
    activate(o)
    m = o.modifiers.new("less", "DECIMATE")
    m.ratio = ratio
    bpy.ops.object.modifier_apply(modifier="less")


# --- Faces -------------------------------------------------------------------------------------------------------

def split_iris(face, rects, drop):
    """Gives the irises a material of their own that shows the whole picture once per eye, and removes `drop`."""
    face.data.materials.append(plain("iris"))
    slot = len(face.data.materials) - 1
    me, gone, eyes = face.data, [], []
    for faces, box in islands(face):
        if inside(box, rects):
            eyes.append(faces)
        elif inside(box, drop):
            gone += faces
    assert len(eyes) == 2, len(eyes)
    uv = me.uv_layers.active.data
    for faces in eyes:
        loops = [i for f in faces for i in me.polygons[f].loop_indices]
        points = [me.vertices[me.loops[i].vertex_index].co for i in loops]
        x0, x1 = min(p.x for p in points), max(p.x for p in points)
        z0, z1 = min(p.z for p in points), max(p.z for p in points)
        for i, p in zip(loops, points):
            # Seen from the front her right (+X) is on the left, so the highlights fall on the same side of both eyes.
            uv[i].uv = ((x1 - p.x) / (x1 - x0), (p.z - z0) / (z1 - z0))
        for f in faces:
            me.polygons[f].material_index = slot
    delete_faces(face, gone)


def measure(face):
    """What makes two faces look alike: eye position and size, chin and width at eye level."""
    me = face.data
    slot = [m.name for m in me.materials].index("iris")
    right = [me.vertices[v].co for p in me.polygons if p.material_index == slot for v in p.vertices if me.vertices[v].co.x > 0]
    x0, x1 = min(p.x for p in right), max(p.x for p in right)
    z0, z1 = min(p.z for p in right), max(p.z for p in right)
    eye = Vector(((x0 + x1) / 2, sum(p.y for p in right) / len(right), (z0 + z1) / 2))
    unit = (z1 - z0) / IRIS_H
    middle = [v.co for v in me.vertices if abs(v.co.x) < 0.007 * unit and eye.z - 0.135 * unit < v.co.z < eye.z - 0.04 * unit and v.co.y > eye.y - 0.018 * unit]
    chin = min(p.z for p in middle)
    cheek = [abs(v.co.x) for v in me.vertices if abs(v.co.z - (eye.z - 0.035 * unit)) < 0.008 * unit and v.co.y > eye.y - 0.020 * unit]
    jaw = [abs(v.co.x) for v in me.vertices if abs(v.co.z - (eye.z - 0.066 * unit)) < 0.005 * unit and v.co.y > eye.y - 0.070 * unit]
    return {"jaw": max(jaw), "eye": eye, "w": x1 - x0, "h": z1 - z0, "chin": eye.z - chin, "chin_y": min(middle, key=lambda p: p.z).y - eye.y, "cheek": max(cheek)}


def fit_face(objects, rig, face, head_bones, cheek=None):
    """Scales the head to the shared iris size and then bends it until the eyes, the chin and the cheeks match."""
    now = measure(face)
    cheek = cheek or CHEEK
    pivot = rig.data.bones["Head"].head_local.copy()
    grow = (IRIS_W / now["w"] + IRIS_H / now["h"] + EYE_X / now["eye"].x) / 3
    eye = pivot + (now["eye"] - pivot) * grow
    chin = now["chin"]
    side = eye
    wide = now["cheek"] * grow
    # The eyes are moved; the rest of the face is stretched evenly, or a chin pushed up by itself goes flat.
    moves = [(Vector((side.x * s, side.y, side.z)), Vector(((EYE_X - side.x) * s, 0, 0)), 0.05) for s in (-1, 1)]
    low = CHIN / (chin * grow)
    levels = [-0.06, 0.0, 0.035, 0.066, 0.12]
    jaw = min(1.05, max(0.90, JAW / (now["jaw"] * grow)))
    widths = [1.0, (1.0 + cheek / wide) / 2, cheek / wide, jaw, jaw]
    # Weights so that every landmark lands exactly where asked, whatever the others do.
    kernel = np.array([[math.exp(-((a[0] - b[0]).length / b[2]) ** 2) for b in moves] for a in moves])
    pull = np.linalg.solve(kernel, np.array([m[1][:] for m in moves]))
    centres, reach = np.array([m[0][:] for m in moves]), np.array([m[2] for m in moves])
    iris_scale = Vector((IRIS_W / (now["w"] * grow), 1.0, IRIS_H / (now["h"] * grow)))

    def place(points, share):
        points = np.asarray(points, float)
        p = np.array(pivot) + (points - np.array(pivot)) * grow
        # Around each eye the opening takes the shared size as well.
        for s in (-1, 1):
            centre = np.array((side.x * s, side.y, side.z))
            near = np.exp(-(np.linalg.norm((p - centre) * (1, 0.5, 1), axis=1) / 0.036) ** 4)[:, None]
            p = p + (p - centre) * (np.array(iris_scale[:]) - 1) * near
        far = np.linalg.norm(p[:, None, :] - centres[None], axis=2) / reach
        p = p + np.exp(-far ** 2) @ pull
        front = np.clip((p[:, 1] - (side.y - 0.135)) / 0.075, 0, 1)
        front = front * front * (3 - 2 * front)
        depth = side.z - p[:, 2]
        fall = np.where(depth <= chin * grow, np.maximum(depth, 0) * (1 - low), chin * grow * (1 - low) * np.clip(1 - (depth - chin * grow) / 0.045, 0, 1))
        p[:, 0] *= 1 + (np.interp(depth, levels, widths) - 1) * front
        p[:, 2] += fall * front
        return points + (p - points) * share[:, None]
    for o in objects:
        names = {g.index: g.name for g in o.vertex_groups}
        share = np.array([sum(g.weight for g in v.groups if names[g.group] in head_bones) / max(1e-6, sum(g.weight for g in v.groups)) for v in o.data.vertices])
        if share.max() <= 0:
            continue
        for data in layers(o):
            co = np.array([p.co[:] for p in data])
            data.foreach_set("co", place(co, share).ravel().astype(np.float32))
        if o.data.shape_keys:
            o.data.vertices.foreach_set("co", np.array([p.co[:] for p in layers(o)[0]]).ravel().astype(np.float32))
    activate(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    for b in rig.data.edit_bones:
        if b.name in head_bones:
            b.use_connect = False
            ends = place([b.head[:], b.tail[:]], np.ones(2))
            if b.name == "Head":
                b.tail = ends[1]
            else:
                b.head, b.tail = ends[0], ends[1]
    bpy.ops.object.mode_set(mode="OBJECT")


def report(role, face):
    m = measure(face)
    print("FACE %-11s eye x %.1f (%.1f)  eye z %.1f  iris %.1f x %.1f (%.1f x %.1f)  chin %.1f (%.1f)  cheek %.1f (%.1f) mm" % (
        role, m["eye"].x * 1e3, EYE_X * 1e3, m["eye"].z * 1e3, m["w"] * 1e3, m["h"] * 1e3, IRIS_W * 1e3, IRIS_H * 1e3, m["chin"] * 1e3, CHIN * 1e3, m["cheek"] * 1e3, CHEEK * 1e3))


def soften_nose(face, amount):
    """Takes a sharp nose back towards the face."""
    eye = measure(face)["eye"]
    for data in layers(face):
        for v in data:
            x, z, ahead = v.co.x / 0.019, (eye.z - 0.029 - v.co.z) / 0.019, v.co.y - eye.y
            if ahead > 0:
                v.co.y -= amount * math.exp(-x * x - z * z)


def round_jaw(face, widths):
    """Turns a square jaw into a round one. `widths`: metres below the eyes -> how much wider the front of the face gets."""
    eye = measure(face)["eye"]
    levels = sorted(widths)
    for data in layers(face):
        for v in data:
            front = min(1.0, max(0.0, (v.co.y - eye.y + 0.10) / 0.06))
            v.co.x *= 1 + (float(np.interp(eye.z - v.co.z, levels, [widths[k] for k in levels])) - 1) * front


def narrow_mouth(face, share, down=0.0525):
    """Brings the corners of the mouth in, in every shape. `down`: how far below the eyes it is."""
    eye = measure(face)["eye"]
    rest = np.array([p.co[:] for p in layers(face)[0]])
    tall = eye.z - down - rest[:, 2]
    near = np.exp(-(tall / np.where(tall > 0, 0.018, 0.013)) ** 2) * (rest[:, 1] > eye.y - 0.06)
    side = np.clip((0.050 - np.abs(rest[:, 0])) / 0.036, 0, 1)
    scale = 1 - share * near * side * side * (3 - 2 * side)
    for data in layers(face):
        co = np.array([p.co[:] for p in data])
        co[:, 0] *= scale
        data.foreach_set("co", co.ravel().astype(np.float32))
    face.data.vertices.foreach_set("co", np.array([p.co[:] for p in layers(face)[0]]).ravel().astype(np.float32))


def open_eyes(face, share):
    """Part of the "wide" shape goes into the rest pose, for faces drawn half asleep."""
    keys = face.data.shape_keys.key_blocks
    rest, wide = (np.array([p.co[:] for p in keys[n].data]) for n in (keys[0].name, "wide"))
    for k in keys:
        if k.name != "wide":
            co = np.array([p.co[:] for p in k.data]) + (wide - rest) * share
            k.data.foreach_set("co", co.ravel().astype(np.float32))
    face.data.vertices.foreach_set("co", (rest + (wide - rest) * share).ravel().astype(np.float32))


def lash_spikes(face, rects, code, count=7, size=1.0):
    """Separate points along the upper lashes and small ones below. They follow the lid in every face shape."""
    me = face.data
    box_of = islands(face)
    slot = [m.name for m in me.materials].index("iris")
    iris = [me.vertices[v].co for p in me.polygons if p.material_index == slot for v in p.vertices]
    base = [np.array([p.co[:] for p in data]) for data in layers(face)]
    names = [b.name for b in me.shape_keys.key_blocks]
    lid = sorted({v for faces, box in box_of if inside(box, rects) for f in faces for v in me.polygons[f].vertices})
    points, faces, deltas, seat = [], [], [[] for _ in base], []
    for s in (-1, 1):
        eye = np.mean([p[:] for p in iris if p.x * s > 0], axis=0)
        mine = [v for v in lid if base[0][v][0] * s > 0]
        # The upper border: the outermost vertex in each direction from the eye.
        border = {}
        for v in mine:
            d = base[0][v] - eye
            turn = math.degrees(math.atan2(d[2], d[0] * s))
            key = round(turn / 6)
            if key not in border or np.hypot(d[0], d[2]) > border[key][1]:
                border[key] = (v, np.hypot(d[0], d[2]), turn)
        ring = sorted(border.values(), key=lambda e: e[2])
        for k in range(count):
            want = 8 + 118 * (k / (count - 1)) ** 1.15
            v, _, turn = min(ring, key=lambda e: abs(e[2] - want))
            if abs(turn - want) > 14:
                continue
            root = base[0][v]
            out = np.array((math.cos(math.radians(want * 0.72 + 4)) * s, 0.10, math.sin(math.radians(want * 0.72 + 4))))
            along = np.array((-out[2], 0, out[0]))
            long = size * (0.0085 - 0.0045 * k / (count - 1)) * (1.0 if k % 2 == 0 else 0.7)
            half = 0.0021 * size
            n = len(points)
            forward = np.array((0, 0.0012, 0))
            points += [root + along * half - out * 0.0015 + forward, root - along * half - out * 0.0015 + forward, root + out * long + forward * 1.5]
            faces.append((n, n + 1, n + 2))
            seat += [v, v, v]
            for i, shape in enumerate(base):
                move = shape[v] - root
                # A closing lid turns its lashes down.
                fall = max(0.0, min(1.0, -move[2] / 0.018))
                tip = np.array((0, 0, -2.0 * max(0.0, out[2]) * long * fall))
                deltas[i] += [move, move, move + tip]
    lashes = bpy.data.meshes.new("Lash")
    lashes.from_pydata([p[:] for p in points], [], faces)
    o = bpy.data.objects.new("Lash", lashes)
    bpy.context.collection.objects.link(o)
    lashes.uv_layers.new(name=me.uv_layers.active.name)
    lashes.materials.append(plain("lash_" + code, code))
    o.vertex_groups.new(name="Head").add(range(len(points)), 1.0, "REPLACE")
    o.shape_key_add(name="Basis")
    for i, name in enumerate(names[1:], 1):
        o.shape_key_add(name=name, from_mix=False).data.foreach_set("co", (np.array(points) + np.array(deltas[i])).ravel().astype(np.float32))
    activate(face)
    o.select_set(True)
    bpy.ops.object.join()


# --- Bones -------------------------------------------------------------------------------------------------------

def add_chain(rig, names, points, parent):
    activate(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    before = rig.data.edit_bones[parent]
    for i, name in enumerate(names):
        b = rig.data.edit_bones.get(name) or rig.data.edit_bones.new(name)
        b.head, b.tail = points[i], points[i + 1]
        b.parent, b.use_connect = before, False
        before = b
    bpy.ops.object.mode_set(mode="OBJECT")


def rename_bones(rig, rename):
    for bone in rig.data.bones:
        new = rename(bone.name)
        if new != bone.name:
            old, bone.name = bone.name, new
            for o in meshes():
                if old in o.vertex_groups:
                    o.vertex_groups[old].name = new


# --- Shapes ------------------------------------------------------------------------------------------------------

def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


class Maker:
    """Collects simple shapes, each tied to bones, into one object. `hair` is the uv spot of a lock in the hair picture."""

    def __init__(self, name, rig, hair=(0.055, 0.045, 0.70, 0.52)):
        self.mesh = bpy.data.meshes.new(name)
        self.o = bpy.data.objects.new(name, self.mesh)
        bpy.context.collection.objects.link(self.o)
        self.rig, self.hair = rig, hair
        self.fades = False  # Whether her hair changes colour from the root to the tip, so that the tail does too.
        self.bm = bmesh.new()
        self.layer = self.bm.verts.layers.deform.verify()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.colors = {}

    def slot(self, code):
        if code not in self.colors:
            self.colors[code] = len(self.mesh.materials)
            named = code in ("hair", "cloth", "gear", "skin")
            self.mesh.materials.append(plain(code if named else "gear_" + code, None if named else code))
        return self.colors[code]

    def surface(self, on=()):
        """What is made so far and the objects in `on`, for rays."""
        self.bm.verts.index_update()
        points, faces = [v.co.copy() for v in self.bm.verts], [[v.index for v in f.verts] for f in self.bm.faces]
        for o in on:
            start = len(points)
            points += [v.co.copy() for v in o.data.vertices]
            faces += [[v + start for v in p.vertices] for p in o.data.polygons]
        return BVHTree.FromPolygons(points, faces)

    def finish(self, verts, code, bone, soft=True):
        self.slot(code)
        for f in {f for v in verts for f in v.link_faces}:
            f.material_index = self.colors[code]
            f.smooth = soft
        for v in verts:
            pull = bone(v.co) if callable(bone) else {bone: 1.0}
            for name, weight in pull.items():
                group = self.o.vertex_groups.get(name) or self.o.vertex_groups.new(name=name)
                v[self.layer][group.index] = weight

    def box(self, size, at, code, bone, turn=(0, 0, 0), bevel=0.0):
        m = Matrix.Translation(at) @ Matrix.Rotation(turn[2], 4, "Z") @ Matrix.Rotation(turn[1], 4, "Y") @ Matrix.Rotation(turn[0], 4, "X") @ Matrix.Diagonal((*size, 1))
        verts = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)["verts"]
        if bevel:
            made = bmesh.ops.bevel(self.bm, geom=list({e for v in verts for e in v.link_edges}), offset=bevel, segments=2, affect="EDGES")
            verts = list({v for f in made["faces"] for v in f.verts} | {v for v in verts if v.is_valid})
        self.finish(verts, code, bone, bevel > 0)

    def ball(self, radius, at, code, bone, keep=None, segments=20):
        m = Matrix.Translation(at) @ Matrix.Diagonal((*(radius if isinstance(radius, tuple) else (radius,) * 3), 1))
        verts = bmesh.ops.create_uvsphere(self.bm, u_segments=segments, v_segments=segments // 2, radius=1.0, matrix=m)["verts"]
        if keep:
            bmesh.ops.delete(self.bm, geom=[v for v in verts if not keep(v.co)], context="VERTS")
            verts = [v for v in verts if v.is_valid]
        self.finish(verts, code, bone)

    def rod(self, a, b, r1, r2, code, bone, segments=14):
        a, b = Vector(a), Vector(b)
        m = Matrix.Translation((a + b) / 2) @ (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()
        self.finish(bmesh.ops.create_cone(self.bm, cap_ends=True, segments=segments, radius1=r1, radius2=r2, depth=(b - a).length, matrix=m)["verts"], code, bone)

    def tube(self, points, radii, code, bone, segments=10, flat=1.0, closed=False, frill=0.0):
        """A swept tube. `flat` squashes it, as a lock of hair; `frill` makes its section wavy, as fur."""
        points = [Vector(p) for p in points]
        rings, count = [], len(points)
        up = None
        for i, p in enumerate(points):
            before = points[i - 1] if i or closed else p
            after = points[(i + 1) % count] if i < count - 1 or closed else p
            along = (after - before).normalized()
            if up is None:
                side = along.cross(Vector((0, 1, 0)))
                side = side.normalized() if side.length > 0.05 else Vector((1, 0, 0))
            else:
                side = along.cross(up).normalized() if along.cross(up).length > 1e-4 else side
            up = side.cross(along).normalized()
            r = radii if isinstance(radii, float) else radii[i]
            ring = []
            for k in range(segments):
                t = k * math.tau / segments
                wave = 1.0 + frill * (1 if k % 2 else -1)
                ring.append(self.bm.verts.new(p + (side * math.cos(t) + up * math.sin(t) * flat) * r * wave))
            rings.append(ring)
        for i in range(count if closed else count - 1):
            for k in range(segments):
                self.bm.faces.new([rings[i][k], rings[i][(k + 1) % segments], rings[(i + 1) % count][(k + 1) % segments], rings[(i + 1) % count][k]])
        if not closed:
            self.bm.faces.new(rings[0][::-1])
            self.bm.faces.new(rings[-1])
        self.finish([v for ring in rings for v in ring], code, bone)
        if code == "hair":
            u, wide, top, low = self.hair
            for i, ring in enumerate(rings):
                for k, v in enumerate(ring):
                    for loop in v.link_loops:
                        loop[self.uv].uv = (u + abs(k / segments * 2 - 1) * wide, top + (low - top) * i / max(1, count - 1))

    def grid(self, rows, code, bone, thick=0.0, closed=False, soft=True):
        """A sheet through rows of points; `thick` gives it an inside and closed borders."""
        verts = [[self.bm.verts.new(p) for p in row] for row in rows]
        wide = len(rows[0])
        steps = wide if closed else wide - 1
        for i in range(len(rows) - 1):
            for k in range(steps):
                self.bm.faces.new([verts[i][k], verts[i][(k + 1) % wide], verts[i + 1][(k + 1) % wide], verts[i + 1][k]])
        every = [v for row in verts for v in row]
        if thick:
            faces = list({f for v in every for f in v.link_faces})
            bmesh.ops.recalc_face_normals(self.bm, faces=faces)
            made = bmesh.ops.solidify(self.bm, geom=faces, thickness=thick)
            every = list({v for f in made["geom"] if isinstance(f, bmesh.types.BMFace) for v in f.verts} | set(every))
        self.finish(every, code, bone, soft)

    def done(self):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        self.bm.to_mesh(self.mesh)
        self.bm.free()
        return self.o


def ears(g, kind, at, inner="ffd9cf", tuft="fff6ee", size=1.0, tips=None, on=(), hem=None):
    """A pair of ears. `at`: where the right one is, seen from above; it grows out of whatever it meets there:
    the gear made so far and the objects in `on`. `hem`: the colour of the border of the hole when they come out of a cloth.
    Kinds: cat, shiba, floppy."""
    head = g.surface(on)
    middle = Vector((0.0, -0.015, 1.53))
    seats = {}
    tall, wide, deep, lean, fold = {"cat": (0.118, 0.098, 0.030, 0.42, 0.0), "shiba": (0.098, 0.100, 0.040, 0.36, 0.0), "floppy": (0.150, 0.096, 0.030, 0.95, 1.0)}[kind]
    tall, wide, deep = tall * size, wide * size, deep * size
    for s in (-1, 1):
        letter = "R" if s > 0 else "L"
        out = Vector((math.cos(lean) * s, 0.0, -math.sin(lean)))   # Across the ear, outwards.
        up = Vector((math.sin(lean) * s, -0.10, math.cos(lean))).normalized()
        ahead = Vector((0.34 * s, 0.94, 0.05)).normalized()
        ahead = (ahead - up * ahead.dot(up)).normalized()
        across = up.cross(ahead) * (1 if up.cross(ahead).dot(out) > 0 else -1)
        root = head.ray_cast(Vector((at[0] * s, at[1], 2.2)), Vector((0, 0, -1)))[0]
        def spot(a, t, lift):
            # a: -1 inner border, 1 outer. t: 0 root, 1 tip.
            half = wide * 0.5 * (1 - t) ** (0.72 if kind != "floppy" else 0.42) * (1 + 0.10 * math.sin(t * math.pi)) * (0.74 + 0.26 * smooth(0.0, 0.26, t))
            p = root + across * (a * half + 0.012 * size * t) + up * tall * t
            p += ahead * (lift * (1 - a * a) * (1 - t) ** 0.6)
            if fold:
                # Hangs from about a third of its length.
                bend = max(0.0, t - 0.22) / 0.78
                turn = bend * 2.25
                stem = root + up * tall * 0.22
                rest = p - stem
                length = rest.dot(up)
                p = p - up * length + (out * math.sin(turn) * 0.62 + up * math.cos(turn) * 0.75 + Vector((0, 0.10 * math.sin(turn), -0.62 * math.sin(turn)))) * length * 0.98
            # The foot of the ear follows the head and goes into it, all the way round.
            near = head.find_nearest(p)[0]
            foot = near + (middle - near).normalized() * 0.014
            return p.lerp(foot, 1 - smooth(0.0, 0.30, t))

        base = head.ray_cast(root + up * 0.05, -up)[0] or root
        seats[letter] = [base + (middle - base).normalized() * 0.012, root + up * tall * 0.45, root + up * tall]

        def pull(p):
            t = max(-1.0, min(1.0, (p - root).dot(up) / tall))
            if t < 0.10:
                k = smooth(-0.10, 0.10, t)
                return {"Head": 1 - k, f"dog_ear.{letter}.001": k} if k > 0 else {"Head": 1.0}
            k = smooth(0.25, 0.75, t)
            return {f"dog_ear.{letter}.001": 1 - k, f"dog_ear.{letter}.002": k} if k < 1 else {f"dog_ear.{letter}.002": 1.0}
        n, m = 12, 14
        back = [[spot(k / n * 2 - 1, i / m, -deep) for k in range(n + 1)] for i in range(m + 1)]
        front = [[spot((k / n * 2 - 1), i / m, -deep * 0.10) for k in range(n + 1)] for i in range(m + 1)]
        start = len(g.bm.verts)
        g.grid(back, "hair", pull)
        g.grid(front, "hair", pull)
        g.bm.verts.ensure_lookup_table()
        u, half, top, low = g.hair
        for i, v in enumerate(list(g.bm.verts)[start:]):
            row, column = (i % ((n + 1) * (m + 1))) // (n + 1), i % (n + 1)
            for loop in v.link_loops:
                loop[g.uv].uv = (u + abs(column / n * 2 - 1) * half, top + (low - top) * row / m)
        # The inside: a smaller sheet just ahead of the front one, and tufts of fur from the inner border.
        inset = [[spot((k / n * 2 - 1) * 0.70, 0.06 + i / m * 0.74, deep * 0.10) + ahead * 0.0016 for k in range(n + 1)] for i in range(m + 1)]
        g.grid(inset, inner, pull)
        for j, (a, t, long) in enumerate(((-0.72, 0.03, 0.56), (-0.52, 0.0, 0.50), (-0.30, 0.0, 0.40), (-0.05, 0.0, 0.30), (0.22, 0.0, 0.22), (0.48, 0.0, 0.17), (0.70, 0.02, 0.14))):
            line = [spot(a * (1 - i / 5 * 0.5) + 0.05 * i / 5, t + long * i / 5, deep * 0.25) + ahead * (0.005 + 0.007 * math.sin(i / 5 * math.pi)) for i in range(6)]
            g.tube(line, [0.0062 * size, 0.0072 * size, 0.0062 * size, 0.0046 * size, 0.0026 * size, 0.0003], tuft, pull, 6, 0.45)
        if hem:
            ring = [spot(k / n * 2 - 1, 0.15, deep * 0.10) + ahead * 0.002 for k in range(n + 1)] + [spot(1 - k / n * 2, 0.15, -deep) - ahead * 0.002 for k in range(n + 1)]
            g.tube(ring, 0.0058, hem, "Head", 8, 1.0, True)
        if tips:
            cap = [[spot(k / n * 2 - 1, 0.74 + i / 6 * 0.26, -deep * 1.02) - ahead * 0.0012 for k in range(n + 1)] for i in range(7)]
            g.grid(cap, tips, pull)
    # The bones turn where the ear meets the head, or it would swing off it.
    parent = g.rig.data.bones["dog_ear.L.001"].parent.name if "dog_ear.L.001" in g.rig.data.bones else "Head"
    for letter, (foot, half, end) in seats.items():
        add_chain(g.rig, [f"dog_ear.{letter}.001", f"dog_ear.{letter}.002"], [foot, half, end], parent)


def drop_tail(rig, hair, others):
    """Takes out the tail that came with the model: its hair, its bones and what else hung from them."""
    own = lambda n: n.startswith("Tail")
    delete(hair, lambda i, p: sum(w for n, w in weights(hair, i).items() if own(n)) > 0.3)
    for o in others:
        hips = o.vertex_groups.get("Hips") or o.vertex_groups.new(name="Hips")
        for v in o.data.vertices:
            w = sum(w for n, w in weights(o, v.index).items() if own(n))
            if w > 0:
                hips.add([v.index], w, "ADD")
    for o in [hair, *others]:
        for group in [x for x in o.vertex_groups if own(x.name)]:
            o.vertex_groups.remove(group)
    activate(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    for b in [b for b in rig.data.edit_bones if own(b.name)]:
        rig.data.edit_bones.remove(b)
    bpy.ops.object.mode_set(mode="OBJECT")


def curve(points, steps):
    """Smooth line through points (Catmull-Rom)."""
    points = [Vector(p) for p in points]
    points = [points[0] * 2 - points[1]] + points + [points[-1] * 2 - points[-2]]
    line = []
    for i in range(1, len(points) - 2):
        a, b, c, d = points[i - 1:i + 3]
        for k in range(steps):
            t = k / steps
            line.append(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return line + [points[-2]]


TAIL_BONES, TIP_BONES = 8, 3


def tail(g, on, tip="fff6ee", z=0.965, long=0.62, thick=0.050, white=0.70, ring="33272a", seed=7):
    """A tail of hair: a dock that comes out of the clothes, and long locks that part at the tip. `on`: what she wears.
    Bones Tail.001 to .008 run down the middle; TailL and TailR carry the locks of each side from half way on."""
    worn = g.surface(on)
    found = [worn.ray_cast(Vector((x, -1.5, z)), Vector((0, 1, 0)))[0] for x in (-0.026, -0.012, 0.004, 0.012, 0.026)]  # Some skirts have a slit there.
    skin = min((p for p in found if p), key=lambda p: p.y)
    steps, line, ways = 48, [Vector((0, skin.y + 0.030, z + 0.004))], []
    for i in range(steps + 1):
        t = i / steps
        e = math.radians(-10 - 72 * smooth(0.02, 0.50, t) + 26 * smooth(0.70, 1.0, t))
        ways.append(Vector((0, -math.cos(e), math.sin(e))))
        if i < steps:
            line.append(line[-1] + ways[-1] * long / steps)

    def at(t):
        if t >= 1:
            return line[-1] + ways[-1] * (t - 1) * long, ways[-1]
        k = min(steps - 1, int(t * steps))
        f = t * steps - k
        return line[k].lerp(line[k + 1], f), ways[k].lerp(ways[k + 1], f).normalized()

    names = [f"Tail.{i + 1:03d}" for i in range(TAIL_BONES)]
    add_chain(g.rig, names, [at(i / TAIL_BONES)[0] for i in range(TAIL_BONES + 1)], "Hips")
    split = 0.5
    for side, s in (("L", -1), ("R", 1)):
        marks = [at(split + (1 - split) * i / TIP_BONES)[0] + Vector((s * thick * 0.35, 0, 0)) for i in range(TIP_BONES + 1)]
        add_chain(g.rig, [f"Tail{side}.{i + 1:03d}" for i in range(TIP_BONES)], marks, names[int(split * TAIL_BONES) - 1])

    def share(chain, count, t):
        u = max(0.0, min(count - 1.0, t * count - 0.5))
        k = min(count - 2, int(u))
        return {f"{chain}.{k + 1:03d}": 1 - (u - k), f"{chain}.{k + 2:03d}": u - k}

    def pull(t, aside):
        mine = smooth(split, split + 0.25, t) * min(1.0, abs(aside) * 1.5)
        result = {n: w * (1 - mine) for n, w in share("Tail", TAIL_BONES, t).items()}
        for n, w in share("TailR" if aside > 0 else "TailL", TIP_BONES, (t - split) / (1 - split)).items():
            result[n] = w * mine
        return {n: w for n, w in result.items() if w > 0.004}

    def girth(t):
        return thick * (0.40 + 0.60 * smooth(0.0, 0.42, t)) * (1 - 0.72 * smooth(0.55, 1.0, t))

    deep, pale = g.slot("hair"), g.slot(tip)
    u, half, top, low = g.hair

    def lock(t0, t1, angle, wide, out, rows=11, sides=8, turn=0.0, flat=0.42, cut=0.0):
        """One lock lying on the tail at `angle` (0 on top, towards her right), from t0 to its point at t1."""
        rings = []
        for i in range(rows):
            s = i / (rows - 1)
            t = t0 + (t1 - t0) * s
            centre, way = at(t)
            up = Vector((1, 0, 0)).cross(way).normalized()
            up = up if up.z > 0 or up.y < 0 and up.z > -0.2 else -up
            a = angle + turn * s
            away = up * math.cos(a) + Vector((1, 0, 0)) * math.sin(a)
            over = way.cross(away).normalized()
            size = wide * (0.42 + 0.58 * smooth(0.0, 0.35, s)) * (max(0.0, 1 - s ** 2.6) ** 0.8) + 0.0002
            p = centre + away * girth(t) * out * (1 + 0.55 * s ** 3)
            ring = []
            for k in range(sides):
                b = k * math.tau / sides
                v = g.bm.verts.new(p + over * math.cos(b) * size + away * math.sin(b) * size * flat)
                for name, w in pull(t, math.sin(a)).items():
                    group = g.o.vertex_groups.get(name) or g.o.vertex_groups.new(name=name)
                    v[g.layer][group.index] = w
                ring.append(v)
            rings.append(ring)
        for i in range(rows - 1):
            t = t0 + (t1 - t0) * (i + 0.5) / (rows - 1)
            for k in range(sides):
                f = g.bm.faces.new([rings[i][k], rings[i][(k + 1) % sides], rings[i + 1][(k + 1) % sides], rings[i + 1][k]])
                f.smooth = True
                f.material_index = pale if t > white + cut else deep
                for loop, (r, c) in zip(f.loops, ((i, k), (i, k + 1), (i + 1, k + 1), (i + 1, k))):
                    down = min(1.0, t0 + (t1 - t0) * r / (rows - 1)) if g.fades else r / (rows - 1)
                    loop[g.uv].uv = (u + abs(c / sides * 2 - 1) * half, top + (low - top) * down)
        g.bm.faces.new(rings[0][::-1]).material_index = deep

    rng = random.Random(seed)
    lock(0.0, 0.93, 0.0, thick * 0.86, 0.0, 18, 14, 0.0, 0.92)
    for count, t0, t1, wide, out in ((7, 0.10, 1.04, 0.52, 0.62), (8, 0.06, 0.86, 0.50, 0.80), (7, 0.015, 0.62, 0.42, 0.86)):
        for j in range(count):
            angle = (j + (count % 2) * 0.5 + rng.uniform(-0.18, 0.18)) * math.tau / count
            lock(t0 + rng.uniform(0, 0.05), t1 + rng.uniform(-0.09, 0.05), angle, thick * wide * rng.uniform(0.85, 1.15), out, 12, 8, rng.uniform(-0.5, 0.5), 0.40, rng.uniform(-0.05, 0.05))
    # A hemmed opening in the clothes, so that it is seen to come out of them.
    hem = girth(0.0) * 1.12
    g.tube([Vector((math.sin(a) * hem, skin.y - 0.001, z + math.cos(a) * hem)) for a in [k * math.tau / 18 for k in range(18)]], 0.0055, ring, "Hips", 8, 1.0, True)


def gaze_bones(rig, face):
    """Each iris hangs from a bone of its own, at its middle and pointing out of the eye, so that she can look around."""
    me = face.data
    slot = [m.name for m in me.materials].index("iris")
    for letter, s in (("L", -1), ("R", 1)):
        faces = [p for p in me.polygons if p.material_index == slot and p.center.x * s > 0]
        mine = {v for p in faces for v in p.vertices}
        centre = sum((me.vertices[v].co for v in mine), Vector()) / len(mine)
        way = sum((p.normal * p.area for p in faces), Vector()).normalized()
        name = "Gaze." + letter
        add_chain(rig, [name], [centre, centre + (way if way.y > 0 else -way) * 0.02], "Head")
        for group in face.vertex_groups:
            group.remove(list(mine))
        (face.vertex_groups.get(name) or face.vertex_groups.new(name=name)).add(list(mine), 1.0, "REPLACE")


class Body:
    """Rays against the dressed body, so that garments follow it. `parts`: objects that count as body."""

    def __init__(self, parts, half=0.24):
        points, faces = [], []
        self.where, self.pull = [], []
        for o in parts:
            start = len(points)
            points += [v.co.copy() for v in o.data.vertices]
            faces += [[v + start for v in p.vertices] for p in o.data.polygons if all(abs(o.data.vertices[v].co.x) < half for v in p.vertices)]
            names = {g.index: g.name for g in o.vertex_groups}
            for v in o.data.vertices:
                self.where.append(v.co.copy())
                self.pull.append({names[g.group]: g.weight for g in v.groups if g.weight > 0.02})
        self.tree = BVHTree.FromPolygons(points, faces)
        self.near = KDTree(len(self.where))
        for i, p in enumerate(self.where):
            self.near.insert(p, i)
        self.near.balance()

    def out(self, z, angle, centre=0.0):
        """Distance from the axis to the surface at height z. Angle 0 is the front, positive to her right."""
        way = Vector((math.sin(angle), math.cos(angle), 0))
        hit = self.tree.ray_cast(Vector((0, centre, z)) + way * 0.6, -way, 0.6)[0]
        return (hit - Vector((0, centre, z))).length if hit else 0.05

    def hit(self, start, way):
        return self.tree.ray_cast(Vector(start), Vector(way), 1.0)[0]

    def ring(self, z, angles, centre=0.0):
        """The section at one height, bridged over dents such as the gap between the legs."""
        raw = [self.out(z, a, centre) for a in angles]
        points = [Vector((math.sin(a) * r, math.cos(a) * r)) for a, r in zip(angles, raw)]
        result = []
        for a, r in zip(angles, raw):
            way = Vector((math.sin(a), math.cos(a)))
            best = r
            for i in range(len(points)):
                for j in range(i + 1, len(points), 2):
                    p, q = points[i], points[j]
                    d = q - p
                    cross = way.x * d.y - way.y * d.x
                    if abs(cross) < 1e-9:
                        continue
                    t = (p.x * d.y - p.y * d.x) / cross
                    s = (p.x * way.y - p.y * way.x) / cross
                    if t > best and 0 <= s <= 1:
                        best = t
            result.append(best)
        return result

    def weigh(self, p, skirt=None):
        """The bones of the nearest body point. `skirt`: (top, length) loosens what hangs below from the legs."""
        pull = {}
        for co, i, d in self.near.find_n(p, 4):
            for name, w in self.pull[i].items():
                pull[name] = pull.get(name, 0) + w / (d + 0.01)
        if skirt:
            k = smooth(skirt[0], skirt[0] - skirt[1], p.z)
            side = smooth(-0.07, 0.07, p.x)
            pull = {"Hips": 1.0 - 0.62 * k, "UpperLeg_R": 0.62 * k * side, "UpperLeg_L": 0.62 * k * (1 - side)}
        best = sorted(pull.items(), key=lambda e: -e[1])[:4]
        total = sum(w for _, w in best)
        return {n: w / total for n, w in best if w / total > 0.01}


def wrap(g, body, code, levels, sweep=(-180, 180), thick=0.003, steps=48, skirt=None, pleat=0.0, waves=0, centre=0.0, falling=True):
    """A garment around the body. `levels`: (height, distance off the body), from the top down.
    `falling`: below the widest level so far it never narrows, as cloth that hangs."""
    closed = sweep[1] - sweep[0] >= 360
    angles = [math.radians(sweep[0] + (sweep[1] - sweep[0]) * k / steps) for k in range(steps if closed else steps + 1)]
    whole = [math.radians(k * 7.5) for k in range(48)]
    rows, least = [], [0.0] * len(angles)
    top, bottom = levels[0][0], levels[-1][0]
    for z, off in levels:
        ring = body.ring(z, whole, centre)
        row = []
        for k, a in enumerate(angles):
            at = math.degrees(a) % 360 / 7.5
            i = int(at) % 48
            r = ring[i] + (ring[(i + 1) % 48] - ring[i]) * (at - int(at)) + off
            if falling:
                r = max(r, least[k])
                least[k] = r
            down = (top - z) / max(1e-6, top - bottom)
            if pleat:
                r += pleat * down * math.cos(a * waves)
            row.append((math.sin(a) * r, centre + math.cos(a) * r, z))
        rows.append(row)
    g.grid(rows, code, (lambda p: body.weigh(p, skirt)), thick, closed)
    return rows


def strap(g, body, code, front, back, wide=0.03, off=0.005, thick=0.004, bone="Chest"):
    """A flat strap over each shoulder. `front`, `back`: (x, z) where it starts and ends; it goes over the top."""
    for s in (-1, 1):
        points = []
        for i in range(9):
            t = i / 8
            x, z = front[0] + (0.074 - front[0]) * t, front[1] + (1.325 - front[1]) * t
            p = body.hit((x * s, 0.5, z), (0, -1, 0))
            if p:
                points.append(p + Vector((0, off, 0)))
        for y in (0.045, 0.020, -0.010, -0.035):
            p = body.hit((0.076 * s, y, 1.6), (0, 0, -1))
            if p:
                points.append(p + Vector((0, 0, off)))
        for i in range(9):
            t = i / 8
            x, z = 0.074 + (back[0] - 0.074) * t, 1.315 + (back[1] - 1.315) * t
            p = body.hit((x * s, -0.5, z), (0, 1, 0))
            if p:
                points.append(p - Vector((0, off, 0)))
        # Lies tight: dents of the body are bridged.
        for _ in range(6):
            for i in range(1, len(points) - 1):
                mean = points[i] * 0.5 + (points[i - 1] + points[i + 1]) * 0.25
                away = points[i] - Vector((0.074 * s, 0.0, min(points[i].z, 1.24)))
                if (mean - points[i]).dot(away) > 0:
                    points[i] = mean
        rows = []
        for i, p in enumerate(points):
            along = (points[min(len(points) - 1, i + 1)] - points[max(0, i - 1)]).normalized()
            way = Vector((1, 0, 0)) - along * along.x
            rows.append([p - way.normalized() * wide / 2, p + way.normalized() * wide / 2])
        g.grid(rows, code, (lambda q: body.weigh(q)), thick)


def shade(objects, distance=0.07):
    """Darkens folds and what lies under clothes: ambient occlusion in the vertex colours."""
    def tree_of(parts):
        points, faces = [], []
        for o in parts:
            start = len(points)
            points += [v.co.copy() for v in o.data.vertices]
            faces += [[v + start for v in p.vertices] for p in o.data.polygons]
        return BVHTree.FromPolygons(points, faces)
    whole, bald = tree_of(objects), tree_of([o for o in objects if o.name != "Hair"])  # Hair moves: it leaves no marks on the clothes.
    rng = random.Random(3)
    rays = []
    while len(rays) < 28:
        v = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
        if 0.1 < v.length < 1:
            rays.append(v.normalized())
    for o in objects:
        while o.data.color_attributes:
            o.data.color_attributes.remove(o.data.color_attributes[0])
        layer = o.data.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        o.data.color_attributes.active_color = layer
        o.data.color_attributes.render_color_index = 0
        flat = o.name == "Face"
        tree = whole if o.name == "Hair" else bald
        for v in o.data.vertices:
            light = 1.0
            if not flat:
                hits = 0.0
                start = v.co + v.normal * 0.003
                for ray in rays:
                    way = ray if ray.dot(v.normal) > 0 else -ray
                    hit = tree.ray_cast(start, way, distance)
                    if hit[0]:
                        hits += 1 - hit[3] / distance
                light = 1.0 - 0.75 * hits / len(rays)
                if o.name == "Pants":
                    light = max(light, 0.86)  # One leg near the other would leave a stain between them.
            layer.data[v.index].color = (light, light, light, 1)


def export(role, rig, objects):
    total = 0
    for o in objects:
        o.parent = rig
        for m in list(o.modifiers):
            o.modifiers.remove(m)
        o.modifiers.new("Armature", "ARMATURE").object = rig
        for p in o.data.polygons:
            p.use_smooth = True if o.name in ("Face", "Skin", "Hair", "Shirt", "Pants", "Cloth") else p.use_smooth
        if o.data.shape_keys:
            for k in o.data.shape_keys.key_blocks:
                k.value = 0.0
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
    gaze_bones(rig, next(o for o in objects if o.name == "Face"))
    clothes = [v.co for o in objects if o.name not in ("Hair", "Face", "Skin") for v in o.data.vertices
               if abs(v.co.x) < 0.42 and not any("ail" in o.vertex_groups[g.group].name or "ear" in o.vertex_groups[g.group].name for g in v.groups if g.weight > 0.05)]
    outline = []
    for z in (1.0, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3):
        ring = [p for p in clothes if abs(p.z - z) < 0.045 and (abs(p.x) < 0.24 or z < 0.75)]
        back = [-p.y for p in ring if abs(p.x) < 0.07]
        outline.append([round(max(back), 3) if back else 0.0, round(max(abs(p.x) for p in ring), 3) if ring else 0.0])
    print("OUTLINE", role, outline)
    path = ROOT / role / "model.glb"
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True, export_image_format="NONE", export_animations=False,
                              export_morph_normal=False, export_apply=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    print("SAVED %s: %d triangles, %d KB" % (role, total, path.stat().st_size // 1024))
