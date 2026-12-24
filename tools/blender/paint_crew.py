"""Paints the crew's textures from their sources, after build_crew.py. Only what each model shows is kept.

python tools/blender/paint_crew.py <folder with the unpacked sources> [role ...]
"""
import json, pathlib, struct, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SRC = pathlib.Path(sys.argv[1])
OUT = pathlib.Path(__file__).resolve().parents[2] / "assets/characters"
SKIN = np.array([1.0, 0.872, 0.790], np.float32)  # Akane's cheek; every human face is brought to it before its own tone.
# hair and lash: dark, middle, light. skin: multiplier.
LOOKS = {
    "engineer": {"hair": ("2a1612", "5b3226", "a9694a"), "lash": ("3a0f0e", "7a2418", "c25a34"), "jacket": "f3ede2", "accent": "d8352a", "sleeve": "3a3f46", "skin": (1, 1, 1)},
    "electrician": {"hair": ("9a5a1c", "efae42", "ffe9a0"), "lash": ("5a2a0c", "a8561a", "e8983c"), "skin": (0.96, 0.89, 0.83)},
    "cleaner": {"hair": ("2f73a0", "79c6ea", "dff6ff"), "lash": ("33204e", "5a3a86", "8f74c4"), "skin": (1, 0.99, 0.98)},
    "curator": {"hair": ("8d86ad", "d9d5ea", "ffffff"), "lash": ("4a1a38", "8a3a62", "c47a9c"), "skin": (1, 0.99, 0.99)},
    "network": {"hair": ("3f1f60", "8a4fc0", "d6a6f6"), "lash": ("2c1040", "5e2a80", "a05ac0"), "jacket": "464c78", "accent": "2fe0d0", "sleeve": "33375a", "skin": (0.99, 0.95, 0.93)},
}


def rgb(code):
    return np.array([int(code[i:i + 2], 16) for i in (0, 2, 4)], np.float32) / 255


def load(name, size):
    image = Image.open(SRC / name).convert("RGBA").resize((size, size), Image.LANCZOS)
    data = np.asarray(image, np.float32) / 255
    return data[..., :3].copy()


def used(role, material, size):
    """Where the model's faces of one material fall on the picture."""
    raw = (OUT / role / "model.glb").read_bytes()
    length = struct.unpack("<I", raw[12:16])[0]
    doc, blob = json.loads(raw[20:20 + length]), raw[28 + length:]

    def read(index):
        a = doc["accessors"][index]
        view = doc["bufferViews"][a["bufferView"]]
        kind = {5126: "<f4", 5125: "<u4", 5123: "<u2"}[a["componentType"]]
        wide = {"SCALAR": 1, "VEC2": 2}[a["type"]]
        return np.frombuffer(blob, kind, a["count"] * wide, view.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, wide)
    mask = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask)
    for mesh in doc["meshes"]:
        for part in mesh["primitives"]:
            if doc["materials"][part["material"]]["name"].split(".")[0] != material:
                continue
            uv = read(part["attributes"]["TEXCOORD_0"]) % 1.00001 * size
            for face in read(part["indices"]).reshape(-1, 3):
                draw.polygon([tuple(uv[i]) for i in face], fill=255, outline=255)
    return np.asarray(mask.filter(ImageFilter.MaxFilter(2 * (size // 256) + 1))) > 0


def save(role, name, color):
    size = color.shape[0]
    mask = used(role, name, size)
    assert mask.any(), (role, name)
    color = np.where(mask[..., None], color, color[mask].mean(0))
    image = Image.fromarray((np.clip(color, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB")
    image.save(OUT / role / (name + ".webp"), quality=91, method=6)


def ramp(value, codes):
    dark, middle, light = (rgb(code) for code in codes)
    value = np.clip(value, 0, 1)[..., None]
    return np.where(value < 0.5, dark + (middle - dark) * value * 2, middle + (light - middle) * (value * 2 - 1))


def grey(color):
    return color @ np.array([0.3, 0.59, 0.11], np.float32)


def place(shape, box):
    mask = np.zeros(shape[:2], bool)
    h, w = mask.shape
    mask[int(box[1] * h):int(box[3] * h), int(box[0] * w):int(box[2] * w)] = True
    return mask


def streaks(shape, seed, count, along=1):
    """Fine lines that run down the picture, as brush strokes in hair or lashes."""
    rng = np.random.default_rng(seed)
    line = np.interp(np.linspace(0, count, shape[1 - along] if along == 0 else shape[1]), np.arange(count + 1), rng.random(count + 1))
    return line[None, :] if along else line[:, None]


def spread(value, mask):
    """Stretches the tones found under the mask to the whole range."""
    low, high = np.percentile(value[mask], [3, 97])
    return np.clip((value - low) / max(1e-3, high - low), 0, 1)


def blush(color, box, strength, code="ff9a8c"):
    """A soft warm oval."""
    h, w = color.shape[:2]
    v, u = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.hypot((u / w - (box[0] + box[2]) / 2) / ((box[2] - box[0]) / 2), (v / h - (box[1] + box[3]) / 2) / ((box[3] - box[1]) / 2))
    m = (np.clip(1 - d, 0, 1) ** 1.3 * strength)[..., None]
    return color * (1 - m) + rgb(code) * m


def bare_nails(color, tone):
    """The source paints the nails red: they become plain nails, a little pinker than the skin."""
    m = place(color.shape, (0.30, 0.66, 0.70, 0.725))
    level = grey(color)
    # Outline, lower edge, nail and shine, by how light each one is in the source.
    nail = np.stack([np.interp(level, (0.12, 0.27, 0.46, 0.64), steps) for steps in ((0.84, 0.97, 0.99, 1.0), (0.72, 0.88, 0.91, 0.97), (0.70, 0.87, 0.90, 0.97))], -1)
    return np.where(m[..., None], SKIN * tone * nail, color).astype(np.float32)


def akane(role):
    look = LOOKS[role]
    tone = np.array(look["skin"], np.float32)
    face = load("akane/EX3_Body1.png", 2048)
    high, low = face.max(2), face.min(2)
    saturation = (high - low) / np.maximum(high, 1e-4)
    is_skin = (face[..., 0] > 0.75) & (saturation > 0.08) & (saturation < 0.5) & ~place(face.shape, (0, 0, 0.27, 0.14)) & ~place(face.shape, (0, 0.62, 1, 1))
    out = np.where(is_skin[..., None], face * tone, face)
    # Lashes and brows: warm, with strokes, lighter towards the middle of the eye.
    lids = place(face.shape, (0, 0.285, 0.295, 0.48)) | place(face.shape, (0.705, 0.285, 1, 0.48))
    lash = lids & (saturation > 0.35)
    u = np.linspace(0, 1, 2048)[None, :]
    inner = np.clip(1 - np.abs(np.minimum(u, 1 - u) - 0.19) / 0.17, 0, 1)
    level = 0.10 + 0.42 * inner + 0.30 * (streaks(face.shape, 5, 260) - 0.5) + 0.5 * np.clip(high - 0.35, 0, 1)
    out = np.where(lash[..., None], ramp(np.broadcast_to(level, high.shape), look["lash"]), out)
    # Brows follow the hair, darker.
    brows = (place(face.shape, (0, 0.285, 0.295, 0.335)) | place(face.shape, (0.705, 0.285, 1, 0.335))) & (saturation > 0.35)
    out = np.where(brows[..., None], ramp(0.42 + 0.25 * inner * np.ones_like(high), look["hair"]) * 0.80, out)
    # The white of the eye with the lid's shadow fading instead of a hard step.
    for box in ((0.300, 0.385, 0.420, 0.492), (0.578, 0.385, 0.695, 0.492)):
        m = place(face.shape, box)
        v = (np.linspace(0, 1, 2048)[:, None] - box[1]) / (box[3] - box[1])
        t = np.clip((v - 0.30) / 0.42, 0, 1)
        t = (t * t * (3 - 2 * t))[..., None]
        white = rgb("c9a9b8") * (1 - t) + rgb("fdfaf8") * t
        out = np.where(m[..., None], np.broadcast_to(white, out.shape), out)
    for box in ((0.335, 0.235, 0.445, 0.325), (0.570, 0.235, 0.680, 0.325)):
        out = blush(out, box, 0.34)
    save(role, "face", out)
    save(role, "skin", bare_nails(load("akane/EX3_Body2(SiroinoSotai).png", 1024) * tone, tone))
    hair = load("akane/EX3_hair.png", 2048)
    level = grey(hair)
    save(role, "hair", ramp(np.clip((level - 0.05) / 0.5, 0, 1) + 0.10 * (streaks(hair.shape, 9, 420) - 0.5), look["hair"]))
    if "jacket" not in look:
        return
    cloth = load("akane/EX3_clothes.png", 2048)
    high, low = cloth.max(2), cloth.min(2)
    saturation = (high - low) / np.maximum(high, 1e-4)
    level = grey(cloth)
    sleeves = place(cloth.shape, (0.06, 0, 0.32, 0.28)) | place(cloth.shape, (0.68, 0, 0.94, 0.28))
    red = saturation > 0.55
    white = (level > 0.6) & ~red
    out = cloth.copy()
    out = np.where((sleeves & ~red)[..., None], rgb(look["sleeve"]) * np.clip(0.80 + level * 0.75, 0, 1.25)[..., None], out)
    out = np.where(white[..., None], rgb(look["jacket"]) * np.clip(level * 1.05, 0, 1.02)[..., None], out)
    out = np.where(red[..., None], rgb(look["accent"]) * np.clip(high * 1.12, 0, 1)[..., None], out)
    # Fine weave, so that the cloth is not one flat colour up close.
    v, u = np.mgrid[0:2048, 0:2048]
    out = out * (1 + 0.018 * (((u + v) // 3 % 2) - 0.5))[..., None]
    save(role, "cloth", out)


def skin_like(color, sample, tone=(1, 1, 1)):
    """Brings a face's own skin colour to the shared one."""
    h, w = color.shape[:2]
    now = np.median(color[place(color.shape, sample)], axis=0)
    return color * (SKIN * np.array(tone, np.float32) / now)


def assembler():
    face = load("sick/Face_Color.png", 2048)
    warm = place(face.shape, (0.26, 0.0, 0.74, 0.50)) | place(face.shape, (0.17, 0.48, 0.29, 0.66)) | place(face.shape, (0.71, 0.48, 0.83, 0.66))
    is_skin = warm & (face[..., 0] > 0.72) & (face[..., 0] - face[..., 2] > 0.02)
    out = np.where(is_skin[..., None], skin_like(face, (0.45, 0.20, 0.55, 0.28)), face)
    for box in ((0.37, 0.315, 0.47, 0.40), (0.53, 0.315, 0.63, 0.40)):
        out = blush(out, box, 0.26)
    # Grey lashes become plum.
    lids = place(face.shape, (0.0, 0.45, 0.19, 0.82)) | place(face.shape, (0.81, 0.45, 1.0, 0.82))
    dull = lids & (face.max(2) < 0.72) & (face.max(2) - face.min(2) < 0.10)
    level = np.clip(grey(face) * 1.1 + 0.25 * (streaks(face.shape, 4, 300) - 0.5), 0, 1)
    out = np.where(dull[..., None], ramp(level, ("3c1030", "7a2c58", "c87a9c")), out)
    save("assembler", "face", out)
    save("assembler", "skin", load("akane/EX3_Body2(SiroinoSotai).png", 1024))
    hair = load("sick/Hair_Color.png", 2048)
    level = grey(hair)
    save("assembler", "hair", ramp(spread(level, used("assembler", "hair", 2048)) * 0.9 + 0.08 * (streaks(hair.shape, 6, 420) - 0.5), ("2c2140", "5d4d80", "c3aee8")))


def cooler():
    save("cooler", "face", load("ameko/Head_Ameko_1_AlbedoTransparency.png", 2048))
    save("cooler", "skin", load("ameko/Body_Ameko1_AlbedoTransparency.png", 1024))
    save("cooler", "hair", load("ameko/Hair_Ameko_1_AlbedoTransparency.png", 2048))
    save("cooler", "cloth", load("ameko/winter_AlbedoTransparency.png", 2048))


def support():
    face = load("shapell/shapell_body.png", 2048)
    # Only the skin: lashes and brows sit in the upper right of the picture.
    marks = place(face.shape, (0.57, 0.0, 0.71, 0.13))
    grey_marks = marks & (face.max(2) - face.min(2) < 0.06) & (face.max(2) < 0.8)
    out = np.where((face[..., 0] > 0.80)[..., None] & ~marks[..., None], skin_like(face, (0.20, 0.27, 0.25, 0.30), (1, 0.985, 0.975)), face)
    out = np.where(grey_marks[..., None], ramp(0.25 + 0.4 * streaks(face.shape, 3, 260) * np.ones(face.shape[:2]), ("5a1f44", "a8487c", "e08cb4")), out)
    save("support", "face", out)
    save("support", "skin", out[::2, ::2])
    save("support", "hair", load("shapell/shapell_hair.png", 2048))
    clothes = load("shapell/shapell_clothes.png", 2048)
    # A plain slate skirt with a light line near the hem, to go with the headset instead of a uniform.
    for top, low in ((0.0, 0.195), (0.195, 0.392)):
        part = place(clothes.shape, (0, top, 1, low))
        clothes = np.where(part[..., None], rgb("3f4a63") * (0.92 + 0.16 * grey(clothes))[..., None], clothes)
    save("support", "cloth", clothes)
    jacket = load("shapell/shapell_blazer.png", 1024)
    level = grey(jacket)
    dull = (jacket.max(2) - jacket.min(2) < 0.22) & (level < 0.80)
    save("support", "jacket", np.where(dull[..., None], ramp(spread(level, dull) * 0.45 + 0.3, ("12504e", "1f9c93", "8fe6dc")), jacket))


def courier():
    face = load("hiyori/mizunashi_20240621_subs_Face_2048_AlbedoTransparency.png", 2048)
    lash = place(face.shape, (0.42, 0.0, 1.0, 0.10)) & (face.max(2) - face.min(2) > 0.35)
    face = np.where(lash[..., None], ramp(spread(grey(face), lash) * 0.7 + 0.2 * streaks(face.shape, 7, 200), ("3c0c12", "8a2620", "d4683e")), face)
    face = np.where(((face[..., 0] > 0.8) & (face[..., 2] < 0.95))[..., None], skin_like(face, (0.15, 0.03, 0.35, 0.10), (1, 0.985, 0.97)), face)
    # A drawn mouth, as the others have.
    v, u = np.mgrid[0:2048, 0:2048].astype(np.float32) / 2048
    # Her lips lose their colour: skin from just above and below takes its place.
    top, low = face[int(0.232 * 2048)], face[int(0.268 * 2048)]
    mix = np.clip((v - 0.232) / 0.036, 0, 1)[..., None]
    lips = (np.clip((0.050 - np.abs(u - 0.25)) / 0.010, 0, 1) * ((v > 0.232) & (v < 0.268)))[..., None]
    face = face * (1 - lips) + (top[None] * (1 - mix) + low[None] * mix) * lips
    line = np.exp(-((v - 0.2468 - 0.8 * (u - 0.25) ** 2) / 0.0010) ** 2) * np.clip((0.030 - np.abs(u - 0.25)) / 0.008, 0, 1)
    face = face * (1 - line[..., None] * 0.8) + rgb("a8433a") * line[..., None] * 0.8
    save("courier", "face", face)
    hair = load("hiyori/mizunashi_20240621_subs_hair_2048_AlbedoTransparency.png", 2048)
    red = hair[..., 0] - hair[..., 1] > 0.2
    save("courier", "hair", np.where(red[..., None], ramp(spread(grey(hair), red) * 0.85, ("6a1618", "cf4630", "ff9f78")), hair))
    wear = load("hiyori/mizunashi_20240621_subs_wear_2048_AlbedoTransparency.png", 2048)
    wear[place(wear.shape, (0.885, 0.098, 0.988, 0.162))] = rgb("f59a00")  # A patch with the name of a real program.
    save("courier", "cloth", wear)
    for name, picture in (("gear", "Bag"),):
        save("courier", name, load(f"hiyori/mizunashi_20240621_subs_{picture}_2048_AlbedoTransparency.png", 2048 if name != "gear" else 1024))


for role in sys.argv[2:] or ["engineer", "electrician", "cleaner", "curator", "network", "assembler", "cooler", "support", "courier"]:
    akane(role) if role in LOOKS else globals()[role]()
    print("PAINTED", role, sum(f.stat().st_size for f in (OUT / role).glob("*.webp")) // 1024, "KB")
