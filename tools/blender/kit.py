"""Mesh kit for build_parts.py: analytic primitives, vertex-baked colour and occlusion, GLB export.

Units are millimetres, Blender axes (Z up, +Y is the rear). glTF turns that into Godot's
(x, z, -y). Colour lives in the vertices so each model needs only a few surfaces.
"""
import json, math, os, shutil, struct, tempfile, time
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
MODELS = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "models"))
TEX = os.path.join(MODELS, "textures")
ATLAS = json.load(open(os.path.join(HERE, "atlas.json")))
TILE = 40.0  # mm covered by one repeat of the tiling textures
MM = 0.001

# family: factor, metallic, roughness, base texture, orm texture, normal texture, emissive colour
# "factor" scales the vertex colour: 8-bit colours need it to resolve near-black plastics.
FAMILIES = {
    "plastic_dark": (0.2, 0.0, 0.55, None, None, "grain_n", None),
    "plastic_light": (1.0, 0.0, 0.5, None, None, "grain_n", None),
    "gloss": (0.2, 0.0, 0.22, None, None, None, None),
    "metal_brushed": (1.0, 1.0, 1.0, None, "brushed_orm", "brushed_n", None),
    "metal_cast": (1.0, 1.0, 1.0, None, "cast_orm", "grain_n", None),
    "metal_polished": (1.0, 1.0, 0.2, None, None, None, None),
    "label": (1.0, 0.0, 0.42, "labels", None, None, None),
    "label_metal": (1.0, 1.0, 0.33, "labels", None, None, None),
    "pcb_b1": (1.0, 0.0, 0.38, "pcb_b1", None, None, None),
    "pcb_duo": (1.0, 0.0, 0.38, "pcb_duo", None, None, None),
    "pcb_cinder": (1.0, 0.0, 0.38, "pcb_cinder", None, None, None),
    "pcb_tile": (1.0, 0.0, 0.38, "pcb_tile", None, None, None),
    # led_* surfaces are lit only while the rig is powered (BenchView swaps them).
    "led_label": (1.0, 0.0, 0.3, "labels", None, None, (1, 1, 1)),
    "led_white": (0.04, 0.0, 0.3, None, None, None, (0.8, 0.9, 1.0)),
    "led_blue": (0.04, 0.0, 0.3, None, None, None, (0.1, 0.55, 1.0)),
    "led_red": (0.04, 0.0, 0.3, None, None, None, (1.0, 0.12, 0.06)),
    "led_green": (0.04, 0.0, 0.3, None, None, None, (0.1, 1.0, 0.3)),
    "led_lime": (0.04, 0.0, 0.3, None, None, None, (0.4, 1.0, 0.03)),
    "led_violet": (0.04, 0.0, 0.3, None, None, None, (0.5, 0.2, 1.0)),
    "led_amber": (0.04, 0.0, 0.3, None, None, None, (1.0, 0.55, 0.12)),
}

# name: family, linear colour
MATS = {
    "black": ("plastic_dark", (0.022, 0.023, 0.025)), "charcoal": ("plastic_dark", (0.05, 0.052, 0.056)),
    "rubber": ("plastic_dark", (0.012, 0.012, 0.012)), "hole": ("plastic_dark", (0.003, 0.003, 0.003)),
    "slot": ("plastic_dark", (0.03, 0.031, 0.034)), "blade": ("gloss", (0.028, 0.03, 0.033)),
    "grey": ("plastic_light", (0.2, 0.21, 0.22)), "white": ("plastic_light", (0.72, 0.72, 0.69)),
    "blade_light": ("plastic_light", (0.42, 0.45, 0.47)), "tan": ("plastic_light", (0.4, 0.27, 0.15)),
    "blue": ("plastic_light", (0.03, 0.12, 0.33)), "red": ("plastic_light", (0.4, 0.025, 0.02)),
    "yellow": ("plastic_light", (0.7, 0.42, 0.03)), "green": ("plastic_light", (0.03, 0.2, 0.08)),
    "blade_red": ("plastic_light", (0.36, 0.022, 0.016)), "lime": ("plastic_light", (0.2, 0.46, 0.008)),
    "violet": ("plastic_light", (0.2, 0.07, 0.5)), "zinc": ("plastic_light", (0.46, 0.47, 0.48)),
    "bezel": ("plastic_light", (0.075, 0.078, 0.085)), "chip": ("gloss", (0.014, 0.014, 0.016)), "glass": ("gloss", (0.01, 0.012, 0.015)),
    "alu": ("metal_brushed", (0.8, 0.81, 0.82)), "steel": ("metal_brushed", (0.55, 0.56, 0.57)),
    "dark_alu": ("metal_brushed", (0.09, 0.092, 0.1)), "gun": ("metal_brushed", (0.2, 0.21, 0.225)),
    "anod_blue": ("metal_brushed", (0.05, 0.2, 0.5)), "anod_red": ("metal_brushed", (0.52, 0.035, 0.03)),
    "anod_lime": ("metal_brushed", (0.22, 0.5, 0.02)), "anod_violet": ("metal_brushed", (0.24, 0.1, 0.6)),
    "champagne": ("metal_brushed", (0.8, 0.56, 0.27)),
    "tray": ("metal_cast", (0.3, 0.31, 0.33)), "cast": ("metal_cast", (0.5, 0.51, 0.52)), "powder": ("metal_cast", (0.055, 0.057, 0.062)),
    "nickel": ("metal_polished", (0.78, 0.77, 0.74)), "copper": ("metal_polished", (0.9, 0.42, 0.24)),
    "gold": ("metal_polished", (0.95, 0.66, 0.28)), "tin": ("metal_polished", (0.62, 0.63, 0.64)),
    **{f: (f, (1, 1, 1)) for f in FAMILIES if f.startswith(("label", "pcb", "led"))},
}


def rot(axis, deg):
    return Matrix.Rotation(math.radians(deg), 4, axis)


class Part:
    def __init__(self, name):
        self.name, self.verts, self.faces, self.mats, self.uvs = name, [], [], [], []
        self.stack, self.ports, self.rotors = [Matrix()], [], []

    # --- placement ---
    def at(self, x=0, y=0, z=0, *rots):
        m = Matrix.Translation((x, y, z))
        for r in rots:
            m = m @ r
        self.stack.append(self.stack[-1] @ m)
        return self

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.stack.pop()

    def add(self, verts, faces, mat, uvs=None):
        base, m = len(self.verts), self.stack[-1]
        self.verts += [m @ Vector(v) for v in verts]
        for i, f in enumerate(faces):
            self.faces.append([base + k for k in f])
            self.mats.append(mat)
            self.uvs.append(uvs[i] if uvs else None)

    def port(self, name, at, out, wide):
        """A connector: glTF Y points out along the cable, X along the wide side."""
        z, x = Vector(out).normalized(), Vector(wide).normalized()
        m = Matrix((x, z.cross(x), z)).transposed().to_4x4()
        self.ports.append((name, self.stack[-1] @ Matrix.Translation(at) @ m))

    # --- primitives ---
    def box(self, size, at, mat, ch=0.0):
        """Box standing on `at` (centre of its underside), with a one-step chamfer."""
        hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
        cx, cy, cz = at[0], at[1], at[2] + hz
        ch = min(ch, hx * 0.95, hy * 0.95, hz * 0.95)
        if ch <= 0:
            v = [(cx + sx * hx, cy + sy * hy, cz + sz * hz) for sz in (-1, 1) for sy in (-1, 1) for sx in (-1, 1)]
            f = [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)]
            thin, middle, _ = sorted(size)
            if thin <= 0.5 and middle > 4 * thin:
                # The four edge faces of a contact pad or a slit are never visible.
                k = {size[2]: 0, size[1]: 2, size[0]: 4}[thin]
                f = f[k:k + 2]
            return self.add(v, f, mat)
        v, idx = [], {}
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    for a in range(3):
                        o = [hx, hy, hz]
                        for b in range(3):
                            if b != a:
                                o[b] -= ch
                        idx[sx, sy, sz, a] = len(v)
                        v.append((cx + sx * o[0], cy + sy * o[1], cz + sz * o[2]))
        f = []
        for a in range(3):
            b, c = (a + 1) % 3, (a + 2) % 3
            for s in (-1, 1):
                quad = []
                for t, u in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    k = [0, 0, 0]
                    k[a], k[b], k[c] = s, t, u
                    quad.append(idx[k[0], k[1], k[2], a])
                f.append(quad if s > 0 else quad[::-1])
            for t in (-1, 1):
                for u in (-1, 1):
                    k0, k1 = [0, 0, 0], [0, 0, 0]
                    k0[b] = k1[b] = t
                    k0[c] = k1[c] = u
                    k0[a], k1[a] = -1, 1
                    quad = [idx[(*k0, b)], idx[(*k1, b)], idx[(*k1, c)], idx[(*k0, c)]]
                    f.append(quad if t * u < 0 else quad[::-1])
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    tri = [idx[sx, sy, sz, a] for a in range(3)]
                    f.append(tri if sx * sy * sz > 0 else tri[::-1])
        self.add(v, f, mat)

    def sheet(self, at, u, v, nx, ny, mat):
        """A subdivided panel facing u x v. Large flat faces need the grid: with corners only,
        the occlusion baked there would darken the whole face."""
        a, u, v = Vector(at), Vector(u), Vector(v)
        self.add([a + u * (i / nx) + v * (j / ny) for j in range(ny + 1) for i in range(nx + 1)],
                 [(j * (nx + 1) + i, j * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i) for j in range(ny) for i in range(nx)], mat)

    def loft(self, loops, mat, close=False, caps=(False, False)):
        """Skins same-length closed loops. Loops run counter-clockwise seen from the +Z end."""
        n, v, f = len(loops[0]), [p for loop in loops for p in loop], []
        for i in range(len(loops) if close else len(loops) - 1):
            a, b = i * n, ((i + 1) % len(loops)) * n
            f += [(a + k, a + (k + 1) % n, b + (k + 1) % n, b + k) for k in range(n)]
        if caps[0]:
            f.append(tuple(range(n))[::-1])
        if caps[1]:
            f.append(tuple((len(loops) - 1) * n + k for k in range(n)))
        self.add(v, f, mat)

    def lathe(self, profile, mat, seg=24, at=(0, 0, 0), caps=(True, True), close=False):
        """Revolves (radius, z) points about Z, listed bottom to top along the outside."""
        ring = [(math.cos(2 * math.pi * k / seg), math.sin(2 * math.pi * k / seg)) for k in range(seg)]
        self.loft([[(at[0] + r * c, at[1] + r * s, at[2] + z) for c, s in ring] for r, z in profile], mat, close,
                  (False, False) if close else caps)

    def cyl(self, r, h, at, mat, seg=20, ch=0.0):
        self.lathe([(r, 0), (r, h - ch), (r - ch, h)] if ch else [(r, 0), (r, h)], mat, seg, at)

    def disc(self, r, at, mat, seg=10):
        """A flat round mark facing +Z, for screw holes."""
        self.add([(at[0] + r * math.cos(2 * math.pi * k / seg), at[1] + r * math.sin(2 * math.pi * k / seg), at[2]) for k in range(seg)], [tuple(range(seg))], mat)

    def ring(self, r_out, r_in, h, at, mat, seg=48):
        self.lathe([(r_out, 0), (r_out, h), (r_in, h), (r_in, 0)], mat, seg, at, close=True)

    def prism(self, poly, h, at, mat, ch=0.0):
        """Extrudes a polygon along Z, with a chamfered top edge."""
        if sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(poly, poly[1:] + poly[:1])) < 0:
            poly = poly[::-1]
        def inset(d):
            out, n = [], len(poly)
            for i in range(n):
                p, a, b = Vector(poly[i]), Vector(poly[i - 1]), Vector(poly[(i + 1) % n])
                e0, e1 = (p - a).normalized(), (b - p).normalized()
                n0, n1 = Vector((-e0.y, e0.x)), Vector((-e1.y, e1.x))
                m = n0 + n1
                out.append(p + m * (d / max(0.2, m.dot(n0))))
            return out
        levels = [(0, 0), (0, h - ch), (ch, h)] if ch else [(0, 0), (0, h)]
        self.loft([[(at[0] + q[0], at[1] + q[1], at[2] + z) for q in inset(d)] for d, z in levels], mat, False, (True, True))

    def plate_hole(self, w, d, t, r, at, mat, corner=0.0, seg=48, ch=0.0, bore=None):
        """Rectangular plate (rounded corners) with a round through-hole."""
        angles = {2 * math.pi * k / seg for k in range(seg)}
        ca = math.atan2(d, w)
        for base in (ca, math.pi - ca, math.pi + ca, 2 * math.pi - ca):
            angles |= {base, base - 0.05, base + 0.05} if corner else {base}
        angles = sorted(angles)

        def outer(a, inset):
            c, s, hw, hd = abs(math.cos(a)), abs(math.sin(a)), w / 2 - inset, d / 2 - inset
            k = min(hw / max(c, 1e-9), hd / max(s, 1e-9))
            x, y = k * c, k * s
            if corner and x > hw - corner and y > hd - corner:
                # Intersect the ray with the corner arc.
                ox, oy = hw - corner, hd - corner
                b = c * ox + s * oy
                k = b + math.sqrt(max(0, b * b - ox * ox - oy * oy + corner * corner))
            return k
        z = at[2]
        rows = [(1, 0, 0), (1, 0, t - ch), (1, ch, t), (0, -ch, t), (0, 0, t - ch), (0, 0, 0)] if ch else \
            [(1, 0, 0), (1, 0, t), (0, 0, t), (0, 0, 0)]
        self.loft([[(at[0] + math.cos(a) * (outer(a, i) if o else r - i), at[1] + math.sin(a) * (outer(a, i) if o else r - i), z + h)
                    for a in angles] for o, i, h in rows], mat, True)

    def sweep(self, pts, r, mat, seg=8, close=False):
        pts = [Vector(p) for p in pts]
        n, loops, side = len(pts), [], None
        for i, p in enumerate(pts):
            a = pts[i - 1] if i or close else p
            b = pts[(i + 1) % n] if i < n - 1 or close else p
            t = (b - a).normalized()
            if side is None:
                side = t.orthogonal().normalized()
            side = (side - t * side.dot(t)).normalized()
            up = t.cross(side)
            loops.append([p + (side * math.cos(2 * math.pi * k / seg) + up * math.sin(2 * math.pi * k / seg)) * r for k in range(seg)])
        self.loft(loops, mat, close, (not close, not close))

    def quad(self, w, h, at, normal, up, mat, region=None):
        """A decal: `region` names an atlas rectangle. Sits 0.05 mm off the surface."""
        n, u = Vector(normal).normalized(), Vector(up).normalized()
        r, c = u.cross(n), Vector(at) + n * 0.05
        v = [c - r * w / 2 - u * h / 2, c + r * w / 2 - u * h / 2, c + r * w / 2 + u * h / 2, c - r * w / 2 + u * h / 2]
        uv = None
        if region:
            a, b, cc, d = ATLAS[region]
            uv = [[(a, b), (cc, b), (cc, d), (a, d)]]
        self.add(v, [(0, 1, 2, 3)], mat, uv)

    # --- finishing ---
    def build(self, occluder=None):
        """Creates the Blender objects. Returns the parent empty."""
        root = bpy.data.objects.new(self.name, None)
        bpy.context.collection.objects.link(root)
        obj = self._mesh(self.name + "_body", occluder)
        if obj:
            obj.parent = root
        for sub, m in self.rotors:
            blocked = BVHTree.FromPolygons([m.inverted() @ v for v in self.verts], self.faces) if self.verts else None
            o = sub._mesh(sub.name, blocked)
            o.parent = root
            o.matrix_local = scaled(m)
        for name, m in self.ports:
            e = bpy.data.objects.new(name, None)
            e.empty_display_size = 0.01
            bpy.context.collection.objects.link(e)
            e.parent = root
            e.matrix_local = scaled(m)
        return root

    def _mesh(self, name, extra):
        if not self.verts:
            return None
        me = bpy.data.meshes.new(name)
        me.from_pydata([v * MM for v in self.verts], [], self.faces)
        families = []
        for m in self.mats:
            if MATS[m][0] not in families:
                families.append(MATS[m][0])
        for f in families:
            me.materials.append(material(f))
        me.polygons.foreach_set("material_index", [families.index(MATS[m][0]) for m in self.mats])
        me.shade_smooth()
        me.set_sharp_from_angle(angle=math.radians(47))
        me.update()
        uv = me.uv_layers.new(name="UVMap").data
        col = me.color_attributes.new("Color", "BYTE_COLOR", "CORNER").data
        lo = [min(v[i] for v in self.verts) for i in range(3)]
        reach = min(26.0, max(5.0, 0.22 * max(max(v[i] for v in self.verts) - lo[i] for i in range(3))))
        tree = BVHTree.FromPolygons(self.verts, self.faces)
        cache, normals = {}, me.corner_normals
        for poly in me.polygons:
            i, n = poly.index, poly.normal
            axis = max(range(3), key=lambda k: abs(n[k]))
            family, color = MATS[self.mats[i]]
            color, own = [min(1.0, c / FAMILIES[family][0]) for c in color], self.uvs[i]
            glow = self.mats[i].startswith("led")
            for j, li in enumerate(poly.loop_indices):
                vi = me.loops[li].vertex_index
                p = self.verts[vi]
                if own:
                    uv[li].uv = own[j]
                else:
                    uv[li].uv = ((p.y, p.z) if axis == 0 else (p.x, p.z) if axis == 1 else (p.x, p.y))
                    uv[li].uv /= TILE
                nn = normals[li].vector
                key = (vi, round(nn.x, 1), round(nn.y, 1), round(nn.z, 1))
                if key not in cache:
                    centre = poly.center / MM
                    cache[key] = 1.0 if glow else occlusion(tree, extra, p + (centre - p) * 0.04, nn, reach)
                ao = cache[key]
                col[li].color = (color[0] * ao, color[1] * ao, color[2] * ao, 1.0)
        me.color_attributes.active_color = me.color_attributes["Color"]
        obj = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(obj)
        w = obj.modifiers.new("Weighted", "WEIGHTED_NORMAL")
        w.keep_sharp = True
        return obj


def scaled(m):
    out = m.copy()
    out.translation = m.translation * MM
    return out


_dirs = []
for _i in range(28):
    _u, _a = (_i + 0.5) / 28, _i * 2.399963
    _dirs.append((math.sqrt(_u) * math.cos(_a), math.sqrt(_u) * math.sin(_a), math.sqrt(1 - _u)))


def occlusion(tree, extra, p, n, reach):
    """Cosine-weighted ambient occlusion, 0.25 (buried) to 1 (open)."""
    side = n.orthogonal().normalized()
    up = n.cross(side)
    start, hit = p + n * 0.08, 0.0
    for a, b, c in _dirs:
        d = side * a + up * b + n * c
        best = reach
        for t in (tree, extra):
            if t:
                dist = t.ray_cast(start, d, best)[3]
                if dist is not None:
                    best = min(best, dist)
        hit += 1 - best / reach
    return max(0.25, 1 - 0.85 * hit / len(_dirs))


def material(family):
    if family in bpy.data.materials:
        return bpy.data.materials[family]
    factor, metal, rough, base, orm, normal, glow = FAMILIES[family]
    mat = bpy.data.materials.new(family)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]

    def image(name, data):
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(os.path.join(TEX, name + ".png"), check_existing=True)
        node.image.colorspace_settings.name = "Non-Color" if data else "sRGB"
        return node

    def times(a, b):
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        a_in, b_in = [s for s in mix.inputs if s.type == "RGBA"]
        nt.links.new(a, a_in)
        nt.links.new(b, b_in)
        return [s for s in mix.outputs if s.type == "RGBA"][0]
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Color"
    tint = nt.nodes.new("ShaderNodeRGB")
    tint.outputs[0].default_value = (factor, factor, factor, 1)
    out = times(vc.outputs["Color"], tint.outputs[0])
    if base:
        tex = image(base, False)
        out = times(out, tex.outputs["Color"])
    nt.links.new(out, bsdf.inputs["Base Color"])
    bsdf.inputs["Metallic"].default_value = metal
    bsdf.inputs["Roughness"].default_value = rough
    if orm:
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(image(orm, True).outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    if normal:
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(image(normal, True).outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    if glow:
        bsdf.inputs["Emission Color"].default_value = (*glow, 1)
        if base:
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 2.0
    return mat


def export(root, path):
    """Writes a GLB whose materials point at the shared files in textures/."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in [root, *root.children_recursive]:
        o.select_set(True)
    draft = os.path.join(tempfile.mkdtemp(), "part.glb")
    bpy.ops.export_scene.gltf(filepath=draft, export_format="GLB", use_selection=True, export_apply=True, export_yup=True,
                              export_image_format="NONE", export_animations=False, export_vertex_color="ACTIVE",
                              export_all_vertex_colors=False, export_tangents=False, export_normals=True, export_texcoords=True)
    raw = open(draft, "rb").read()
    size = struct.unpack("<I", raw[12:16])[0]
    doc, rest = json.loads(raw[20:20 + size]), raw[20 + size:]
    images, up = [], "../" * (len(os.path.relpath(path, MODELS).replace("\\", "/").split("/")) - 1)

    def tex(name):
        if name not in images:
            images.append(name)
        return {"index": images.index(name)}
    for m in doc.get("materials", []):
        family = m["name"]
        factor, metal, rough, base, orm, normal, glow = FAMILIES[family]
        m.clear()
        pbr = {"baseColorFactor": [factor, factor, factor, 1], "metallicFactor": metal, "roughnessFactor": rough}
        if base:
            pbr["baseColorTexture"] = tex(base)
        if orm:
            pbr["metallicRoughnessTexture"] = tex(orm)
        m.update(name=family, pbrMetallicRoughness=pbr)
        if normal:
            m["normalTexture"] = tex(normal)
        if glow:
            m["emissiveFactor"] = list(glow)
            if base:
                m["emissiveTexture"] = tex(base)
    for key in ("images", "textures", "samplers"):
        doc.pop(key, None)
    if images:
        doc["images"] = [{"uri": up + "textures/%s.png" % n, "name": n} for n in images]
        doc["samplers"] = [{"magFilter": 9729, "minFilter": 9987}]
        doc["textures"] = [{"source": i, "sampler": 0} for i in range(len(images))]
    body = json.dumps(doc, separators=(",", ":")).encode()
    body += b" " * (-len(body) % 4)
    with open(draft, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(body) + len(rest)))
        f.write(struct.pack("<I4s", len(body), b"JSON") + body + rest)
    # Virus scanners briefly lock fresh files, so give the swap a few tries.
    for attempt in range(20):
        try:
            shutil.copyfile(draft, path)
            break
        except OSError:
            if attempt == 19:
                raise
            time.sleep(0.25)
    shutil.rmtree(os.path.dirname(draft), ignore_errors=True)
    tris = sum(len(p.vertices) - 2 for o in root.children_recursive if o.type == "MESH" for p in o.data.polygons)
    return tris, os.path.getsize(path)
