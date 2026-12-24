"""Builds Blubi, the tiny whale-hooded companion, the things she leaves on the floor and the air duster.

blender -b --factory-startup --python tools/blender/build_blubi.py

An original design made of simple shapes. She is about 0.3 m tall, floats, and faces +Y here (-Z in the game).
Objects of blubi.glb: Hood, Fin_L, Fin_R, Tail (turn about their origins), Head, Face, Hair, Dress, Hand_L, Hand_R, Foot_L, Foot_R
and what she wears at each stage: Stage0 (plaster), Stage1 (nothing broken), Stage2 (glasses), Stage3 (graduation cap).
"""
import math, pathlib
import bpy, bmesh
from mathutils import Vector, Matrix

OUT = pathlib.Path(__file__).resolve().parents[2] / "assets"
TEAL, DEEP, CREAM, CORAL, SKIN, HAIR, NAVY = "2fa79b", "1d7d78", "fdf1dc", "ff8a70", "ffe0c8", "f4b6a6", "27344d"


def material(code):
    name = "flat_" + code
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    if len(code) == 6:
        value = [int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)]
        linear = [((c + 0.055) / 1.055) ** 2.4 if c > 0.04045 else c / 12.92 for c in value]
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*linear, 1)
    m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.75
    return m


class Maker:
    def __init__(self, name, origin=(0, 0, 0)):
        self.mesh = bpy.data.meshes.new(name)
        self.o = bpy.data.objects.new(name, self.mesh)
        bpy.context.collection.objects.link(self.o)
        self.origin = Vector(origin)
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")

    def _finish(self, verts, code, smooth=True):
        m = material(code)
        if m.name not in self.mesh.materials:
            self.mesh.materials.append(m)
        index = list(self.mesh.materials).index(m)
        for f in {f for v in verts for f in v.link_faces}:
            f.material_index = index
            f.smooth = smooth
        return verts

    def ball(self, radius, at, code, keep=None, bend=None, u=28, v=16):
        r = radius if isinstance(radius, tuple) else (radius,) * 3
        verts = bmesh.ops.create_uvsphere(self.bm, u_segments=u, v_segments=v, radius=1.0, matrix=Matrix.Translation(at) @ Matrix.Diagonal((*r, 1)))["verts"]
        if keep:
            bmesh.ops.delete(self.bm, geom=[p for p in verts if not keep(p.co)], context="VERTS")
            verts = [p for p in verts if p.is_valid]
        if bend:
            for p in verts:
                p.co = bend(p.co.copy())
        return self._finish(verts, code)

    def rod(self, a, b, r1, r2, code, segments=16):
        a, b = Vector(a), Vector(b)
        m = Matrix.Translation((a + b) / 2) @ (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()
        return self._finish(bmesh.ops.create_cone(self.bm, cap_ends=True, segments=segments, radius1=r1, radius2=r2, depth=(b - a).length, matrix=m)["verts"], code)

    def box(self, size, at, code, turn=(0, 0, 0), bevel=0.0):
        m = Matrix.Translation(at) @ Matrix.Rotation(turn[2], 4, "Z") @ Matrix.Rotation(turn[1], 4, "Y") @ Matrix.Rotation(turn[0], 4, "X") @ Matrix.Diagonal((*size, 1))
        verts = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)["verts"]
        if bevel:
            made = bmesh.ops.bevel(self.bm, geom=list({e for v in verts for e in v.link_edges}), offset=bevel, segments=2, affect="EDGES")
            verts = list({v for f in made["faces"] for v in f.verts} | {v for v in verts if v.is_valid})
        return self._finish(verts, code, bevel > 0)

    def tube(self, points, radii, code, segments=8, closed=False):
        points = [Vector(p) for p in points]
        rings = []
        for i, p in enumerate(points):
            before = points[i - 1] if i or closed else p
            after = points[(i + 1) % len(points)] if i < len(points) - 1 or closed else p
            q = (after - before).to_track_quat("Z", "Y")
            r = radii if isinstance(radii, float) else radii[i]
            rings.append([self.bm.verts.new(p + q @ Vector((math.cos(k * math.tau / segments) * r, math.sin(k * math.tau / segments) * r, 0))) for k in range(segments)])
        n = len(rings)
        for i in range(n if closed else n - 1):
            for k in range(segments):
                self.bm.faces.new([rings[i][k], rings[i][(k + 1) % segments], rings[(i + 1) % n][(k + 1) % segments], rings[(i + 1) % n][k]])
        if not closed:
            self.bm.faces.new(rings[0][::-1])
            self.bm.faces.new(rings[-1])
        return self._finish([v for ring in rings for v in ring], code)

    def done(self, sub=0):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        bmesh.ops.translate(self.bm, verts=self.bm.verts, vec=-self.origin)
        self.bm.to_mesh(self.mesh)
        self.bm.free()
        self.o.location = self.origin
        if sub:
            self.o.modifiers.new("s", "SUBSURF").levels = sub
        return self.o


def start():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export(path):
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True, export_image_format="NONE", export_apply=True)
    count = sum(len(o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.polygons) for o in bpy.data.objects if o.type == "MESH")
    print("SAVED", path.name, path.stat().st_size // 1024, "KB", count, "faces")


# --- Blubi. The head is most of her: its middle is at z = 0.2.
start()
C = Vector((0, 0, 0.2))
R = 0.092


def opening(p):
    """The round hole of the hood where the face shows."""
    d = (p - C).normalized()
    return d.angle(Vector((0, 1, -0.14)).normalized()) > 0.81


def whale(p):
    # The hood stretches back into a body that ends in the tail, and rises a little over the brow.
    d = p - C
    if d.y < 0:
        back = min(1.0, -d.y / 0.11)
        d.y -= back ** 2 * 0.035
        d.x *= 1.0 - 0.18 * back ** 2
        d.z = d.z * (1.0 - 0.22 * back ** 2) + 0.018 * back ** 2
    return C + d


m = Maker("Hood")
m.ball((0.112, 0.112, 0.106), C, TEAL, opening, whale, 60, 44)
m.ball((0.1065, 0.106, 0.1005), C, DEEP, opening, whale, 60, 44)
rim = []
axis = Vector((0, 1, -0.14)).normalized()
side = axis.cross(Vector((0, 0, 1))).normalized()
up = side.cross(axis).normalized()
for k in range(40):
    t = k * math.tau / 40
    d = axis * math.cos(0.87) + (side * math.cos(t) + up * math.sin(t)) * math.sin(0.87)
    rim.append(C + Vector((d.x * 0.11, d.y * 0.11, d.z * 0.104)))
m.tube(rim, 0.0088, CREAM, 8, True)
# A pale belly under the chin, with grooves, two sleepy whale eyes and a blowhole.
m.ball((0.1135, 0.1135, 0.1075), C, CREAM, lambda p: opening(p) and (p - C).z < -0.052 and (p - C).y > -0.075, whale, 60, 44)
for s in (-1, 1):
    m.ball((0.0055, 0.011, 0.013), C + Vector((0.0985 * s, 0.028, 0.052)), NAVY, None, None, 14, 10)
    m.ball((0.003, 0.004, 0.0045), C + Vector((0.1025 * s, 0.033, 0.057)), "ffffff", None, None, 10, 8)
    m.ball((0.0045, 0.012, 0.0075), C + Vector((0.1065 * s, 0.03, 0.026)), CORAL, None, None, 12, 8)
m.tube([C + Vector((math.cos(t) * 0.014, -0.02 + math.sin(t) * 0.01, 0.1045)) for t in [k * math.tau / 14 for k in range(14)]], 0.004, DEEP, 6, True)
# A little spout of water for a crest.
for s in (-1, 1):
    m.tube([C + Vector((0, -0.02, 0.103)), C + Vector((0.004 * s, -0.02, 0.125)), C + Vector((0.017 * s, -0.02, 0.14)), C + Vector((0.031 * s, -0.02, 0.134)), C + Vector((0.036 * s, -0.02, 0.121))], [0.005, 0.0065, 0.0075, 0.0065, 0.002], "a9ecf0", 8)
m.done()

for s, name in ((-1, "Fin_L"), (1, "Fin_R")):
    m = Maker(name, C + Vector((0.103 * s, -0.012, -0.03)))
    m.ball((0.034, 0.02, 0.0065), C + Vector((0.133 * s, -0.018, -0.038)), TEAL, None, lambda p: Vector((p.x, p.y - abs(p.x) * 0.25 + 0.03, p.z - (abs(p.x) - 0.1) ** 2 * 5)), 18, 10)
    m.done()

T = C + Vector((0, -0.135, 0.016))
m = Maker("Tail", T)
m.tube([T + Vector((0, 0.022, -0.002)), T + Vector((0, -0.012, 0.012)), T + Vector((0, -0.035, 0.036)), T + Vector((0, -0.045, 0.06))], [0.034, 0.024, 0.0145, 0.01], TEAL, 14)
for s in (-1, 1):
    m.ball((0.036, 0.0075, 0.02), T + Vector((0.03 * s, -0.05, 0.075)), TEAL, None, lambda p, s=s: Vector((p.x, p.y, p.z + (p.x * s) ** 2 * 5.5 - 0.004)), 18, 10)
m.done()

# The face is one patch of the head with its own picture.
m = Maker("Head")
m.ball(R, C, SKIN, None, None, 32, 20)
m.done()
m = Maker("Face")
size = 24
grid = {}
for i in range(size + 1):
    for j in range(size + 1):
        a, b = (i / size - 0.5) * 1.62, (j / size - 0.5) * 1.42 - 0.1
        d = Vector((math.sin(a) * math.cos(b), math.cos(a) * math.cos(b), math.sin(b)))
        grid[i, j] = m.bm.verts.new(C + d * (R + 0.0012))
faces = []
for i in range(size):
    for j in range(size):
        f = m.bm.faces.new([grid[i + 1, j], grid[i + 1, j + 1], grid[i, j + 1], grid[i, j]])
        f.smooth = True
        # The front seen from outside: her right is on the left of the picture. One cell of a 4 by 2 atlas.
        for loop, (x, y) in zip(f.loops, ((i + 1, j), (i + 1, j + 1), (i, j + 1), (i, j))):
            loop[m.uv].uv = ((1.0 - x / size) / 4, 1.0 - (1.0 - y / size) / 2)
m._finish(list(grid.values()), "face")
m.done()

m = Maker("Hair")
for x, drop, width, lean in ((-0.062, 0.062, 0.02, -0.012), (-0.038, 0.047, 0.0205, 0.002), (-0.012, 0.038, 0.0195, 0.01), (0.014, 0.044, 0.02, -0.004), (0.04, 0.052, 0.0205, 0.004), (0.064, 0.064, 0.0195, 0.012)):
    points, radii = [], []
    for k in range(6):
        t = k / 5
        b = 1.0 - t * drop / 0.062
        xx = x + lean * t
        yy = math.sqrt(max(0.0, (R - 0.003) ** 2 - xx ** 2 - (R * 0.76 * b) ** 2))
        points.append(C + Vector((xx, yy, R * 0.76 * b)))
        radii.append(width * (0.72, 0.68, 0.6, 0.47, 0.28, 0.03)[k])
    m.tube(points, radii, HAIR, 8)
for s in (-1, 1):
    m.tube([C + Vector((0.068 * s, 0.05, 0.025)), C + Vector((0.076 * s, 0.058, -0.015)), C + Vector((0.081 * s, 0.071, -0.055)), C + Vector((0.076 * s, 0.076, -0.095))], [0.011, 0.0145, 0.012, 0.0015], HAIR, 8)
m.done()

m = Maker("Dress")
m.rod((0, -0.004, 0.035), (0, -0.004, 0.115), 0.056, 0.027, CREAM, 24)
m.tube([(math.cos(t) * 0.0555, -0.004 + math.sin(t) * 0.0555, 0.0375) for t in [k * math.tau / 24 for k in range(24)]], 0.0055, TEAL, 6, True)
m.ball((0.026, 0.009, 0.013), (0, 0.032, 0.1), CORAL, None, lambda p: Vector((p.x, p.y, 0.1 + (p.z - 0.1) * (0.35 + abs(p.x) / 0.02))), 16, 8)
m.done()
for s, side in ((-1, "L"), (1, "R")):
    m = Maker("Hand_" + side, (0.034 * s, 0.0, 0.098))
    m.tube([(0.03 * s, 0.0, 0.1), (0.05 * s, 0.006, 0.088), (0.064 * s, 0.012, 0.075)], [0.0125, 0.0135, 0.0145], CREAM, 10)
    m.ball(0.0125, (0.069 * s, 0.014, 0.069), SKIN, None, None, 14, 10)
    m.done()
    m = Maker("Foot_" + side, (0.022 * s, 0.0, 0.04))
    m.rod((0.022 * s, 0.0, 0.045), (0.022 * s, 0.004, 0.018), 0.0115, 0.012, SKIN, 12)
    m.ball((0.016, 0.022, 0.012), (0.022 * s, 0.01, 0.012), CORAL, None, None, 14, 10)
    m.done()

m = Maker("Stage0")
for turn in (0.65, -0.65):
    m.box((0.036, 0.0035, 0.011), C + Vector((-0.058, 0.076, 0.071)), "f6d9a8", (-0.75, turn, 0.55), 0.0015)
m.done()
m = Maker("Stage1")
m.box((0.034, 0.02, 0.026), C + Vector((0.066, 0.034, 0.083)), "e0b23c", (-0.3, 0.55, 0.3), 0.004)
m.done()
m = Maker("Stage2")
for s in (-1, 1):
    m.tube([C + Vector((0.036 * s + math.cos(t) * 0.026, 0.1 - abs(math.cos(t) + s) * 0.004, -0.012 + math.sin(t) * 0.024)) for t in [k * math.tau / 24 for k in range(24)]], 0.0026, NAVY, 6, True)
m.tube([C + Vector((-0.0105, 0.1, -0.009)), C + Vector((0, 0.103, -0.006)), C + Vector((0.0105, 0.1, -0.009))], 0.0022, NAVY, 6)
m.done()
m = Maker("Stage3")
for s in (-1, 1):
    m.tube([C + Vector((0.036 * s + math.cos(t) * 0.026, 0.1 - abs(math.cos(t) + s) * 0.004, -0.012 + math.sin(t) * 0.024)) for t in [k * math.tau / 24 for k in range(24)]], 0.0024, "c9a227", 6, True)
m.tube([C + Vector((-0.0105, 0.1, -0.009)), C + Vector((0, 0.103, -0.006)), C + Vector((0.0105, 0.1, -0.009))], 0.002, "c9a227", 6)
m.rod(C + Vector((0, -0.005, 0.092)), C + Vector((0, -0.005, 0.122)), 0.056, 0.05, NAVY, 24)
m.box((0.15, 0.15, 0.007), C + Vector((0, -0.005, 0.126)), NAVY, (0, 0, 0.35), 0.002)
m.tube([C + Vector((0, -0.005, 0.131)), C + Vector((0.055, 0.02, 0.131)), C + Vector((0.083, 0.034, 0.122)), C + Vector((0.085, 0.036, 0.09))], 0.002, "f2c230", 6)
m.rod(C + Vector((0.085, 0.036, 0.092)), C + Vector((0.085, 0.036, 0.064)), 0.004, 0.008, "f2c230", 10)
m.done()
export(OUT / "characters/blubi/blubi.glb")

# --- What ends up on the floor, and the duster. Origins on the ground.
MODELS = OUT / "models"
start()
m = Maker("sock")
m.tube([(-0.07, 0, 0.024), (-0.02, 0.004, 0.026), (0.03, 0.0, 0.028), (0.055, 0.028, 0.026), (0.058, 0.07, 0.024), (0.055, 0.1, 0.02)], [0.03, 0.028, 0.03, 0.033, 0.03, 0.018], "e8e4da", 14)
m.tube([(-0.075, 0, 0.024), (-0.055, 0.001, 0.0245)], [0.032, 0.0315], "d9534a", 14)
m.tube([(-0.044, 0.002, 0.025), (-0.036, 0.003, 0.0255)], [0.0305, 0.0302], "d9534a", 14)
for v in m.bm.verts:
    v.co.z *= 0.62
m.done()
export(MODELS / "mess_sock.glb")
start()
m = Maker("can")
m.rod((-0.05, 0, 0.033), (0.05, 0, 0.033), 0.031, 0.031, "e2562f", 24)
m.rod((-0.058, 0, 0.033), (-0.05, 0, 0.033), 0.025, 0.031, "b9c0c6", 24)
m.rod((0.05, 0, 0.033), (0.058, 0, 0.033), 0.031, 0.025, "b9c0c6", 24)
m.rod((-0.012, 0, 0.033), (0.012, 0, 0.033), 0.0318, 0.0318, "ffe9c4", 24)
m.ball((0.05, 0.035, 0.0015), (0.085, 0.02, 0.001), "7a3413", None, None, 18, 6)
m.done()
export(MODELS / "mess_can.glb")
start()
import random
random.seed(4)
m = Maker("paper")
for at, size in (((0, 0, 0.034), 0.036), ((0.075, 0.03, 0.026), 0.028), ((-0.03, 0.075, 0.022), 0.024)):
    made = bmesh.ops.create_icosphere(m.bm, subdivisions=2, radius=size, matrix=Matrix.Translation(at))["verts"]
    for v in made:
        v.co = Vector(at) + (v.co - Vector(at)) * random.uniform(0.76, 1.08)
    m._finish(made, "f1eee4", False)
m.done()
export(MODELS / "mess_paper.glb")
start()
m = Maker("peel")
for k in range(4):
    t = k * math.tau / 4 + 0.4
    d = Vector((math.cos(t), math.sin(t), 0))
    m.tube([Vector((0, 0, 0.05)), d * 0.025 + Vector((0, 0, 0.042)), d * 0.06 + Vector((0, 0, 0.02)), d * 0.1 + Vector((0, 0, 0.006)), d * 0.125 + Vector((0, 0, 0.007))], [0.009, 0.014, 0.018, 0.013, 0.002], "f5cf3d", 8)
m.rod((0, 0, 0.045), (0.004, 0, 0.078), 0.009, 0.005, "8a6a24", 8)
m.done()
export(MODELS / "mess_peel.glb")
start()
m = Maker("cup")
m.rod((-0.04, 0, 0.041), (0.06, 0, 0.034), 0.041, 0.03, "f7f4ec", 24)
m.rod((-0.01, 0, 0.039), (0.025, 0, 0.0365), 0.0375, 0.0345, "4f9a8f", 24)
m.rod((-0.052, 0, 0.0415), (-0.04, 0, 0.041), 0.043, 0.043, "3a3f46", 24)
m.ball((0.06, 0.045, 0.0015), (-0.095, 0.01, 0.001), "5a3a22", None, None, 20, 6)
m.done()
export(MODELS / "mess_cup.glb")
start()
m = Maker("fish")
m.ball((0.05, 0.022, 0.03), (0, 0, 0.031), "ff9a5a", None, None, 20, 12)
for s in (-1, 1):
    m.ball((0.02, 0.005, 0.017), (-0.058, 0, 0.031 + 0.013 * s), "ff7a4a", None, None, 12, 8)
    m.ball(0.0055, (0.031, 0.0185 * s, 0.037), "27344d", None, None, 10, 8)
m.ball((0.018, 0.004, 0.014), (-0.002, 0, 0.062), "ff7a4a", None, None, 12, 8)
m.done()
export(MODELS / "mess_fish.glb")
start()
m = Maker("duster")
m.rod((0, 0, 0), (0, 0, 0.15), 0.033, 0.033, "2f86c9", 28)
m.rod((0, 0, 0.055), (0, 0, 0.11), 0.0335, 0.0335, "f4f6f7", 28)
m.rod((0, 0, 0.15), (0, 0, 0.172), 0.033, 0.014, "c4cbd1", 28)
m.rod((0, 0, 0.172), (0, 0, 0.192), 0.013, 0.013, "23272b", 16)
m.box((0.018, 0.045, 0.012), (0, 0.012, 0.198), "23272b", (0.25, 0, 0), 0.003)
m.rod((0, 0.02, 0.188), (0, 0.12, 0.188), 0.0022, 0.0022, "e2562f", 8)
m.done()
export(MODELS / "tool_air_duster.glb")
