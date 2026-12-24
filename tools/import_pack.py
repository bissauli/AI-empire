"""Turns the GLB files of the PC parts pack into the game's models. The pack itself is never written to.

    python tools/import_pack.py C:/path/to/pc-parts-pack/dist [id ...]

Each model becomes one assets/models/<id>.glb with its three levels of detail (nodes LOD1 and LOD2) that share
one set of WebP textures in assets/models/textures/pack. Needs Pillow."""
import hashlib, io, json, re, struct, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
MODELS = ROOT / "assets/models"
TEXTURES = MODELS / "textures/pack"
KINDS = {"BaseColor": "color", "Normal": "normal", "ORM": "orm", "Emissive": "glow"}


def read(path):
    data = path.read_bytes()
    size = struct.unpack_from("<I", data, 12)[0]
    return json.loads(data[20:20 + size]), data[28 + size:]


def view(doc, binary, index):
    v = doc["bufferViews"][index]
    start = v.get("byteOffset", 0)
    return binary[start:start + v["byteLength"]]


def texture_settings(kind):
    """Compressed on the graphics card, with mipmaps. Godot fills in the rest on import.
    Roughness and glow are kept at half size: it does not show and the game weighs 120 MB less."""
    normal = 1 if kind == "normal" else 0
    return ("[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n\n[params]\n\ncompress/mode=2\ncompress/normal_map=%d\n"
            "mipmaps/generate=true\nprocess/size_limit=%d\ndetect_3d/compress_to=0\n" % (normal, 1024 if kind in ("orm", "glow") else 0))


def convert(source):
    name = source.stem
    folder = MODELS / "plugs" if name.startswith("plug_") else MODELS
    prefix = "../textures/pack/" if folder != MODELS else "textures/pack/"
    levels = [read(source)] + [read(source.with_name("%s_LOD%d.glb" % (name, n))) for n in (1, 2)]
    base, binary = levels[0]

    # Textures: the three levels carry identical copies, so only the first is used. Equal images are stored once.
    uris = []
    for image in base["images"]:
        raw = view(base, binary, image["bufferView"])
        kind = KINDS[image["name"].rsplit("_", 1)[1]]
        picture = Image.open(io.BytesIO(raw)).convert("RGB")
        if kind == "glow" and max(high for _, high in picture.getextrema()) < 8:
            uris.append(None)
            continue
        owner = OWNERS.setdefault(hashlib.md5(raw).hexdigest(), "%s_%s.webp" % (name, kind))
        if owner.startswith(name + "_"):
            picture.save(TEXTURES / owner, "WEBP", quality=92, method=5, use_sharp_yuv=True)
            settings = TEXTURES / (owner + ".import")
            if not settings.exists():
                settings.write_text(texture_settings(kind), encoding="utf-8", newline="\n")
        uris.append(prefix + owner)

    out = {"asset": {"version": "2.0", "generator": "tools/import_pack.py"}, "scene": 0, "nodes": [], "meshes": [], "accessors": [],
           "bufferViews": [], "materials": [], "textures": [], "images": [], "extensionsUsed": base.get("extensionsUsed", [])}
    place = {}
    for i, texture in enumerate(base["textures"]):
        if uris[texture["source"]] is not None:
            place[i] = len(out["textures"])
            out["textures"].append({"source": len(out["images"])})
            out["images"].append({"uri": uris[texture["source"]]})
    for material in json.loads(json.dumps(base["materials"])):
        pbr = material.get("pbrMetallicRoughness", {})
        for holder, key in ((material, "emissiveTexture"), (material, "normalTexture"), (material, "occlusionTexture"),
                            (pbr, "baseColorTexture"), (pbr, "metallicRoughnessTexture")):
            if key in holder:
                if holder[key]["index"] in place:
                    holder[key]["index"] = place[holder[key]["index"]]
                else:
                    del holder[key]
        if "emissiveTexture" not in material:
            material.pop("emissiveFactor", None)
            material.pop("extensions", None)
        out["materials"].append(material)

    blob = bytearray()
    tops = []
    for level, (doc, data) in enumerate(levels):
        accessors, meshes = {}, {}
        suffix = "_LOD%d" % level if level else ""

        def accessor(index):
            if index not in accessors:
                a = dict(doc["accessors"][index])
                raw = view(doc, data, a["bufferView"])
                while len(blob) % 4:
                    blob.append(0)
                v = {"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw)}
                if "target" in doc["bufferViews"][a["bufferView"]]:
                    v["target"] = doc["bufferViews"][a["bufferView"]]["target"]
                a["bufferView"] = len(out["bufferViews"])
                out["bufferViews"].append(v)
                blob.extend(raw)
                accessors[index] = len(out["accessors"])
                out["accessors"].append(a)
            return accessors[index]

        first = len(out["nodes"])
        root = next(i for i, n in enumerate(doc["nodes"]) if i in doc["scenes"][0]["nodes"])
        for node in doc["nodes"]:
            node = json.loads(json.dumps(node))
            node["name"] += suffix
            if "children" in node:
                node["children"] = [c + first for c in node["children"]]
            if "mesh" in node:
                if node["mesh"] not in meshes:
                    mesh = json.loads(json.dumps(doc["meshes"][node["mesh"]]))
                    mesh["name"] = mesh.get("name", "mesh") + suffix
                    for primitive in mesh["primitives"]:
                        primitive["attributes"] = {k: accessor(v) for k, v in primitive["attributes"].items()}
                        primitive["indices"] = accessor(primitive["indices"])
                    meshes[node["mesh"]] = len(out["meshes"])
                    out["meshes"].append(mesh)
                node["mesh"] = meshes[node["mesh"]]
            out["nodes"].append(node)
        tops.append(first + root)
        if level:
            out["nodes"][tops[level]]["name"] = "LOD%d" % level
    out["nodes"][tops[0]].setdefault("children", []).extend(tops[1:])
    out["scenes"] = [{"nodes": [tops[0]]}]
    out["buffers"] = [{"byteLength": len(blob)}]

    text = json.dumps(out, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob.extend(b"\0" * (-len(blob) % 4))
    target = folder / (name + ".glb")
    target.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON") + text
                       + struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob))
    # The levels of detail are in the file, so Godot must not make its own.
    settings = target.with_name(target.name + ".import")
    text = settings.read_text(encoding="utf-8") if settings.exists() else "[remap]\n\nimporter=\"scene\"\ntype=\"PackedScene\"\n\n[params]\n\nmeshes/generate_lods=false\n"
    settings.write_text(re.sub(r"meshes/generate_lods=\w+", "meshes/generate_lods=false", text), encoding="utf-8", newline="\n")
    return "%s: %.1f MB of geometry" % (name, len(blob) / 1e6)


OWNERS = {}
if __name__ == "__main__":
    TEXTURES.mkdir(parents=True, exist_ok=True)
    found = sorted(p for p in Path(sys.argv[1]).glob("*/GLB/*.glb") if not re.search(r"_(LOD\d|Collision)$", p.stem))
    # Every image gets its owner in a fixed order, so running it again gives the same files.
    for path in found:
        doc, binary = read(path)
        for image in doc["images"]:
            OWNERS.setdefault(hashlib.md5(view(doc, binary, image["bufferView"])).hexdigest(), "%s_%s.webp" % (path.stem, KINDS[image["name"].rsplit("_", 1)[1]]))
    wanted = [p for p in found if len(sys.argv) < 3 or p.stem in sys.argv[2:]]
    with ThreadPoolExecutor(4) as pool:
        for line in pool.map(convert, wanted):
            print(line)
    print(len(wanted), "models")
