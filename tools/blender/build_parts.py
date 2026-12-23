"""Builds every PC part, cable plug and server model of the game.

    blender -b --python tools/blender/build_parts.py -- [ids...] [--render DIR]

Conventions (mm, Z up, +Y is the rear, where the IO ports are):
- A part's origin is where it seats: CPU pads, RAM and PCIe contacts, cold plate, feet.
- PORT_* empties are connectors, SLOT_* empties are seats for other parts.
- FanRotor_* objects spin about their own Z (glTF Y).
"""
import math, os, random, sys
import bpy
from mathutils import Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import MODELS, Part, export, rot

BUILDERS = {}

# Board frame: origin is the centre of the PCB underside. An ATX board lies with its IO edge at +Y
# and its top edge (CPU side) at +X, so PCIe cards run front to back.
PCB = 1.6
SEATS = {"cpu": (77.5, 27, 5.6), "cooler": (77.5, 27, 10.1), "ram0": (77.5, -42, 4.6), "ram1": (77.5, -62, 4.6),
         "gpu0": (-32.5, 32.5, 4.6), "gpu1": (-113.5, 32.5, 4.6), "m2": (-8, 33, PCB)}
HOLES = [(x - 152.5, 122 - y) for x, y in ((6, 34), (163, 34), (299, 34), (6, 238), (163, 238), (299, 238), (6, 160), (299, 160))]


def model(*names):
    def wrap(fn):
        for n in names:
            BUILDERS[n] = fn
        return fn
    return wrap


# --- Shared sub-assemblies ---

def connector(p, cols, rows, at, mat="black", pitch=4.2, h=10.5, clip=True):
    """Male power header: shroud, pin wells and pins. Its mating plane is `h` above `at`."""
    w, d = cols * pitch + 1.6, rows * pitch + 1.6
    with p.at(*at):
        p.box((w, d, h - 1), (0, 0, 0), mat, 0.4)
        for i in range(cols):
            for j in range(rows):
                x, y = (i - (cols - 1) / 2) * pitch, (j - (rows - 1) / 2) * pitch
                p.quad(pitch - 0.7, pitch - 0.7, (x, y, h - 1.0), (0, 0, 1), (0, 1, 0), "hole")
                p.quad(1.1, 1.1, (x, y, h - 0.9), (0, 0, 1), (0, 1, 0), "gold")
        for s in (-1, 1):
            p.box((w, 0.8, 1.2), (0, s * (d / 2 - 0.4), h - 1.2), mat)
            p.box((0.8, d, 1.2), (s * (w / 2 - 0.4), 0, h - 1.2), mat)
        if clip:
            p.box((min(4.5, w * 0.5), 1.4, h * 0.6), (0, -d / 2 - 0.6, h * 0.25), mat, 0.4)


def fan(p, name, size, depth, blades, frame="black", blade="blade", hub="hub_breeze", at=(0, 0, 0), rots=(), open_frame=False, ring=None):
    """Axial fan along local Z, intake side up. Adds a separate rotor object."""
    bore = size / 2 - size * 0.028
    seg = 40 if size > 105 else 28
    with p.at(*at, *rots):
        if not open_frame:
            c, lip = size * 0.07, depth * 0.17
            p.plate_hole(size, size, lip, bore, (0, 0, 0), frame, c, seg, 0.5)
            p.plate_hole(size, size, lip, bore, (0, 0, depth - lip), frame, c, seg, 0.5)
            p.ring(bore + size * 0.016, bore, depth - 2 * lip, (0, 0, lip), frame, seg)
            for sx in (-1, 1):
                for sy in (-1, 1):
                    q = size * 0.4375
                    p.cyl(size * 0.036, depth - 2 * lip, (sx * q, sy * q, lip), frame, 10)
                    for z in (depth, 0.0):
                        with p.at(sx * q, sy * q, z, *([] if z else [rot("X", 180)])):
                            p.disc(size * 0.02, (0, 0, 0.1), "hole", 8)
            if ring:
                p.ring(bore + 0.6, bore - size * 0.02, depth * 0.1, (0, 0, depth * 0.9), ring, 48)
        for a in range(4):
            with p.at(0, 0, 0, rot("Z", 45 + 90 * a), rot("Z", 9)):
                p.box((bore * 0.8, size * 0.035, depth * 0.12), (bore * 0.6, 0, 0), frame, 0.3)
        hub_r = size * 0.165
        p.cyl(hub_r * 1.02, depth * 0.14, (0, 0, 0), frame, 24)
        r = Part(name)
        top = depth * 0.92
        r.lathe([(hub_r, depth * 0.18), (hub_r, top - 1), (hub_r - 1, top)], blade, 28)
        r.quad(hub_r * 1.34, hub_r * 1.34, (0, 0, top), (0, 0, 1), (0, 1, 0), "label", hub)
        tip, ni, nj = bore - size * 0.009, 5, 3
        for b in range(blades):
            v, base = [], 2 * math.pi * b / blades
            for i in range(ni + 1):
                t = i / ni
                rad = hub_r - 0.4 + (tip - hub_r + 0.4) * t
                sweep = 0.55 * t ** 1.4
                chord = (2 * math.pi / blades) * (0.98 - 0.12 * t)
                rise = depth * (0.62 - 0.2 * t)
                for j in range(nj + 1):
                    u = j / nj - 0.5
                    a = base + sweep + u * chord
                    z = depth * 0.52 + u * rise + depth * 0.09 * (1 - 4 * u * u)
                    for o in (0.45, -0.45):
                        v.append((rad * math.cos(a), rad * math.sin(a), z + o * max(1, size / 120)))
            k = lambda i, j, s: (i * (nj + 1) + j) * 2 + s
            f = []
            for i in range(ni):
                for j in range(nj):
                    f.append((k(i, j, 0), k(i + 1, j, 0), k(i + 1, j + 1, 0), k(i, j + 1, 0)))
                    f.append((k(i, j, 1), k(i, j + 1, 1), k(i + 1, j + 1, 1), k(i + 1, j, 1)))
                f.append((k(i, 0, 1), k(i + 1, 0, 1), k(i + 1, 0, 0), k(i, 0, 0)))
                f.append((k(i, nj, 0), k(i + 1, nj, 0), k(i + 1, nj, 1), k(i, nj, 1)))
            for j in range(nj):
                f.append((k(ni, j, 0), k(ni, j, 1), k(ni, j + 1, 1), k(ni, j + 1, 0)))
            r.add(v, f, blade)
        p.rotors.append((r, p.stack[-1].copy()))


def grill(p, r, z, mat, rings=5, wire=0.9, spokes=4):
    n = 36 if r > 55 else 22
    for i in range(rings):
        q = r * (i + 1) / rings
        p.sweep([(q * math.cos(a * 2 * math.pi / n), q * math.sin(a * 2 * math.pi / n), z) for a in range(n)], wire, mat, 4, True)
    for i in range(spokes):
        a = math.pi * i / spokes + math.pi / 4
        c, s = r * 1.03 * math.cos(a), r * 1.03 * math.sin(a)
        p.sweep([(-c, -s, z - wire), (c, s, z - wire)], wire, mat, 4)


def screw(p, at, r=2.6, mat="tin"):
    p.lathe([(r, 0), (r, r * 0.35), (r * 0.7, r * 0.7)], mat, 12, at)
    p.box((r * 1.1, r * 0.28, 0.06), (at[0], at[1], at[2] + r * 0.7), "hole")
    p.box((r * 0.28, r * 1.1, 0.06), (at[0], at[1], at[2] + r * 0.7), "hole")


# --- Motherboards ---

@model("mobo_plinth_b1", "mobo_plinth_duo", "mobo_cinder_x6")
def mobo(name):
    p, duo, cinder = Part(name), not name.endswith("b1"), name.endswith("x6")
    skin = "pcb_cinder" if cinder else "pcb_duo" if duo else "pcb_b1"
    sink = "gun" if cinder else "powder" if duo else "alu"
    # A grid, not one quad, so the baked occlusion can form contact shadows around components.
    nx, ny, w, d = 48, 38, 305.0, 244.0
    v = [((i / nx - 0.5) * w, (j / ny - 0.5) * d, PCB) for j in range(ny + 1) for i in range(nx + 1)]
    f = [(j * (nx + 1) + i, j * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i) for j in range(ny) for i in range(nx)]
    uv = lambda q: (v[q][0] / w + 0.5, v[q][1] / d + 0.5)
    p.add(v, f, skin, [[uv(q) for q in face] for face in f])
    e = [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)]
    p.loft([[(x, y, z) for x, y in e] for z in (0, PCB)], "green" if not duo else "black", caps=(True, False))
    for x, y in HOLES:
        screw(p, (x, y, PCB), 3.2)

    # CPU socket: plastic cage, contact field, steel load frame and lever.
    cx, cy, _ = SEATS["cpu"]
    with p.at(cx, cy, PCB):
        p.plate_hole(48, 48, 3.4, 20, (0, 0, 0), "slot", 3, 24, 0.5)
        p.box((41, 41, 3.2), (0, 0, 0), "slot")
        for i in range(17):
            for j in range(17):
                if abs(i - 8) > 3 or abs(j - 8) > 3:
                    p.box((0.9, 0.9, 0.3), ((i - 8) * 2.1, (j - 8) * 2.1, 3.2), "gold")
        if cinder:
            # The red platform clamps with two long rails instead of a plain frame.
            for s in (-1, 1):
                p.box((9, 74, 3), (s * 33, 0, 0), "dark_alu", 1)
                p.box((3, 60, 0.6), (s * 33, 0, 3), "anod_red")
        for s in (-1, 1):
            p.box((55, 5.5, 1.3), (0, s * 24, 4.6), "nickel", 0.5)
            p.box((5.5, 43, 1.3), (s * 24.7, 0, 4.6), "nickel", 0.5)
        p.sweep([(31, 26, 3), (31, -24, 3), (31, -29, 5), (27, -31, 5.5)], 0.95, "nickel", 6)
        for sx in (-1, 1):
            for sy in (-1, 1):
                p.cyl(3.8, 0.3, (sx * 37.5, sy * 37.5, 0), "tin", 16)
                p.cyl(2.0, 0.4, (sx * 37.5, sy * 37.5, 0), "hole", 12)

    # Voltage regulators: heatsinks over the rear and top edges, chokes and capacitors beside them.
    fins = 9 if duo else 6
    for (sx, sy, sz, x, y) in ((86, 17, 25 if duo else 17, cx, 82), (16, 62, 25 if duo else 17, 137, 14)):
        p.box((sx, sy, sz * 0.35), (x, y, PCB + 1.5), sink, 1)
        along = sx > sy
        for i in range(fins):
            t = (i / (fins - 1) - 0.5) * ((sx if along else sy) - 5)
            size = (4.2, sy, sz * 0.65) if along else (sx, 4.2, sz * 0.65)
            p.box(size, (x + (t if along else 0), y + (0 if along else t), PCB + 1.5 + sz * 0.35 - 0.3), "anod_red" if cinder and i in (2, 6) else sink, 0.8)
    for i in range(8 if duo else 5):
        t = i / (7 if duo else 4)
        p.box((8.6, 8.6, 6.5), (cx - 38 + 76 * t, 66.5, PCB), "chip" if duo else "grey", 0.9)
    for i in range(5 if duo else 3):
        p.box((8.6, 8.6, 6.5), (121, -10 + 48 * i / (4 if duo else 2), PCB), "chip" if duo else "grey", 0.9)

    def can(x, y, r=3.1, h=8.0):
        p.lathe([(r, 0), (r, h - 0.6), (r - 0.6, h)], "tin", 12, (x, y, PCB))
        p.box((r * 1.2, r * 0.7, 0.05), (x, y + r * 0.45, PCB + h), "gold" if duo else "blue")
    for i in range(9):
        can(cx - 40 + i * 10, 55.5 if i % 2 else 57)
    for i in range(5):
        can(28, -5 + i * 11)
    for i in range(4):
        can(92 + i * 9, -86)

    # Memory slots.
    for k, slot in enumerate(("ram0", "ram1")):
        x, y, _ = SEATS[slot]
        with p.at(x, y, PCB):
            tone = "blade_red" if cinder and k == 0 else "grey" if duo and k == 0 else "slot"
            for s in (-1, 1):
                p.box((137, 2.2, 6.2), (0, s * 2.3, 0), tone, 0.4)
                p.box((7, 7.4, 13), (s * 70.5, 0, 0), "white" if not duo else "charcoal", 1.2)
                p.box((4, 3.2, 5), (s * 73.5, 0, 11), "white" if not duo else "charcoal", 1)
            p.box((137, 3, 2.4), (0, 0, 0), "hole")
            for i in range(32):
                if i != 17:
                    for s in (-1, 1):
                        p.box((1.8, 0.35, 3.4), ((i - 15.5) * 4.1, s * 1.2, 2.2), "gold")

    # PCIe slots: x16 where the game installs cards, a short x1 as filler.
    slots = [("gpu0", True)] + ([("gpu1", True)] if duo else [(-93.5, False)])
    for slot, full in slots:
        x, y = SEATS[slot][:2] if full else (slot, 63)
        length = 89 if full else 25
        with p.at(x, y, PCB):
            shell = "nickel" if duo and full else "slot"
            for s in (-1, 1):
                p.box((2.4, length, 11), (s * 2.6, 0, 0), shell, 0.5)
            for s in (-1, 1):
                p.box((7.6, 3, 11), (0, s * (length / 2 + 0.5), 0), "slot", 0.5)
            p.box((3, length, 3), (0, 0, 0), "hole")
            p.box((3, 2.4, 9), (0, length / 2 - 13.5, 0), "slot")
            if full:
                p.box((6, 9, 9), (0, -length / 2 - 6, 0), "slot", 1.2)
                p.box((9, 4, 3), (-2, -length / 2 - 9, 7), "slot", 0.8)

    # Rear IO: shroud and ports facing the back.
    p.box((150, 30, 32 if duo else 5), (66, 106, PCB), sink if duo else "grey", 1.5)
    if duo:
        p.box((150, 9, 5), (66, 86.8, PCB + 22), "anod_red" if cinder else "powder", 1.5)
        p.quad(72, 14, (66, 105, PCB + 32), (0, 0, 1), (0, 1, 0), "label", "plinth_cinder" if cinder else "plinth_duo")
        for i in range(12):
            p.box((1.2, 18, 0.4), (112 + i * 2.4, 105, PCB + 31.9), "hole")
    y = 121.4
    for x, kind in ((132, "usb"), (114, "usb"), (96, "hdmi"), (77, "usb"), (58, "lan"), (36, "audio"), (14, "audio")):
        with p.at(x, y, PCB + 1):
            if not duo:
                p.box((16, 17, 27 if kind != "hdmi" else 15), (0, -9.5, 0), "steel" if kind != "audio" else "black", 0.6)
            if kind == "usb":
                for z in (4, 11, 18):
                    p.box((13.5, 1.4, 5.6), (0, -0.2, z), "steel", 0.3)
                    p.box((12, 0.4, 4.2), (0, 0.5, z + 0.7), "hole")
                    p.box((10.5, 0.4, 1.5), (0, 0.6, z + 2.6), "blue" if z != 4 else "red")
            elif kind == "lan":
                p.box((15.5, 1.4, 13), (0, -0.2, 12), "steel", 0.3)
                p.box((11.5, 0.4, 8.5), (0, 0.5, 13.5), "hole")
                p.box((13.5, 1.4, 9), (0, -0.2, 2), "steel", 0.3)
                p.box((12, 0.4, 5), (0, 0.5, 4), "hole")
            elif kind == "hdmi":
                p.box((16, 1.4, 6.5), (0, -0.2, 4), "nickel", 0.8)
                p.box((13.6, 0.4, 4.2), (0, 0.5, 5.1), "hole")
            else:
                for i, z in enumerate((3, 11.5, 20)):
                    with p.at(0, 0, z + 3.2, rot("X", -90)):
                        p.ring(3.6, 1.9, 1, (0, 0, 0), ("green", "blue", "red")[i], 16)
                        p.cyl(1.9, 0.4, (0, 0, 0), "hole", 12)
    p.port("PORT_lan", (58, 122.6, PCB + 18.5), (0, 1, 0), (1, 0, 0))

    # Chipset, storage and front-edge connectors.
    with p.at(-76, -66, PCB):
        p.prism([(-24, -21), (20, -21), (27, -14), (27, 21), (-17, 21), (-24, 14)], 7.5, (0, 0, 0), sink, 1.2)
        p.quad(26, 20, (1, 0, 7.5), (0, 0, 1), (0, 1, 0), "label" if duo else "label_metal", "chipset_cinder" if cinder else "chipset_duo" if duo else "chipset_b1")
    if duo:
        p.box((22, 84, 6), (-72, 30, PCB + 2), sink, 1)
        for s in (-1, 1):
            screw(p, (-72, 30 + s * 37, PCB + 8), 2.2)
    # M.2 slot: edge connector and the standoff that holds the far end of the module.
    x, y, _ = SEATS["m2"]
    p.box((22, 7, 4.2), (x, y + 3, PCB), "slot", 0.5)
    p.box((20, 0.3, 1.4), (x, y - 0.6, PCB + 2.2), "hole")
    p.cyl(2.8, 2.6, (x, y - 78.5, PCB), "gold", 6)
    p.lathe([(10.4, 0), (10.4, 3.4), (9.6, 4.2)], "tin", 28, (-17, -72 if not duo else -78, PCB))
    connector(p, 12, 2, (47.5, -113, PCB), "black" if duo else "white")
    p.port("PORT_atx24", (47.5, -113, PCB + 10.5), (0, 0, 1), (1, 0, 0))
    connector(p, 4, 2, (136, 74, PCB), "black" if duo else "white")
    p.port("PORT_eps8", (136, 74, PCB + 10.5), (0, 0, 1), (1, 0, 0))
    for i in range(3):
        for z in (0, 8):
            p.box((15, 12, 7), (-94.5 + i * 18, -115.5, PCB + z), "black", 0.5)
            p.box((11.5, 0.3, 2.4), (-94.5 + i * 18, -121.6, PCB + z + 2.4), "hole")
    p.port("PORT_sata", (-94.5, -121.6, PCB + 11.5), (0, -1, 0), (1, 0, 0))
    for key, x, y in (("cpufan", 119.5, -4 - 24, ), ("fan", 84, -114)):
        p.box((10.2, 3.4, 3), (x, y, PCB), "white" if not duo else "black", 0.3)
        p.box((6.5, 1, 7), (x, y + 2, PCB), "white" if not duo else "black", 0.2)
        for i in range(4):
            p.box((0.64, 0.64, 8), (x + (i - 1.5) * 2.54, y, PCB), "gold")
        p.port("PORT_" + key, (x, y, PCB + 3), (0, 0, 1), (1, 0, 0))
    # Front panel and USB pin headers, with coloured blocks.
    for x, cols, tint in ((-140, 5, "blue"), (-118, 5, "red"), (4, 8, "black")):
        p.box((cols * 2.54 + 0.6, 5.6, 2.6), (x, -114, PCB), tint, 0.3)
        for i in range(cols):
            for j in (-1, 1):
                p.box((0.64, 0.64, 7), (x + (i - (cols - 1) / 2) * 2.54, -114 + j * 1.27, PCB), "gold")
    p.box((22, 5, 9), (116, -114, PCB), "blue", 0.5)
    p.box((19, 2.6, 0.2), (116, -114, PCB + 9), "hole")

    # Controllers and the scatter of small parts, kept clear of everything placed above.
    for i, (x, y) in enumerate(((-134, 92), (-140, 20), (-60, 100), (-134, -72))):
        p.box((12, 12, 1.5), (x, y, PCB), "chip", 0.25)
        p.quad(10.5, 10.5, (x, y, PCB + 1.5), (0, 0, 1), (0, 1, 0), "label", "chip_%d" % i)
        for k in range(8):
            for s in (-1, 1):
                p.box((0.5, 1.4, 0.4), (x + (k - 3.5) * 1.35, y + s * 6.4, PCB), "tin")
                p.box((1.4, 0.5, 0.4), (x + s * 6.4, y + (k - 3.5) * 1.35, PCB), "tin")
    rnd = random.Random(name)
    keep = [(cx, cy, 47, 47), (66, 100, 80, 26), (77.5, -52, 82, 20), (-32.5, 25, 7, 58), (-113.5, 25, 7, 58), (-76, -66, 32, 27),
            (47, -112, 60, 12), (137, 14, 12, 34), (-76, -114, 34, 12), (136, 74, 14, 9), (-17, -75, 13, 16), (106, -86, 19, 6)] + [(x, y, 7, 7) for x, y in HOLES] + \
        [(x, y, 10, 10) for x, y in ((-134, 92), (-140, 20), (-60, 100), (-134, -72))]
    keep.append((-8, -6, 13, 46))
    if duo:
        keep.append((-72, 30, 13, 44))
    made = 0
    while made < 170:
        x, y = rnd.uniform(-148, 148), rnd.uniform(-118, 118)
        if any(abs(x - a) < c and abs(y - b) < e for a, b, c, e in keep):
            continue
        n, along = rnd.choice((1, 2, 3, 5)), rnd.random() < 0.5
        for i in range(n):
            q = (x + (i * 1.9 if along else 0), y + (0 if along else i * 1.9), PCB)
            size = (0.95, 1.9, 0.9) if along else (1.9, 0.95, 0.9)
            body = (size[0], size[1] * 0.5, 0.95) if along else (size[0] * 0.5, size[1], 0.95)
            p.box(size, q, "tin")
            p.box(body, q, rnd.choice(("tan", "tan", "chip")))
        made += n
    for x, y, r in ((-148 + 14, 58, 3), (-148 + 23, 58, 3), (-128, 66, 3), (-137, 66, 3), (-55, 20, 3), (-55, -20, 3), (10, 88, 3)):
        can(x, y, r, 6.5)
    if duo:
        p.box((62, 1.6, 0.8), (-104, -119.6, PCB), "led_red" if cinder else "led_amber")
    for seat, q in SEATS.items():
        if seat != "gpu1" or duo:
            p.port("SLOT_" + seat, q, (0, 0, 1), (1, 0, 0))
    return p


# --- CPUs and coolers ---

@model("cpu_cinder_6", "cpu_cinder_16")
def cpu_cinder(name):
    """Square 40 mm package whose lid has eight legs, with the capacitors showing between them."""
    p = Part(name)
    p.box((40, 40, 1.1), (0, 0, 0.2), "black", 0.15)
    for i in range(15):
        for j in range(15):
            if abs(i - 7) > 2 or abs(j - 7) > 2:
                p.box((1.4, 1.4, 0.2), ((i - 7) * 2.45, (j - 7) * 2.45, 0), "gold")
    p.box((30.5, 30.5, 3.2), (0, 0, 1.3), "nickel", 0.8)
    for a in range(4):
        with p.at(0, 0, 0, rot("Z", 90 * a)):
            for x in (-10.5, 10.5):
                p.box((7.5, 7, 3.2), (x, 15.6, 1.3), "nickel", 0.8)
            for i in range(5):
                p.box((1.5, 0.8, 0.7), ((i - 2) * 2.2, 17.3, 1.3), "tan")
    p.quad(25, 25, (0, 0, 4.5), (0, 0, 1), (0, 1, 0), "label_metal", "cpu_cinder16" if name.endswith("16") else "cpu_cinder6")
    p.prism([(-19.4, -19.4), (-16, -19.4), (-19.4, -16)], 0.06, (0, 0, 1.3), "gold")
    if name.endswith("16"):
        for s in (-1, 1):
            p.box((1.4, 26, 0.12), (s * 13.6, 0, 4.5), "anod_red")
    return p


@model("cpu_scrap_core", "cpu_workhorse_8")
def cpu(name):
    p, top = Part(name), name.endswith("8")
    p.box((37.5, 37.5, 1.1), (0, 0, 0.2), "black" if top else "green", 0.15)
    for i in range(15):
        for j in range(15):
            if abs(i - 7) > 2 or abs(j - 7) > 2:
                p.box((1.3, 1.3, 0.2), ((i - 7) * 2.3, (j - 7) * 2.3, 0), "gold")
    p.box((33, 33, 1.1), (0, 0, 1.3), "nickel", 0.5)
    if top:
        for s in (-1, 1):
            p.box((8, 3.4, 1.1), (s * 11, 16.6, 1.3), "nickel", 0.5)
    p.box((29, 29, 2.1), (0, 0, 2.4), "nickel", 0.9)
    p.quad(26, 26, (0, 0, 4.5), (0, 0, 1), (0, 1, 0), "label_metal", "cpu_workhorse" if top else "cpu_scrap")
    for i in range(8):
        for s in (-1, 1):
            p.box((1.6, 0.8, 0.6), ((i - 3.5) * 3.6, s * 17.6, 1.3), "tan")
    p.prism([(-18, -18), (-14.5, -18), (-18, -14.5)], 0.06, (0, 0, 1.3), "gold")
    return p


@model("cooler_stock")
def cooler_stock(name):
    p = Part(name)
    p.cyl(17, 5, (0, 0, 0), "copper", 32, 0.6)
    p.cyl(15, 24, (0, 0, 5), "alu", 28)
    for i in range(44):
        with p.at(0, 0, 4, rot("Z", i * 360 / 44)):
            p.box((14, 0.9, 24), (21, 0, 0), "alu")
            with p.at(28, 0, 0, rot("Z", 28)):
                p.box((16, 0.9, 24), (7.6, 0, 0), "alu")
    p.ring(45, 42.6, 5, (0, 0, 27.5), "black", 48)
    for i in range(4):
        with p.at(0, 0, 0, rot("Z", 45 + 90 * i)):
            p.box((14, 9, 5), (47, 0, 21), "black", 1)
            p.box((5, 8, 24), (52, 0, -2), "black", 1)
            # Push-pins reach the board, 8.5 mm below the cold plate.
            p.cyl(4.6, 9, (53, 0, 21), "black", 16, 0.8)
            p.box((6.5, 1.6, 1.4), (53, 0, 30), "charcoal")
            p.cyl(2.6, 27, (53, 0, -8), "white", 12)
            p.cyl(4.4, 2, (53, 0, -8.5), "black", 14)
    fan(p, "FanRotor_Cooler", 88, 20, 7, "black", "blade_light", "hub_breeze", (0, 0, 32), (), True)
    p.ring(45, 43, 21, (0, 0, 32), "black", 48)
    p.port("PORT_lead", (47, -8, 34), (1, 0, 0), (0, 1, 0))
    return p


@model("cooler_tower_dual")
def cooler_tower(name):
    p = Part(name)
    p.box((44, 44, 9), (0, 0, 0), "nickel", 1)
    p.box((40, 40, 8), (0, 0, 9), "alu", 1)
    p.box((86, 13, 3), (0, 0, 12), "nickel", 1)
    for s in (-1, 1):
        p.cyl(3.4, 21, (s * 37.5, 0, -8.5), "nickel", 14)
        screw(p, (s * 37.5, 0, 15), 4.4, "nickel")
    stacks = (-16, 38)
    for sy in stacks:
        for i in range(40):
            p.box((120, 42, 0.45), (0, sy + 8, 39 + i * 2.5), "alu")
        p.box((121, 43, 3.2), (0, sy + 8, 138.5), "powder", 1)
        for s in (-1, 1):
            p.box((0.5, 26, 100), (s * 60, sy + 8, 39), "alu")
    p.quad(63, 18, (0, -8, 141.7), (0, 0, 1), (0, 1, 0), "label", "tower_top")
    for i in range(6):
        x0, x1 = (i - 2.5) * 6.6, (i - 2.5) * 19
        for sy in stacks:
            y1 = sy + 8 + (14 if i % 2 else -14)
            path = [(x0, 0, 7), (x0, y1 * 0.45, 7.5), (x0 + (x1 - x0) * 0.25, y1 * 0.85, 13), (x1 * 0.8 + x0 * 0.2, y1, 24), (x1, y1, 36), (x1, y1, 141)]
            p.sweep(path, 3, "nickel", 10)
            p.lathe([(3, 0), (2.4, 2.4), (0.8, 3.4)], "nickel", 10, (x1, y1, 141))
    fan(p, "FanRotor_Cooler", 120, 25, 9, "black", "blade_light", "hub_breeze", (0, -29.5, 90), (rot("X", 90),))
    for s in (-1, 1):
        p.sweep([(s * 53, -50, 40), (s * 62, -50, 52), (s * 62, -20, 62), (s * 62, -20, 118), (s * 62, -50, 128), (s * 53, -50, 140)], 0.8, "tin", 5)
    p.port("PORT_lead", (57, -46, 34), (0, 0, -1), (1, 0, 0))
    return p


@model("cooler_tower_slim")
def cooler_slim(name):
    """Single black tower with one fan: 52 mm shallower than the dual tower."""
    p = Part(name)
    p.box((42, 42, 8), (0, 0, 0), "nickel", 1)
    p.box((86, 13, 3), (0, 0, 11), "nickel", 1)
    p.box((38, 38, 6), (0, 0, 8), "dark_alu", 1)
    for s in (-1, 1):
        p.cyl(3.4, 20, (s * 37.5, 0, -8.5), "nickel", 14)
        screw(p, (s * 37.5, 0, 14), 4.4, "nickel")
    for i in range(36):
        p.box((118, 46, 0.45), (0, 8, 36 + i * 2.7), "dark_alu")
    p.box((120, 48, 3), (0, 8, 133), "powder", 1)
    for s in (-1, 1):
        p.box((3, 48.4, 100), (s * 58.6, 8, 35.5), "powder", 0.8)
        p.box((3.4, 5, 96), (s * 58.8, 8, 37), "anod_red", 0.6)
    p.quad(80, 17, (0, 8, 136), (0, 0, 1), (0, 1, 0), "label", "slim_top")
    for i in range(4):
        x0, x1, y1 = (i - 1.5) * 8.4, (i - 1.5) * 28, 8 + (11 if i % 2 else -11)
        p.sweep([(x0, 0, 7), (x0, y1 * 0.45, 7.5), (x0 + (x1 - x0) * 0.25, y1 * 0.85, 13), (x1 * 0.8 + x0 * 0.2, y1, 23), (x1, y1, 34), (x1, y1, 135.5)], 3, "nickel", 8)
        p.lathe([(3, 0), (2.4, 2.4), (0.8, 3.4)], "nickel", 8, (x1, y1, 135.5))
    fan(p, "FanRotor_Cooler", 120, 25, 9, "black", "blade", "hub_cinder", (0, -16, 86), (rot("X", 90),), False, "led_red")
    p.port("PORT_lead", (57, -32, 30), (0, 0, -1), (1, 0, 0))
    return p


@model("cooler_cinder_halo")
def cooler_halo(name):
    """Square down-blowing cooler with a light ring, the one boxed with Cinder processors."""
    p = Part(name)
    p.box((44, 44, 6), (0, 0, 0), "copper", 0.8)
    p.box((52, 52, 13), (0, 0, 6), "alu", 1)
    for i in range(30):
        p.box((0.8, 98, 24), ((i - 14.5) * 3.35, 0, 19.5), "alu")
    for x in (-15, 0, 15):
        for s in (-1, 1):
            p.sweep([(x, 0, 8), (x, s * 30, 8), (x, s * 47, 12), (x, s * 53, 21), (x, s * 53, 30), (x, s * 46, 36), (x, s * 20, 37)], 3, "copper", 8)
    p.plate_hole(102, 102, 21, 46.5, (0, 0, 43.5), "black", 16, 48, 1.5)
    p.ring(50, 46.8, 1.6, (0, 0, 64), "led_red", 56)
    for a in range(4):
        with p.at(0, 0, 0, rot("Z", 90 * a)):
            p.box((34, 1.4, 9), (0, 51, 50), "gun", 0.4)
    fan(p, "FanRotor_Cooler", 92, 20, 7, "black", "blade", "hub_cinder", (0, 0, 44), (), True)
    for s in (-1, 1):
        # Spring clips that reach the bracket on the board.
        p.box((8, 11, 3), (s * 33, 0, 8), "tin", 0.6)
        p.box((3, 11, 17), (s * 36.5, 0, -7), "tin", 0.6)
    p.port("PORT_lead", (51, -20, 50), (1, 0, 0), (0, 1, 0))
    return p


# --- Memory and storage ---

@model("ram_tally_4", "ram_tally_8", "ram_tally_16", "ram_tally_32", "ram_quill_24")
def ram(name):
    p, gb = Part(name), int(name.rsplit("_", 1)[1])
    tall = {4: 31, 8: 34, 16: 42, 24: 44, 32: 46}[gb]
    p.box((133.3, 1.3, 30), (0, 0, 0.5), "pcb_tile" if gb > 4 else "green", 0)
    for i in range(36):
        if i != 19:
            for s in (-1, 1):
                p.box((2.3, 0.1, 3.4), ((i - 17.5) * 3.55, s * 0.68, 0.6), "gold")
    p.box((2.4, 1.6, 4), (5.4, 0, 0.4), "hole")
    if gb == 4:
        for i in range(8):
            for s in (-1, 1):
                x = (i - 3.5) * 15.6 + (2.6 if i > 3 else -2.6)
                p.box((9.4, 1.2, 12), (x, s * 1.2, 11), "chip", 0.2)
                for k in range(5):
                    p.box((0.9, 0.7, 0.5), (x + (k - 2) * 1.7, s * 0.95, 8), "tan")
        p.quad(68, 14.2, (20, -1.8, 20), (0, -1, 0), (0, 0, 1), "label", "ram_4")
        return p
    skin = {8: "anod_blue", 16: "anod_red", 24: "white", 32: "powder"}[gb]
    h = tall - 5.5
    for s in (-1, 1):
        with p.at(0, s * 0.7, 5.5, rot("X", 90), rot("Y", 0 if s < 0 else 180)):
            half = 66.4
            if gb == 24:
                poly = [(-half, 0), (half, 0), (half, h - 7), (-half, h - 7)]
            elif gb == 8:
                poly = [(-half, 0), (half, 0), (half, h - 4), (half - 4, h), (22, h), (18, h - 4), (-18, h - 4), (-22, h), (-half + 4, h), (-half, h - 4)]
            else:
                poly = [(-half, 0), (half, 0), (half, h - 9), (half - 9, h), (34, h), (27, h - 7), (-27, h - 7), (-34, h), (-half + 9, h), (-half, h - 9)]
            p.prism(poly, 2.4, (0, 0, 0), skin, 0.6)
            p.prism([(-60, 4), (60, 4), (56, 9), (-56, 9)], 0.7, (0, 0, 2.4), "champagne" if gb == 32 else skin, 0.4)
            for i in range(7):
                for e in (-1, 1):
                    with p.at(e * (44 + i * 2.7), 0, 2.4):
                        p.prism([(-0.7, 12), (0.7, 12), (0.7, h - 11), (-0.7, h - 11)], 0.7, (0, 0, 0), skin, 0.3)
            p.quad(72, 15.1, (0, 18.5, 2.4), (0, 0, 1), (0, 1, 0), "label", "ram_%d" % gb)
    if gb == 24:
        # A light guide along the whole top edge.
        p.box((132.8, 5.6, 7.6), (0, 0, tall - 7.4), "led_violet", 2)
    elif gb >= 16:
        bar = "led_red" if gb == 16 else "led_amber"
        p.box((54, 3.4, 4), (0, 0, tall - 7.6), bar, 1)
    return p


@model("ssd_burrow_nvme")
def ssd_nvme(name):
    """M.2 2280 module. The origin is the contact end, on the board; it runs towards -Y."""
    p = Part(name)
    p.box((22, 80, 0.8), (0, -40, 2.6), "pcb_tile")
    for i in range(16):
        if i != 12:
            p.box((0.8, 3.2, 0.1), ((i - 7.5) * 1.25, -1.8, 3.4), "gold")
    p.box((22.6, 70, 3.4), (0, -40.5, 3.4), "dark_alu", 0.6)
    for i in range(6):
        p.box((2.2, 70, 3), ((i - 2.5) * 4.05, -40.5, 6.6), "dark_alu", 0.4)
    p.box((19, 62, 0.8), (0, -40.5, 9.4), "black")
    p.quad(60, 15, (0, -40.5, 10.2), (0, 0, 1), (-1, 0, 0), "label", "ssd_nvme")
    screw(p, (0, -78.5, 3.4), 2.4)
    return p


@model("ssd_burrow_250", "ssd_burrow_1tb")
def ssd(name):
    p, big = Part(name), name.endswith("1tb")
    shell = "powder" if big else "gun"
    p.box((69.85, 100, 2.6), (0, 0, 0), shell, 0.6)
    p.box((69.85, 95, 4.6), (0, -2.5, 2.4), shell, 0.8)
    p.quad(86, 62, (0, -4, 7), (0, 0, 1), (-1, 0, 0), "label", "ssd_1tb" if big else "ssd_250gb")
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.cyl(1.9, 0.12, (sx * 32.6, sy * 44 - 2, 6.92), "hole", 12)
            with p.at(sx * 34.9, sy * 34 - 4, 3.2, rot("Y", 90 * sx)):
                p.cyl(1.6, 0.12, (0, 0, 0), "hole", 10)
    # SATA power (15 pin) and data (7 pin) edge connectors at the rear.
    p.box((46, 5, 4.4), (4, 47.4, 2.4), "black", 0.4)
    for x, w, n in ((11, 21, 15), (-10.5, 10.5, 7)):
        p.box((w, 4, 1.3), (x, 49.4, 3.6), "black", 0.2)
        for i in range(n):
            p.box((0.8, 3.4, 0.12), (x + (i - (n - 1) / 2) * 1.27, 49.4, 4.9), "gold")
    p.port("PORT_power", (11, 51.4, 4.2), (0, 1, 0), (1, 0, 0))
    p.port("PORT_data", (-10.5, 51.4, 4.2), (0, 1, 0), (1, 0, 0))
    return p


# --- Graphics cards ---

def card_core(p, length, height, body, fin="alu", step=2.6):
    """Board, slot contacts and fin stack shared by every card. Contacts down, bracket at +Y."""
    rear, z0 = 89.0, 13.0
    front = rear - length
    mid = (rear + front) / 2
    p.box((1.6, length - 8, height - 6), (0, mid + 2, z0), "pcb_tile")
    p.box((1.6, 82, 11), (0, -2.5, 3), "pcb_tile")
    for i in range(38):
        if i != 6:
            for s in (-1, 1):
                p.box((0.1, 1.5, 6), (s * 0.85, 36.8 - i * 2.07, 3), "gold")
    # Heatsink: base plate and fin stack, seen through the open top and tail.
    p.box((4, length - 24, height - 22), (-3.4, mid, z0 + 8), "nickel")
    n = int((length - 22) / step)
    for i in range(n):
        p.box((body - 13, 0.5, height - 15), (-5 - (body - 13) / 2, rear - 11 - i * (length - 22) / (n - 1), z0 + 6), fin)
    return front, mid, z0 + height


def card_face(p, body):
    """The plane the fans sit in: local x runs to the tail (-Y), y is up, z points away from the board."""
    return p.at(-body, 0, 0, rot("Y", -90), rot("Z", -90))


def card_bracket(p, thick, mat="nickel", outputs=4):
    rear, wide = 89.0, min(thick, 58) - 2
    p.box((wide, 1.1, 112), (-min(thick, 58) / 2 + 6, rear + 1.2, 8), mat, 0.3)
    p.box((wide, 12, 1.1), (-min(thick, 58) / 2 + 6, rear + 7, 119), mat, 0.3)
    for i in range(outputs):
        with p.at(-1.5, rear + 1.6, 26 + i * 23):
            p.box((7, 1.2, 17), (0, 0, 0), "nickel", 0.6)
            p.box((4.6, 0.3, 14.4), (0, 0.6, 1.3), "hole")
    for i in range(7):
        for j in range(max(1, int((min(thick, 58) - 22) / 9))):
            p.box((6, 0.2, 9), (-15 - j * 9, rear + 1.8, 20 + i * 13), "hole")


def card_power(p, i, y, top):
    """An 8-pin socket on the top edge."""
    p.box((18, 23, 6), (-9, y, top - 7), "black", 0.6)
    with p.at(-9, y, top - 5.5, rot("Z", 90)):
        connector(p, 4, 2, (0, 0, 0), "black", h=9.5)
    p.port("PORT_pwr%d" % i, (-9, y, top + 4), (0, 0, 1), (0, 1, 0))


def card_back(p, key, length, height, mid, plate, trim=None, window=62):
    """Backplate with a flow-through window at the tail."""
    with p.at(1.6, mid, 13, rot("Z", 90), rot("X", 90)):
        h, half = height - 3, length / 2 - 3
        p.prism([(-half, 0), (half - 8, 0), (half, 8), (half, h - 8), (half - 8, h), (-half + 8, h), (-half, h - 8)], 2.4, (0, 0, 0), plate, 0.7)
        for i in range(int(window / 5)):
            with p.at(-half + 16 + i * 5, 18, 2.45):
                p.add([(0, 0, 0), (2.4, 0, 0), (10.4, h - 36, 0), (8, h - 36, 0)], [(0, 1, 2, 3)], "hole")
        p.quad(96, 28.8, (half - 78, h * 0.55, 2.4), (0, 0, 1), (0, 1, 0), "label", "back_" + key)
        for x in (-half + 8, 0, half - 8):
            for y in (6, h - 6):
                screw(p, (x, y, 2.4), 2)
        if trim:
            p.prism([(half - 128, 12), (half - 20, 12), (half - 26, 17), (half - 122, 17)], 0.7, (0, 0, 2.4), trim, 0.3)


def card_logo(p, key, body, top, skin, led=None, length=0.0, mid=0.0):
    """Lit name on the top edge, readable from the front, with an optional light line."""
    p.box((17, 104, 3.6), (-body / 2 - 2, 25, top - 2.6), skin, 1)
    p.quad(94, 11.1, (-body / 2 - 2, 25, top + 1.0), (0, 0, 1), (1, 0, 0), "led_label", "gpu_" + key)
    if led:
        p.box((1.6, length - 40, 1), (-body + 3, mid, top - 0.6), led, 0.4)


@model("gpu_verdant_v30")
def gpu_blower(name):
    """Closed shroud with one radial blower at the tail, like a workstation card."""
    p, length, height, thick = Part(name), 267, 111, 38
    body = thick - 9
    front, mid, top = card_core(p, length, height, body, step=6)
    with card_face(p, body):
        zc, tail = 13 + height / 2, -front
        p.plate_hole(100, height, 8, 34, (tail - 50, zc, 0), "charcoal", 0, 48, 0)
        p.ring(37.5, 34, 1.4, (tail - 50, zc, 8), "anod_lime", 48)
        p.box((length - 100, height, 8), (tail - 100 - (length - 100) / 2, zc, 0), "charcoal")
        # Window onto the fins, a slanted green blade and the raised name plate.
        x0 = tail - 100 - 72
        p.box((58, 70, 0.4), (x0 + 28, zc, 7.9), "hole")
        for i in range(12):
            p.box((1.2, 70, 1.6), (x0 + 2 + i * 4.8, zc, 7.6), "alu")
        p.prism([(x0 - 34, zc - height / 2), (x0 - 20, zc - height / 2), (x0 - 4, zc + height / 2), (x0 - 18, zc + height / 2)], 2, (0, 0, 8), "anod_lime", 0.6)
        r = Part("FanRotor_1")
        r.cyl(18, 9, (0, 0, 0), "blade", 28, 1)
        r.quad(24, 24, (0, 0, 9), (0, 0, 1), (0, 1, 0), "label", "hub_verdant")
        r.cyl(32, 0.8, (0, 0, 0), "blade", 32)
        for i in range(30):
            with r.at(0, 0, 0.8, rot("Z", 12 * i)):
                with r.at(28, 0, 0, rot("Z", 32)):
                    r.box((8.5, 0.9, 8), (0, 0, 0), "blade")
        with p.at(tail - 50, zc, -2):
            p.rotors.append((r, p.stack[-1].copy()))
        for x in (tail - 5, tail - 104, tail - length + 5):
            for e in (-1, 1):
                screw(p, (x, zc + e * (height / 2 - 5), 8), 1.9)
    for z in (13, top - 2):
        p.box((body, length, 2), (-body / 2 - 1, mid, z), "charcoal", 0.6)
    p.box((body - 4, 2, height - 4), (-body / 2 - 1, front + 1, 15), "charcoal", 0.6)
    p.box((12, 74, 1), (-body / 2 - 1, 38, top - 0.2), "black", 0.4)
    p.quad(70, 8.3, (-body / 2 - 1, 38, top + 0.8), (0, 0, 1), (1, 0, 0), "label", "gpu_v30")
    card_back(p, "v30", length, height, mid, "charcoal", "anod_lime", 0)
    card_bracket(p, thick, outputs=3)
    card_power(p, 0, front + 30, top)
    return p


@model("gpu_verdant_v60")
def gpu_v60(name):
    p, length, height, thick, size = Part(name), 246, 115, 42, 94
    body = thick - 9
    front, mid, top = card_core(p, length, height, body)
    with card_face(p, body):
        zc, pitch = 13 + height / 2, (length - 4) / 2
        for s in (-1, 1):
            c = -mid + s * pitch / 2
            p.plate_hole(pitch, height, 6, size / 2, (c, zc, 0), "bezel", 0, 48, 0)
            fan(p, "FanRotor_%d" % (1 if s < 0 else 2), size - 1, 12, 11, "black", "blade", "hub_verdant", (c, zc, -5), (), True)
            # Folded outer corners and three slanted green blades.
            for e in (-1, 1):
                x1, y1 = -mid + s * (length / 2 - 2), zc + e * height / 2
                tri = [(x1, y1), (x1 - s * 34, y1), (x1, y1 - e * 34)]
                p.prism(tri if s * e < 0 else tri[::-1], 4, (0, 0, 6), "black", 1.2)
        for i in range(3):
            x = -mid + (i - 1) * 11
            for e in (-1, 1):
                y0, y1 = zc + e * (height / 2 - 1), zc + e * (22 + 7 * abs(i - 1))
                q = [(x - 3 + e * 5, y0), (x + 3 + e * 5, y0), (x + 3, y1), (x - 3, y1)]
                p.prism(q if e < 0 else q[::-1], 3.4, (0, 0, 6), "anod_lime" if i == 1 else "black", 0.8)
    for z in (13, top - 3):
        p.box((body * 0.45, length - 6, 3), (-body + body * 0.225, mid, z), "bezel", 1)
        for i in range(4):
            p.box((body - 2, 7, 3), (-body / 2 - 0.5, 81 - i * (length - 16) / 3, z), "bezel", 1)
    card_logo(p, "v60", body, top, "black", "led_lime", length, mid)
    card_back(p, "v60", length, height, mid, "charcoal", "anod_lime", 45)
    card_bracket(p, thick)
    card_power(p, 0, front + 62, top)
    return p


@model("gpu_verdant_v90")
def gpu_v90(name):
    """Metal frame with crossed bars over exposed fins, one large fan at each end."""
    p, length, height, thick, size = Part(name), 304, 137, 61, 114
    body = thick - 9
    front, mid, top = card_core(p, length, height, body, "dark_alu", 3.2)
    with card_face(p, body):
        zc, hw, hh, off = 13 + height / 2, length / 2, height / 2, 88
        # Vertical fins fill the face, cut around both fan openings.
        for i in range(int((length - 18) / 4.4)):
            x = -hw + 10 + i * 4.4
            near = min(abs(x - off), abs(x + off))
            gap = math.sqrt(max(0, (size / 2 + 3) ** 2 - near ** 2))
            for e in (-1, 1):
                tall = hh - 5 - gap
                if tall > 3:
                    p.box((0.9, tall, 5), (-mid + x, zc + e * (gap + tall / 2), 0), "dark_alu")
        for k, s in enumerate((-1, 1)):
            p.ring(size / 2 + 3.4, size / 2, 9, (-mid + s * off, zc, 0), "gun", 56)
            fan(p, "FanRotor_%d" % (k + 1), size - 1, 14, 7, "black", "blade", "hub_verdant", (-mid + s * off, zc, -7), (), True)
        for e in (-1, 1):
            p.box((length, 8, 9), (-mid, zc + e * (hh - 4), 0), "alu", 2)
            p.box((8, height, 9), (-mid + e * (hw - 4), zc, 0), "alu", 2)
        # The cross: four bars from the centre plate to the frame.
        for sx in (-1, 1):
            for sy in (-1, 1):
                q = [(-mid + sx * 9, zc + sy * 12), (-mid + sx * 17, zc + sy * 6), (-mid + sx * 46, zc + sy * (hh - 5)), (-mid + sx * 34, zc + sy * (hh - 5))]
                p.prism(q if sx * sy > 0 else q[::-1], 9, (0, 0, 0), "alu", 1.6)
        p.box((36, 26, 10), (-mid, zc, 0), "gun", 2)
        p.box((22, 3, 0.8), (-mid, zc, 10), "led_lime")
    for z in (13, top - 4):
        p.box((8, length, 4), (-body + 2, mid, z), "alu", 1.2)
        for y in (front + 5, mid, 84):
            p.box((body - 4, 10, 3), (-body / 2, y, z + 0.5), "gun", 1)
    p.box((body - 2, 5, height), (-body / 2 - 1, front + 1, 13), "alu", 1.6)
    card_logo(p, "v90", body, top, "gun")
    card_back(p, "v90", length, height, mid, "gun", "anod_lime", 88)
    card_bracket(p, thick, "powder")
    p.box((13, 26, 6), (-11, mid, top - 7), "black", 0.8)
    with p.at(-11, mid, top - 5.5, rot("Z", 90)):
        connector(p, 6, 2, (0, 0, 0), "charcoal", 3.0, 9.5)
    p.port("PORT_pwr0", (-11, mid, top + 4), (0, 0, 1), (0, 1, 0))
    return p


@model("gpu_cinder_c500")
def gpu_c500(name):
    """Short, thick and boxy: red blades behind square openings."""
    p, length, height, thick, size = Part(name), 226, 120, 46, 90
    body = thick - 9
    front, mid, top = card_core(p, length, height, body)
    with card_face(p, body):
        zc, pitch = 13 + height / 2, (length - 4) / 2
        for k, s in enumerate((-1, 1)):
            c = -mid + s * pitch / 2
            p.plate_hole(pitch, height, 6, size / 2, (c, zc, 0), "black", 0, 48, 0)
            fan(p, "FanRotor_%d" % (k + 1), size - 1, 12, 9, "black", "blade_red", "hub_cinder", (c, zc, -5), (), True)
            for e in (-1, 1):
                p.box((pitch - 10, 7, 4), (c, zc + e * (height / 2 - 5), 5.6), "gun", 1.2)
                p.box((7, height - 26, 4), (c + e * (pitch / 2 - 5), zc, 5.6), "gun" if s * e > 0 else "anod_red", 1.2)
    for z in (13, top - 3):
        p.box((body * 0.55, length - 6, 3), (-body + body * 0.275, mid, z), "black", 1)
        for i in range(3):
            p.box((body - 2, 9, 3), (-body / 2 - 0.5, 80 - i * (length - 18) / 2, z), "anod_red" if i == 1 else "black", 1)
    card_logo(p, "c500", body, top, "black")
    card_back(p, "c500", length, height, mid, "powder", "anod_red", 40)
    card_bracket(p, thick)
    card_power(p, 0, front + 58, top)
    return p


@model("gpu_cinder_c900")
def gpu_c900(name):
    """Three fans in a black tray between silver rails; three red fins mark the heatsink."""
    p, length, height, thick, size = Part(name), 287, 129, 53, 88
    body = thick - 9
    front, mid, top = card_core(p, length, height, body, "dark_alu", 3.0)
    with card_face(p, body):
        zc, pitch = 13 + height / 2, (length - 8) / 3
        for i in range(3):
            c = -mid + (i - 1) * pitch
            p.plate_hole(pitch, height - 16, 6, size / 2, (c, zc, 0), "powder", 0, 48, 0)
            fan(p, "FanRotor_%d" % (i + 1), size - 1, 12, 9, "black", "blade", "hub_cinder", (c, zc, -5), (), True)
        p.ring(size / 2 + 2.6, size / 2, 1.4, (-mid, zc, 6), "anod_red", 56)
        for e in (-1, 1):
            p.box((length, 9, 10), (-mid, zc + e * (height / 2 - 4.5), 0), "alu", 3)
            p.box((5, height - 18, 7), (-mid + e * (length / 2 - 2.5), zc, 0), "powder", 1)
            p.box((70, 2, 0.8), (-mid, zc + e * (height / 2 - 4.5), 10), "anod_red")
    for z in (13, top - 3):
        p.box((9, length, 3), (-body + 3, mid, z), "alu", 1)
        for y in (front + 7, 82):
            p.box((body - 2, 13, 3), (-body / 2 - 0.5, y, z), "powder", 1)
    for i in range(3):
        p.box((body - 12, 2.2, height - 13), (-5 - (body - 13) / 2, mid - 34 + i * 7, 19), "anod_red")
    p.box((body - 4, 4, height - 4), (-body / 2 - 1, front + 2, 15), "powder", 1.4)
    card_logo(p, "c900", body, top, "powder", "led_red", length, mid)
    card_back(p, "c900", length, height, mid, "powder", "anod_red", 70)
    card_bracket(p, thick, "powder")
    for i in range(2):
        card_power(p, i, front + 46 + i * 24, top)
    return p


@model("accel_verdant_h80", "accel_cinder_m60")
def accelerator(name):
    """Passive server card: no fans, the chassis pushes air through it. Power at the tail."""
    p, green = Part(name), name.endswith("h80")
    length, height, thick = 268, 107, 40
    body = thick - 2
    front, mid, top = card_core(p, length, height, body - 2, "alu", 9)
    skin, trim = ("gun", "anod_lime") if green else ("alu", "anod_red")
    x = -body / 2 - 1
    # A full metal box, open at both ends.
    p.box((2.4, length - 2, height), (-body, mid, 13), skin, 0.8)
    p.box((body, length - 2, 2.4), (x, mid, 13), skin, 0.8)
    p.box((body, length - 2, 2.4), (x, mid, top - 2.4), skin, 0.8)
    p.box((2.6, length - 2, height), (2.2, mid, 13), "powder", 0.8)
    for i in range(12):
        p.box((0.7, 0.4, height - 10), (x + (i - 5.5) * 2.9, front + 4, 18), "alu")
    with card_face(p, body + 1.2):
        zc = 13 + height / 2
        if green:
            for i in range(17):
                p.box((3, height - 16, 1.6), (-mid + 124 - i * 6.2, zc, 0), "gun", 0.5)
            p.box((8, height - 2, 2), (-mid + 12, zc, 0), trim, 0.6)
        else:
            for e in (-1, 1):
                p.box((length - 30, 3, 1.6), (-mid, zc + e * 34, 0), trim, 0.5)
            p.prism([(-mid - 60, zc - 26), (-mid + 60, zc - 26), (-mid + 84, zc + 26), (-mid - 36, zc + 26)], 1.8, (0, 0, 0), "powder", 0.6)
        p.quad(108, 12.8, (-mid + (-58 if green else 12), zc, 0.1 if green else 1.8), (0, 0, 1), (0, 1, 0), "label", "gpu_h80" if green else "gpu_m60")
    p.box((body - 6, 40, 1.4), (x, 62, top - 0.2), trim, 0.5)
    p.quad(120, 14.2, (x, -24, top), (0, 0, 1), (1, 0, 0), "led_label", "gpu_h80" if green else "gpu_m60")
    card_bracket(p, thick, outputs=0)
    with p.at(-12, front + 2, top - 18, rot("X", 90)):
        connector(p, 4, 2, (0, 0, 0), "black", h=8, clip=False)
    p.port("PORT_pwr0", (-12, front - 6, top - 18), (0, -1, 0), (1, 0, 0))
    return p


GPUS = {  # length, height, thickness, fans (size, count), power sockets
    "gpu_varro_spark": (172, 111, 38, 84, 1, 0),
    "gpu_varro_pulse4": (242, 116, 42, 92, 2, 1),
    "gpu_varro_surge12": (292, 124, 52, 92, 3, 2),
    "gpu_varro_apex40": (312, 136, 62, 98, 3, 2),
}


@model(*GPUS)
def gpu(name):
    """Stands in its slot: contacts down, IO bracket at +Y, fans facing -X, backplate at +X."""
    p, key = Part(name), name.split("_")[-1]
    length, height, thick, size, fans, sockets = GPUS[name]
    skin, trim, led = {"spark": ("charcoal", "grey", None), "pulse4": ("black", "gun", "led_blue"),
                       "surge12": ("white", "anod_violet", "led_violet"), "apex40": ("powder", "champagne", "led_amber")}[key]
    rear, z0 = 89.0, 13.0
    body = thick - 9
    front, mid, top = card_core(p, length, height, body)
    pipes = {"spark": 0, "pulse4": 3, "surge12": 4, "apex40": 5}[key]
    for i in range(pipes):
        z = z0 + 24 + i * (height - 48) / max(1, pipes - 1)
        x0, x1 = -7.0, -body + 8
        p.sweep([(x0, front + 30, z), (x0, front + 8, z), (x0 - 2, front + 3, z), ((x0 + x1) / 2, front + 1, z), (x1 + 2, front + 3, z), (x1, front + 8, z), (x1, front + 30, z)],
                3, "nickel" if key == "apex40" else "copper", 8)
    # Shroud. A frame with one bore per fan, then skirts, end caps and trim.
    with p.at(-body, 0, 0, rot("Y", -90), rot("Z", -90)):
        # local x = -y(world), local y = world z, local z = away from the PCB
        def lx(y):
            return -y
        pitch = (length - 6) / fans
        w = min(pitch, size + 8)
        edge = 8 if key == "apex40" else 6
        for i in range(fans):
            c = lx(mid) + (i - (fans - 1) / 2) * pitch
            p.plate_hole(pitch, height, 7, size / 2, (c, z0 + height / 2, 0), skin, 0, 48, 0)
            if key != "spark":
                p.ring(size / 2 + 2.2, size / 2, 1.2, (c, z0 + height / 2, 7), trim, 56)
            q = Part("FanRotor_%d" % (i + 1))
            fan(p, "FanRotor_%d" % (i + 1), size - 1, 12, 9 if key == "spark" else 11, skin, "blade", "hub_apex" if key == "apex40" else "hub_varro",
                (c, z0 + height / 2, -5), (), True)
        for s in (-1, 1):
            yy = z0 + height / 2 + s * (height / 2 - edge / 2)
            p.box((length - 6, edge, 3), (lx(mid), yy, 6.6), skin, 1.4)
        if key in ("surge12", "apex40"):
            for i in range(fans - 1):
                c = lx(mid) + (i - (fans - 2) / 2) * pitch
                for s in (-1, 1):
                    h0, h1 = height / 2 - edge, height * 0.16
                    tri = [(c - 21, s * h0), (c + 21, s * h0), (c + 3, s * h1), (c - 3, s * h1)]
                    if s > 0:
                        tri = tri[::-1]
                    p.prism([(x, z0 + height / 2 + y) for x, y in tri], 3.4, (0, 0, 6.6), trim if key == "apex40" or i % 2 == 0 else skin, 1)
        if key == "pulse4":
            for s in (-1, 1):
                with p.at(lx(mid), z0 + height / 2 + s * height * 0.36, 6.8, rot("Z", 28 * s)):
                    p.box((40, 5, 2.4), (0, 0, 0), trim, 1)
        for s in (-1, 1):
            for e in (-1, 1):
                screw(p, (lx(mid) + s * (length / 2 - 8), z0 + height / 2 + e * (height / 2 - 5), 9.5 if key != "spark" else 9.4), 1.9)
    # Side skirts: the top one carries the lit logo, vents leave the fins visible.
    depth = body - 2
    for z, up in ((z0, False), (top - 3, True)):
        p.box((depth * 0.5, length - 6, 3), (-body + depth * 0.25, mid, z), skin, 1)
        ribs = 5 if key != "spark" else 3
        for i in range(ribs):
            y = rear - 8 - i * (length - 16) / (ribs - 1)
            p.box((depth, 7, 3), (-depth / 2 - 1.5, y, z), skin, 1)
    label_y = rear - 64
    if led:
        p.box((17, 104, 3.6), (-body / 2 - 2, label_y, top - 2.6), skin, 1)
        p.quad(94, 11.1, (-body / 2 - 2, label_y, top + 1.0), (0, 0, 1), (1, 0, 0), "led_label", "gpu_" + key)
        p.box((1.6, length - 40, 1), (-body + 3, mid, top - 0.6), led, 0.4)
    else:
        p.box((14, 74, 3.4), (-body / 2 - 2, rear - 50, top - 2.6), skin, 1)
        p.quad(66, 7.8, (-body / 2 - 2, rear - 50, top + 0.8), (0, 0, 1), (1, 0, 0), "label", "gpu_" + key)
    if key == "apex40":
        # Die-cast rails wrap the tail and both long edges.
        for z in (z0 - 1, top - 5):
            p.box((6, length - 2, 6), (-thick + 6, mid, z), "champagne", 2)
        p.box((thick - 4, 7, height), (-thick / 2 + 1, front - 2, z0), "powder", 2)
        p.box((thick - 26, 2, 7), (-thick / 2 + 1, front - 5.6, z0 + height * 0.5 - 3.5), "champagne", 0.8)
        for i in range(9):
            p.box((thick - 18, 0.6, 5), (-thick / 2 + 1, front - 5.3, z0 + 9 + i * 14), "hole") if i != 4 else None
    # Backplate with a flow-through window (or a bare PCB with solder joints on the cheap card).
    if key == "spark":
        rnd = random.Random(1)
        for _ in range(90):
            p.box((0.9, rnd.choice((1, 2)), rnd.choice((1, 2))), (1.1, rnd.uniform(front + 12, rear - 12), rnd.uniform(z0 + 6, top - 14)), rnd.choice(("tin", "tan", "chip")))
        for s in (-1, 1):
            for e in (-1, 1):
                with p.at(0.8, mid + s * 26, z0 + height / 2 + e * 26, rot("Y", 90)):
                    screw(p, (0, 0, 0), 3)
    else:
        plate = {"pulse4": "gun", "surge12": "white"}.get(key, "powder")
        card_back(p, key, length, height, mid, plate, trim if key != "pulse4" else None, 62 if key != "pulse4" else 40)
    card_bracket(p, thick, "nickel" if key != "apex40" else "powder", 4 if key != "spark" else 2)
    for i in range(sockets):
        card_power(p, i, front + 62 + i * 24, top)
    return p


# --- Power supplies ---

@model("psu_hearth_300", "psu_hearth_650", "psu_anvil_850", "psu_hearth_1200")
def psu(name):
    p, watts = Part(name), int(name.rsplit("_", 1)[1])
    shell = {300: "steel", 850: "white"}.get(watts, "powder")
    accent = {300: "grey", 650: "anod_red", 850: "gun", 1200: "champagne"}[watts]
    w, d, h = 150, 140, 86
    # Folded sheet: walls and floor, with the fan opening in the lid.
    p.box((w, d, 1.5), (0, 0, 0), shell, 0.5)
    for s in (-1, 1):
        p.box((1.5, d, h), (s * (w / 2 - 0.75), 0, 0), shell, 0.5)
        p.box((w, 1.5, h), (0, s * (d / 2 - 0.75), 0), shell, 0.5)
    p.plate_hole(w, d, 1.6, 62, (0, 0, h - 1.6), shell, 0, 64, 0.4)
    fan(p, "FanRotor_PSU", 122, 24, 7 if watts == 300 else 9, "black", "blade_light" if watts == 300 else "blade", "hub_anvil" if watts == 850 else "hub_hearth", (0, 0, h - 29))
    p.box((w - 6, d - 6, 2), (0, 0, h - 32), "hole")
    if watts == 300:
        grill(p, 62, h + 1.2, "tin", 7)
    else:
        for i in range(6):
            p.ring(62 - i * 10, 60.4 - i * 10, 1.6, (0, 0, h - 1.4), shell, 48)
        for a in range(3):
            with p.at(0, 0, 0, rot("Z", 60 * a + 15)):
                p.box((122, 3, 1.4), (0, 0, h - 1.5), shell, 0.3)
        p.ring(64.5, 62.4, 0.8, (0, 0, h - 0.1), accent, 64)
    for sx in (-1, 1):
        for sy in (-1, 1):
            screw(p, (sx * 69, sy * 64, h), 2.6)
    for s in (-1, 1):
        with p.at(s * w / 2, 0, h / 2):
            p.quad(118, 60.8, (0, 0, 0), (s, 0, 0), (0, 0, 1), "label", "psu_%d" % watts)
    if watts > 300:
        p.box((w + 0.6, d + 0.6, 2.2), (0, 0, h - 12), accent, 0.4)
    # Rear: honeycomb, C14 inlet and rocker switch.
    y = d / 2
    for i in range(13):
        for j in range(8):
            x = -8 + i * 5.6 + (2.8 if j % 2 else 0)
            with p.at(x, y, 14 + j * 7.6, rot("X", -90)):
                p.disc(2.5, (0, 0, 0.1), "hole", 6)
    with p.at(-46, y, 52, rot("X", -90)):
        p.box((31, 24, 2.4), (0, 0, 0), "black", 0.8)
        p.box((24.5, 17, 0.2), (0, 0, 2.4), "hole")
        for x in (-7, 0, 7):
            p.box((2, 4, 1.2), (x, 1.5 if x else -3, 2.5), "tin")
    p.port("PORT_ac", (-46, y + 2.4, 52), (0, 1, 0), (1, 0, 0))
    with p.at(-46, y, 24, rot("X", -90)):
        p.box((22, 15, 1.6), (0, 0, 0), "black", 0.5)
        with p.at(0, 0, 1.6, rot("Y", 7)):
            p.box((17, 10.5, 2), (0, 0, 0), "charcoal", 0.6)
        p.box((1, 5, 0.1), (-4, 0, 4.2), "white")
    # Front: where the cables leave.
    y = -d / 2
    if watts == 300:
        with p.at(28, y, 34, rot("X", 90)):
            p.ring(19, 14, 3, (0, 0, 0), "black", 28)
            p.cyl(14.2, 0.4, (0, 0, 0), "hole", 28)
        at = {"atx24": (28, 34), "eps8": (20, 28), "pcie0": (36, 28), "pcie1": (36, 40), "sata": (20, 40)}
        for key, (x, z) in at.items():
            p.port("PORT_" + key, (x, y - 1, z), (0, -1, 0), (1, 0, 0))
        for i in range(9):
            for j in range(4):
                with p.at(-60 + i * 6.4, y, 18 + j * 14, rot("X", 90)):
                    p.box((2.6, 10, 0.12), (0, 0, 0), "hole")
    else:
        p.box((138, 2, 66), (0, y - 0.6, 8), "black", 0.6)
        spots = {"atx24": (32, 58, 12), "eps8": (-20, 58, 4), "sata": (-52, 58, 3), "pcie0": (54, 26, 4), "pcie1": (29, 26, 4)}
        if watts >= 850:
            spots.update(pcie2=(4, 26, 4), pcie3=(-21, 26, 4))
        for key, (x, z, cols) in spots.items():
            with p.at(x, y - 1.4, z, rot("X", 90)):
                connector(p, cols, 2, (0, 0, 0), "charcoal", h=6, clip=False)
            p.port("PORT_" + key, (x, y - 7.4, z), (0, -1, 0), (1, 0, 0))
    return p


# --- Fans ---

@model("fan_breeze_120", "fan_halo_120")
def case_fan(name):
    p, halo = Part(name), name == "fan_halo_120"
    fan(p, "FanRotor_Case", 120, 25, 7 if halo else 9, "white" if halo else "black", "blade" if halo else "blade_light", "hub_cinder" if halo else "hub_breeze",
        (0, 12.5, 60), (rot("X", 90),), False, "led_red" if halo else "led_blue")
    for sx in (-1, 1):
        for sz in (0, 1):
            for y in (-1, 1):
                p.box((13, 1.6, 13), (sx * 52.5, y * 12.6, 1 + sz * 105), "rubber", 0.7)
    p.port("PORT_lead", (50, 11, 6), (0, 1, 0), (1, 0, 0))
    return p


@model("prop_box_fan")
def box_fan(name):
    p, s, d = Part(name), 500, 130
    with p.at(0, 0, 14):
        for sx in (-1, 1):
            p.box((26, d, s), (sx * (s / 2 - 13), 0, 0), "white", 9)
            p.box((s - 40, d, 26), (0, 0, 0 if sx < 0 else s - 26), "white", 9)
        fan(p, "FanRotor_Box", 446, 70, 5, "white", "blade_light", "hub_varro", (0, 35, s / 2), (rot("X", 90),), True)
        with p.at(0, 0, s / 2, rot("X", 90)):
            for z in (d / 2 - 6, -d / 2 + 6):
                p.ring(232, 224, 4, (0, 0, z - 2), "white", 64)
                for i in range(23):
                    x = (i - 11) * 19.6
                    half = math.sqrt(228 ** 2 - x * x)
                    p.box((3, 2 * half, 4), (x, 0, z - 2), "white", 0.8)
                p.box((452, 5, 4), (0, 0, z - 3), "white", 1)
                p.box((5, 452, 4), (0, 0, z - 3), "white", 1)
            p.cyl(46, 4, (0, 0, d / 2 - 6), "white", 40, 2)
            p.quad(52, 23, (0, 0, d / 2 - 2), (0, 0, 1), (0, 1, 0), "label", "box_fan")
        p.sweep([(-70, 0, s - 2), (-66, 0, s + 24), (-50, 0, s + 34), (50, 0, s + 34), (66, 0, s + 24), (70, 0, s - 2)], 8, "charcoal", 10)
        with p.at(180, 0, s):
            p.cyl(17, 5, (0, 0, 0), "charcoal", 28, 1.5)
            p.box((5, 30, 12), (0, 0, 5), "grey", 2)
    for sx in (-1, 1):
        p.box((40, 210, 16), (sx * 190, 0, 0), "charcoal", 5)
    p.port("PORT_ac", (-200, 66, 50), (0, 1, 0), (1, 0, 0))
    return p


# --- The bench the rig is built on, and the wall outlet ---

BOARD_AT, PSU_AT, SSD_AT, FAN_AT = (130, 0, 22), (-262, 72, 12), (-270, -106, 14), (330, 15, 12)


@model("prop_test_bench")
def test_bench(name):
    p = Part(name)
    p.box((770, 350, 3.9), (0, 0, 8), "tray")
    # The visible face is a grid: with corners only, their occlusion would darken all of it.
    nx, ny = 44, 20
    v = [((i / nx - 0.5) * 756, (j / ny - 0.5) * 336, 12) for j in range(ny + 1) for i in range(nx + 1)]
    p.add(v, [(j * (nx + 1) + i, j * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i) for j in range(ny) for i in range(nx)], "tray")
    for sx in (-1, 1):
        p.box((8, 350, 14), (sx * 381, 0, 4), "dark_alu", 2)
        p.box((754, 8, 14), (0, sx * 171, 4), "dark_alu", 2)
        for sy in (-1, 1):
            p.cyl(15, 5, (sx * 360, sy * 150, 0), "rubber", 24, 1)
            screw(p, (sx * 366, sy * 158, 12), 4)
    for i in range(16):
        for y in (-150, 150):
            p.box((22, 6, 0.1), (-100 + i * 27, y, 12), "hole")
    for x, y in HOLES:
        p.lathe([(3.4, 0), (3.4, 9), (2.2, 10)], "gold", 6, (BOARD_AT[0] + x, BOARD_AT[1] + y, 12))
    # Power supply cradle.
    x, y, z = PSU_AT
    for s in (-1, 1):
        p.box((3, 146, 30), (x + s * 77.5, y, z), "powder", 1)
        for e in (-1, 1):
            p.box((14, 3, 18), (x + s * 71, y + e * 72.5 - (0 if e > 0 else 0), z), "powder", 1)
    # Drive bay, turned so the drive's connectors face the board.
    with p.at(SSD_AT[0], SSD_AT[1], 0, rot("Z", -90)):
        for s in (-1, 1):
            p.box((6, 96, 2), (s * 30, 0, 12), "rubber", 0.5)
            p.box((2.5, 80, 12), (s * 37.5, -4, 12), "powder", 0.8)
        p.box((78, 2.5, 8), (0, -53, 12), "powder", 0.8)
    # Fan bracket: two uprights hold the frame edge-on to the board.
    x, y, z = FAN_AT
    for s in (-1, 1):
        p.box((31, 3, 44), (x, y + s * 62.5, z), "powder", 1)
        p.box((31, 14, 3), (x, y + s * 69, z), "powder", 1)
        screw(p, (x, y + s * 70, z + 3), 3)
    # Power switch console. The button is its own lit surface.
    p.box((92, 40, 16), (-108, -138, 12), "charcoal", 3)
    p.quad(36, 12.6, (-88, -138, 28), (0, 0, 1), (0, 1, 0), "label", "power_mark")
    p.ring(13.5, 10.6, 3, (-132, -138, 27.5), "nickel", 36)
    p.cyl(10.4, 4.5, (-132, -138, 27), "nickel", 32, 1)
    p.ring(8, 6.4, 0.4, (-132, -138, 31.4), "led_green", 32)
    return p


@model("prop_wall_outlet")
def outlet(name):
    """Duplex outlet. The origin is on the wall; the face points to -Y."""
    p = Part(name)
    with p.at(0, 0, 0, rot("X", 90)):
        p.box((72, 116, 5), (0, 0, 0), "white", 2)
        for i, y in enumerate((-20, 20)):
            p.box((34, 29, 2), (0, y, 4.6), "white", 1)
            for x, h in ((-6.4, 8), (6.4, 6.5)):
                p.box((2, h, 0.1), (x, y + 3, 6.6), "hole")
            p.cyl(2.4, 0.1, (0, y - 7, 6.6), "hole", 14)
            p.port("PORT_ac%d" % i, (0, y, 6.6), (0, 0, 1), (1, 0, 0))
        screw(p, (0, 0, 5), 2.8)
    return p


# --- Cable plugs: origin on the mating plane, wires leave along +Z ---

@model("plug_pcie16")
def plug_pcie16(name):
    """Compact 12+4 pin plug of the largest cards."""
    p = Part(name)
    p.box((18.6, 7, 13), (0, 0, -3), "black", 0.6)
    p.box((20.4, 8.6, 9), (0, 0, 1.2), "charcoal", 0.8)
    p.box((20.6, 8.8, 1.2), (0, 0, 7), "lime")
    p.box((5, 1.2, 12), (0, -6.2, -3), "black", 0.4)
    return p


@model("plug_atx24", "plug_eps8", "plug_pcie8", "plug_sata6")
def power_plug(name):
    p = Part(name)
    cols = {"plug_atx24": 12, "plug_eps8": 4, "plug_pcie8": 4, "plug_sata6": 3}[name]
    w, d = cols * 4.2, 8.4
    p.box((w, d, 14), (0, 0, -3), "black", 0.6)
    p.box((w + 1.4, d + 1.4, 9), (0, 0, 1.2), "black", 0.8)
    for i in range(cols):
        for s in (-1, 1):
            p.cyl(1.75, 0.8, ((i - (cols - 1) / 2) * 4.2, s * 2.1, 11), "hole", 8)
    if cols > 4:
        p.box((0.4, d + 1.6, 9.2), (w / 2 - 8.6, 0, 1.1), "hole")
    # Latch: arm, thumb pad and hook.
    p.box((4.6, 1.2, 14), (0, -d / 2 - 2.2, -4), "black", 0.4)
    p.box((6, 2.4, 3.5), (0, -d / 2 - 1.8, 7), "black", 0.7)
    return p


@model("plug_sata_power")
def plug_sata_power(name):
    p = Part(name)
    p.box((24, 6.5, 14), (0, 0, -3), "black", 0.8)
    p.box((26, 8, 5), (0, 0, 4), "black", 1)
    return p


@model("plug_sata_data")
def plug_sata_data(name):
    p = Part(name)
    p.box((12.5, 5, 15), (0, 0, -3), "black", 0.8)
    p.box((10, 0.6, 9), (0, -3.1, 0), "nickel", 0.2)
    p.box((9.4, 3.2, 5), (0, 0, 11.5), "black", 0.8)
    return p


@model("plug_fan4")
def plug_fan4(name):
    p = Part(name)
    p.box((10.4, 4.6, 11), (0, 0, 0), "black", 0.4)
    for i in range(4):
        p.box((1.5, 0.2, 5), ((i - 1.5) * 2.54, -2.35, 3), "hole")
    return p


@model("plug_c13")
def plug_c13(name):
    p = Part(name)
    p.box((22.5, 15, 8), (0, 0, -6), "black", 1.5)
    p.loft([[(x * k, y * k, z) for x, y in ((13.5, -7), (13.5, 7), (10.5, 10), (-10.5, 10), (-13.5, 7), (-13.5, -7), (-10.5, -10), (10.5, -10))]
            for k, z in ((0.96, 0), (1, 1.5), (1, 20), (0.86, 28))], "black", caps=(True, True))
    for i in range(5):
        p.lathe([(6.2 - i * 0.35, 0), (6.2 - i * 0.35, 2.4)], "black", 16, (0, 0, 28 + i * 3.6))
    p.cyl(4.4, 19, (0, 0, 28), "black", 14)
    return p


@model("plug_wall")
def plug_wall(name):
    p = Part(name)
    p.loft([[(x * k, y * k, z) for x, y in ((14, -11), (14, 8), (9, 13), (-9, 13), (-14, 8), (-14, -11), (-9, -14), (9, -14))]
            for k, z in ((1, 0), (1, 13), (0.72, 22))], "black", caps=(True, True))
    for i in range(5):
        p.lathe([(6.4 - i * 0.35, 0), (6.4 - i * 0.35, 2.4)], "black", 16, (0, 0, 22 + i * 3.6))
    p.cyl(4.4, 19, (0, 0, 22), "black", 14)
    return p


@model("plug_rj45")
def plug_rj45(name):
    p = Part(name)
    p.box((11.7, 8.2, 16), (0, 0, -8), "glass", 0.5)
    p.box((13, 9.6, 14), (0, 0, 7), "blue", 1.5)
    p.box((5, 1, 14), (0, -5.2, -6), "glass", 0.3)
    return p


# --- Servers: 19-inch rack, 1U = 44.45 mm. A chassis origin is the bottom centre of its front face plane. ---

U = 44.45
RACK_UNITS = 42
INNER = 433.4  # clear width inside a chassis


def rack_ears(p, units, h, grips=True):
    for s in (-1, 1):
        p.box((24, 2.4, h), (s * 229.3, -1.2, 0), "powder", 0.8)
        for k in range(units):
            for z in (6.35, U - 7.35):
                with p.at(s * 233, -2.45, k * U + z, rot("X", 90)):
                    p.disc(3.2, (0, 0, 0), "hole")
        if grips:
            grip = min(h - 10, 90)
            z0 = (h - grip) / 2
            p.sweep([(s * 224, -2, z0), (s * 224, -26, z0 + 3), (s * 224, -30, z0 + 8), (s * 224, -30, z0 + grip - 8), (s * 224, -26, z0 + grip - 3), (s * 224, -2, z0 + grip)], 3.2, "alu", 8)


def chassis(p, units, depth, lid=None):
    """Folded steel tray with ears, handles and slide rails. Front at -Y, body runs back to +Y."""
    h, w = units * U - 1, 436
    p.box((w, depth, 1.2), (0, depth / 2, 0), "steel", 0.3)
    for s in (-1, 1):
        p.box((1.2, depth, h), (s * (w / 2 - 0.6), depth / 2, 0), "steel", 0.3)
        p.box((8, depth - 60, 32), (s * (w / 2 + 4), depth / 2 + 20, h / 2 - 16), "tin", 1)
    rack_ears(p, units, h)
    if lid:
        p.box((w, depth, 1.2), (0, depth / 2, h - 1.2), "steel" if lid == "steel" else "powder", 0.3)
        p.sheet((-w / 2 + 1, 2, h + 0.02), (w - 2, 0, 0), (0, depth - 4, 0), 12, 18, lid)
    else:
        # Painted lining, so the open chassis reads as a lit interior and not a black box.
        half = w / 2 - 1.3
        p.sheet((-half, 2, 1.3), (2 * half, 0, 0), (0, depth - 4, 0), 22, 36, "zinc")
        p.sheet((-half, 2, 1.3), (0, depth - 4, 0), (0, 0, h - 2), 36, 8, "zinc")
        p.sheet((half, 2, 1.3), (0, 0, h - 2), (0, depth - 4, 0), 8, 36, "zinc")
    return h


def drive_bay(p, x, z, w, h, handle="blue"):
    with p.at(x, 0, z):
        p.box((w, 6, h), (0, -3, 0), "bezel", 0.8)
        for i in range(int((w - 34) / 5)):
            p.box((3, 0.2, h * 0.6), (-w / 2 + 26 + i * 5, -6.1, h * 0.2), "hole")
        p.box((14, 3, h - 5), (-w / 2 + 10, -7, 2.5), "black", 1)
        p.box((5, 1, 5), (-w / 2 + 10, -8.4, h / 2 - 2.5), handle, 0.5)
        p.box((2, 0.8, 3), (w / 2 - 5, -6.2, h * 0.6), "led_green")
        p.box((2, 0.8, 3), (w / 2 - 5, -6.2, h * 0.25), "led_blue")


def control_panel(p, h):
    """The same on every server, at the right: power button, status bar and front network port."""
    with p.at(189, 0, 0):
        p.box((44, 5, h - 1), (0, -2.5, 0.5), "bezel", 0.8)
        z = h - 22 if h > 60 else h / 2
        with p.at(-10, -5, z, rot("X", 90)):
            p.ring(8, 6.2, 2, (0, 0, 0), "nickel", 24)
            p.cyl(6, 1.4, (0, 0, 0), "bezel", 24, 0.4)
            p.ring(4, 3, 0.2, (0, 0, 1.4), "led_green", 20)
        p.port("BTN_power", (-10, -6.4, z), (0, -1, 0), (1, 0, 0))
        z = h - 52 if h > 60 else h / 2 - 8
        x = -10 if h > 60 else 11
        p.box((16.4, 1.4, 15), (x, -5.4, z), "nickel", 0.5)
        p.box((11.7, 0.1, 8.6), (x, -6.15, z + 2.4), "hole")
        p.port("PORT_net0", (x, -6.2, z + 6.7), (0, -1, 0), (1, 0, 0))
        if h > 60:
            for i in range(5):
                p.box((3, 0.6, 7), (13, -5.2, h - 32 - i * 12), "led_green")


def server_rear(p, depth, supplies, plate, ports=(), tall=40):
    """`supplies` are (x, z) of 73.5 x 40 mm units; `plate` is the sheet around them (x0, x1, h)."""
    x0, x1, h = plate
    p.box((x1 - x0, 1.2, h - 1), ((x0 + x1) / 2, depth - 0.6, 0.5), "steel", 0.2)
    for i, (x, z) in enumerate(supplies):
        with p.at(x, depth, z + tall / 2, rot("X", -90)):
            p.box((73, tall - 1, 3), (0, 0, 0), "tin", 0.6)
            p.box((27, 20, 3), (-19, 0, 3), "black", 0.6)
            p.box((23, 15, 0.1), (-19, 0, 6), "hole")
            p.ring(16, 14.6, 1, (17, 0, 3), "tin", 20)
            grill(p, 14.6, 4, "tin", 2, 0.6, 2)
            p.box((5, 14, 5), (34, 0, 3), "green", 1)
            p.port("PORT_ac%d" % i, (-19, 0, 6), (0, 0, 1), (1, 0, 0))
    for i, x in enumerate(ports):
        with p.at(x, depth, 20, rot("X", -90)):
            p.box((15.5, 13.5, 2), (0, 0, 0), "nickel", 0.5)
            p.box((11.7, 8.4, 0.1), (0, 0, 2), "hole")


@model("server_node_1u")
def node_1u(name):
    p, depth = Part(name), 680
    h = chassis(p, 1, depth, "steel")
    p.box((434, 2, h), (0, 1, 0), "powder", 0.4)
    for i in range(4):
        drive_bay(p, -168 + i * 84, 9, 80, 26)
    p.quad(42, 8.4, (146, 0, 30), (0, -1, 0), (0, 0, 1), "label", "node_1u")
    for i in range(10):
        p.box((2.6, 0.2, 14), (128 + i * 4, -0.1, 7), "hole")
    control_panel(p, h)
    for i in range(30):
        for j in range(4):
            p.box((6, 14, 0.1), (-200 + i * 13.8, 150 + j * 20, h), "hole")
    p.quad(60, 30, (120, 560, h), (0, 0, 1), (0, 1, 0), "label", "warning")
    server_rear(p, depth, ((-170, 2), (-90, 2)), (-217, 217, h), (10, 28, 46, 64))
    return p


@model("server_node_2u")
def node_2u(name):
    """Black 2U with 24 upright drives and a red bezel line."""
    p, depth = Part(name), 720
    h = chassis(p, 2, depth, "powder")
    p.box((434, 2, h), (0, 1, 0), "powder", 0.4)
    for i in range(24):
        with p.at(-207.5 + i * 15.6, 0, 7):
            p.box((14.6, 6, 70), (0, -3, 0), "bezel" if i % 2 else "black", 0.6)
            for k in range(4):
                p.box((8, 0.2, 3), (0, -6.1, 14 + k * 7), "hole")
            p.box((9, 2.4, 14), (0, -7, 50), "anod_red", 0.6)
            p.box((2, 0.6, 2), (-3, -6.2, 5), "led_green")
    p.box((372, 7, 5), (-28, -3.5, h - 7), "anod_red", 1)
    control_panel(p, h)
    p.quad(42, 8.4, (189, -5, 7), (0, -1, 0), (0, 0, 1), "label", "node_2u")
    for s in (-1, 1):
        p.box((12, depth - 80, 1.2), (s * 150, depth / 2, h), "anod_red", 0.4)
    for i in range(24):
        for j in range(3):
            p.box((9, 5, 0.1), (-138 + i * 12, 110 + j * 12, h + 0.05), "hole")
    p.quad(60, 30, (90, 600, h + 0.05), (0, 0, 1), (0, 1, 0), "label", "warning")
    server_rear(p, depth, ((-170, 3), (-170, 45)), (-217, 217, h), (10, 28, 46, 64))
    return p


NODE_SEATS = [(x, 667, 16) for x in (-170, -108, -46, 16)]


@model("server_node_4u_gpu")
def node_4u(name):
    """Open 4U chassis. SLOT_gpu0..3 seat accelerators; PORT_gpu0..3 are their power headers."""
    p, depth = Part(name), 760
    h = chassis(p, 4, depth)
    # Front: fan wall behind bores, above a row of drives.
    p.box((378, 2, 40), (-28, 1, 0), "powder", 0.4)
    for i in range(4):
        x = -168 + i * 93.4
        with p.at(x, 0, 104, rot("X", 90)):
            p.plate_hole(93.4, 128, 2, 44, (0, 0, -2), "powder", 0, 36)
            grill(p, 44, 0.6, "tin", 3, 0.8, 2)
        fan(p, "FanRotor_Node_%d" % i, 92, 38, 9, "black", "blade", "hub_hearth", (x, 42, 104), (rot("X", 90),))
        drive_bay(p, x, 6, 88, 27)
    p.box((436, 14, 7), (0, 0, h - 8), "powder", 1)
    p.quad(92, 14, (-160, -7, h - 5), (0, -1, 0), (0, 0, 1), "label", "node_4u")
    p.box((434, 2, 60), (0, 46, 1), "zinc")
    control_panel(p, h - 9)
    # Main board: two processors under passive sinks, eight memory sticks each.
    p.sheet((-210, 78, 10), (420, 0, 0), (0, 380, 0), 28, 24, "pcb_tile")
    p.box((420, 380, 2), (0, 268, 7.8), "black")
    for sx in (-1, 1):
        with p.at(sx * 106, 180, 10):
            p.box((78, 78, 6), (0, 0, 0), "nickel", 1)
            for i in range(17):
                p.box((1.6, 100, 58), ((i - 8) * 4.8, 0, 6), "alu")
            for y in (-26, 0, 26):
                p.sweep([(-42, y, 16), (-45, y, 28), (-42, y, 40), (42, y, 40), (45, y, 28), (42, y, 16)], 3, "copper", 6)
        for k in range(8):
            x = sx * 106 + (1 if k > 3 else -1) * (55 + (k % 4) * 9.4)
            p.box((6, 142, 6), (x, 180, 10), "slot", 0.5)
            p.box((1.4, 133, 30), (x, 180, 14), "green")
            for c in range(9):
                p.box((3.4, 9, 12), (x, 180 + (c - 4) * 14, 24), "chip")
    for i in range(10):
        p.lathe([(4, 0), (4, 11), (3.2, 12)], "tin", 10, (-190 + i * 42, 300, 10))
    for x, y in ((-150, 350), (-60, 360), (60, 350)):
        p.box((34, 34, 9), (x, y, 10), "gun", 1.5)
        for i in range(5):
            p.box((34, 2.4, 6), (x, y + (i - 2) * 7, 19), "gun")
    # Accelerator risers: one slot per card, with a green latch at the front end.
    p.box((250, 200, 3), (-80, 655, 9), "pcb_tile")
    for i, (x, y, z) in enumerate(NODE_SEATS):
        for s in (-1, 1):
            p.box((2.4, 89, 11), (x + s * 2.6, y, 12), "nickel", 0.5)
            p.box((7.6, 3, 11), (x, y + s * 45, 12), "slot", 0.5)
        p.box((3, 89, 3), (x, y, 12), "hole")
        p.box((8, 10, 10), (x, y - 51, 12), "lime", 1.2)
        p.port("SLOT_gpu%d" % i, (x, y, z), (0, 0, 1), (1, 0, 0))
    # Card guide with a support comb in front of the cards.
    p.box((250, 3, 26), (-80, 478, 9), "zinc", 0.8)
    # Four hot-swap supplies, and the board that feeds the cards.
    for x in (98, 174):
        for z in (3, 45):
            p.box((73.5, 184, 40), (x, depth - 94, z), "tin", 1)
        p.box((60, 150, 0.3), (x, depth - 100, 85), "gun")
    p.box((152, 60, 2), (136, 530, 62), "pcb_tile")
    for sx in (68, 204):
        p.cyl(3, 52, (sx, 530, 10), "nickel", 8)
    for i in range(4):
        with p.at(82 + i * 36, 508, 64):
            p.box((22, 12, 13), (0, 0, 0), "black", 0.6)
        with p.at(82 + i * 36, 503, 71, rot("X", 90)):
            connector(p, 4, 2, (0, 0, 0), "white", h=7, clip=False)
        p.port("PORT_gpu%d" % i, (82 + i * 36, 496, 71), (0, -1, 0), (1, 0, 0))
        p.lathe([(8, 0), (8, 20), (7, 21)], "chip", 14, (76 + i * 40, 540, 64))
    p.quad(60, 30, (136, 640, 85.4), (0, 0, 1), (0, 1, 0), "label", "warning")
    server_rear(p, depth, ((98, 3), (174, 3), (98, 45), (174, 45)), (56, 217, h), ())
    p.box((272, 1.2, 9), (-81, depth - 0.6, 0.5), "steel", 0.2)
    p.box((272, 1.2, h - 134), (-81, depth - 0.6, 134), "steel", 0.2)
    return p


@model("prop_net_switch")
def net_switch(name):
    p, depth = Part(name), 260
    h = U - 1
    p.box((438, depth, h), (0, depth / 2, 0), "powder", 1.5)
    p.box((436, 2, h), (0, 0, 0), "blue", 0.6)
    rack_ears(p, 1, h, False)
    p.quad(68, 9.7, (-172, -1, 32), (0, -1, 0), (0, 0, 1), "label", "switch")
    for i in range(24):
        x, z = -120 + (i // 2) * 16 + (i // 12) * 8, 6 + (1 - i % 2) * 17
        with p.at(x, -1, z):
            p.box((14.5, 2, 14), (0, -1, 0), "nickel", 0.4)
            p.box((11.7, 0.1, 8.4), (0, -2.05, 2.4), "hole")
            p.box((2.4, 0.4, 1.4), (-4.5, -2.1, 11.6), "led_green")
            p.box((2.4, 0.4, 1.4), (4.5, -2.1, 11.6), "led_amber")
            p.port("PORT_net%02d" % i, (0, -2, 6.6), (0, -1, 0), (1, 0, 0))
    for i in range(4):
        x = 98 + i * 19
        p.box((15.5, 2, 12), (x, -2, 14), "nickel", 0.5)
        p.box((13.4, 0.1, 9), (x, -3.05, 15.5), "hole")
        p.port("PORT_sfp%d" % i, (x, -3, 20), (0, -1, 0), (1, 0, 0))
    for i in range(3):
        p.box((3, 0.4, 3), (-196 + i * 10, -1.2, 12), ("led_green", "led_blue", "led_amber")[i])
    with p.at(-150, depth, h / 2, rot("X", -90)):
        p.box((31, 24, 2.4), (0, 0, 0), "black", 0.8)
        p.box((24.5, 17, 0.2), (0, 0, 2.4), "hole")
        p.port("PORT_ac0", (0, 0, 2.4), (0, 0, 1), (1, 0, 0))
    return p


@model("rack_blank")
def rack_blank(name):
    """1U vented filler panel for the empty units between servers."""
    p, h = Part(name), U - 1
    p.box((436, 2, h), (0, 0, 0), "bezel", 0.5)
    rack_ears(p, 1, h, False)
    for i in range(34):
        for j in range(3):
            p.box((8, 0.1, 5), (-198 + i * 12, -1.05, 9 + j * 10), "hole")
    return p


@model("rack_corbel_n4")
def rack(name):
    """42U open-front rack. SLOT_U01..U42 seat a chassis by its front face, bottom to top."""
    p, w, depth = Part(name), 600, 900
    base = 90.0
    inner = RACK_UNITS * U
    height = base + inner + 70
    f = -depth / 2
    p.box((w, depth, 45), (0, 0, 40), "powder", 3)
    p.box((w, depth, 45), (0, 0, height - 45), "powder", 3)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.box((42, 42, height - 60), (sx * (w / 2 - 21), sy * (depth / 2 - 21), 60), "powder", 3)
            p.cyl(24, 14, (sx * 250, sy * 390, 0), "rubber", 20, 3)
            p.cyl(8, 30, (sx * 250, sy * 390, 12), "tin", 10)
        x = sx * (w / 2 - 2)
        for lining in (0, 1):
            u, v = ((0, depth - 84, 0), (0, 0, height - 130))
            out = (sx > 0) != bool(lining)
            p.sheet((x - sx * 3 * lining, f + 42, 85), u if out else v, v if out else u, *((6, 14) if out else (14, 6)), "bezel" if lining else "powder")
        # Mounting rails: square cage-nut holes, three per unit, front and rear.
        for ry, face in ((f + 60, -1), (f + 790, 1)):
            p.box((32, 3, inner), (sx * 239, ry, base), "steel", 0.5)
            p.box((3, 36, inner), (sx * 256, ry - face * 18, base), "steel", 0.5)
            if face < 0:
                for k in range(RACK_UNITS):
                    for z in (6.35, 22.2, 38.1):
                        p.quad(7, 7, (sx * 233, ry + face * 1.5, base + k * U + z), (0, face, 0), (0, 0, 1), "hole")
        # Vertical cable combs beside the front rails.
        for k in range(24):
            p.box((14, 46, 3), (sx * 276, f + 34, base + 40 + k * 75), "bezel", 1)
    p.quad(150, 31, (0, f, height - 22), (0, -1, 0), (0, 0, 1), "label", "rack_logo")
    p.box((420, 4, 3), (0, f + 6, height - 49), "led_white")
    for i, y in enumerate((-200, 200)):
        p.plate_hole(300, 300, 4, 104, (0, y, height), "powder", 0, 40, 1)
        fan(p, "FanRotor_Rack_%d" % i, 206, 40, 7, "black", "blade", "hub_breeze", (0, y, height - 38), (), True)
        with p.at(0, y, 0):
            grill(p, 104, height + 5, "tin", 4, 1.2, 2)
    # Rear power strip with 12 outlets.
    x, y = 205, f + 838
    p.box((56, 46, 1500), (x, y, base + 180), "powder", 3)
    for i in range(12):
        z = base + 260 + i * 112
        p.box((34, 2, 26), (x, y + 23.4, z), "black", 0.8)
        p.box((26, 0.2, 18), (x, y + 24.5, z + 4), "hole")
        p.box((3, 0.6, 3), (x - 22, y + 23.2, z + 11), "led_green")
        p.port("PORT_pdu%02d" % i, (x, y + 24.4, z + 13), (0, 1, 0), (1, 0, 0))
    for k in range(RACK_UNITS):
        p.port("SLOT_U%02d" % (k + 1), (0, f + 58.5, base + k * U), (0, 0, 1), (1, 0, 0))
    return p


def path_of(name):
    return os.path.join(MODELS, "plugs" if name.startswith("plug_") else "", name + ".glb")


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    names = [a for a in args if a in BUILDERS] or list(BUILDERS)
    os.makedirs(os.path.join(MODELS, "plugs"), exist_ok=True)
    for name in names:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        root = BUILDERS[name](name).build()
        bpy.context.view_layer.update()
        tris, size = export(root, path_of(name))
        print("BUILT %-20s %6d tris %5d KB" % (name, tris, size // 1024), flush=True)


if __name__ == "__main__":
    main()
