"""Draws the shared textures used by build_parts.py. Run with a Python that has Pillow and numpy.

    python tools/blender/make_textures.py

Writes assets/models/textures/* and tools/blender/atlas.json (label rectangles in UV space).
"""
import json, os, random
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "assets", "models", "textures")
FONTS = "C:/Windows/Fonts/"
SIZE, HIGH = 2048, 3072
random.seed(7)
rng = np.random.default_rng(7)
os.makedirs(OUT, exist_ok=True)


def font(px, mono=False):
    f = ImageFont.truetype(FONTS + ("consolab.ttf" if mono else "bahnschrift.ttf"), px)
    if not mono:
        f.set_variation_by_name("Bold")
    return f


def text(d, xy, s, px, fill, anchor="lm", mono=False):
    d.text(xy, s, font=font(px, mono), fill=fill, anchor=anchor)


def barcode(d, x, y, w, h, fill=(20, 20, 20)):
    end = x + w
    while x < end:
        bar = random.choice((2, 2, 3, 5))
        d.rectangle((x, y, min(x + bar, end), y + h), fill=fill)
        x += bar + random.choice((2, 3, 4))


# --- Label atlas ---

atlas = Image.new("RGB", (SIZE, HIGH), (30, 31, 33))
rects = {}
pending = []


def region(name, w, h, bg):
    tile = Image.new("RGB", (w, h), bg)
    pending.append((h, name, bg, tile))
    return tile, ImageDraw.Draw(tile), lambda: None


def pack():
    """Shelf packing, tallest first. Returns the rows used."""
    x, y, row = 8, 8, 0
    for h, name, bg, tile in sorted(pending, key=lambda p: (-p[0], p[1])):
        w = tile.width
        if x + w + 8 > SIZE:
            x, y, row = 8, y + row + 8, 0
        assert y + h <= HIGH, "atlas is full at " + name
        # Bleed the background past the rectangle so mipmaps do not pull in neighbours.
        ImageDraw.Draw(atlas).rectangle((x - 4, y - 4, x + w + 3, y + h + 3), fill=bg)
        atlas.paste(tile, (x, y))
        rects[name] = [x / SIZE, 1 - (y + h) / HIGH, (x + w) / SIZE, 1 - y / HIGH]
        x += w + 8
        row = max(row, h)
    return y + row


for gb, mhz, bg, ink in ((4, 2133, (225, 226, 222), (25, 28, 30)), (8, 2666, (32, 92, 150), (240, 244, 248)),
                         (16, 3600, (150, 28, 34), (248, 240, 238)), (32, 6000, (24, 24, 26), (214, 176, 92)),
                         (24, 7200, (236, 237, 238), (38, 40, 46))):
    t, d, done = region("ram_%d" % gb, 620, 130, bg)
    text(d, (24, 44), "QUILL" if gb == 24 else "TALLY", 58, ink)
    text(d, (26, 98), "DDR %d MHz  CL%d  1.2V" % (mhz, 15 + gb // 8), 24, ink)
    text(d, (596, 66), "%dGB" % gb, 84, ink, "rm")
    done()
for cap, bg, ink in (("250 GB", (36, 40, 46), (110, 200, 225)), ("1 TB", (20, 20, 22), (235, 150, 60))):
    t, d, done = region("ssd_" + cap.replace(" ", "").lower(), 500, 360, bg)
    d.polygon([(0, 236), (500, 150), (500, 186), (0, 272)], fill=ink)
    text(d, (28, 62), "BURROW", 78, (238, 240, 242))
    text(d, (30, 120), "solid state drive", 30, (170, 176, 182))
    text(d, (472, 296), cap, 84, ink, "rm")
    text(d, (30, 326), "SATA 6Gb/s", 24, (150, 154, 160))
    done()
t, d, done = region("ssd_nvme", 600, 150, (20, 21, 23))
d.polygon([(330, 0), (372, 0), (322, 150), (280, 150)], fill=(60, 200, 170))
text(d, (20, 52), "BURROW", 62, (238, 240, 242))
text(d, (22, 112), "NVMe  7000 MB/s", 28, (150, 156, 162))
text(d, (580, 78), "2 TB", 84, (60, 200, 170), "rm")
done()
for watts, bg in ((300, (232, 230, 222)), (650, (232, 232, 232)), (1200, (22, 22, 24)), (850, (226, 230, 234))):
    ink = (24, 24, 26) if watts < 1000 else (222, 186, 104)
    t, d, done = region("psu_%d" % watts, 640, 330, bg)
    text(d, (22, 40), "ANVIL" if watts == 850 else "HEARTH", 52, ink)
    text(d, (618, 40), "%dW" % watts, 56, ink, "rm")
    text(d, (24, 82), "AC INPUT 100-240V~ 50/60Hz", 20, ink, mono=True)
    for y in (104, 138, 172, 240):
        d.line((22, y, 618, y), fill=ink, width=2)
    for col in range(6):
        d.line((22 + col * 119.2, 104, 22 + col * 119.2, 240), fill=ink, width=2)
    amps = [watts // 25, watts // 25, watts // 12, 0.3, 3]
    for col, (rail, amp) in enumerate(zip(("+3.3V", "+5V", "+12V", "-12V", "+5Vsb"), amps)):
        x = 81 + col * 119.2
        text(d, (x, 121), rail, 22, ink, "mm", True)
        text(d, (x, 155), "%sA" % amp, 22, ink, "mm", True)
        text(d, (x, 206), "%dW" % (watts if col == 2 else watts // 6), 20, ink, "mm", True)
    barcode(d, 24, 262, 250, 46, ink)
    text(d, (618, 285), "80+ " + {300: "WHITE", 650: "GOLD", 850: "PLATINUM", 1200: "TITANIUM"}[watts], 34, ink, "rm")
    done()
for name, line, sub in (("scrap", "SCRAPCORE", "SC-2 2.90GHZ"), ("workhorse", "WORKHORSE 8", "W8-8700 4.40GHZ"),
                        ("cinder6", "CINDER 6", "CX-600 4.70GHZ"), ("cinder16", "CINDER 16", "CX-1600 5.70GHZ")):
    t, d, done = region("cpu_" + name, 330, 330, (178, 181, 184))
    ink = (92, 95, 98)
    text(d, (165, 80), line, 42, ink, "mm")
    for i, s in enumerate((sub, "SR3QS  MALAY", "L735C182", "e4")):
        text(d, (165, 140 + i * 38), s, 28, ink, "mm", True)
    for i in range(14):
        for j in range(3):
            if random.random() < 0.55:
                d.rectangle((95 + i * 10, 290 + j * 10, 103 + i * 10, 298 + j * 10), fill=ink)
    done()
for name, title, sub, ink in (("spark", "VARRO SPARK", "", (205, 210, 214)), ("pulse4", "VARRO PULSE 4", "", (96, 205, 235)),
                              ("surge12", "VARRO SURGE 12", "", (176, 130, 255)), ("apex40", "VARRO APEX 40", "", (255, 200, 96)),
                              ("v30", "VERDANT V30", "", (140, 214, 20)), ("v60", "VERDANT V60", "", (140, 214, 20)), ("v90", "VERDANT V90", "", (150, 230, 24)),
                              ("c500", "CINDER C500", "", (255, 70, 44)), ("c900", "CINDER C900", "", (255, 70, 44)),
                              ("h80", "VERDANT H80", "", (150, 230, 24)), ("m60", "CINDER M60", "", (255, 70, 44))):
    t, d, done = region("gpu_" + name, 760, 90, (8, 8, 9))
    text(d, (380, 47), title, 74, ink, "mm")
    done()
    if name in ("h80", "m60"):
        continue
    paper = {"surge12": (222, 224, 226), "v90": (70, 73, 76), "v60": (40, 43, 45)}.get(name, (26, 27, 29))
    if name == "surge12":
        ink = (120, 70, 210)
    t, d, done = region("back_" + name, 500, 150, paper)
    text(d, (16, 60), title.split(" ", 1)[1], 84, tuple(int(c * 0.75) for c in ink))
    text(d, (18, 124), "GRAPHICS ACCELERATOR", 28, (120, 124, 128))
    done()
for name, s, bg, ink in (("hub_breeze", "BREEZE", (228, 230, 232), (30, 90, 130)), ("hub_varro", "VARRO", (18, 18, 20), (190, 194, 198)),
                         ("hub_hearth", "HEARTH", (24, 24, 26), (214, 120, 50)), ("hub_apex", "APEX", (20, 19, 17), (226, 186, 100)),
                         ("hub_verdant", "V", (16, 18, 16), (140, 214, 20)), ("hub_cinder", "C", (18, 16, 16), (255, 70, 44)),
                         ("hub_anvil", "ANVIL", (30, 33, 37), (206, 214, 222))):
    t, d, done = region(name, 190, 190, bg)
    text(d, (95, 82), s, 40 if len(s) > 1 else 104, ink, "mm")
    text(d, (95, 122 if len(s) > 1 else 152), "12V DC", 22, ink, "mm")
    done()
for name, s, w, h, px, bg, ink in (
        ("plinth_b1", "PLINTH B1", 420, 90, 66, (54, 57, 60), (225, 228, 230)),
        ("plinth_duo", "PLINTH DUO", 460, 90, 66, (26, 27, 29), (222, 178, 92)),
        ("chipset_b1", "B1", 170, 170, 110, (120, 124, 128), (40, 42, 44)),
        ("chipset_duo", "DUO", 220, 170, 100, (30, 31, 33), (222, 178, 92)),
        ("plinth_cinder", "CINDER X6", 460, 90, 66, (30, 29, 30), (255, 84, 56)),
        ("chipset_cinder", "X6", 220, 170, 110, (32, 30, 31), (255, 84, 56)),
        ("slim_top", "BREEZE SLIM", 420, 90, 62, (22, 23, 25), (236, 90, 70)),
        ("node_2u", "CINDER 2U", 300, 60, 46, (32, 34, 37), (255, 84, 56)),
        ("panel", "PWR   NET", 200, 40, 26, (32, 34, 37), (190, 196, 202)),
        ("tower_top", "BREEZE", 420, 120, 96, (22, 23, 25), (200, 204, 208)),
        ("rack_logo", "CORBEL N4", 480, 100, 84, (22, 23, 25), (205, 209, 213)),
        ("node_1u", "CORBEL 1U", 300, 60, 46, (32, 34, 37), (205, 209, 213)),
        ("node_4u", "CORBEL 4U-GPU", 460, 70, 56, (32, 34, 37), (205, 209, 213)),
        ("switch", "BRIGHTWIRE 24G", 420, 60, 46, (32, 42, 56), (220, 228, 236)),
        ("power_mark", "POWER", 200, 70, 50, (34, 36, 39), (210, 214, 218)),
        ("box_fan", "GALE", 200, 90, 70, (214, 216, 212), (40, 60, 80))):
    t, d, done = region(name, w, h, bg)
    text(d, (w // 2, h // 2 + 2), s, px, ink, "mm")
    done()
for i, (a, b) in enumerate((("RTL8125BG", "K7G24C1"), ("ALC1220P", "J41T3"), ("NCT6796D", "013AC3"), ("GD25Q127", "CSIG 2030"))):
    t, d, done = region("chip_%d" % i, 150, 150, (28, 29, 31))
    text(d, (75, 60), a, 26, (128, 130, 132), "mm", True)
    text(d, (75, 95), b, 22, (112, 114, 116), "mm", True)
    d.ellipse((12, 124, 24, 136), fill=(80, 82, 84))
    done()
t, d, done = region("port_numbers", 960, 40, (32, 42, 56))
for i in range(24):
    text(d, (20 + i * 40, 20), str(i + 1), 24, (220, 228, 236), "mm")
done()
t, d, done = region("warning", 260, 130, (236, 190, 40))
d.polygon([(66, 18), (118, 110), (14, 110)], outline=(20, 20, 20), width=7)
text(d, (66, 78), "!", 56, (20, 20, 20), "mm")
text(d, (190, 46), "HIGH", 34, (20, 20, 20), "mm")
text(d, (190, 86), "VOLTAGE", 28, (20, 20, 20), "mm")
done()
used = pack()
print("label atlas: %d of %d rows" % (used, HIGH))
atlas.save(OUT + "/labels.png")
json.dump(rects, open(HERE + "/atlas.json", "w"), indent=1, sort_keys=True)


# --- Circuit boards ---

def traces(d, w, h, count, color, scale, keepout=()):
    """Bus-like bundles with 45 degree bends, ending in vias."""
    for _ in range(count):
        n = random.choice((1, 2, 4, 8, 12))
        pitch = 0.42 * scale
        x, y = random.uniform(0, w), random.uniform(0, h)
        horizontal = random.random() < 0.5
        a, b, c = (random.uniform(4, 45) * scale for _ in range(3))
        sx, sy = random.choice((-1, 1)), random.choice((-1, 1))
        for i in range(n):
            o = i * pitch
            if horizontal:
                p = [(x, y + o), (x + sx * (a - sy * sx * o * 0.41), y + o)]
                p.append((p[1][0] + sx * b * 0.5, p[1][1] + sy * b * 0.5))
                p.append((p[2][0] + sx * c, p[2][1]))
            else:
                p = [(x + o, y), (x + o, y + sy * (a - sy * sx * o * 0.41))]
                p.append((p[1][0] + sx * b * 0.5, p[1][1] + sy * b * 0.5))
                p.append((p[2][0], p[2][1] + sy * c))
            d.line(p, fill=color, width=max(1, round(0.2 * scale)), joint="curve")
            for q in (p[0], p[-1]):
                r = 0.32 * scale
                d.ellipse((q[0] - r, q[1] - r, q[0] + r, q[1] + r), fill=color)


def vias(d, w, h, count, scale, ring, hole):
    for _ in range(count):
        x, y, r = random.uniform(0, w), random.uniform(0, h), 0.36 * scale
        d.ellipse((x - r, y - r, x + r, y + r), fill=ring)
        r *= 0.45
        d.ellipse((x - r, y - r, x + r, y + r), fill=hole)


# Text positions are in board millimetres: x from the left, y from the IO (rear) edge.
SILK = [("PCIE_1", 118, 150), ("DIMM_A", 262, 176), ("DIMM_B", 262, 196), ("ATX_PWR", 200, 238), ("CPU_FAN", 272, 122),
        ("EPS_12V", 268, 62), ("SATA", 58, 224), ("SYS_FAN", 236, 238), ("CMOS", 96, 196)]


def board(name, base, trace, silk, extra):
    s = 5.0
    w, h = int(305 * s), int(244 * s)
    im = Image.new("RGB", (w, h), base)
    d = ImageDraw.Draw(im)
    traces(d, w, h, 620, trace, s)
    vias(d, w, h, 900, s, (150, 140, 100), tuple(c // 2 for c in base))
    for x, y in ((6, 34), (163, 34), (299, 34), (6, 238), (163, 238), (299, 238), (6, 160), (299, 160)):
        r = 4.6 * s
        d.ellipse((x * s - r, y * s - r, x * s + r, y * s + r), fill=(176, 178, 176))
    for label, x, y in SILK + extra:
        text(d, (x * s, y * s), label, int(2.7 * s), silk, "mm")
    for _ in range(90):
        x, y = random.uniform(4, 300), random.uniform(4, 238)
        text(d, (x * s, y * s), random.choice("RCQLDU") + str(random.randint(1, 499)), int(1.7 * s), silk, "mm")
        d.rectangle((x * s - 9, y * s + 7, x * s + 9, y * s + 15), outline=silk)
    # A fine grain keeps the solder mask from reading as flat plastic.
    noise = rng.normal(0, 2.0, (h, w, 1))
    Image.fromarray(np.clip(np.asarray(im) + noise, 0, 255).astype(np.uint8)).save(OUT + "/" + name + ".png")


board("pcb_b1", (18, 66, 42), (30, 92, 58), (214, 220, 212), [("PLINTH B1  REV 1.2", 40, 238)])
board("pcb_duo", (17, 18, 21), (33, 35, 41), (196, 200, 206), [("PLINTH DUO  REV 2.0", 40, 238), ("PCIE_2", 36, 150)])
board("pcb_cinder", (24, 17, 18), (70, 26, 26), (214, 200, 198), [("CINDER X6  REV 1.0", 40, 238), ("PCIE_2", 36, 150)])
im = Image.new("RGB", (512, 512), (16, 22, 24))
d = ImageDraw.Draw(im)
for ox in (-512, 0, 512):
    for oy in (-512, 0, 512):
        state = random.getstate()
        random.seed(3)
        layer = Image.new("L", (512, 512), 0)
        # Draw shifted copies so the tile wraps without a seam.
        ld = ImageDraw.Draw(layer)
        class Shift:
            def line(self, p, **k): ld.line([(x + ox, y + oy) for x, y in p], fill=255, width=k["width"])
            def ellipse(self, b, **k): ld.ellipse((b[0] + ox, b[1] + oy, b[2] + ox, b[3] + oy), fill=255)
        traces(Shift(), 512, 512, 70, None, 10.0)
        im.paste((30, 40, 43), mask=layer)
        random.setstate(state)
im.save(OUT + "/pcb_tile.png")


# --- Tiling surface detail (wraps because the filters are applied in frequency space) ---

def wrapped_noise(size, sx, sy):
    n = rng.normal(size=(size, size))
    fx, fy = np.meshgrid(np.fft.fftfreq(size), np.fft.fftfreq(size))
    n = np.fft.ifft2(np.fft.fft2(n) * np.exp(-2 * np.pi ** 2 * ((fx * sx) ** 2 + (fy * sy) ** 2))).real
    return n / n.std()


def normal_map(height, strength, path):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, 1, 0) - np.roll(height, -1, 0)) * strength
    n = np.dstack((-dx, -dy, np.ones_like(height)))
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(path)


def orm(rough, metal, path):
    out = np.dstack((np.ones_like(rough), rough, np.full_like(rough, metal)))
    Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).save(path)


grain = wrapped_noise(256, 1.6, 1.6)
normal_map(grain, 0.11, OUT + "/grain_n.png")
brushed = wrapped_noise(512, 60, 0.7)
normal_map(brushed, 0.05, OUT + "/brushed_n.png")
orm(0.34 + brushed * 0.055, 1.0, OUT + "/brushed_orm.png")
cast = wrapped_noise(256, 5, 5) * 0.6 + wrapped_noise(256, 1.2, 1.2) * 0.4
orm(0.5 + cast * 0.06, 1.0, OUT + "/cast_orm.png")


# --- Reflection panorama: a dim workshop with strip lights, so metal has something to mirror ---

h, w = 256, 512
v, u = np.mgrid[0:h, 0:w]
up = np.cos((v + 0.5) / h * np.pi)
lon = (u + 0.5) / w * 2 * np.pi
env = np.where(up[..., None] > 0, 0.34 + 0.22 * up[..., None], 0.20 + 0.10 * up[..., None]) * np.array([1.0, 1.02, 1.06])
flat = np.sqrt(1 - up ** 2) + 1e-6
px, pz = flat * np.sin(lon) / np.maximum(up, 1e-3), flat * np.cos(lon) / np.maximum(up, 1e-3)
for cx in (-1.5, 0.0, 1.5):
    strip = (up > 0.05) & (abs(px - cx) < 0.16) & (abs(pz) < 1.3)
    env[strip] = (7.5, 7.2, 6.7)
window = (abs(up - 0.28) < 0.2) & (abs(lon - 4.2) < 0.4)
env[window] = (2.0, 2.4, 3.0)
warm = (abs(up - 0.2) < 0.12) & (abs(lon - 1.4) < 0.3)
env[warm] = (2.6, 1.9, 1.2)
env = sum(np.roll(env, (a, b), (0, 1)) for a in range(-1, 2) for b in range(-2, 3)) / 15
peak = env.max(axis=2)
mant, exp = np.frexp(peak)
rgbe = np.dstack((env * (mant / peak * 256)[..., None], exp + 128)).clip(0, 255).astype(np.uint8)
with open(OUT + "/workshop.hdr", "wb") as f:
    f.write(b"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y %d +X %d\n" % (h, w) + rgbe.tobytes())
print("textures written, atlas used %d of %d rows" % (used, SIZE))
