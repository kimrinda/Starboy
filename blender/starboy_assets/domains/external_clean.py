"""Reprocess clean CC0 source assets into the Starboy visual contract.

Pure Python GLB work: no Blender and no PIL. Muted atlases are stored
beside the originals in blender/source/clean and embedded here, so a
build never depends on an external image library. Only verified CC0
sources listed in docs/ASSET_LICENSES.md may be added to the tables
below. Conditional assets are reference only and must not enter here.
"""
import copy
import hashlib
import json
import math
import pathlib
import struct

WHEEL_MAP = {
    "wheel-front-left": "Wheel_FL",
    "wheel-front-right": "Wheel_FR",
    "wheel-back-left": "Wheel_RL",
    "wheel-back-right": "Wheel_RR",
}

VEHICLES = [
    # source stem, kit root, length scale, height scale
    ("sedan", "Car", 1.79, 1.12),
    ("taxi", "Car_B_Taxi", 1.71, 1.08),
    ("van", "Car_C_Van", 1.82, 1.32),
    ("police", "Car_Police", 1.66, 1.12),
    ("ambulance", "Car_Ambulance", 1.72, 1.18),
    ("delivery", "Car_Delivery", 1.72, 1.22),
    ("firetruck", "Car_Firetruck", 1.55, 1.18),
    ("garbage-truck", "Car_Garbage", 1.55, 1.18),
    ("truck", "Car_Truck", 1.55, 1.15),
    ("hatchback-sports", "Car_Hatchback", 1.72, 1.05),
    ("sedan-sports", "Car_Sports", 1.78, 1.02),
]

FILLER = [
    ("low-detail-building-a", "Filler_LowA", (24.0, 10.0, 24.0)),
    ("low-detail-building-b", "Filler_LowB", (24.0, 10.0, 24.0)),
    ("low-detail-building-c", "Filler_LowC", (24.0, 10.0, 24.0)),
    ("low-detail-building-d", "Filler_LowD", (24.0, 10.0, 24.0)),
    ("low-detail-building-e", "Filler_LowE", (24.0, 10.0, 24.0)),
    ("low-detail-building-f", "Filler_LowF", (24.0, 10.0, 24.0)),
    ("low-detail-building-g", "Filler_LowG", (24.0, 10.0, 24.0)),
    ("low-detail-building-wide-a", "Filler_WideA", (16.0, 18.0, 24.0)),
    ("low-detail-building-wide-b", "Filler_WideB", (16.0, 18.0, 24.0)),
    ("building-skyscraper-a", "Filler_SkyscraperA", (11.0, 16.0, 11.0)),
    ("building-skyscraper-b", "Filler_SkyscraperB", (11.0, 16.0, 11.0)),
    ("building-skyscraper-c", "Filler_SkyscraperC", (11.0, 16.0, 11.0)),
    ("building-skyscraper-d", "Filler_SkyscraperD", (11.0, 16.0, 11.0)),
    ("building-skyscraper-e", "Filler_SkyscraperE", (11.0, 16.0, 11.0)),
]

# Kenney road pieces use a small tile unit. Scales below land on
# adult street furniture sizes in meters. The stop sign source is
# centered on the sign face, so it also needs a ground offset.
ROAD_PROPS = [
    ("construction-barrier", "ConstructionBarrier", (7.7, 7.7, 7.7),
     (0.0, 0.0, 0.0)),
    ("construction-cone", "ConstructionCone", (8.0, 8.0, 8.0),
     (0.0, 0.0, 0.0)),
    ("construction-light", "ConstructionLight", (7.7, 7.7, 7.7),
     (0.0, 0.0, 0.0)),
    ("construction-fence", "ConstructionFence", (7.8, 7.8, 7.8),
     (0.0, 0.0, 0.0)),
    ("road-sign-object-stop", "StopSign", (12.0, 12.0, 12.0),
     (0.0, 1.65, 0.0)),
    ("light-curved", "CurvedStreetLamp", (8.9, 8.9, 8.9),
     (0.0, 0.0, 0.0)),
    ("electricity-pole", "ElectricityPole", (13.0, 13.0, 13.0),
     (0.0, 0.0, 0.0)),
]

BLASTERS = [
    # stem, key, root, scale, muzzle z, z offset. The railgun source
    # origin sits at the butt and the barrel runs 1.39 m forward, so
    # it is shortened and pulled back until the grip sits under the
    # receiver instead of behind it.
    ("blaster-a", "laser", "LaserBlaster", (0.95, 1.0, 1.15), 0.52, 0.0),
    ("blaster-e", "railgun", "RailgunBlaster", (1.0, 1.05, 0.85),
     0.72, -0.48),
    ("blaster-r", "cryo_cannon", "CryoBlaster", (1.05, 1.1, 1.1),
     0.32, 0.0),
]


def parse_glb(data):
    if data[:4] != b"glTF":
        raise ValueError("not a GLB")
    json_len = struct.unpack("<I", data[12:16])[0]
    doc = json.loads(data[20:20 + json_len])
    offset = 20 + json_len
    bin_len = struct.unpack("<I", data[offset:offset + 4])[0]
    buf = bytearray(data[offset + 8:offset + 8 + bin_len])
    return doc, buf


def pack_glb(doc, buf):
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    raw = bytes(buf)
    raw += b"\0" * ((4 - len(raw) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(raw)
    return (struct.pack("<III", 0x46546C67, 2, total)
            + struct.pack("<II", len(js), 0x4E4F534A) + js
            + struct.pack("<II", len(raw), 0x004E4942) + raw)


def _scale_accessor(doc, buf, accessor_index, scale, offset):
    acc = doc["accessors"][accessor_index]
    view = doc["bufferViews"][acc["bufferView"]]
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = view.get("byteStride", 12)
    mins = [1e9] * 3
    maxs = [-1e9] * 3
    for i in range(acc["count"]):
        pos = start + i * stride
        x, y, z = struct.unpack_from("<fff", buf, pos)
        x = x * scale[0] + offset[0]
        y = y * scale[1] + offset[1]
        z = z * scale[2] + offset[2]
        struct.pack_into("<fff", buf, pos, x, y, z)
        for axis, value in enumerate((x, y, z)):
            mins[axis] = min(mins[axis], value)
            maxs[axis] = max(maxs[axis], value)
    acc["min"] = mins
    acc["max"] = maxs


def _scale_normals(doc, buf, accessor_index, scale):
    acc = doc["accessors"][accessor_index]
    view = doc["bufferViews"][acc["bufferView"]]
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = view.get("byteStride", 12)
    for i in range(acc["count"]):
        pos = start + i * stride
        x, y, z = struct.unpack_from("<fff", buf, pos)
        x /= scale[0]
        y /= scale[1]
        z /= scale[2]
        length = math.sqrt(x * x + y * y + z * z) or 1.0
        struct.pack_into("<fff", buf, pos,
                         x / length, y / length, z / length)


def scale_node_mesh(doc, buf, node, scale, offset=(0.0, 0.0, 0.0)):
    mesh = doc["meshes"][node["mesh"]]
    for prim in mesh["primitives"]:
        _scale_accessor(doc, buf, prim["attributes"]["POSITION"],
                        scale, offset)
        if "NORMAL" in prim["attributes"]:
            _scale_normals(doc, buf, prim["attributes"]["NORMAL"], scale)


def replace_image(doc, buf, image_bytes):
    views = []
    for view in doc["bufferViews"]:
        start = view.get("byteOffset", 0)
        views.append(bytes(buf[start:start + view["byteLength"]]))
    if not doc.get("images"):
        doc["images"] = [{}]
    image = doc["images"][0]
    if "bufferView" in image:
        views[image["bufferView"]] = image_bytes
    else:
        image.pop("uri", None)
        image["bufferView"] = len(views)
        doc["bufferViews"].append(
            {"buffer": 0, "byteOffset": 0, "byteLength": len(image_bytes)})
        views.append(image_bytes)
    image["mimeType"] = "image/png"
    image["name"] = "muted_atlas_256"
    new_buf = bytearray()
    for index, raw in enumerate(views):
        while len(new_buf) % 4:
            new_buf.append(0)
        doc["bufferViews"][index]["byteOffset"] = len(new_buf)
        doc["bufferViews"][index]["byteLength"] = len(raw)
        new_buf += raw
    doc["buffers"][0]["byteLength"] = len(new_buf)
    doc["buffers"][0].pop("uri", None)
    return new_buf


def finish(doc, buf, root_name, markers=None):
    scene = doc["scenes"][doc.get("scene", 0)]
    if len(scene["nodes"]) == 1:
        root = scene["nodes"][0]
        doc["nodes"][root]["name"] = root_name
    else:
        root = len(doc["nodes"])
        doc["nodes"].append({"name": root_name, "children": scene["nodes"]})
        scene["nodes"] = [root]
    for name, pos in markers or []:
        index = len(doc["nodes"])
        doc["nodes"].append({"name": name, "translation": list(pos)})
        doc["nodes"][root].setdefault("children", []).append(index)
    for material in doc.get("materials", []):
        pbr = material.setdefault("pbrMetallicRoughness", {})
        pbr["roughnessFactor"] = 0.82
        pbr["metallicFactor"] = 0.05
        pbr["baseColorFactor"] = [0.92, 0.94, 0.97, 1.0]
        material["name"] = "CleanCC0MutedAtlas"
    return doc, buf


def load_kenney(source_dir, stem, atlas_name="muted_colormap_256.png"):
    source_dir = pathlib.Path(source_dir)
    doc, buf = parse_glb((source_dir / (stem + ".glb")).read_bytes())
    buf = replace_image(doc, buf, (source_dir / atlas_name).read_bytes())
    return doc, buf


def load_kaykit(source_dir, stem, atlas_name):
    source_dir = pathlib.Path(source_dir)
    doc = json.loads((source_dir / (stem + ".gltf")).read_text())
    buf = bytearray((source_dir / doc["buffers"][0]["uri"]).read_bytes())
    doc["buffers"][0].pop("uri", None)
    buf = replace_image(doc, buf, (source_dir / atlas_name).read_bytes())
    return doc, buf


def build_vehicle(source_dir, stem, root_name, z_scale, y_scale):
    doc, buf = load_kenney(source_dir, stem)
    for node in doc["nodes"]:
        name = node.get("name", "")
        trans = node.get("translation", [0.0, 0.0, 0.0])
        if name in WHEEL_MAP:
            node["name"] = WHEEL_MAP[name]
            scale_node_mesh(doc, buf, node, (1.05, 1.15, 1.15))
            node["translation"] = [trans[0] * 1.28, 0.345,
                                   trans[2] * z_scale]
        elif "mesh" in node:
            scale_node_mesh(doc, buf, node, (1.28, y_scale, z_scale))
            node["translation"] = [trans[0] * 1.28, trans[1] * y_scale,
                                   trans[2] * z_scale]
    return finish(doc, buf, root_name)


def build_scaled(source_dir, stem, root_name, scale, kaykit_atlas=None,
                 offset=(0.0, 0.0, 0.0)):
    if kaykit_atlas:
        doc, buf = load_kaykit(source_dir, stem, kaykit_atlas)
    else:
        doc, buf = load_kenney(source_dir, stem)
    for node in doc["nodes"]:
        if "mesh" in node:
            scale_node_mesh(doc, buf, node, scale, offset)
            trans = node.get("translation", [0.0, 0.0, 0.0])
            node["translation"] = [trans[0] * scale[0],
                                   trans[1] * scale[1],
                                   trans[2] * scale[2]]
    return finish(doc, buf, root_name)


def build_blaster(source_dir, stem, root_name, scale, muzzle_z,
                  z_offset=0.0):
    doc, buf = load_kenney(source_dir, stem)
    for node in doc["nodes"]:
        if "mesh" in node:
            scale_node_mesh(doc, buf, node, scale)
            trans = node.get("translation", [0.0, 0.0, 0.0])
            node["translation"] = [trans[0] * scale[0],
                                   trans[1] * scale[1],
                                   trans[2] * scale[2] + z_offset]
    return finish(doc, buf, root_name,
                  markers=[("Grip", (0.0, -0.12, -0.05)),
                           ("Muzzle", (0.0, 0.03, muzzle_z))])


def build_kaykit_weapon(source_dir, stem, root_name, scale, atlas_name,
                        offset=(0.0, 0.0, 0.0), markers=None):
    doc, buf = load_kaykit(source_dir, stem, atlas_name)
    for node in doc["nodes"]:
        if "mesh" in node:
            scale_node_mesh(doc, buf, node, scale, offset)
    return finish(doc, buf, root_name, markers=markers)


def triangle_count(doc):
    total = 0
    for mesh in doc.get("meshes", []):
        for prim in mesh["primitives"]:
            if "indices" in prim:
                total += doc["accessors"][prim["indices"]]["count"] // 3
            else:
                total += doc["accessors"][
                    prim["attributes"]["POSITION"]]["count"] // 3
    return total


def _canonical(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"))


def merge_into_city_kit(city_doc, city_buf, pieces):
    """Append clean pieces to the authored city kit GLB.

    pieces is a list of (root_name, doc, buf, grid_translation).
    Images, samplers, textures and materials are deduplicated by
    content so eleven vehicles sharing one muted atlas do not embed
    eleven copies. Node, mesh, accessor and bufferView indices are
    remapped; animations and skins are rejected because clean city
    pieces are static by contract.
    """
    doc = copy.deepcopy(city_doc)
    buf = bytearray(city_buf)
    for key in ("nodes", "meshes", "accessors", "bufferViews", "materials",
                "textures", "images", "samplers"):
        doc.setdefault(key, [])
    image_map = {}
    for index, image in enumerate(doc["images"]):
        if "bufferView" in image:
            view = doc["bufferViews"][image["bufferView"]]
            start = view.get("byteOffset", 0)
            raw = bytes(buf[start:start + view["byteLength"]])
            image_map[hashlib.sha256(raw).hexdigest()] = index
    sampler_map = {_canonical(s): i for i, s in enumerate(doc["samplers"])}
    texture_map = {_canonical(t): i for i, t in enumerate(doc["textures"])}
    material_map = {_canonical(m): i for i, m in enumerate(doc["materials"])}
    scene = doc["scenes"][doc.get("scene", 0)]
    for root_name, piece_doc, piece_buf, grid_pos in pieces:
        if piece_doc.get("animations") or piece_doc.get("skins"):
            raise ValueError(root_name + " is not a static city piece")
        # Buffer views first, with image deduplication.
        view_map = {}
        piece_image_views = {
            image["bufferView"] for image in piece_doc.get("images", [])
            if "bufferView" in image}
        for index, view in enumerate(piece_doc.get("bufferViews", [])):
            start = view.get("byteOffset", 0)
            raw = bytes(piece_buf[start:start + view["byteLength"]])
            if index in piece_image_views:
                digest = hashlib.sha256(raw).hexdigest()
                if digest in image_map:
                    existing = doc["images"][image_map[digest]]
                    view_map[index] = existing["bufferView"]
                    continue
            while len(buf) % 4:
                buf.append(0)
            new_view = copy.deepcopy(view)
            new_view["buffer"] = 0
            new_view["byteOffset"] = len(buf)
            new_view["byteLength"] = len(raw)
            view_map[index] = len(doc["bufferViews"])
            doc["bufferViews"].append(new_view)
            buf += raw
        # Images, samplers, textures, materials.
        piece_image_map = {}
        for index, image in enumerate(piece_doc.get("images", [])):
            if "bufferView" in image:
                view = piece_doc["bufferViews"][image["bufferView"]]
                start = view.get("byteOffset", 0)
                raw = bytes(piece_buf[start:start + view["byteLength"]])
                digest = hashlib.sha256(raw).hexdigest()
                if digest in image_map:
                    piece_image_map[index] = image_map[digest]
                    continue
            new_image = copy.deepcopy(image)
            if "bufferView" in new_image:
                new_image["bufferView"] = view_map[new_image["bufferView"]]
            piece_image_map[index] = len(doc["images"])
            doc["images"].append(new_image)
            if "bufferView" in image:
                image_map[digest] = piece_image_map[index]
        piece_sampler_map = {}
        for index, sampler in enumerate(piece_doc.get("samplers", [])):
            key = _canonical(sampler)
            if key not in sampler_map:
                sampler_map[key] = len(doc["samplers"])
                doc["samplers"].append(copy.deepcopy(sampler))
            piece_sampler_map[index] = sampler_map[key]
        piece_texture_map = {}
        for index, texture in enumerate(piece_doc.get("textures", [])):
            new_texture = copy.deepcopy(texture)
            if "source" in new_texture:
                new_texture["source"] = piece_image_map[new_texture["source"]]
            if "sampler" in new_texture:
                new_texture["sampler"] = piece_sampler_map[
                    new_texture["sampler"]]
            key = _canonical(new_texture)
            if key not in texture_map:
                texture_map[key] = len(doc["textures"])
                doc["textures"].append(new_texture)
            piece_texture_map[index] = texture_map[key]
        piece_material_map = {}
        for index, material in enumerate(piece_doc.get("materials", [])):
            new_material = copy.deepcopy(material)
            pbr = new_material.get("pbrMetallicRoughness", {})
            for tex_key in ("baseColorTexture", "metallicRoughnessTexture"):
                if tex_key in pbr:
                    pbr[tex_key]["index"] = piece_texture_map[
                        pbr[tex_key]["index"]]
            for tex_key in ("normalTexture", "occlusionTexture",
                            "emissiveTexture"):
                if tex_key in new_material:
                    new_material[tex_key]["index"] = piece_texture_map[
                        new_material[tex_key]["index"]]
            key = _canonical(new_material)
            if key not in material_map:
                material_map[key] = len(doc["materials"])
                doc["materials"].append(new_material)
            piece_material_map[index] = material_map[key]
        # Accessors and meshes.
        accessor_map = {}
        for index, accessor in enumerate(piece_doc.get("accessors", [])):
            new_accessor = copy.deepcopy(accessor)
            if "bufferView" in new_accessor:
                new_accessor["bufferView"] = view_map[
                    new_accessor["bufferView"]]
            accessor_map[index] = len(doc["accessors"])
            doc["accessors"].append(new_accessor)
        mesh_map = {}
        for index, mesh in enumerate(piece_doc.get("meshes", [])):
            new_mesh = copy.deepcopy(mesh)
            for prim in new_mesh["primitives"]:
                prim["attributes"] = {
                    name: accessor_map[value]
                    for name, value in prim["attributes"].items()}
                if "indices" in prim:
                    prim["indices"] = accessor_map[prim["indices"]]
                if "material" in prim:
                    prim["material"] = piece_material_map[prim["material"]]
                for target in prim.get("targets", []):
                    for name in target:
                        target[name] = accessor_map[target[name]]
            mesh_map[index] = len(doc["meshes"])
            doc["meshes"].append(new_mesh)
        # Nodes, preserving hierarchy and wheel names.
        node_offset = len(doc["nodes"])
        for node in piece_doc.get("nodes", []):
            new_node = copy.deepcopy(node)
            if "mesh" in new_node:
                new_node["mesh"] = mesh_map[new_node["mesh"]]
            if "children" in new_node:
                new_node["children"] = [child + node_offset
                                        for child in new_node["children"]]
            doc["nodes"].append(new_node)
        piece_scene = piece_doc["scenes"][piece_doc.get("scene", 0)]
        for root_index in piece_scene["nodes"]:
            merged_root = root_index + node_offset
            doc["nodes"][merged_root]["name"] = root_name
            doc["nodes"][merged_root]["translation"] = list(grid_pos)
            scene["nodes"].append(merged_root)
    doc["buffers"][0]["byteLength"] = len(buf)
    doc["buffers"][0].pop("uri", None)
    return doc, buf


def _rotate_accessor(doc, buf, accessor_index, matrix, is_normal=False):
    acc = doc["accessors"][accessor_index]
    view = doc["bufferViews"][acc["bufferView"]]
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = view.get("byteStride", 12)
    mins = [1e9] * 3
    maxs = [-1e9] * 3
    for i in range(acc["count"]):
        pos = start + i * stride
        x, y, z = struct.unpack_from("<fff", buf, pos)
        values = (
            matrix[0][0] * x + matrix[0][1] * y + matrix[0][2] * z,
            matrix[1][0] * x + matrix[1][1] * y + matrix[1][2] * z,
            matrix[2][0] * x + matrix[2][1] * y + matrix[2][2] * z,
        )
        if is_normal:
            length = math.sqrt(sum(v * v for v in values)) or 1.0
            values = tuple(v / length for v in values)
        struct.pack_into("<fff", buf, pos, *values)
        for axis, value in enumerate(values):
            mins[axis] = min(mins[axis], value)
            maxs[axis] = max(maxs[axis], value)
    if not is_normal:
        acc["min"] = mins
        acc["max"] = maxs


def rotate_node_mesh(doc, buf, node, matrix):
    mesh = doc["meshes"][node["mesh"]]
    for prim in mesh["primitives"]:
        _rotate_accessor(doc, buf, prim["attributes"]["POSITION"], matrix)
        if "NORMAL" in prim["attributes"]:
            _rotate_accessor(doc, buf, prim["attributes"]["NORMAL"],
                             matrix, is_normal=True)
    trans = node.get("translation", [0.0, 0.0, 0.0])
    node["translation"] = [
        matrix[row][0] * trans[0] + matrix[row][1] * trans[1]
        + matrix[row][2] * trans[2] for row in range(3)]


# KayKit bow limbs run along native Z with the curve in X. Starboy
# weapons stand in the hand: limbs along Y, curve depth toward +Z,
# thickness along X. Sword blade runs along native Y and must point
# toward +Z like every other Starboy weapon.
BOW_ROTATION = ((0, 1, 0), (0, 0, 1), (1, 0, 0))
SWORD_ROTATION = ((1, 0, 0), (0, 0, -1), (0, 1, 0))


def build_kaykit_weapon_rotated(source_dir, stem, root_name, scale,
                                atlas_name, rotation, offset, markers):
    doc, buf = load_kaykit(source_dir, stem, atlas_name)
    for node in doc["nodes"]:
        if "mesh" in node:
            scale_node_mesh(doc, buf, node, scale, offset)
            rotate_node_mesh(doc, buf, node, rotation)
    return finish(doc, buf, root_name, markers=markers)


def _bounds(doc):
    mins = [1e9] * 3
    maxs = [-1e9] * 3
    for node in doc.get("nodes", []):
        if "mesh" not in node:
            continue
        trans = node.get("translation", [0.0, 0.0, 0.0])
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            acc = doc["accessors"][prim["attributes"]["POSITION"]]
            for axis in range(3):
                mins[axis] = min(mins[axis], acc["min"][axis] + trans[axis])
                maxs[axis] = max(maxs[axis], acc["max"][axis] + trans[axis])
    return mins, maxs


def _metrics_entry(ctx, key, path, doc, buf, objects):
    mins, maxs = _bounds(doc)
    images = []
    for image in doc.get("images", []):
        view = doc["bufferViews"][image["bufferView"]]
        info = {"name": image.get("name", ""),
                "mime": image.get("mimeType", ""),
                "embedded_bytes": view["byteLength"]}
        images.append(info)
        ctx.metrics["textures"][info["name"]] = info
    entry = {
        "file": str(path.relative_to(ctx.config.root)),
        "objects": objects,
        "nodes": [n.get("name", "") for n in doc.get("nodes", [])],
        "object_triangles": {},
        "triangles": triangle_count(doc),
        "bbox_min": [round(v, 3) for v in mins],
        "bbox_max": [round(v, 3) for v in maxs],
        "size_m": [round(maxs[i] - mins[i], 3) for i in range(3)],
        "bytes": len(pack_glb(doc, buf)),
        "materials": [m.get("name", "")
                      for m in doc.get("materials", [])],
        "source": "clean CC0 reprocessed, see docs/ASSET_LICENSES.md",
    }
    if images:
        entry["images"] = images
        entry["embedded_texture_bytes"] = sum(
            i["embedded_bytes"] for i in images)
    ctx.metrics["assets"][key] = entry
    print("ASSET", key, entry["triangles"], "tris", entry["bytes"],
          "bytes")
    return entry


def clean_source_dir(ctx):
    return ctx.config.clean_source_dir


def install_city_pieces(ctx):
    """Merge clean fleet, filler and road props into city_kit.glb."""
    source = clean_source_dir(ctx)
    pieces = []
    grid_x = -120.0
    for stem, root_name, z_scale, y_scale in VEHICLES:
        doc, buf = build_vehicle(source / "kenney-car-kit", stem,
                                 root_name, z_scale, y_scale)
        pieces.append((root_name, doc, buf, (grid_x, 0.0, 70.0)))
        grid_x += 10.0
    for stem, root_name, scale in FILLER:
        doc, buf = build_scaled(source / "kenney-city-commercial", stem,
                                root_name, scale)
        pieces.append((root_name, doc, buf, (grid_x, 0.0, 105.0)))
        grid_x += 26.0
    for letter in "ABCDEFGH":
        root_name = "Filler_KayKit" + letter
        doc, buf = build_scaled(
            source / "kaykit-city-builder",
            "building_" + letter + "_withoutBase", root_name,
            (7.0, 7.0, 7.0), kaykit_atlas="muted_citybits_256.png",
            offset=(0.0, -0.7, 0.0))
        pieces.append((root_name, doc, buf, (grid_x, 0.0, 105.0)))
        grid_x += 26.0
    for stem, root_name, scale, offset in ROAD_PROPS:
        doc, buf = build_scaled(source / "kenney-city-roads", stem,
                                root_name, scale, offset=offset)
        pieces.append((root_name, doc, buf, (grid_x, 0.0, 70.0)))
        grid_x += 10.0
    city_path = ctx.config.models_dir / "city_kit.glb"
    city_doc, city_buf = parse_glb(city_path.read_bytes())
    doc, buf = merge_into_city_kit(city_doc, city_buf, pieces)
    city_path.write_bytes(pack_glb(doc, buf))
    entry = ctx.metrics["assets"]["city_kit"]
    scene = doc["scenes"][doc.get("scene", 0)]
    entry["objects"] = [doc["nodes"][i].get("name", "")
                        for i in scene["nodes"]]
    entry["nodes"] = [n.get("name", "") for n in doc.get("nodes", [])]
    entry["triangles"] = triangle_count(doc)
    entry["bytes"] = city_path.stat().st_size
    entry["materials"] = [m.get("name", "")
                          for m in doc.get("materials", [])]
    entry["clean_pieces"] = [name for name, _, _, _ in pieces]
    entry["source"] = ("authored hero kit plus clean CC0 fleet, filler "
                       "and road props, see docs/ASSET_LICENSES.md")
    print("ASSET city_kit clean merge", entry["triangles"], "tris",
          entry["bytes"], "bytes", len(pieces), "clean pieces")
    return entry


def install_weapons(ctx):
    """Install clean bow, sword and blasters over authored placeholders."""
    source = clean_source_dir(ctx)
    jobs = []
    doc, buf = build_kaykit_weapon_rotated(
        source / "kaykit-adventurers", "bow_withString", "StarBow",
        (0.72, 0.72, 0.72), "muted_ranger_256.png", BOW_ROTATION,
        (0.0, 0.0, 0.0),
        markers=[("Grip", (0.0, 0.0, 0.0)),
                 ("ArrowRest", (0.0, 0.0, 0.05))])
    jobs.append(("bow", doc, buf))
    doc, buf = build_kaykit_weapon_rotated(
        source / "kaykit-adventurers", "sword_2handed", "IronSword",
        (0.55, 0.55, 0.55), "muted_knight_256.png", SWORD_ROTATION,
        (0.0, 0.22, 0.0),
        markers=[("Grip", (0.0, 0.0, 0.0)),
                 ("Tip", (0.0, 0.0, 1.08))])
    jobs.append(("sword", doc, buf))
    for stem, key, root_name, scale, muzzle_z, z_offset in BLASTERS:
        doc, buf = build_blaster(source / "kenney-blaster-kit", stem,
                                 root_name, scale, muzzle_z, z_offset)
        jobs.append((key, doc, buf))
    for key, doc, buf in jobs:
        path = ctx.config.weapons_dir / (key + ".glb")
        path.write_bytes(pack_glb(doc, buf))
        scene = doc["scenes"][doc.get("scene", 0)]
        objects = [doc["nodes"][i].get("name", "") for i in scene["nodes"]]
        entry = _metrics_entry(ctx, "weapon_" + key, path, doc, buf,
                               objects)
        entry["forward_godot"] = "+Z muzzle or tip"
        entry["child_yaw_rad"] = math.pi
    return jobs


def install_textures_and_sky(ctx):
    """Copy downscaled clean PBR maps and the 1K sky into assets."""
    import shutil
    source = clean_source_dir(ctx)
    textures_dir = ctx.config.textures_dir
    textures_dir.mkdir(parents=True, exist_ok=True)
    copied = []
    for path in sorted((source / "ambientcg").glob("*_512.jpg")):
        target = textures_dir / path.name
        shutil.copyfile(path, target)
        copied.append(str(target.relative_to(ctx.config.root)))
    sky_target = textures_dir / "kloofendal_puresky_1k.hdr"
    shutil.copyfile(source / "polyhaven-kloofendal-puresky-1k.hdr",
                    sky_target)
    copied.append(str(sky_target.relative_to(ctx.config.root)))
    ctx.metrics["clean_textures"] = copied
    print("ASSET clean textures", len(copied), "files")
    return copied
