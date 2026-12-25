"""Builds assets/characters/<role>/model.glb for the crew.

blender -b --factory-startup --python tools/blender/build_crew.py -- <folder with the unpacked sources> [role ...]

Sources, one folder each: akane/ (minto_akayama, CC0), ameko/ and hiyori/ (HENGE, CC0), shapell/ (CC0) and sick/ (no licence
came with it: only the role "assembler" uses it). Six girls share Akane's body and wear clothes made here; the others keep theirs.
Every face is bent to the same measures (crew_kit.fit_face) and every iris shows the picture painted by paint_eyes.py.
"""
import sys, math, pathlib
sys.dont_write_bytecode = True
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import bpy, bmesh
import numpy as np
from mathutils import Matrix, Vector
from crew_kit import *

ARGS = sys.argv[sys.argv.index("--") + 1:]
SRC = pathlib.Path(ARGS[0])
TURN = Matrix.Rotation(math.pi, 4, "Z")
HAIR_BONES = ("hair_back_root", "back.001", "back.002", "back.003")
LASH = {"engineer": "5a1a16", "electrician": "7a3d12", "cleaner": "4a2450", "curator": "5e1f3c", "network": "3d1a4a", "assembler": "5a1a3a", "support": "8a3a5c"}

AKANE_SHAPES = {
    "open": [("A", 1)], "oh": [("O", 1)], "ee": [("I", 1)], "blink": [("EYE_close", 1)], "wink": [("EYE_close.L", 1), ("EYE_smile.L", 0.0)],
    "smile_eye": [("EYE_smile", 1)], "smile": [("smile", 1)], "grin": [("ワ", 1)], "cat": [("ω_normal", 1)], "frown": [("∧_normal", 1)],
    "angry": [("EYE_Angry", 0.8), ("eyebrows_anger", 1)], "sad": [("eyebrows_Sorrow", 1)], "wide": [("EYE_surprised", 0.7), ("eyebrows_top", 0.8)],
    "narrow": [("EYE_Narrow", 0.8)], "pout": [("∧_normal", 0.7), ("eyebrows_anger", 0.4)], "brow_up": [("eyebrows_top", 1)], "blush": [("HEAD_Blushing", 1)],
}
SICK_SHAPES = {
    "open": [("あ", 1)], "oh": [("お", 1)], "ee": [("い", 1)], "blink": [("Eye_Blink_L", 1), ("Eye_Blink_R", 1)], "wink": [("Eye_Blink_L", 1)],
    "smile_eye": [("Eye_Smail_L", 1), ("Eye_Smail_R", 1)], "smile": [("Mouth_Smail_L", 1), ("Mouth_Smail_R", 1)], "grin": [("Mouth_WA", 1)], "cat": [("Mouth_ω", 1)],
    "frown": [("Mouth_∧", 1)], "angry": [("怒り", 1), ("Eye_Angry_L", 0.7), ("Eye_Angry_R", 0.7)], "sad": [("困る", 1)], "wide": [("Eye_Surprised_L", 0.7), ("Eye_Surprised_R", 0.7), ("browInnerUp", 0.6)],
    "narrow": [("Eye_Zitome_L", 0.8), ("Eye_Zitome_R", 0.8)], "pout": [("Mouth_Mu", 1)], "brow_up": [("browInnerUp", 1)], "blush": [],
}
HENGE_SHAPES = {
    "open": [("vrc.v_aa", 1)], "oh": [("vrc.v_oh", 1)], "ee": [("vrc.v_ih", 1)], "blink": [("blend_face_eye_blink", 1)], "wink": [("eyeBlinkLeft", 1)],
    "smile_eye": [("blend_face_eye_joy", 1)], "smile": [("blend_face_mouth_joy", 1)], "grin": [("blend_face_mouth_aa", 1)], "cat": [("blend_face_mouth_niko", 1)],
    "frown": [("blend_face_mouth_sorrow", 1)], "angry": [("blend_face_eye_angry", 1)], "sad": [("blend_face_eye_sorrow", 1)], "wide": [("blend_face_eye_surprised", 0.8)],
    "narrow": [("blend_face_eye_zito", 0.8)], "pout": [("blend_face_mouth_mu", 1)], "brow_up": [("browInnerUp", 1)], "blush": [],
}
SHAPELL_SHAPES = {
    "open": [("A", 1)], "oh": [("O", 1)], "ee": [("I", 1)], "blink": [("Eye_toji", 1)], "wink": [("eye_toji_l", 1)], "smile_eye": [("Eye_nico", 1)],
    "smile": [("Mouth_Middle", 0.0)], "grin": [("Mouth_ワ", 1)], "cat": [("Mouth_△", 1)], "frown": [("Mouth_△", 0.6)], "angry": [("EyeBrow_down", 1), ("Eye_jito", 0.4)],
    "sad": [("Eye_jito", 0.3)], "wide": [("Eye_toji", -0.18)], "narrow": [("Eye_jito", 0.8)], "pout": [("U", 0.5)], "brow_up": [("EyeBrow_down", -0.7)], "blush": [],
}


def shapes_in(o, table):
    """Leaves out what a model does not have, and says so."""
    have = o.data.shape_keys.key_blocks
    result = {}
    for new, recipe in table.items():
        missing = [old for old, _ in recipe if old not in have]
        if missing:
            print("NO SHAPE", o.name, new, missing)
        result[new] = [(old, w) for old, w in recipe if old in have and w]
    return result


def join(objects, name):
    activate(objects[0])
    for o in objects:
        o.select_set(True)
    bpy.ops.object.join()
    objects[0].name = objects[0].data.name = name
    return objects[0]


def heads_of(rig):
    tops = [rig.data.bones[n] for n in ("Head", "Face", "Hair_Root", "Ear_Root") if n in rig.data.bones]  # HENGE's hang from the neck.
    return {b.name for t in tops for b in [t] + list(t.children_recursive)}


# --- The shared body ----------------------------------------------------------------------------------------------

def akane_body(role):
    """Loads Akane and returns (rig, face, skin, hair pieces, jacket, arm covers, leg covers)."""
    rig = reset(SRC / "akane/PC_akane.fbx")
    wanted = {"Body": "Face", "SiroinoSotai_PC": "Skin", "C_jacket": "Cloth", "C_armcover": "Sleeves", "C_sandal": "Clogs",
              "Hair_front": "HairFront", "Hair_side": "HairSide", "Hair_back": "HairBack", "Hair_ahoge": "HairAhoge", "dog_ear": "DogEar", "C_hairpin": "Clips"}
    for o in list(bpy.data.objects):
        if o.type == "MESH" and o.name not in wanted:
            bpy.data.objects.remove(o)
    for o in meshes():
        o.name = o.data.name = wanted[o.name]
    part = {o.name: o for o in meshes()}
    face = part["Face"]
    keep_shapes(face, shapes_in(face, AKANE_SHAPES))
    for name, o in part.items():
        if name != "Face" and o.data.shape_keys:
            o.shape_key_clear()
    settle(rig, TURN)
    # Akane sets the measure: her eyes end up exactly at the shared height.
    split_iris(face, [(0.33, 0.70, 0.67, 0.99)], [(0.0, 0.62, 1.0, 1.0), (0.05, 0.44, 0.27, 0.553)])
    now = measure(face)
    scale = EYE_Z / now["eye"].z
    for o in meshes() + [rig]:
        if o.type == "MESH" and o.data.shape_keys:
            o.data.transform(Matrix.Scale(scale, 4), shape_keys=True)
        else:
            o.data.transform(Matrix.Scale(scale, 4))
    return rig, part


def tailor(skin, name, code, test, loose, rounds=3, cuts=()):
    """Cloth cut from the body itself: the part that passes `test`, smoothed and `loose(p)` metres off the skin.
    `cuts`: ("x" or "z", metres) lines along which the cloth ends cleanly."""
    o = copy(skin, name)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for axis, at in cuts:
        for s in ((-1, 1) if axis == "x" else (1,)):
            way = Vector((s, 0, 0)) if axis == "x" else Vector((0, 0, 1))
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=way * at, plane_no=way, dist=1e-5)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not test(f.calc_center_median())], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0004)
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * loose(v.co)
    inner = [v for v in bm.verts if not v.is_boundary]
    for _ in range(rounds):
        bmesh.ops.smooth_vert(bm, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    bm.free()
    o.data.materials.clear()
    o.data.materials.append(plain(code if code in ("skin", "cloth") else "gear_" + code, None if code in ("skin", "cloth") else code))
    for p in o.data.polygons:
        p.use_smooth = True
        p.material_index = 0
    return o


def section(o, z, s):
    """The points where the plane at height `z` cuts the edges of `o` on one side."""
    v = o.data.vertices
    points = []
    for e in o.data.edges:
        a, b = v[e.vertices[0]].co, v[e.vertices[1]].co
        if a.x * s > 0 and abs(a.x) < 0.3 and (a.z - z) * (b.z - z) <= 0 and a.z != b.z:
            points.append(a.lerp(b, (z - a.z) / (b.z - a.z)))
    return points


def boots(g, body_legs, skin, code, sole, top=0.24, laces=None, cuff=None):
    """Boots built around the feet: a rounded shoe on a sole, and a shaft that follows the leg up to `top`."""
    for s in (-1, 1):
        letter = "R" if s > 0 else "L"
        foot = [v.co for v in skin.data.vertices if v.co.x * s > 0 and v.co.z < 0.09]
        x0, x1 = min(p.x for p in foot) - 0.006, max(p.x for p in foot) + 0.006
        y0, y1 = min(p.y for p in foot) - 0.008, max(p.y for p in foot) + 0.008
        cx = (x0 + x1) / 2

        def leg(z):
            ring = section(skin, z, s)
            c = Vector(((min(p.x for p in ring) + max(p.x for p in ring)) / 2, (min(p.y for p in ring) + max(p.y for p in ring)) / 2, z))
            return c, (max(p.x for p in ring) - min(p.x for p in ring)) / 2, (max(p.y for p in ring) - min(p.y for p in ring)) / 2
        ankle, ax, ay = leg(0.135)
        steps = 32

        def shoe(z, more=0.0):
            # t: 0 at the sole, 1 at the ankle. The toe box is a quarter of an ellipse.
            t = max(0.0, min(1.0, (z - 0.030) / 0.100))
            round_toe = math.sqrt(max(0.0, 1 - t ** 2.2))
            front = (ankle.y + ay + 0.012) + (y1 - ankle.y - ay - 0.012) * round_toe
            heel = y0 + (ankle.y - ay - 0.012 - y0) * smooth(0.2, 1.0, t)
            wide = (x1 - x0) / 2 + (ax + 0.013 - (x1 - x0) / 2) * smooth(0.1, 1.0, t)
            mx = cx + (ankle.x - cx) * t
            my, half = (front + heel) / 2, (front - heel) / 2
            ring = []
            for k in range(steps):
                a = k * math.tau / steps
                c, d = math.cos(a), math.sin(a)
                narrow = 1.0 - 0.16 * max(0.0, -d) - 0.10 * max(0.0, d) ** 3
                ring.append((mx + math.copysign(abs(c) ** 0.84, c) * (wide + more) * narrow, my + math.copysign(abs(d) ** 0.88, d) * (half + more), z))
            return ring
        rows = [shoe(z) for z in (0.028, 0.040, 0.055, 0.070, 0.084, 0.097, 0.108, 0.118, 0.126)]
        z = 0.145
        while z <= top + 1e-6:
            c, rx, ry = leg(z)
            grow = 0.013 + 0.008 * smooth(0.14, top, z)
            rows.append([(c.x + math.cos(k * math.tau / steps) * (rx + grow), c.y + math.sin(k * math.tau / steps) * (ry + grow), z) for k in range(steps)])
            z += 0.016

        def pull(p):
            if p.z > 0.115:
                k = smooth(0.115, 0.150, p.z)
                return {"Foot_" + letter: 1 - k, "LowerLeg_" + letter: k} if 0 < k < 1 else {("LowerLeg_" if k else "Foot_") + letter: 1.0}
            k = smooth(ankle.y + (y1 - ankle.y) * 0.45, ankle.y + (y1 - ankle.y) * 0.75, p.y)
            return {"Foot_" + letter: 1 - k, "Toe_" + letter: k} if 0 < k < 1 else {("Toe_" if k else "Foot_") + letter: 1.0}
        g.grid(rows, code, pull, 0.0, True)
        edge = [shoe(0.030, 0.005), shoe(0.031, 0.006), [(p[0], p[1], 0.006) for p in shoe(0.03, 0.006)], [(p[0], p[1], 0.0) for p in shoe(0.03, 0.002)], [(cx, (y0 + y1) / 2, 0.0)] * steps]
        g.grid(edge, sole, pull, 0.0, True)
        g.grid([[(p[0], p[1], 0.032) for p in shoe(0.03, 0.005)], shoe(0.036, 0.0015)], sole, pull, 0.0, True)
        last = rows[-1]
        if cuff:
            g.tube([Vector(p) for p in last], 0.0075, cuff, "LowerLeg_" + letter, 8, 1.0, True)
        if laces:
            tree = BVHTree.FromPolygons([Vector(p) for row in rows for p in row], [(i * steps + k, i * steps + (k + 1) % steps, (i + 1) * steps + (k + 1) % steps, (i + 1) * steps + k) for i in range(len(rows) - 1) for k in range(steps)])
            for k in range(5):
                h = 0.088 + k * 0.024
                row = []
                for i in range(7):
                    hit = tree.ray_cast(Vector((ankle.x + (i / 6 - 0.5) * 0.050, 0.5, h + abs(i / 6 - 0.5) * 0.010)), Vector((0, -1, 0)))[0]
                    if hit:
                        row.append(hit + Vector((0, 0.0018, 0.001)))
                if len(row) > 3:
                    g.tube(row, 0.0030, laces, pull, 6)


def ring_on(o, bone, at, width, code, g, off=0.004, thick=0.003, axis="x"):
    """A band around a limb of `o`: at |x| = `at` on an arm or at z = `at` on a leg."""
    tree = BVHTree.FromPolygons([v.co for v in o.data.vertices], [p.vertices[:] for p in o.data.polygons])
    for s in (-1, 1):
        rows = []
        near = [v.co for v in o.data.vertices if v.co.x * s > 0 and abs((abs(v.co.x) if axis == "x" else v.co.z) - at) < 0.02]
        if not near:
            continue
        c = sum(near, Vector()) / len(near)
        for w in (-0.5, 0.5):
            row = []
            for k in range(24):
                t = k * math.tau / 24
                way = Vector((0, math.cos(t), math.sin(t))) if axis == "x" else Vector((math.cos(t), math.sin(t), 0))
                centre = Vector(((at + w * width) * s, c.y, c.z)) if axis == "x" else Vector((c.x, c.y, at + w * width))
                hits, start = 0.0, centre + way * 0.2
                hit = tree.ray_cast(start, -way, 0.2)[0]
                row.append(centre + way * ((hit - centre).length + off if hit else 0.05))
            rows.append(row)
        g.grid(rows, code, f"{bone}_{'R' if s > 0 else 'L'}", thick, True)


def bow(g, at, size, code, bone, tails=0.0, facing=1):
    x, y, z = at
    for s in (-1, 1):
        rows = []
        for i in range(7):
            t = i / 6
            half = size * (0.10 + 0.42 * math.sin(min(1.0, t * 1.12) * math.pi * 0.62))
            rows.append([(x + s * size * t, y + facing * size * 0.24 * math.sin(k / 8 * math.tau) * math.sin(t * math.pi) + facing * 0.004, z + half * (math.cos(k / 8 * math.tau)) - size * 0.10 * t) for k in range(8)])
        g.grid(rows, code, bone, 0.0, True)
        if tails:
            g.tube(curve([(x, y, z), (x + s * size * 0.35, y + facing * 0.012, z - tails * 0.5), (x + s * size * 0.5, y + facing * 0.008, z - tails)], 4), [size * 0.10] + [size * 0.20] * 7 + [size * 0.24], code, bone, 6, 0.16)
    g.ball((size * 0.17, size * 0.14, size * 0.17), (x, y + facing * size * 0.05, z), code, bone, None, 12)


def bundle(g, way, radii, bone, strands=9, spread=0.62):
    """A thick lock made of thinner ones that end at different lengths."""
    line = curve(way, 5)
    n = len(line) - 1
    width = [radii[min(int(i / n * (len(radii) - 1)), len(radii) - 2)] * (1 - (i / n * (len(radii) - 1)) % 1) + radii[min(int(i / n * (len(radii) - 1)) + 1, len(radii) - 1)] * ((i / n * (len(radii) - 1)) % 1) if i < n else radii[-1] for i in range(n + 1)]
    for k in range(strands):
        turn = k * math.tau / (strands - 1) if k else 0.0
        off = spread if k else 0.0
        end = round(n * (1.0 if k == 0 else 0.80 + 0.19 * math.sin(k * 2.4)))
        points, sizes = [], []
        for i in range(end + 1):
            along = (line[min(n, i + 1)] - line[max(0, i - 1)]).normalized()
            side = along.cross(Vector((0, 1, 0.001))).normalized()
            other = along.cross(side)
            twist = turn + 0.5 * i / n
            t = i / end
            points.append(line[i] + (side * math.cos(twist) + other * math.sin(twist)) * width[i] * off)
            sizes.append(max(0.0006, width[i] * 0.52 * (1 - smooth(0.55, 1.0, t) * 0.97)))
        g.tube(points, sizes, "hair", bone, 8, 0.8)


def by_height(names, tops):
    def pick(p):
        for i, z in enumerate(tops):
            if p.z > z:
                if i == 0:
                    return {names[0]: 1.0}
                t = max(0.0, min(1.0, (tops[i - 1] - p.z) / (tops[i - 1] - z)))
                return {names[i - 1]: 1.0 - t, names[i]: t}
        return {names[-1]: 1.0}
    return pick


# --- Hair cuts, as moves of Akane's hair --------------------------------------------------------------------------

def short(p):
    if p.z < 1.50 and p.y < 0.07:
        depth = 1.50 - p.z
        p.z = 1.50 - depth * 0.42
        p.x *= 1.0 + depth * 0.35
    return p


def long(p):
    if p.z < 1.52 and p.y < 0.03:
        depth = 1.52 - p.z
        p.z = 1.52 - depth * 2.3
        p.y -= 0.05 * min(1.0, depth / 0.1)
        p.x *= 1.0 - min(0.18, depth * 0.8)
    return p


def tied(p):
    if p.z < 1.52 and p.y < 0.04:
        depth = 1.52 - p.z
        p.z = 1.52 - depth * 0.25
        p.x *= 1.0 - min(0.12, depth)
        p.y *= 0.92
    return p


CUTS = {"engineer": None, "electrician": short, "cleaner": tied, "curator": long, "network": tied}


def hair_of(role, part):
    pieces = [part[n] for n in ("HairFront", "HairSide", "HairBack")]
    if role in ("electrician", "cleaner"):  # It would come out through the hat.
        bpy.data.objects.remove(part.pop("HairAhoge"))
    else:
        pieces.append(part["HairAhoge"])
    if role == "engineer":
        pieces.append(part.pop("DogEar"))
    else:
        bpy.data.objects.remove(part.pop("DogEar"))
    hair = join(pieces, "Hair")
    if role in ("electrician", "cleaner", "assembler"):
        for v in hair.data.vertices:
            v.co.x = -v.co.x
        hair.data.flip_normals()
        for a, b in ((".L", ".tmp"), (".R", ".L"), (".tmp", ".R")):
            for g in hair.vertex_groups:
                if a in g.name:
                    g.name = g.name.replace(a, b)
    move = CUTS.get(role)
    if move:
        for v in hair.data.vertices:
            v.co = move(v.co.copy())
    hair.data.materials.clear()
    hair.data.materials.append(plain("hair"))
    for p in hair.data.polygons:
        p.material_index = 0
    return hair


def only_slots(face, slots):
    """The face mesh carries a scalp with the hair's material: names follow what each slot shows."""
    for i, m in enumerate(face.data.materials):
        if m.name != "iris":
            face.data.materials[i] = plain(slots[i])


# --- The six who share a body ----------------------------------------------------------------------------------------

LOOKS = {  # shirt, trousers or skirt, trim, boots, sole
    "engineer": ("33272a", "4a505a", "d8352a", "6b4426", "2a2320"),
    "electrician": ("2f4668", "f08a1c", "eef1d8", "5a4a3c", "f2c230"),
    "cleaner": ("d9f2ea", "5fae9f", "ffffff", "ffffff", "7fc4b0"),
    "curator": ("2f3a5c", "3a3f58", "c9a24a", "3a2c2c", "221c1e"),
    "network": ("1d2030", "2b2e44", "2fe0d0", "e8ecf5", "2fe0d0"),
    "assembler": ("6e5a86", "6e5a86", "ffb84d", "3b3340", "ffb84d"),
}


TAILS = {  # tip, height, length, thickness, where the tip's colour begins, the hem around it
    "engineer": ("e9d2bd", 0.965, 0.60, 0.056, 0.70, "d8352a"), "electrician": ("fff3d8", 0.965, 0.52, 0.062, 0.64, "eef1d8"),
    "cleaner": ("e6f7ff", 0.955, 0.66, 0.046, 0.74, "ffffff"), "curator": ("ffffff", 0.955, 0.72, 0.054, 0.72, "c9a24a"),
    "network": ("2fe0d0", 0.965, 0.66, 0.046, 0.72, "2fe0d0"), "assembler": ("2c2430", 0.965, 0.62, 0.044, 0.74, "ffb84d"),
    "courier": ("ffe3cf", 0.975, 0.58, 0.056, 0.68, "2b2b2e"), "cooler": ("hair", 0.955, 0.70, 0.056, 9.0, "2b3a4a"),
    "support": ("hair", 0.925, 0.70, 0.058, 9.0, "35c2b4"),
}


def build_shared(role):
    rig, part = akane_body(role)
    face, skin = part["Face"], part["Skin"]
    shirt_c, legs_c, trim, boot_c, sole_c = LOOKS[role]
    heads = heads_of(rig)
    if role == "assembler":
        face, hair = sick_head(rig, part)
    else:
        only_slots(face, ["face", "hair", "face"])
        hair = hair_of(role, part)
        lash_spikes(face, [(0.0, 0.38, 0.30, 0.48), (0.70, 0.38, 1.0, 0.48)], LASH[role], 7, 1.0 if role != "engineer" else 1.1)
    skin.data.materials.clear()
    skin.data.materials.append(plain("skin"))
    for p in skin.data.polygons:
        p.material_index = 0
    g = Maker("Gear", rig)
    keep = [face, skin, hair]

    # Under everything: a shirt with sleeves, trousers or tights, boots.
    sleeve = {"cleaner": 0.30, "engineer": 0.20, "network": 0.20}.get(role, 0.55)
    arm = lambda p: smooth(0.16, 0.24, abs(p.x))
    shirt = tailor(skin, "Shirt", shirt_c, lambda p: 0.90 < p.z < 1.378 and abs(p.x) < sleeve, lambda p: 0.0085 + arm(p) * (0.013 if role != "cleaner" else 0.030 * math.sin(max(0.0, min(1.0, (abs(p.x) - 0.15) / 0.16)) * math.pi)), 5,
                   [("x", sleeve), ("z", 0.90), ("z", 1.378)])
    keep.append(shirt)
    skirted = role in ("cleaner", "curator")
    hem = 0.10 if skirted else 0.185
    legs = tailor(skin, "Pants", {"cleaner": "f4f1ee", "curator": "2b2a38"}.get(role, legs_c), lambda p: hem < p.z < 1.02 and abs(p.x) < 0.26,
                  lambda p: 0.004 if skirted else 0.016 + 0.017 * smooth(0.88, 0.45, p.z) + 0.010 * smooth(0.36, 0.20, p.z), 5, [("z", hem), ("z", 1.02)])
    keep.append(legs)
    boots(g, legs, skin, boot_c, sole_c, {"cleaner": 0.30, "curator": 0.27}.get(role, 0.225), {"engineer": "e9d2a8", "assembler": trim, "electrician": "e9d2a8", "cleaner": "8fd0c2", "network": trim}.get(role, "c9a24a"), {"cleaner": "8fd0c2", "curator": "5a4444"}.get(role))
    if not skirted:
        hems(g, legs, hem, {"engineer": "3a3f48", "electrician": "d8730f", "network": "1d2030", "assembler": "4a3f55"}[role])
    if role in ("engineer", "network"):
        jacket = part["Cloth"]
        hanging = {v.index for v in jacket.data.vertices if sum(w for n, w in weights(jacket, v.index).items() if "fittings" in n or "Name_tag" in n) > 0.3}
        delete(jacket, lambda i, p: i in hanging or p.z < 0.80)
        # Shorter, so that it reads as a jacket and frees the legs.
        for v in jacket.data.vertices:
            if v.co.z < 1.10:
                v.co.z = 1.10 - (1.10 - v.co.z) * 0.70
        sleeves = part["Sleeves"]
        cloth = join([jacket, sleeves], "Cloth")
        cloth.data.materials.clear()
        cloth.data.materials.append(plain("cloth"))
        for p in cloth.data.polygons:
            p.material_index = 0
        keep.append(cloth)
    gloves = {"electrician": "e8782a", "cleaner": "8fd0c2", "assembler": "4a3f55"}.get(role)
    if gloves:
        glove = tailor(skin, "Gloves", gloves, lambda p: abs(p.x) > (0.50 if role != "cleaner" else 0.44), lambda p: 0.0028 + 0.012 * smooth(0.56, 0.50, abs(p.x)), 0, [("x", 0.50 if role != "cleaner" else 0.44)])
        keep.append(glove)
        delete(skin, lambda i, p: abs(p.x) > 0.525)
    body = Body([shirt, legs] + ([part["Cloth"]] if role in ("engineer", "network") else []))
    globals()["dress_" + role](g, body, {"shirt": shirt, "legs": legs, "rig": rig, "hair": hair, "skin": skin, "trim": trim})
    tail(g, [o for o in keep if o not in (face, hair, skin)] + EXTRA, *TAILS[role])

    if role in ("engineer", "network"):
        delete(shirt, lambda i, p: abs(p.x) > 0.115)
    # Skin that is covered goes: it would show through.
    delete(skin, lambda i, p: 0.10 < p.z < 0.985 and abs(p.x) < 0.3)
    delete(skin, lambda i, p: p.z < 0.12)
    delete(skin, lambda i, p: 0.95 < p.z < 1.366 and abs(p.x) < min(0.52, sleeve - 0.02))
    if role in ("engineer", "network"):
        delete(skin, lambda i, p: 0.16 < abs(p.x) < 0.50)
    keep += EXTRA + [g.done()]
    used = set(keep)
    for o in meshes():
        if o not in used:
            bpy.data.objects.remove(o)
    report(role, face)
    shade(keep)
    export(role, rig, keep)


def hems(g, legs, z, code):
    """A turned-up hem where each trouser leg ends."""
    for s in (-1, 1):
        ring = section(legs, z + 0.012, s)
        c = sum(ring, Vector()) / len(ring)
        ring.sort(key=lambda p: math.atan2(p.y - c.y, p.x - c.x))
        ring = [ring[i] for i in range(0, len(ring), max(1, len(ring) // 28))]
        bone = "LowerLeg_" + ("R" if s > 0 else "L")
        g.grid([[c + Vector(((p.x - c.x) * k, (p.y - c.y) * k, z + h - c.z)) for p in ring] for k, h in ((0.80, 0.002), (0.98, -0.003), (1.05, 0.004), (1.05, 0.030), (1.0, 0.033))], code, bone, 0.0, True)


def collar(g, body, code, tall=0.032, fold=0.0, off=0.0):
    """A standing collar around the neck, from the shoulders up. `fold`: how far it turns down again."""
    levels = [(1.360, 0.078, 0.052, -0.001), (1.371, 0.058, 0.046, 0.001), (1.380, 0.046, 0.043, 0.003), (1.380 + tall, 0.039, 0.041, 0.006)]
    if fold:
        levels += [(1.381 + tall, 0.043, 0.045, 0.006), (1.380 + tall - fold * 0.5, 0.056, 0.054, 0.004), (1.380 + tall - fold, 0.070, 0.063, 0.002)]
    rows = [[(math.sin(k * math.tau / 40) * (rx + off), y + math.cos(k * math.tau / 40) * (ry + off), z) for k in range(40)] for z, rx, ry, y in levels]
    g.grid(rows, code, (lambda p: {"Neck": smooth(1.372, 1.400, p.z), "Chest": 1 - smooth(1.372, 1.400, p.z)} if 1.372 < p.z < 1.400 else {"Neck" if p.z >= 1.4 else "Chest": 1.0}), 0.002, True)


def pocket(g, body, code, angle, z, wide, tall, off=0.006, flap=None):
    a = angle
    wrap(g, body, code, [(z, off), (z - tall * 0.5, off + 0.003), (z - tall, off)], (a - wide, a + wide), 0.004, 12, falling=False)
    if flap:
        wrap(g, body, flap, [(z + 0.006, off + 0.004), (z - tall * 0.30, off + 0.006)], (a - wide * 1.08, a + wide * 1.08), 0.003, 12, falling=False)


def leg_patch(g, legs, code, z0, z1, off, wide, side=0.0, thick=0.006, bone="LowerLeg"):
    """A patch on each trouser leg, turned `side` radians outwards from the front."""
    tree = BVHTree.FromPolygons([v.co for v in legs.data.vertices], [p.vertices[:] for p in legs.data.polygons])
    for s in (-1, 1):
        near = [v.co for v in legs.data.vertices if v.co.x * s > 0.01 and z1 < v.co.z < z0]
        cx, cy = sum(p.x for p in near) / len(near), sum(p.y for p in near) / len(near)
        rows = []
        for i in range(5):
            z = z0 + (z1 - z0) * i / 4
            row = []
            for k in range(7):
                a = (side + (k / 6 - 0.5) * wide) * s
                way = Vector((math.sin(a), math.cos(a), 0))
                c = Vector((cx, cy, z))
                hit = tree.ray_cast(c + way * 0.25, -way, 0.25)[0]
                bulge = off * (1.0 if 0 < i < 4 and 0 < k < 6 else 0.45)
                row.append(c + way * ((hit - c).length + bulge if hit else 0.07))
            rows.append(row)
        g.grid(rows, code, f"{bone}_{'R' if s > 0 else 'L'}", thick)


def belt(g, body, code, z, buckle, wide=0.036, off=0.007):
    wrap(g, body, code, [(z + wide / 2, off), (z - wide / 2, off)], thick=0.004, steps=48, falling=False)
    r = body.out(z, 0.0) + off + 0.004
    g.box((0.052, 0.010, wide + 0.012), (0, r, z), buckle, "Hips", bevel=0.004)
    g.box((0.028, 0.012, wide - 0.010), (0, r + 0.001, z), code, "Hips", bevel=0.002)


def dress_engineer(g, body, on):
    rig = on["rig"]
    collar(g, body, "33272a", 0.030)
    belt(g, body, "6b4426", 0.955, "d9b24a", 0.04, 0.016)
    for s in (-1, 1):
        a = 74 * s
        way = Vector((math.sin(math.radians(a)), math.cos(math.radians(a)), 0))
        c = way * (body.out(0.94, math.radians(a)) + 0.040)
        turn = (0, 0, -math.radians(a))
        g.box((0.098, 0.052, 0.125), (c.x, c.y, 0.885), "8a5c36", "Hips", turn, 0.012)
        g.box((0.104, 0.058, 0.040), (c.x, c.y, 0.940), "6b4426", "Hips", turn, 0.010)
        g.box((0.016, 0.062, 0.018), (c.x + way.x * 0.002, c.y + way.y * 0.002, 0.925), "d9b24a", "Hips", turn, 0.003)
    c = Vector((math.sin(0.95), math.cos(0.95), 0)) * (body.out(0.94, 0.95) + 0.030)
    for k, (code, tall) in enumerate((("d8352a", 0.085), ("f2c230", 0.070))):
        g.rod((c.x + 0.020 * k, c.y - 0.020 * k, 0.945), (c.x + 0.020 * k, c.y - 0.020 * k, 0.955 + tall), 0.010, 0.012, code, "Hips")
    leg_patch(g, on["legs"], "3a3f48", 0.555, 0.425, 0.012, 1.5, 0.0)
    leg_patch(g, on["legs"], "565d69", 0.775, 0.645, 0.013, 1.1, 1.45, bone="UpperLeg")
    leg_patch(g, on["legs"], "3a3f48", 0.780, 0.742, 0.020, 1.2, 1.45, bone="UpperLeg")
    # Goggles pushed up on the head, between the ears.
    line = [(math.sin(t) * 0.128, 0.012 + math.cos(t) * 0.118, 1.602 + 0.012 * math.cos(t)) for t in [math.radians(k) for k in range(-170, 171, 10)]]
    g.tube(line, 0.0085, "33272a", "Head", 8, 1.0, True)
    for s in (-1, 1):
        a = Vector((0.041 * s, 0.108, 1.622))
        ahead = Vector((0.22 * s, 0.86, 0.42)).normalized()
        g.rod(a, a + ahead * 0.036, 0.037, 0.034, "3b3f46", "Head", 24)
        g.rod(a + ahead * 0.034, a + ahead * 0.040, 0.0375, 0.0375, "d9b24a", "Head", 24)
        g.rod(a + ahead * 0.037, a + ahead * 0.0425, 0.029, 0.028, "ff9a3c", "Head", 24)
        g.box((0.010, 0.002, 0.026), a + ahead * 0.043 + Vector((-0.009, 0, 0.006)), "ffe2b8", "Head", (-0.45, 0.6, 0))
    g.box((0.026, 0.008, 0.008), (0, 0.140, 1.636), "3b3f46", "Head", (-0.4, 0, 0), 0.003)


def dress_electrician(g, body, on):
    rig, legs = on["rig"], on["legs"]
    collar(g, body, "2f4668", 0.022, 0.026)
    # Dungarees: a bib, a back panel and straps with buckles.
    orange, dark = "f08a1c", "d8730f"
    wrap(g, body, orange, [(1.215, 0.006), (1.16, 0.007), (1.08, 0.009), (1.0, 0.012)], (-46, 46), 0.005, 18)
    wrap(g, body, dark, [(1.218, 0.009), (1.196, 0.010)], (-47, 47), 0.004, 18, falling=False)
    pocket(g, body, dark, 0, 1.155, 19, 0.085, 0.018, orange)
    wrap(g, body, orange, [(1.14, 0.006), (1.06, 0.009), (0.98, 0.012)], (128, 232), 0.005, 18)
    strap(g, body, orange, (0.068, 1.200), (0.045, 1.130), 0.034, 0.013)
    for s in (-1, 1):
        p = body.hit((0.068 * s, 0.5, 1.196), (0, -1, 0))
        g.box((0.040, 0.012, 0.030), p + Vector((0, 0.013, 0)), "d9dde2", "Chest", (0, 0, 0), 0.004)
        g.box((0.026, 0.014, 0.014), p + Vector((0, 0.014, 0)), dark, "Chest", (0, 0, 0), 0.003)
    # Reflective tape, sewn on: around the waist, the legs and the arms.
    wrap(g, body, "eef1d8", [(0.985, 0.014), (0.955, 0.015)], thick=0.002, falling=False)
    ring_on(legs, "LowerLeg", 0.34, 0.030, "eef1d8", g, 0.003, 0.002, "z")
    ring_on(legs, "UpperLeg", 0.62, 0.030, "eef1d8", g, 0.003, 0.002, "z")
    ring_on(on["shirt"], "UpperArm", 0.275, 0.028, "eef1d8", g, 0.003, 0.002)
    ring_on(on["shirt"], "LowerArm", 0.525, 0.030, "26395a", g, 0.004, 0.004)
    leg_patch(g, legs, dark, 0.555, 0.425, 0.012, 1.5)
    # Voltage tester on the hip, with its two leads.
    a = 1.25
    c = Vector((math.sin(a), math.cos(a), 0)) * (body.out(0.93, a) + 0.030)
    g.box((0.058, 0.030, 0.105), (c.x, c.y, 0.905), "ffd21f", "Hips", (0, 0, -a), 0.009)
    front = Vector((math.sin(a), math.cos(a), 0)) * 0.0165
    g.box((0.040, 0.002, 0.026), (c.x + front.x, c.y + front.y, 0.935), "24362a", "Hips", (0, 0, -a))
    g.rod((c.x + front.x * 0.9, c.y + front.y * 0.9, 0.893), (c.x + front.x * 1.25, c.y + front.y * 1.25, 0.893), 0.012, 0.011, "2b2f36", "Hips")
    for k, code in enumerate(("d8352a", "2b2f36")):
        g.tube(curve([(c.x, c.y - 0.012 * k, 0.856), (c.x + 0.012, c.y - 0.03, 0.80 - 0.02 * k), (c.x - 0.01, c.y - 0.075, 0.82), (c.x - 0.012, c.y - 0.065, 0.90)], 5), 0.0032, code, "Hips", 6)
    # Hard hat, open where the ears come out.
    g.ball((0.140, 0.156, 0.128), (0, -0.012, 1.612), "ffd21f", "Head", lambda p: p.z > 1.622, 40)
    g.tube([(math.cos(t) * 0.143, -0.010 + math.sin(t) * 0.160, 1.622) for t in [k * math.tau / 40 for k in range(40)]], 0.0075, "f2b90f", "Head", 8, 1.0, True)
    g.grid([[(math.sin(t) * (0.140 + 0.050 * i / 4 * math.cos(t)), 0.0 + math.cos(t) * (0.150 + 0.062 * i / 4), 1.622 - 0.010 * (i / 4) ** 2) for t in [math.radians(k * 8) for k in range(-9, 10)]] for i in range(5)], "f2b90f", "Head", 0.004)
    for x, wide in ((0, 0.020), (-0.052, 0.010), (0.052, 0.010)):
        ridge = [(x, -0.012 + math.cos(t) * 0.158 * math.sqrt(1 - (x / 0.15) ** 2), 1.612 + math.sin(t) * 0.130 * math.sqrt(1 - (x / 0.15) ** 2)) for t in [math.radians(k) for k in range(12, 169, 12)]]
        g.tube(ridge, wide * 0.55, "f2b90f", "Head", 8, 0.8)
    g.box((0.050, 0.020, 0.034), (0, 0.146, 1.664), "2b2f36", "Head", (0.35, 0, 0), 0.005)
    g.rod((0, 0.152, 1.664), (0, 0.168, 1.669), 0.014, 0.015, "fff6c8", "Head")
    ears(g, "shiba", (0.082, -0.020, 1.692), "ffe9cf", "fff6e4", 1.0, on=[on["hair"]])


def kerchief(g, hair, code, trim):
    """A cloth that lies on her hair, wherever that is, with a trim around its border and dots on it."""
    tree = BVHTree.FromPolygons([v.co for v in hair.data.vertices], [p.vertices[:] for p in hair.data.polygons])
    centre = Vector((0, -0.018, 1.600))
    pole = Vector((0, -0.72, 1)).normalized()  # The border is a plane: high over the bangs, low at the nape.
    ahead = Vector((0, 1, 0.72)).normalized()
    steps, rows = 72, 14

    def way(turn, down):
        return pole * math.cos(down) + (ahead * math.cos(turn) + Vector((1, 0, 0)) * math.sin(turn)) * math.sin(down)

    def head(turn, down):
        d = way(turn, down)
        hit = tree.ray_cast(centre + d * 0.30, -d, 0.30)[0]
        return min(0.150, max(0.118, (hit - centre).length if hit else 0.0))
    edge = math.pi / 2 - 0.04
    far = np.array([[head(k * math.tau / steps, edge * i / rows) for k in range(steps)] for i in range(rows + 1)])
    far[0] = far[0].max()
    for _ in range(10):  # Stretched over the locks: it fills the dents and never goes under them.
        near = (np.roll(far, 1, 1) + np.roll(far, -1, 1) + np.vstack([far[:1], far[:-1]]) + np.vstack([far[1:], far[-1:]])) / 4
        far = np.maximum(far, near)
    for _ in range(3):
        far = (far * 2 + np.roll(far, 1, 1) + np.roll(far, -1, 1)) / 4
    spot = lambda i, k, off: centre + way(k * math.tau / steps, edge * i / rows) * (far[i][k % steps] + off)
    g.grid([[spot(i, k, 0.005) for k in range(steps)] for i in range(rows + 1)] + [[spot(rows, k, -0.012) for k in range(steps)]], code, "Head", 0.0, True)
    g.tube([spot(rows, k, 0.006) for k in range(steps)], 0.0075, trim, "Head", 8, 1.0, True)
    for i, k in ((5, 0), (9, 7), (9, 65), (4, 24), (4, 48), (8, 30), (8, 42), (11, 24), (11, 48)):
        g.ball(0.0080, spot(i, k, 0.004), trim, "Head", None, 10)


def dress_cleaner(g, body, on):
    rig = on["rig"]
    mint, deep, white, blush = "8fd0c2", "5fae9f", "ffffff", "ffb9c4"
    # A long flared skirt with a frill, and an apron that goes around her.
    wrap(g, body, deep, [(1.015, 0.010), (0.97, 0.018), (0.90, 0.034), (0.82, 0.056), (0.72, 0.080), (0.62, 0.100), (0.52, 0.116), (0.44, 0.126)], thick=0.003, steps=72, skirt=(0.90, 0.46), pleat=0.012, waves=12)
    wrap(g, body, white, [(0.455, 0.130), (0.425, 0.142), (0.398, 0.150)], thick=0.002, steps=96, skirt=(0.90, 0.46), pleat=0.010, waves=24)
    wrap(g, body, white, [(1.012, 0.016), (0.97, 0.025), (0.90, 0.042), (0.82, 0.066), (0.72, 0.092), (0.62, 0.114), (0.545, 0.128)], (-62, 62), 0.003, 40, (0.90, 0.46), 0.006, 12)
    wrap(g, body, white, [(0.552, 0.132), (0.525, 0.142), (0.505, 0.147)], (-64, 64), 0.002, 64, (0.90, 0.46), 0.008, 30)
    for s in (-1, 1):
        wrap(g, body, white, [(0.985, 0.028), (0.90, 0.052), (0.80, 0.080), (0.70, 0.104), (0.60, 0.124), (0.54, 0.136)], (62 * s - 5, 62 * s + 5), 0.002, 8, (0.90, 0.46), 0.007, 36)
    wrap(g, body, white, [(1.225, 0.007), (1.17, 0.008), (1.10, 0.010), (1.02, 0.014)], (-40, 40), 0.003, 18)
    wrap(g, body, white, [(1.242, 0.010), (1.218, 0.011)], (-42, 42), 0.002, 40, None, 0.004, 40, falling=False)
    wrap(g, body, mint, [(1.034, 0.018), (1.005, 0.026), (0.972, 0.036)], thick=0.004, falling=False)
    # A pocket with a paw on the apron.
    for s in (-1, 1):
        wrap(g, body, mint, [(0.842, 0.076), (0.80, 0.088), (0.760, 0.099)], (24 * s - 11, 24 * s + 11), 0.003, 12, (0.90, 0.46))
        wrap(g, body, white, [(0.846, 0.079), (0.832, 0.083)], (24 * s - 11.5, 24 * s + 11.5), 0.003, 12, (0.90, 0.46))
    a = math.radians(24)
    r = body.out(0.80, a) + 0.097
    for dx, dz, size in ((0, 0, 0.016), (-0.017, 0.018, 0.0072), (-0.006, 0.026, 0.0076), (0.008, 0.025, 0.0074), (0.018, 0.015, 0.0070)):
        g.ball((size, 0.005, size), (math.sin(a) * r + dx, math.cos(a) * r - dx * 0.5, 0.812 + dz), blush, "Hips", None, 12)
    bow(g, (0, -body.out(1.0, math.pi) - 0.034, 1.008), 0.105, white, "Hips", 0.24, -1)
    for s in (-1, 1):
        # Frills that stand on the shoulders.
        g.grid([[(s * (0.088 + 0.040 * i / 3 + 0.006 * math.cos(k * 2.1) * i / 3), 0.075 - 0.145 * k / 16, 1.366 + (0.030 * math.sin(math.pi * k / 16) + 0.006 * math.sin(k * 2.1)) * i / 3 - 0.012 * abs(k / 8 - 1) ** 2) for k in range(17)] for i in range(4)], white, "Chest", 0.002)
    strap(g, body, white, (0.062, 1.215), (0.030, 1.030), 0.034, 0.008)
    ring_on(on["shirt"], "UpperArm", 0.290, 0.022, mint, g, 0.002, 0.004)
    collar(g, body, white, 0.018, 0.026)
    bow(g, (0, body.out(1.335, 0) + 0.014, 1.338), 0.042, blush, "Chest", 0.05)
    # Kerchief tied behind, ears through it, and the ponytail.
    kerchief(g, on["hair"], white, mint)
    hold = by_height(list(HAIR_BONES), [1.58, 1.48, 1.36, 1.2])
    bundle(g, [(0, -0.115, 1.62), (0, -0.185, 1.635), (0.008, -0.235, 1.57), (0.014, -0.250, 1.45), (0.004, -0.235, 1.31), (-0.012, -0.215, 1.18), (0, -0.215, 1.07)], [0.022, 0.042, 0.058, 0.062, 0.052, 0.036, 0.012], hold)
    bow(g, (0, -0.165, 1.642), 0.062, mint, "hair_back_root", 0.10, -1)
    ears(g, "cat", (0.080, -0.012, 1.680), "ffc9d2", "f4fbff", 0.95, hem=mint)


def dress_curator(g, body, on):
    rig = on["rig"]
    collar(g, body, "2f3a5c", 0.034)
    # Pleated skirt over dark tights.
    wrap(g, body, "4a5170", [(1.0, 0.008), (0.95, 0.014), (0.88, 0.026), (0.78, 0.044), (0.68, 0.060), (0.58, 0.074)], thick=0.003, steps=96, skirt=(0.90, 0.42), pleat=0.007, waves=24)
    wrap(g, body, "c9a24a", [(0.612, 0.078), (0.600, 0.080)], thick=0.0015, steps=96, skirt=(0.90, 0.42), pleat=0.007, waves=24)
    # Lab coat, open at the front, down to the knees.
    white, shade_c = "fbfbfd", "dfe3ee"
    def off_front(p):
        return abs(p.x) > 0.050 or p.y < 0
    coat = tailor(on["shirt"], "Coat", white, lambda p: p.z > 1.0 and off_front(p), lambda p: 0.012 + 0.008 * smooth(1.20, 1.0, p.z) + 0.006 * smooth(0.40, 0.54, abs(p.x)), 2, [("z", 1.0), ("x", 0.050)])
    EXTRA.append(coat)
    wrap(g, body, white, [(1.015, 0.020), (0.96, 0.030), (0.90, 0.046), (0.80, 0.066), (0.70, 0.084), (0.60, 0.100), (0.50, 0.112)], (27, 333), 0.004, 72, (0.90, 0.60), 0.004, 7)
    for s in (-1, 1):
        # Lapels folded back over the chest: from the neck to a point at the waist.
        rows = []
        for i in range(10):
            t = i / 9
            z = 1.350 - 0.270 * t
            inner = 0.0475
            width = 0.052 * math.sin(math.pi * min(1.0, 0.30 + 0.70 * t)) ** 0.8 * (1.0 if t < 0.35 else 1.0 - 0.75 * smooth(0.35, 1.0, t)) + 0.002
            row = []
            for k in range(5):
                x = inner + width * k / 4
                p = body.hit((x * s, 0.5, z), (0, -1, 0))
                row.append(p + Vector((0, 0.021 + 0.005 * math.sin(k / 4 * math.pi), 0)))
            rows.append(row)
        g.grid(rows, shade_c, (lambda p: body.weigh(p)), 0.003)
        wrap(g, body, shade_c, [(0.86, 0.060), (0.835, 0.066)], (58 * s - 16, 58 * s + 16), 0.003, 8, (0.90, 0.60), falling=False)
        wrap(g, body, white, [(0.838, 0.064), (0.78, 0.080), (0.72, 0.088)], (58 * s - 15, 58 * s + 15), 0.003, 8, (0.90, 0.60))
    # The coat's collar, behind the neck and down to the lapels.
    turn = [math.radians(k) for k in range(38, 323, 7)]
    g.grid([[(math.sin(t) * rx, y + math.cos(t) * ry, z) for t in turn] for z, rx, ry, y in ((1.372, 0.066, 0.054, 0.0), (1.398, 0.056, 0.052, 0.002), (1.401, 0.060, 0.056, 0.002), (1.384, 0.076, 0.066, 0.0), (1.366, 0.092, 0.074, -0.002))], shade_c, "Chest", 0.002)
    ring_on(on["shirt"], "LowerArm", 0.535, 0.030, white, g, 0.010, 0.004)
    a = math.radians(-38)
    r = body.out(1.19, a) + 0.027
    g.box((0.058, 0.005, 0.038), (math.sin(a) * r, math.cos(a) * r, 1.185), "3f63b5", "Chest", (0, 0, -a), 0.002)
    g.box((0.044, 0.006, 0.010), (math.sin(a) * r, math.cos(a) * r + 0.001, 1.192), "ffffff", "Chest", (0, 0, -a))
    for k in range(2):
        g.rod((math.sin(a) * r + 0.012 * k - 0.004, math.cos(a) * r - 0.004, 1.205), (math.sin(a) * r + 0.012 * k - 0.004, math.cos(a) * r - 0.004, 1.250), 0.004, 0.004, ("d8352a", "3f63b5")[k], "Chest", 8)
    # Glasses.
    for s in (-1, 1):
        c = Vector((EYE_X * s, 0.108, 1.478))
        g.tube([(c.x + math.cos(t) * 0.036, c.y - 0.010 * (abs(c.x + math.cos(t) * 0.036) / 0.08) ** 2, c.z + math.sin(t) * 0.031) for t in [k * math.tau / 28 for k in range(28)]], 0.0026, "8a5a3a", "Head", 8, 1.0, True)
        g.tube([(0.083 * s, 0.098, 1.486), (0.102 * s, 0.060, 1.488), (0.110 * s, 0.0, 1.486)], 0.0024, "8a5a3a", "Head", 6)
    g.tube(curve([(-0.0125, 0.108, 1.482), (0, 0.112, 1.487), (0.0125, 0.108, 1.482)], 4), 0.0024, "8a5a3a", "Head", 6)
    ears(g, "cat", (0.078, -0.012, 1.672), "e8d6f2", "ffffff", 1.05, on=[on["hair"]])
    bow(g, (0.112, 0.012, 1.612), 0.034, "3f63b5", "Head", 0.05)


def dress_network(g, body, on):
    rig, legs = on["rig"], on["legs"]
    neon, dark = "2fe0d0", "23263a"
    collar(g, body, dark, 0.030, 0.0, 0.002)
    g.tube([(math.sin(k * math.tau / 40) * 0.0425, 0.006 + math.cos(k * math.tau / 40) * 0.0445, 1.408) for k in range(40)], 0.0030, neon, "Neck", 6, 1.0, True)
    belt(g, body, dark, 0.945, neon, 0.032, 0.014)
    leg_patch(g, legs, "3a3e5a", 0.770, 0.625, 0.014, 1.1, 1.45, bone="UpperLeg")
    leg_patch(g, legs, neon, 0.772, 0.755, 0.020, 1.15, 1.45, bone="UpperLeg", thick=0.003)
    leg_patch(g, legs, "3a3e5a", 0.550, 0.430, 0.011, 1.4)
    ring_on(legs, "LowerLeg", 0.345, 0.012, neon, g, 0.003, 0.002, "z")
    ring_on(legs, "UpperLeg", 0.60, 0.022, dark, g, 0.004, 0.003, "z")
    # A coil of cable on a hook.
    a = 1.45
    c = Vector((math.sin(a), math.cos(a), 0)) * (body.out(0.93, a) + 0.026)
    side = Vector((math.cos(a), -math.sin(a), 0))
    for k in range(6):
        r = 0.078 - 0.005 * (k % 3)
        out = Vector((math.sin(a), math.cos(a), 0)) * (0.010 * (k // 2))
        g.tube([Vector((c.x, c.y, 0.865)) + out + side * math.cos(t) * r + Vector((0, 0, math.sin(t) * r * 1.12)) for t in [j * math.tau / 28 for j in range(28)]], 0.0056, (neon, "f2c230", "ff5fa2")[k % 3], "Hips", 8, 1.0, True)
    g.box((0.022, 0.030, 0.060), (c.x, c.y, 0.940), dark, "Hips", (0, 0, -a), 0.005)
    # Twin tails, headset with a microphone.
    for s in (-1, 1):
        letter = "R" if s > 0 else "L"
        hold = by_height(["hair_back_root", f"back_.{letter}.001", f"back_.{letter}.002", f"back_.{letter}.003"], [1.6, 1.5, 1.34, 1.16])
        bundle(g, [(0.100 * s, -0.045, 1.655), (0.150 * s, -0.065, 1.680), (0.198 * s, -0.080, 1.63), (0.222 * s, -0.090, 1.50), (0.216 * s, -0.095, 1.34), (0.198 * s, -0.090, 1.19), (0.190 * s, -0.085, 1.05)], [0.018, 0.036, 0.048, 0.050, 0.042, 0.030, 0.010], hold)
        g.tube([(0.122 * s + math.cos(t) * 0.010, -0.052 + math.sin(t) * 0.026, 1.668 + math.cos(t) * 0.026) for t in [k * math.tau / 18 for k in range(18)]], 0.0095, neon, "hair_back_root", 8, 1.0, True)
        g.rod((0.112 * s, 0.0, 1.488), (0.146 * s, 0.0, 1.488), 0.043, 0.038, dark, "Head", 28)
        g.rod((0.144 * s, 0.0, 1.488), (0.150 * s, 0.0, 1.488), 0.028, 0.026, neon, "Head", 28)
        g.rod((0.100 * s, 0.0, 1.488), (0.114 * s, 0.0, 1.488), 0.040, 0.043, "4a4f70", "Head", 28)
    # The band lies on her hair, behind the ears.
    tree = BVHTree.FromPolygons([v.co for v in on["hair"].data.vertices], [p.vertices[:] for p in on["hair"].data.polygons])
    turns = [math.radians(k) for k in range(-84, 85, 6)]
    back = [-0.004 - 0.052 * smooth(1.35, 0.75, abs(t)) for t in turns]
    far = []
    for t, y in zip(turns, back):
        d = Vector((math.sin(t), 0, math.cos(t)))
        hit = tree.ray_cast(Vector((0, y, 1.500)) + d * 0.225, -d, 0.225)[0]
        far.append(min(0.225, max(0.137, (hit - Vector((0, y, 1.500))).length + 0.007 if hit else 0.0)))
    for _ in range(8):
        far = [max(r, (far[max(0, i - 1)] + far[min(len(far) - 1, i + 1)]) / 2) for i, r in enumerate(far)]
    g.tube([(math.sin(t) * r, y, 1.500 + math.cos(t) * r) for t, y, r in zip(turns, back, far)], 0.0095, dark, "Head", 10, 0.7)
    g.tube(curve([(-0.140, 0.020, 1.470), (-0.128, 0.080, 1.425), (-0.072, 0.118, 1.408)], 5), 0.0036, dark, "Head", 8)
    g.ball(0.0105, (-0.066, 0.120, 1.408), neon, "Head", None, 14)
    ears(g, "cat", (0.076, 0.006, 1.690), "d9a8ff", "f1e2ff", 1.0, on=[on["hair"]])


def dress_assembler(g, body, on):
    rig, legs = on["rig"], on["legs"]
    amber, dark, cloth = "ffb84d", "4a3f55", "6e5a86"
    hair_spot(g, on["hair"])
    # A one-piece work suit with a zip, an open collar and pockets.
    wrap(g, body, dark, [(0.985, 0.012), (0.945, 0.013)], thick=0.004, falling=False)
    collar(g, body, cloth, 0.022, 0.030, 0.002)
    line = []
    for i in range(12):
        z = 1.345 - 0.35 * i / 11
        line.append((0, body.out(z, 0.0) + 0.002, z))
    g.tube(line, 0.0050, amber, lambda p: body.weigh(p), 6, 0.5)
    g.box((0.010, 0.006, 0.026), (0, body.out(1.30, 0) + 0.008, 1.285), "d9dde2", "Chest", bevel=0.002)
    for s in (-1, 1):
        pocket(g, body, "5d4b74", 36 * s, 1.215, 13, 0.070, 0.004, cloth)
    leg_patch(g, legs, dark, 0.555, 0.420, 0.013, 1.5)
    leg_patch(g, legs, "5d4b74", 0.770, 0.640, 0.012, 1.1, 1.45, bone="UpperLeg")
    ring_on(on["shirt"], "LowerArm", 0.515, 0.034, amber, g, 0.003, 0.004)
    ring_on(on["shirt"], "UpperArm", 0.285, 0.016, amber, g, 0.003, 0.002)
    # Antistatic wrist strap and its coiled lead to the belt pouch.
    g.box((0.105, 0.050, 0.110), (-0.176, 0.010, 0.90), dark, "Hips", (0, 0, 1.45), 0.012)
    g.box((0.110, 0.055, 0.034), (-0.176, 0.010, 0.945), amber, "Hips", (0, 0, 1.45), 0.008)
    for k, code in enumerate(("d8352a", "2f86c9", "f2c230")):
        g.rod((-0.182, -0.018 + 0.026 * k, 0.94), (-0.182, -0.018 + 0.026 * k, 1.010 - 0.012 * k), 0.0085, 0.010, code, "Hips")
    ears(g, "cat", (0.074, -0.004, 1.668), "ff9aa8", "e9dfe6", 1.0, on=[on["hair"]])


EXTRA = []


def sick_head(rig, part):
    """Her face and hair on the shared body. Both models were made over the same base, so the necks meet."""
    for name in ("Face", "HairFront", "HairSide", "HairBack", "HairAhoge", "DogEar", "Clips"):
        bpy.data.objects.remove(part.pop(name))
    before = set(bpy.data.objects)
    head = rig.data.bones["Head"].head_local.copy()
    bpy.ops.import_scene.fbx(filepath=str(SRC / "sick/Sick.fbx"))
    new = [o for o in bpy.data.objects if o not in before]
    other = next(o for o in new if o.type == "ARMATURE")
    for o in new:
        if o.type == "MESH" and o.name.split(".")[0] not in ("Body", "Hair_Bace", "Hair_Back", "Hair_Front"):
            bpy.data.objects.remove(o)
    pieces = {o.name.split(".")[0]: o for o in bpy.data.objects if o not in before and o.type == "MESH"}
    face = pieces.pop("Body")
    keep_shapes(face, shapes_in(face, SICK_SHAPES))
    # Its own transform first; the shared body is already settled.
    bpy.context.view_layer.update()
    seat = TURN @ other.matrix_world @ other.data.bones["Head"].head_local
    grow = 1.30
    move = Matrix.Translation(head) @ Matrix.Scale(grow, 4) @ Matrix.Translation(-seat) @ TURN
    mine = [face] + list(pieces.values())
    worlds = {o: o.matrix_world.copy() for o in mine + [other]}
    for o in mine + [other]:
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
        if o.type == "MESH" and o.data.shape_keys:
            o.data.transform(move @ worlds[o], shape_keys=True)
        else:
            o.data.transform(move @ worlds[o])
        for m in list(o.modifiers):
            o.modifiers.remove(m)
    face.name = face.data.name = "Face"
    hair = join(list(pieces.values()), "Hair")
    # Her hair bones join the shared skeleton.
    chains = [(b.name, b.parent.name, b.head_local.copy(), b.tail_local.copy()) for b in other.data.bones if b.name.startswith("Hair_") and not b.name.endswith("_end")]
    bpy.data.objects.remove(other)
    for name, parent, a, b in chains:
        add_chain(rig, [name], [a, b], parent if parent in rig.data.bones else "Head")
    for o in (face, hair):
        for group in list(o.vertex_groups):
            if group.name not in rig.data.bones:
                group.name = "Head" if "Head" not in o.vertex_groups else group.name
    translucent = [i for i, m in enumerate(face.data.materials) if m and "Translucent" in m.name]
    delete_faces(face, [p.index for p in face.data.polygons if p.material_index in translucent])
    split_iris(face, [(0.735, 0.0, 1.0, 0.33), (0.0, 0.0, 0.265, 0.33)], [(0.29, 0.65, 0.71, 0.85), (0.20, 0.645, 0.45, 0.85), (0.54, 0.645, 0.80, 0.85), (0.81, 0.34, 0.90, 0.45), (0.10, 0.34, 0.19, 0.45)])
    only_slots(face, ["face"] * 4)
    open_eyes(face, 0.45)
    for _ in range(5):
        fit_face([face, hair], rig, face, heads_of(rig))
        down = Matrix.Translation((0, 0, EYE_Z - measure(face)["eye"].z))
        face.data.transform(down, shape_keys=True)
        hair.data.transform(down)
        activate(rig)
        bpy.ops.object.mode_set(mode="EDIT")
        for name, *_ in chains:
            b = rig.data.edit_bones[name]
            b.use_connect = False
            b.head, b.tail = down @ b.head, down @ b.tail
        bpy.ops.object.mode_set(mode="OBJECT")
    hair.data.materials.clear()
    hair.data.materials.append(plain("hair"))
    for p in hair.data.polygons:
        p.material_index = 0
    for o in (face, hair):
        o.data.uv_layers.active.name = "UVMap"
    return face, hair


# --- Girls with a body of their own ----------------------------------------------------------------------------------

def standard_bones(name):
    for a, b in (("Upper Arm", "UpperArm"), ("Lower Arm", "LowerArm"), ("Upper Leg", "UpperLeg"), ("Lower Leg", "LowerLeg"), ("Toes", "Toe")):
        name = name.replace(a, b)
    for finger in ("Index", "Middle", "Ring", "Little", "Thumb"):
        name = name.replace(finger + " ", finger)
    core = ("Shoulder", "UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot", "Toe", "Index", "Middle", "Ring", "Little", "Thumb")
    if name.startswith(core) and name[-2:] in (".L", ".R"):
        name = name[:-2] + "_" + name[-1]
    return name


def fit_girl(rig, face):
    """The whole girl to the shared eye height and her face to the shared measures; one changes the other, so a few rounds."""
    for _ in range(5):
        scale = EYE_Z / measure(face)["eye"].z
        for o in meshes() + [rig]:
            if o.type == "MESH" and o.data.shape_keys:
                o.data.transform(Matrix.Scale(scale, 4), shape_keys=True)
            else:
                o.data.transform(Matrix.Scale(scale, 4))
        fit_face(meshes(), rig, face, heads_of(rig))


def dress_materials(objects, table):
    """Source material -> material of the game, by a piece of its name; faces of what the game never shows go."""
    for o in objects:
        gone = []
        for i, m in enumerate(o.data.materials):
            if m and m.name == "iris":
                continue
            kind = next((v for k, v in table.items() if m and k in m.name), None)
            if kind is None:
                gone += [p.index for p in o.data.polygons if p.material_index == i]
            o.data.materials[i] = plain(kind or "face")
        delete_faces(o, gone)


def finish_own(role, rig, keep, extra=()):
    face = next(o for o in keep if o.name == "Face")
    report(role, face)
    everything = list(keep) + list(extra)
    for o in meshes():
        if o not in everything:
            bpy.data.objects.remove(o)
    for o in everything:
        o.data.uv_layers.active.name = "UVMap"
    shade(everything)
    export(role, rig, everything)


def mask_skin(skin, picture):
    """Removes the skin that the author's own mask marks as covered."""
    mask = bpy.data.images.load(str(picture))
    w, h = mask.size
    pixels = np.array(mask.pixels[:], dtype=np.float32).reshape(h, w, 4)[:, :, 0]
    uv = skin.data.uv_layers.active.data
    hidden = []
    for p in skin.data.polygons:
        u = sum(uv[i].uv.x for i in p.loop_indices) / p.loop_total
        v = sum(uv[i].uv.y for i in p.loop_indices) / p.loop_total
        if pixels[int(v % 1.0 * (h - 1)), int(u % 1.0 * (w - 1))] < 0.5:
            hidden.append(p.index)
    delete_faces(skin, hidden)


def build_courier():
    rig = reset(SRC / "hiyori/mizunashi2024.fbx")
    names = {"a_Face_Hiyori": ("Face", 1.0), "a_Hair_Hiyori": ("Hair", 1.0), "b_Body_Hiyori": ("Skin", 1.0), "COS_mh_belt": ("Belt", 1.0), "COS_mh_gaiter": ("Gaiter", 1.0),
             "COS_mh_inner.001": ("Inner", 1.0), "COS_mh_inner.002": ("Tights", 1.0), "COS_mh_pants.001": ("Shorts", 1.0), "COS_mh_pants.002": ("Pants", 1.0), "COS_mh_shoes.001": ("Boots", 0.6),
             "COS_mh_top.001": ("Jacket", 1.0), "COS_mh_top.002": ("Cuffs", 1.0), "COS_mhac_cap.001": ("Cap", 1.0), "COS_mhac_cap.002": ("Goggles", 0.6), "COS_mhac_globe": ("Gloves", 0.6), "COS_mhac_pack.002": ("Pouch", 1.0)}
    part = own_parts(names)
    face = part["Face"]
    keep_shapes(face, shapes_in(face, HENGE_SHAPES))
    settle(rig, TURN)
    rename_bones(rig, standard_bones)
    dress_materials(list(part.values()), {"View1": "hair", "View2": "cloth", "View3": "gear", "View4": "face"})
    mask_skin(part["Skin"], SRC / "hiyori/body_mask1.png")
    split_iris(face, [(0.63, 0.12, 0.99, 0.36)], [(0.03, 0.018, 0.08, 0.03)])
    open_eyes(face, 0.45)
    fit_girl(rig, face)
    soften_nose(face, 0.008)
    narrow_mouth(face, 0.52)
    for n, ratio in names.values():
        reduce(part[n], ratio) if n != "Face" else None
    g = Maker("Tail", rig, (0.5, 0.0, 0.6, 0.6))
    hair_spot(g, part["Hair"])
    tail(g, [part[n] for n in ("Shorts", "Pants", "Inner", "Jacket", "Belt", "Tights")], *TAILS["courier"])
    ears(g, "shiba", (0.080, -0.036, 0), "ffcbb4", "fff0e4", 1.0, on=[part["Cap"], part["Hair"]])
    finish_own("courier", rig, list(part.values()), [g.done()])


def own_parts(names):
    for o in list(bpy.data.objects):
        if o.type == "MESH" and o.name not in names:
            bpy.data.objects.remove(o)
    part = {}
    for o in meshes():
        new = names[o.name][0] if isinstance(names[o.name], tuple) else names[o.name]
        if new != "Face" and o.data.shape_keys:
            o.shape_key_clear()
        part[new] = o
    for new, o in part.items():
        o.name = o.data.name = new
    return part


def hair_spot(g, hair):
    """Finds a lock in this girl's hair picture: the uv box of one long lock at the back."""
    best, score = None, 0
    for faces, box in islands(hair):
        tall = box[3] - box[1]
        if tall > score and box[2] - box[0] < tall:
            best, score = box, tall
    if best:
        u = (best[0] + best[2]) / 2
        g.hair = (u, (best[2] - best[0]) * 0.10, 1 - (best[1] + (best[3] - best[1]) * 0.35), 1 - (best[1] + (best[3] - best[1]) * 0.65))
    print("HAIR SPOT", [round(x, 3) for x in g.hair])


def build_cooler():
    rig = reset(SRC / "ameko/Ameko_20231231.fbx")
    part = own_parts({"a_Face": "Face", "b_Body": "Skin", "b_Hair": "Hair", "Cos_Winter_haori": "Haori", "Cos_Winter_head": "Crown", "Cos_Winter_obi": "Obi", "Cos_Winter_pants": "Pants",
                      "Cos_Winter_shoes": "Boots", "Cos_Winter_skirt": "Skirt", "Cos_Winter_top": "Top"})
    face = part["Face"]
    keep_shapes(face, shapes_in(face, HENGE_SHAPES))
    settle(rig, TURN)
    rename_bones(rig, standard_bones)
    dress_materials(list(part.values()), {"Material.003": "face", "body_": "skin", "Hair": "hair", "Default": "cloth"})
    split_iris(face, [(0.33, 0.77, 0.67, 0.97)], [(0.92, 0.97, 0.995, 0.99)])
    fit_girl(rig, face)
    cover = Body([part["Top"], part["Obi"]])
    delete(part["Skin"], lambda i, p: 0.62 < p.z < 1.30 and abs(p.x) < 0.30)
    drop_tail(rig, part["Hair"], [o for n, o in part.items() if n not in ("Hair", "Face")])
    g = Maker("Gear", rig, (0.42, 0.04, 0.60, 0.38))
    g.fades = True
    tail(g, [part[n] for n in ("Skirt", "Obi", "Top", "Pants")], *TAILS["cooler"])
    finish_own("cooler", rig, list(part.values()), [g.done()])


def build_support():
    rig = reset(SRC / "shapell/shapell.fbx")
    whole = bpy.data.objects["Body"]
    keep_shapes(whole, shapes_in(whole, SHAPELL_SHAPES))
    settle(rig, TURN)
    rename_bones(rig, standard_bones)
    for old, new in (("Ear.L", "dog_ear.L.001"), ("Ear.001.L", "dog_ear.L.002"), ("Ear.R", "dog_ear.R.001"), ("Ear.001.R", "dog_ear.R.002")):
        rename_bones(rig, lambda n, old=old, new=new: new if n == old else n)
    slots = [m.name for m in whole.data.materials]
    kinds = {i: next(v for k, v in {"Hair": "Hair", "clothes": "Cloth", "blazer": "Jacket", "body": "Face", "faceex": ""}.items() if k in n) for i, n in enumerate(slots)}
    activate(whole)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.separate(type="MATERIAL")
    bpy.ops.object.mode_set(mode="OBJECT")
    part = {}
    for o in meshes():
        kind = kinds[slots.index(o.data.materials[0].name)] if len(o.data.materials) == 1 else ""
        if not kind:
            bpy.data.objects.remove(o)
            continue
        if kind != "Face":
            o.shape_key_clear()
        o.name = o.data.name = kind
        o.data.materials.clear()
        o.data.materials.append(plain({"Hair": "hair", "Cloth": "cloth", "Jacket": "jacket", "Face": "face"}[kind]))
        part[kind] = o
    face = part["Face"]
    split_iris(face, [(0.08, 0.35, 0.30, 0.50)], [(0.30, 0.46, 0.34, 0.50), (0.05, 0.465, 0.087, 0.50)])
    # Head and hands stay skin; the rest of the body becomes a layer of its own under the clothes.
    neck = rig.data.bones["Neck"].head_local.z
    low = copy(face, "Skin")
    low.shape_key_clear()
    low.data.materials.clear()
    low.data.materials.append(plain("skin"))
    for p in low.data.polygons:
        p.material_index = 0
    delete(low, lambda i, p: p.z > neck + 0.004 and abs(p.x) < 0.2)
    delete(face, lambda i, p: p.z < neck + 0.004 or abs(p.x) > 0.2)
    fit_girl(rig, face)
    round_jaw(face, {-0.03: 1.0, 0.0: 1.03, 0.025: 1.04, 0.036: 1.01, 0.046: 0.945, 0.056: 0.915, 0.068: 0.93, 0.09: 1.0})
    hips = rig.data.bones["Hips"].head_local.z
    tights = tailor(low, "Pants", "3a3346", lambda p: p.z < hips + 0.10 and abs(p.x) < 0.28, lambda p: 0.0025, 0)
    delete(low, lambda i, p: abs(p.x) < 0.28)
    cloth = part["Cloth"]
    # The skirt reaches the knees.
    skirt = {v.index for v in cloth.data.vertices if sum(w for n, w in weights(cloth, v.index).items() if n.startswith("Skirt")) > 0.25}
    edge = max(cloth.data.vertices[i].co.z for i in skirt)
    for i in skirt:
        p = cloth.data.vertices[i].co
        depth = edge - p.z
        p.z = edge - depth * 1.62
    activate(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    for b in rig.data.edit_bones:
        if b.name.startswith("Skirt_"):
            b.use_connect = False
            for end in ("head", "tail"):
                p = getattr(b, end)
                if p.z < edge:
                    p.z = edge - (edge - p.z) * 1.62
                    setattr(b, end, p)
    bpy.ops.object.mode_set(mode="OBJECT")
    lash_spikes(face, [(0.575, 0.05, 0.69, 0.13)], LASH["support"], 6, 0.8)
    g = Maker("Gear", rig)
    white, teal = "f4f6fb", "35c2b4"
    side = max(abs(v.co.x) for v in face.data.vertices if abs(v.co.z - 1.478) < 0.02)
    for s in (-1, 1):
        g.rod(((side + 0.004) * s, -0.012, 1.480), ((side + 0.034) * s, -0.012, 1.480), 0.040, 0.036, white, "Head", 28)
        g.rod(((side + 0.032) * s, -0.012, 1.480), ((side + 0.038) * s, -0.012, 1.480), 0.026, 0.024, teal, "Head", 28)
    top = max(v.co.z for v in part["Hair"].data.vertices if abs(v.co.x) < 0.02)
    g.tube([(math.sin(t) * (side + 0.026), -0.014, 1.492 + math.cos(t) * (top - 1.492 + 0.006)) for t in [math.radians(k) for k in range(-86, 87, 6)]], 0.0090, white, "Head", 10, 0.7)
    g.tube(curve([(-(side + 0.022), 0.012, 1.462), (-0.108, 0.078, 1.418), (-0.056, 0.112, 1.402)], 5), 0.0034, white, "Head", 8)
    g.ball(0.0100, (-0.050, 0.113, 1.402), teal, "Head", None, 14)
    drop_tail(rig, part["Hair"], [cloth, part["Jacket"], tights, low])
    g.hair, g.fades = (0.55, 0.05, 0.62, 0.10), True
    tail(g, [cloth, part["Jacket"]], *TAILS["support"])
    gear = g.done()
    finish_own("support", rig, [face, low, part["Hair"], cloth, part["Jacket"], tights], [gear])


for role in ARGS[1:] or ["engineer", "electrician", "cleaner", "curator", "network", "assembler", "cooler", "support", "courier"]:
    EXTRA.clear()
    if role in LOOKS:
        build_shared(role)
    else:
        globals()["build_" + role]()
