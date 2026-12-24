"""Builds assets/characters/hiyori/: the courier's model and textures.

blender -b --factory-startup --python tools/blender/build_hiyori.py -- <Henge_MizunashiHiyori folder>

Source: Mizunashi Hiyori by HENGE (CC0: CC0_FBX and CC0_Textures), booth.pm/ja/items/6120660.
Bones and face shapes are renamed to the crew's, so game/figure.gd moves her. The front is +Y here.
"""
import sys, pathlib
import bpy, bmesh
import numpy as np
from mathutils import Matrix, Vector

SRC = pathlib.Path(sys.argv[sys.argv.index("--") + 1])
OUT = pathlib.Path(__file__).resolve().parents[2] / "assets/characters/hiyori"
# object -> (name in the game, share of triangles kept)
PARTS = {
    "a_Face_Hiyori": ("Face", 1.0), "a_Hair_Hiyori": ("Hair", 1.0), "b_Body_Hiyori": ("Skin", 0.8),
    "COS_mh_belt": ("Belt", 1.0), "COS_mh_gaiter": ("Gaiter", 1.0), "COS_mh_inner.001": ("Inner", 0.8),
    "COS_mh_inner.002": ("Tights", 0.8), "COS_mh_pants.001": ("Shorts", 1.0), "COS_mh_pants.002": ("Pants", 1.0),
    "COS_mh_shoes.001": ("Boots", 0.45), "COS_mh_top.001": ("Jacket", 0.9), "COS_mh_top.002": ("Cuffs", 1.0),
    "COS_mhac_cap.001": ("Cap", 1.0), "COS_mhac_cap.002": ("Goggles", 0.45), "COS_mhac_globe": ("Gloves", 0.45),
}
# The source picture of each material slot -> (material in the game, texture file)
PICTURES = {"View1": ("hair", "hair"), "View2": ("cloth", "wear"), "View3": ("gear", "Bag"), "View4": ("face", "Face")}
SHAPES = {
    "open": "vrc.v_aa", "oh": "vrc.v_oh", "blink": "blend_face_eye_blink", "smile_eye": "blend_face_eye_joy",
    "smile": "blend_face_mouth_joy", "sad": "blend_face_eye_sorrow", "angry": "blend_face_eye_angry",
}
EYES = 1.47  # Metres: the crew's eye height, so she is as tall as the adults she works beside.
HEAD = 0.93  # A slightly smaller head reads as more grown-up (the model's own menu does the same).


def activate(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=str(SRC / "CC0_FBX/mizunashi2024.fbx"))
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
for o in list(bpy.data.objects):
    if o != rig and o.name not in PARTS:
        bpy.data.objects.remove(o)
meshes = [o for o in bpy.data.objects if o.type == "MESH"]
assert len(meshes) == len(PARTS), [o.name for o in meshes]

# --- Face shapes: keep the ones the game uses, with its names.
for o in meshes:
    keys = o.data.shape_keys
    if not keys:
        continue
    if o.name != "a_Face_Hiyori":
        o.shape_key_clear()
        continue
    missing = [v for v in SHAPES.values() if v not in keys.key_blocks]
    assert not missing, missing
    for block in list(keys.key_blocks)[1:]:
        if block.name not in SHAPES.values():
            o.shape_key_remove(block)
    for new, old in SHAPES.items():
        keys.key_blocks[old].name = new

# --- Everything to world space, turned to face +Y and sized by the eyes.
bpy.context.view_layer.update()
worlds = {o: o.matrix_world.copy() for o in meshes + [rig]}
eye = (worlds[rig] @ rig.data.bones["Eye_L"].head_local).z
toe = worlds[rig] @ rig.data.bones["Toe.L"].head_local
foot = worlds[rig] @ rig.data.bones["Foot.L"].head_local
front = Matrix.Rotation(3.141592653589793, 4, "Z") if toe.y < foot.y else Matrix.Identity(4)
move = Matrix.Scale(EYES / eye, 4) @ front
for o in meshes + [rig]:
    o.parent = None
    o.matrix_world = Matrix.Identity(4)
    if o.type == "MESH" and o.data.shape_keys:
        o.data.transform(move @ worlds[o], shape_keys=True)
    else:
        o.data.transform(move @ worlds[o])
    if (move @ worlds[o]).determinant() < 0 and o.type == "MESH":
        o.data.flip_normals()

# --- A slightly smaller head, about the top of the neck.
pivot = rig.data.bones["Head"].head_local.copy()
heads = {"Head"} | {b.name for b in rig.data.bones["Head"].children_recursive}
for o in meshes:
    names = {g.index: g.name for g in o.vertex_groups}
    share = []
    for v in o.data.vertices:
        total = sum(g.weight for g in v.groups)
        share.append(sum(g.weight for g in v.groups if names[g.group] in heads) / total if total else 0.0)
    blocks = [b.data for b in o.data.shape_keys.key_blocks] if o.data.shape_keys else []
    for data in [o.data.vertices] + blocks:
        for i, point in enumerate(data):
            point.co = pivot + (point.co - pivot) * (1.0 - (1.0 - HEAD) * share[i])
activate(rig)
bpy.ops.object.mode_set(mode="EDIT")
for b in rig.data.edit_bones:
    if b.name in heads:
        b.use_connect = False
        if b.name != "Head":
            b.head = pivot + (b.head - pivot) * HEAD
        b.tail = pivot + (b.tail - pivot) * HEAD
bpy.ops.object.mode_set(mode="OBJECT")

# --- Skin under the clothes goes, by the author's own mask: it would poke through.
mask = bpy.data.images.load(str(SRC / "CC0_Textures/body_mask1.png"))
w, h = mask.size
pixels = np.array(mask.pixels[:], dtype=np.float32).reshape(h, w, 4)[:, :, 0]
skin = bpy.data.objects["b_Body_Hiyori"]
bm = bmesh.new()
bm.from_mesh(skin.data)
uv = bm.loops.layers.uv.active
hidden = []
for f in bm.faces:
    centre = sum((l[uv].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
    if pixels[int(centre.y % 1.0 * (h - 1)), int(centre.x % 1.0 * (w - 1))] < 0.5:
        hidden.append(f)
bmesh.ops.delete(bm, geom=hidden, context="FACES")
bm.to_mesh(skin.data)
bm.free()


def plain(name):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    return m


# --- One material per texture, by name; faces of effects the game never shows are dropped.
for o in meshes:
    kinds = []
    for slot in o.data.materials:
        found = [v for k, v in PICTURES.items() if slot and k in slot.name]
        kinds.append(found[0][0] if found else "")
    bm = bmesh.new()
    bm.from_mesh(o.data)
    drop = [f for f in bm.faces if not kinds[f.material_index]]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    used = sorted({kinds[f.material_index] for f in bm.faces})
    for f in bm.faces:
        f.material_index = used.index(kinds[f.material_index])
    print("MATERIALS", o.name, [s.name for s in o.data.materials], "->", used, "dropped", len(drop))
    bm.to_mesh(o.data)
    bm.free()
    o.data.materials.clear()
    for kind in used:
        o.data.materials.append(plain(kind))

# --- Bones named like the crew's.
FINGERS = ("Index", "Middle", "Ring", "Little", "Thumb")
for bone in rig.data.bones:
    name = bone.name.replace("Upper Arm", "UpperArm").replace("Lower Arm", "LowerArm").replace("Upper Leg", "UpperLeg").replace("Lower Leg", "LowerLeg")
    for finger in FINGERS:
        name = name.replace(finger + " ", finger)
    for side in ("L", "R"):
        if name.endswith("." + side):
            name = name[:-2] + "_" + side
    if name != bone.name:
        old = bone.name
        bone.name = name
        for o in meshes:
            if old in o.vertex_groups:
                o.vertex_groups[old].name = name

total = 0
for o in meshes:
    name, ratio = PARTS[o.name]
    o.name = o.data.name = name
    o.parent = rig
    for m in list(o.modifiers):
        o.modifiers.remove(m)
    if ratio < 1.0:
        activate(o)
        m = o.modifiers.new("less", "DECIMATE")
        m.ratio = ratio
        bpy.ops.object.modifier_apply(modifier="less")
    o.modifiers.new("Armature", "ARMATURE").object = rig
    o.data.calc_loop_triangles()
    total += len(o.data.loop_triangles)
    print("PART", name, len(o.data.loop_triangles))
print("TRIANGLES", total)

OUT.mkdir(parents=True, exist_ok=True)
for kind, picture in PICTURES.values():
    name = "Face" if picture == "Face" else picture
    image = bpy.data.images.load(str(SRC / f"CC0_Textures/mizunashi_20240621_subs_{name}_2048_AlbedoTransparency.png"))
    image.scale(1024, 1024)
    image.filepath_raw = str(OUT / f"{kind}.webp")
    image.file_format = "WEBP"
    image.save(quality=90)
bpy.ops.export_scene.gltf(filepath=str(OUT / "hiyori.glb"), export_format="GLB", export_yup=True, export_image_format="NONE", export_animations=False, export_morph_normal=False, export_apply=False)
print("SAVED", (OUT / "hiyori.glb").stat().st_size // 1024, "KB")
