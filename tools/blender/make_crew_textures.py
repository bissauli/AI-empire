"""Recolours Akane's textures (CC0, by minto_akayama) for each member of the crew.

python tools/blender/make_crew_textures.py <folder with akane_EX3_*.png>
"""
import sys, pathlib
import numpy as np
from PIL import Image

SRC = pathlib.Path(sys.argv[1])
OUT = pathlib.Path(__file__).resolve().parents[2] / "assets/characters/crew"
# hair: dark, middle, light. eyes: dark, middle, light. skin: multiplier.
LOOKS = {
    "engineer": {"hair": None, "eyes": None, "jacket": "e9e4da", "accent": "d8352a", "sleeve": "3a3f46", "pants": "4a5058", "skin": (1, 1, 1)},
    "electrician": {"hair": ("8a5a17", "e2a83a", "ffe48c"), "eyes": ("24451d", "4f9a3a", "b9ea8a"), "jacket": "ff9d2e", "accent": "e8f06a", "sleeve": "f08a1c", "pants": "2f4668", "skin": (0.93, 0.84, 0.76)},
    "cleaner": {"hair": ("2a6a94", "63b4dc", "c5ecfa"), "eyes": ("123a63", "2f86c9", "a5e4ff"), "jacket": "bfe6d6", "accent": "ffffff", "sleeve": "8fcab6", "pants": "56707a", "skin": (1, 0.985, 0.97)},
    "curator": {"hair": ("8f8ca6", "cfcde0", "ffffff"), "eyes": ("3a2470", "7a5cd0", "d3c2ff"), "jacket": "ffffff", "accent": "3f63b5", "sleeve": "f2f3f7", "pants": "34384a", "skin": (1, 0.99, 0.985)},
    "network": {"hair": ("3d1f57", "7d46a8", "c792ea"), "eyes": ("0c5560", "19b3bd", "a8fff4"), "jacket": "454a72", "accent": "2fe0d0", "sleeve": "33375a", "pants": "272a3d", "skin": (0.98, 0.93, 0.9)},
}


def rgb(code):
    return np.array([int(code[i:i + 2], 16) for i in (0, 2, 4)], np.float32) / 255


def load(name, size=1024):
    image = Image.open(SRC / name).convert("RGBA").resize((size, size), Image.LANCZOS)
    data = np.asarray(image, np.float32) / 255
    return data[..., :3].copy(), data[..., 3:].copy()


def save(name, color, alpha):
    data = np.concatenate([np.clip(color, 0, 1), alpha], 2)
    Image.fromarray((data * 255 + 0.5).astype(np.uint8), "RGBA").convert("RGB").save(OUT / name, quality=88, method=6)


def ramp(value, codes):
    dark, middle, light = (rgb(code) for code in codes)
    value = np.clip(value, 0, 1)[..., None]
    return np.where(value < 0.5, dark + (middle - dark) * value * 2, middle + (light - middle) * (value * 2 - 1))


def grey(color):
    return color @ np.array([0.3, 0.59, 0.11], np.float32)


def place(color, box):
    """Mask of a region given as fractions (left, top, right, bottom)."""
    mask = np.zeros(color.shape[:2], bool)
    height, width = mask.shape
    mask[int(box[1] * height):int(box[3] * height), int(box[0] * width):int(box[2] * width)] = True
    return mask


OUT.mkdir(parents=True, exist_ok=True)
face, face_a = load("akane_EX3_Body1.png")
hair, hair_a = load("akane_EX3_hair.png")
cloth, cloth_a = load("akane_EX3_clothes.png")
skin, skin_a = load("akane_EX3_Body2(SiroinoSotai).png", 512)
for role, look in LOOKS.items():
    tone = np.array(look["skin"], np.float32)
    # Face: irises and lashes are the saturated reds outside of the mouth.
    out = face.copy()
    high, low = out.max(2), out.min(2)
    saturation = (high - low) / np.maximum(high, 1e-4)
    is_skin = (out[..., 0] > 0.75) & (saturation > 0.08) & (saturation < 0.5) & ~place(out, (0, 0, 0.27, 0.14))
    is_skin &= ~place(out, (0, 0.62, 1, 1))
    out = np.where(is_skin[..., None], out * tone, out)
    if look["eyes"]:
        eyes = place(out, (0, 0.62, 1, 1)) & (saturation > 0.35)
        lashes = (place(out, (0, 0.285, 0.295, 0.48)) | place(out, (0.705, 0.285, 1, 0.48))) & (saturation > 0.35)
        level = high * 0.75 + grey(face) * 0.4
        out = np.where(eyes[..., None], ramp(level, look["eyes"]) * np.clip(0.35 + level * 1.1, 0, 1.05)[..., None], out)
        out = np.where(lashes[..., None], ramp(level * 0.6, (look["hair"][0], look["hair"][0], look["hair"][1])) * 0.75, out)
    save(f"{role}_face.webp", out, face_a)
    save(f"{role}_skin.webp", skin * tone, skin_a)
    out = hair.copy()
    if look["hair"]:
        level = grey(hair)
        out = ramp((level - 0.05) / 0.5, look["hair"])
    save(f"{role}_hair.webp", out, hair_a)
    # Clothes: white is the jacket, red the accents, the dark cloth is sleeves above and trousers below.
    high, low = cloth.max(2), cloth.min(2)
    saturation = (high - low) / np.maximum(high, 1e-4)
    level = grey(cloth)
    sleeves = place(cloth, (0.06, 0, 0.32, 0.28)) | place(cloth, (0.68, 0, 0.94, 0.28))
    legs = place(cloth, (0, 0.3, 0.155, 0.75)) | place(cloth, (0.84, 0.3, 1, 0.75))
    red = saturation > 0.55
    white = (level > 0.6) & ~red
    out = cloth.copy()
    shade = np.clip(0.72 + level * 0.9, 0, 1.25)[..., None]
    out = np.where((sleeves & ~red)[..., None], rgb(look["sleeve"]) * shade, out)
    out = np.where((legs & ~red)[..., None], rgb(look["pants"]) * shade, out)
    out = np.where(white[..., None], rgb(look["jacket"]) * np.clip(level * 1.05, 0, 1.02)[..., None], out)
    # The cuffs of the trousers are not red stripes any more.
    cuffs = red & place(cloth, (0, 0.27, 0.16, 0.76)) | red & place(cloth, (0.84, 0.27, 1, 0.76))
    out = np.where(red[..., None], rgb(look["accent"]) * np.clip(high * 1.12, 0, 1)[..., None], out)
    out = np.where(cuffs[..., None], rgb(look["pants"]) * 0.78, out)
    save(f"{role}_cloth.webp", out, cloth_a)
print("done", sum(f.stat().st_size for f in OUT.glob("*.webp")) // 1024, "KB")
