"""Builds what the crew hold in their hands.

blender -b --factory-startup --python tools/blender/build_props.py

Tools: the origin is where the hand closes and +Y (in the game) points at the end that works.
Boards: the origin is the middle, +Y is up the page and +Z comes out of it. The broom starts at the bristles.
"""
import bmesh, bpy, math, pathlib, random
from mathutils import Matrix, Vector

OUT = pathlib.Path(__file__).resolve().parents[2] / "assets/models/props"


class Prop:
    def __init__(self, name):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.name, self.bm, self.codes = name, bmesh.new(), []

    def paint(self, faces, code, smooth=True):
        if code not in self.codes:
            self.codes.append(code)
        for f in faces:
            f.material_index, f.smooth = self.codes.index(code), smooth

    def box(self, size, at, code, bevel=0.003, turn=(0, 0, 0)):
        made = bmesh.ops.create_cube(self.bm, size=1.0)["verts"]
        for v in made:
            v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        if bevel:
            edges = list({e for v in made for e in v.link_edges})
            made = list({v for f in bmesh.ops.bevel(self.bm, geom=edges, offset=bevel, segments=3, profile=0.6, affect="EDGES")["faces"] for v in f.verts})
        from mathutils import Euler
        where = Matrix.Translation(at) @ Euler(turn).to_matrix().to_4x4()
        for v in made:
            v.co = where @ v.co
        self.paint({f for v in made for f in v.link_faces}, code)

    def turned(self, profile, code, at=(0, 0, 0), steps=20, flat=1.0, axis="z"):
        """A turned piece: `profile` is (height, radius) from one end to the other."""
        rings = []
        for h, r in profile:
            ring = []
            for k in range(steps):
                a = k * math.tau / steps
                p = Vector((math.cos(a) * r, math.sin(a) * r * flat, h))
                if axis == "y":
                    p = Vector((p.x, p.z, p.y))
                ring.append(self.bm.verts.new(p + Vector(at)))
            rings.append(ring)
        faces = [self.bm.faces.new((a[k], a[(k + 1) % steps], b[(k + 1) % steps], b[k])) for a, b in zip(rings, rings[1:]) for k in range(steps)]
        faces += [self.bm.faces.new(rings[0]), self.bm.faces.new(rings[-1])]
        self.paint(faces, code)

    def strand(self, a, b, r1, r2, code, steps=5):
        a, b = Vector(a), Vector(b)
        way = (b - a).normalized()
        side = way.orthogonal().normalized()
        up = way.cross(side)
        rings = [[self.bm.verts.new(p + (side * math.cos(k * math.tau / steps) + up * math.sin(k * math.tau / steps)) * r) for k in range(steps)] for p, r in ((a, r1), (b, r2))]
        self.paint([self.bm.faces.new((rings[0][k], rings[0][(k + 1) % steps], rings[1][(k + 1) % steps], rings[1][k])) for k in range(steps)] + [self.bm.faces.new(rings[1])], code)

    def save(self):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        for code in self.codes:
            m = bpy.data.materials.new("gear_" + code)
            m.use_nodes = True
            rgb = [((int(code[i:i + 2], 16) / 255 + 0.055) / 1.055) ** 2.4 for i in (0, 2, 4)]
            m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*rgb, 1)
            m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
            me.materials.append(m)
        o = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(o)
        OUT.mkdir(parents=True, exist_ok=True)
        bpy.ops.export_scene.gltf(filepath=str(OUT / f"{self.name}.glb"), export_format="GLB", export_apply=True)
        print("PROP", self.name, sum(len(p.vertices) - 2 for p in me.polygons))


def broom():
    p, rng = Prop("broom"), random.Random(4)
    p.turned([(0.20, 0.0125), (1.33, 0.0115), (1.345, 0.0135), (1.375, 0.0130), (1.385, 0.006)], "e9b872")
    p.turned([(1.27, 0.0128), (1.345, 0.0140), (1.378, 0.0136), (1.388, 0.006)], "8fd0c2")
    p.turned([(0.165, 0.030), (0.190, 0.031), (0.235, 0.020), (0.285, 0.0165), (0.290, 0.013)], "5fae9f")
    p.box((0.250, 0.048, 0.040), (0, 0, 0.158), "8fd0c2", 0.012)
    p.box((0.254, 0.052, 0.008), (0, 0, 0.144), "ffffff", 0.003)
    for row in range(5):
        for k in range(26):
            x = (k / 25 - 0.5) * 0.232
            y = (row / 4 - 0.5) * 0.034
            p.strand((x, y, 0.145), (x * 1.20 + rng.uniform(-0.004, 0.004), y * 1.9 + rng.uniform(-0.004, 0.004), rng.uniform(0.0, 0.008)), 0.0042, 0.0030, "ffd98a" if (k + row) % 3 else "f2c062")
    p.save()


def duster():
    p, rng = Prop("duster"), random.Random(2)
    p.turned([(-0.062, 0.006), (-0.058, 0.0125), (0.055, 0.0105), (0.075, 0.0125), (0.085, 0.008), (0.24, 0.006)], "ff9fb4")
    for k in range(230):
        t = rng.random()
        a = k * 2.39996
        z = 0.085 + 0.165 * t
        r = 0.052 * math.sin(math.pi * (0.12 + 0.80 * t)) ** 0.7
        way = Vector((math.cos(a), math.sin(a), 0.55 * (t - 0.35)))
        p.strand((0, 0, z), Vector((0, 0, z)) + way * r, 0.011, 0.0035, ("fff4f7", "ffd9e2", "ffffff")[k % 3], 5)
    p.save()


def screwdriver():
    p = Prop("screwdriver")
    p.turned([(-0.058, 0.008), (-0.054, 0.0145), (-0.030, 0.0160), (0.020, 0.0135), (0.034, 0.0100), (0.046, 0.0125), (0.052, 0.008)], "d8352a", steps=12)
    p.turned([(-0.040, 0.0166), (-0.030, 0.0172), (0.005, 0.0158), (0.012, 0.0146)], "33272a", steps=12)
    p.turned([(0.050, 0.0032), (0.140, 0.0032), (0.146, 0.0040), (0.150, 0.0012)], "d9dde2", steps=10)
    p.save()


def tester():
    p = Prop("tester")
    p.box((0.066, 0.030, 0.132), (0, 0, 0.018), "ffd21f", 0.009)
    p.box((0.054, 0.004, 0.036), (0, -0.0155, 0.054), "24362a", 0.002)
    p.box((0.030, 0.002, 0.010), (0.004, -0.0180, 0.055), "9dffb0", 0)
    p.turned([(-0.020, 0.018), (-0.0155, 0.018)], "2b2f36", (0, 0, 0.010), axis="y")
    p.box((0.005, 0.005, 0.026), (0, -0.021, 0.010), "fff6c8", 0.001, (0, 0.6, 0))
    for s, code in ((-1, "d8352a"), (1, "2b2f36")):
        p.turned([(-0.066, 0.005), (-0.046, 0.006)], code, (0.016 * s, 0, 0), 10)
    p.save()


def clipboard():
    p = Prop("clipboard")
    p.box((0.215, 0.006, 0.300), (0, 0, 0), "8a5a3a", 0.004)
    p.box((0.195, 0.004, 0.268), (0, -0.004, -0.010), "fffdf6", 0.001)
    for k in range(9):
        p.box((0.150 - 0.030 * (k % 3), 0.0008, 0.0045), (-0.010 - 0.015 * (k % 3), -0.0064, 0.090 - k * 0.024), "9aa6c4", 0)
        p.box((0.009, 0.0008, 0.009), (-0.086, -0.0064, 0.090 - k * 0.024), "ff9fb4" if k % 2 else "7fc4b0", 0)
    p.box((0.080, 0.014, 0.024), (0, -0.007, 0.134), "c9cdd6", 0.004)
    p.turned([(-0.030, 0.006), (0.030, 0.006)], "9aa0ac", (0, -0.013, 0.126), 12)
    p.save()


def pen():
    p = Prop("pen")
    p.turned([(-0.075, 0.003), (-0.072, 0.0052), (0.050, 0.0052), (0.062, 0.0036), (0.070, 0.0008)], "3f63b5", steps=12)
    p.turned([(-0.078, 0.004), (-0.074, 0.0060), (-0.062, 0.0058)], "c9a24a", steps=12)
    p.save()


def tablet():
    p = Prop("tablet")
    p.box((0.185, 0.009, 0.255), (0, 0, 0), "f4f6fb", 0.004)
    p.box((0.165, 0.002, 0.228), (0, -0.0046, 0.002), "12403f", 0.001)
    for k, (w, code) in enumerate(((0.10, "7fe6d8"), (0.07, "ffffff"), (0.12, "7fe6d8"), (0.06, "ffffff"))):
        p.box((w, 0.001, 0.026), ((0.075 - w / 2) * (-1 if k % 2 else 1), -0.0062, 0.082 - k * 0.042), code, 0)
    p.box((0.150, 0.001, 0.018), (0, -0.0062, -0.092), "35c2b4", 0)
    p.save()


def thermometer():
    p = Prop("thermometer")
    p.box((0.028, 0.040, 0.105), (0, -0.004, -0.004), "2f5f9e", 0.010, (-0.16, 0, 0))
    p.box((0.040, 0.128, 0.046), (0, 0.022, 0.068), "eef3fa", 0.012)
    p.box((0.032, 0.004, 0.030), (0, -0.043, 0.070), "12202c", 0.001, (0.1, 0, 0))
    p.box((0.020, 0.002, 0.010), (0, -0.0455, 0.072), "7fd8ff", 0, (0.1, 0, 0))
    p.turned([(0.080, 0.018), (0.098, 0.020), (0.100, 0.014)], "2f5f9e", (0, 0, 0.070), axis="y")
    p.box((0.010, 0.012, 0.026), (0, 0.028, 0.032), "ffb347", 0.003)
    p.save()


def plug():
    p = Prop("plug")
    p.box((0.013, 0.010, 0.026), (0, 0, 0.030), "dff6ff", 0.001)
    p.box((0.008, 0.002, 0.010), (0, -0.0055, 0.036), "e8c25a", 0)
    p.box((0.016, 0.014, 0.022), (0, 0, 0.010), "2fe0d0", 0.003)
    p.turned([(-0.030, 0.0042), (0.0, 0.0065)], "2fe0d0", steps=12)
    p.save()


for make in (broom, duster, screwdriver, tester, clipboard, pen, tablet, thermometer, plug):
    make()
