"""Renders the exported GLBs, to review them without opening the game.

    blender -b --python tools/blender/render.py -- OUT.png VIEW [ids...]

VIEW is `bench` (a full rig assembled on its connectors), `rack`, `node` (an open 4U server with its cards),
or `sheet` (the ids side by side, larger ones sized to the picture).
"""
import math, os, sys
import bpy
from mathutils import Matrix, Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit
from build_parts import BOARD_AT, FAN_AT, NODE_SEATS, PSU_AT, SEATS, SSD_AT, U, path_of

MM = 0.001


def load(name, at=(0, 0, 0), yaw=0.0, pitch=0.0):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path_of(name))
    new = set(bpy.data.objects) - before
    root = bpy.data.objects.new(name + "_holder", None)
    bpy.context.collection.objects.link(root)
    for o in new:
        if o.type == "MESH":
            o.data.color_attributes[0].name = "Color"
            for slot in o.material_slots:
                slot.material = kit.material(slot.material.name.split(".")[0])
        if o.parent is None:
            o.parent = root
    root.matrix_world = Matrix.Translation(Vector(at) * MM) @ kit.rot("Z", yaw) @ kit.rot("X", pitch)
    bpy.context.view_layer.update()
    return new


def bounds(objs):
    pts = [o.matrix_world @ Vector(c) for o in objs if o.type == "MESH" for c in o.bound_box]
    return [min(p[i] for p in pts) for i in range(3)], [max(p[i] for p in pts) for i in range(3)]


def camera(eye, target, lens=50):
    cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    bpy.context.collection.objects.link(cam)
    cam.data.lens, cam.data.clip_start = lens, 0.01
    cam.location = eye
    cam.rotation_euler = (Vector(target) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam


def frame(lo, hi, direction, lens=60, margin=1.06):
    """Puts the camera along `direction`, just far enough to fit the box."""
    lo, hi, d = Vector(lo), Vector(hi), Vector(direction).normalized()
    centre = (lo + hi) / 2
    side = d.cross(Vector((0, 0, 1))).normalized()
    up = side.cross(d)
    tx, ty = 18.0 / lens / margin, 18.0 / lens * 9 / 16 / margin
    dist = 0
    for i in range(8):
        v = Vector([(lo, hi)[i >> k & 1][k] for k in range(3)]) - centre
        dist = max(dist, abs(v.dot(side)) / tx + v.dot(d), abs(v.dot(up)) / ty + v.dot(d))
    camera(centre + d * dist, centre, lens)


def area(at, target, size, watts):
    light = bpy.data.objects.new("Light", bpy.data.lights.new("Light", "AREA"))
    light.data.energy, light.data.size, light.location = watts, size, at
    light.rotation_euler = (Vector(target) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(light)


out, view, *ids = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
world = scene.world = bpy.data.worlds.new("World")
world.use_nodes = True
env = world.node_tree.nodes.new("ShaderNodeTexEnvironment")
env.image = bpy.data.images.load(os.path.join(kit.TEX, "workshop.hdr"))
world.node_tree.links.new(env.outputs["Color"], world.node_tree.nodes["Background"].inputs["Color"])
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.7
span = 1.0
if view == "bench":
    load("prop_test_bench")
    b = Vector(BOARD_AT)
    load("mobo_plinth_duo", b)
    for slot, name in (("cpu", "cpu_workhorse_8"), ("cooler", "cooler_tower_dual"), ("ram0", "ram_tally_16"), ("ram1", "ram_tally_16"),
                       ("gpu0", "gpu_varro_apex40"), ("gpu1", "gpu_varro_surge12")):
        load(name, b + Vector(SEATS[slot]))
    load("psu_hearth_1200", PSU_AT)
    load("ssd_burrow_1tb", SSD_AT, -90)
    load("fan_breeze_120", FAN_AT, -90)
    camera((-0.1, -0.95, 0.75), (0.02, 0, 0.05), 42)
elif view in ("rack", "node"):
    def node(at, cards):
        load("server_node_4u_gpu", at)
        for seat, card in zip(NODE_SEATS, cards):
            if card:
                load(card, Vector(at) + Vector(seat))
    h80, m60 = "accel_verdant_h80", "accel_cinder_m60"
    if view == "rack":
        load("rack_corbel_n4")
        front = lambda unit: (0, -391.5, 90 + (unit - 1) * U)
        node(front(5), (h80, h80, h80, h80))
        node(front(10), (m60, m60, None, None))
        load("server_node_2u", front(15))
        load("server_node_2u", front(17))
        load("server_node_1u", front(20))
        load("server_node_1u", front(21))
        load("prop_net_switch", front(25))
        for unit in (19, 22, 23, 24):
            load("rack_blank", front(unit))
    else:
        node((0, 0, 0), (h80, h80, m60, m60))
    lo, hi = bounds(bpy.data.objects)
    span = max(hi[i] - lo[i] for i in range(3))
    frame(lo, hi, (-0.45, -1.0, 0.3) if view == "rack" else (-0.35, -0.8, 0.95))
else:
    x, objects = 0.0, []
    for name in ids:
        yaw = {"gpu": 90, "accel": 90, "ram": 12, "psu": 28, "ssd": 15, "cpu": 15, "mobo": 0}.get(name.split("_")[0], 25)
        if os.environ.get("BACK"):
            yaw += 180
        objs = load(name, (0, 0, 0), yaw, 62 if name.startswith("mobo") else 0)
        lo, hi = bounds(objs)
        root = bpy.data.objects[name + "_holder"]
        root.matrix_world = Matrix.Translation((x - lo[0], -lo[1], -lo[2])) @ root.matrix_world
        x += (hi[0] - lo[0]) * 1.1
        objects += objs
    bpy.context.view_layer.update()
    lo, hi = bounds(objects)
    span = max(hi[i] - lo[i] for i in range(3))
    frame(lo, hi, (-0.12, -1.0, 0.5))
floor = bpy.data.meshes.new("Floor")
floor.from_pydata([(-20, -20, 0), (20, -20, 0), (20, 20, 0), (-20, 20, 0)], [], [(0, 1, 2, 3)])
plane = bpy.data.objects.new("Floor", floor)
bpy.context.collection.objects.link(plane)
paint = bpy.data.materials.new("Floor")
paint.use_nodes = True
paint.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.17, 0.18, 0.19, 1)
floor.materials.append(paint)
middle = (Vector(lo) + Vector(hi)) / 2 if view != "bench" else Vector((0, 0, 0))
area(middle + Vector((-1.0, -1.3, 1.4)) * span, middle, span * 0.8, 60 * span * span)
area(middle + Vector((1.2, 0.4, 1.0)) * span, middle, span * 0.5, 25 * span * span)
scene.render.engine = "CYCLES" if os.environ.get("CYCLES") else "BLENDER_EEVEE"
if scene.render.engine == "CYCLES":
    scene.cycles.samples = 96
    scene.cycles.use_denoising = True
else:
    scene.eevee.use_raytracing = True
    scene.eevee.taa_render_samples = 16
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.render.resolution_x, scene.render.resolution_y = 1600, 900
scene.render.filepath = out
bpy.ops.render.render(write_still=True)
print("RENDERED", out)
