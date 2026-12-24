"""Builds Blubi's bed, tablet and feather duster, out of simple shapes. What ends up on the floor is in build_items.py.

blender -b --factory-startup --python tools/blender/build_mess.py
"""
import math, pathlib
import bpy, bmesh
from mathutils import Vector, Matrix

OUT = pathlib.Path(__file__).resolve().parents[2] / "assets"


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


MODELS = OUT / "models"

# Blubi's bed, tablet and feather duster. She faces +Y, so the headboard is at -Y.
def slab(m, size, at, code, corner=0.16, puff=0.45):
    """A box with rounded corners and a soft edge."""
    push = lambda x, e: math.copysign(abs(x) ** e, x)
    def shape(p):
        ring = math.hypot(p.x, p.y)
        x, y = (push(p.x / ring, corner), push(p.y / ring, corner)) if ring > 1e-6 else (0, 0)
        r = push(ring, 0.3)
        return Vector((at[0] + x * r * size[0] / 2, at[1] + y * r * size[1] / 2, at[2] + push(p.z, puff) * size[2] / 2))
    return m.ball(1.0, (0, 0, 0), code, bend=shape, u=64, v=16)


start()
m = Maker("bed")
for x in (-1, 1):
    for y in (-1, 1):
        m.ball(0.02, (x * 0.15, y * 0.205, 0.018), "d9b277")
slab(m, (0.35, 0.47, 0.045), (0, 0, 0.052), "f8f6fb")
slab(m, (0.325, 0.445, 0.05), (0, 0, 0.09), "fdfcff")
slab(m, (0.345, 0.25, 0.05), (0, 0.105, 0.094), "3a4384")
slab(m, (0.348, 0.035, 0.053), (0, -0.02, 0.094), "c4e2f8")
for x, y in ((-0.1, 0.05), (0.02, 0.09), (0.11, 0.04), (-0.05, 0.15), (0.09, 0.16)):
    m.ball((0.0085, 0.0085, 0.0025), (x, y, 0.1195), "d9b277", u=12, v=8)
m.ball((0.125, 0.045, 0.062), (0, -0.175, 0.165), "e6f2fc", bend=lambda p: Vector((p.x, p.y - (p.z - 0.165) * 0.35, p.z)))
# The headboard is a whale's tail, flattened.
before = set(m.bm.verts)
for s in (-1, 1):
    m.tube([(s * x, -0.228, z) for x, z in ((0.0, 0.215), (0.05, 0.262), (0.1, 0.3), (0.155, 0.325), (0.2, 0.318), (0.225, 0.29))], [0.034, 0.044, 0.045, 0.036, 0.02, 0.004], "5a68b2", 20)
m.tube([(0, -0.228, z) for z in (0.06, 0.12, 0.18, 0.23, 0.26)], [0.085, 0.07, 0.052, 0.045, 0.03], "4a5599", 20)
for v in set(m.bm.verts) - before:
    v.co.y = -0.232 + (v.co.y + 0.228) * 0.35
m.done()
export(MODELS / "blubi_bed.glb")
start()
m = Maker("tablet") # Held upright: its back, with the star, faces +Y.
m.box((0.148, 0.007, 0.1), (0, 0, 0), "f8f6fb")
m.box((0.138, 0.002, 0.09), (0, -0.0032, 0), "20253f")
m.box((0.024, 0.002, 0.024), (0, 0.0036, 0), "d9b277", (0, math.pi / 4, 0))
m.box((0.024, 0.002, 0.024), (0, 0.0036, 0), "d9b277")
m.done()
export(MODELS / "blubi_tablet.glb")
start()
m = Maker("feathers") # Held at the origin, with the feathers up.
m.rod((0, 0, -0.03), (0, 0, 0.075), 0.0042, 0.0042, "d9b277", 10)
for ring, (z, out, size) in enumerate(((0.078, 0.013, 0.017), (0.1, 0.018, 0.02), (0.124, 0.012, 0.018))):
    for k in range(6):
        a = (k + ring * 0.5) * math.tau / 6
        m.ball((size * 0.75, size * 0.75, size), (math.cos(a) * out, math.sin(a) * out, z), "c4e2f8" if (k + ring) % 2 else "8fc3ea", u=12, v=8)
m.ball((0.012, 0.012, 0.02), (0, 0, 0.145), "f8f6fb", u=12, v=8)
m.done()
export(MODELS / "blubi_duster.glb")
