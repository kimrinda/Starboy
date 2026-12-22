"""Original Blender assets for the Starboy Godot game, v0.8.0.

Everything here is modelled from primitives in this script and every
texture is generated procedurally in this script. No external models,
textures, or copied character designs are used. The 0.8.0 pass keeps the
0.3.0 facing contract, gives every vehicle four separate named wheel
child nodes with thin top half fenders and clearcoat panel paint, adds a
dedicated EvacuationBus piece, and rebuilds the monster as an original
theropod kaiju hybrid with Hand bones, a four bone tail, dorsal plates,
smooth skinning, Idle, swipe, stomp, bite, tail sweep and Roar clips.

Orientation contract, measured from the exported GLB files. Blender -Y
forward becomes +Z in Godot after glTF conversion. Gameplay code owns
the correction, so do not flip these models in the asset script or the
facing bug returns.
- Hero, NPCs and weapons face +Z in Godot. Gameplay applies child yaw
  PI to the loaded GLB node. Weapon muzzles point +Z in the GLB.
- The monster faces +Z in Godot with child yaw 0, matching monster
  steering atan2(x, z) and weak points at positive Z.
- City buildings, cars and props face +Z in Godot. A building on the
  east side of a Z avenue needs yaw -PI/2, west side yaw +PI/2.
- RoadSegment length runs along Godot Z, carriageway width along X.
- Origins sit on the ground. City pieces are separate named objects in
  a preview grid; extract by name and reset the node translation.
- Armatures export with pose_position POSE so glTF actions keep motion.

Run:
  blender -b --factory-startup -noaudio --python build_starboy_assets.py
  blender -b --factory-startup -noaudio --python build_starboy_assets.py -- starboy monster npcs

A selective run regenerates only the named GLB groups and their blend
files and writes no docs metrics, so a partial asset pass cannot clobber
other work.
"""

import json
import math
import re
import os
import struct
import sys

import bpy
from mathutils import Euler, Quaternion, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODELS = os.path.join(ROOT, "assets", "models")
WEAPONS = os.path.join(MODELS, "weapons")
DOCS = os.path.join(ROOT, "docs")
BLEND_DIR = os.path.join(ROOT, "blender")
for path in (MODELS, WEAPONS, DOCS):
    os.makedirs(path, exist_ok=True)

METRICS = {"generator": "blender/build_starboy_assets.py", "version": "0.8.0",
           "units": "meters", "fps": 24, "assets": {}, "textures": {}}
D = math.radians
SELECTED = [a for a in sys.argv[sys.argv.index("--") + 1:]] if "--" in sys.argv else []
SKIP_BLEND = False  # selective runs save only the rebuilt blend files


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 24
    scene.unit_settings.system = "METRIC"
    try:
        bpy.context.preferences.filepaths.save_version = 0
    except Exception:
        pass


def mat(name, color, roughness=0.72, metallic=0.0, emission=None,
        emission_strength=0.0, alpha=1.0, clearcoat=0.0,
        clearcoat_roughness=0.12):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Alpha"].default_value = alpha
    if clearcoat and "Coat Weight" in bsdf.inputs:
        # Principled coat exports as KHR_materials_clearcoat in glTF,
        # which Godot reads as StandardMaterial3D clearcoat.
        bsdf.inputs["Coat Weight"].default_value = clearcoat
        bsdf.inputs["Coat Roughness"].default_value = clearcoat_roughness
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    if alpha < 1.0:
        m.surface_render_method = "BLENDED"
    return m


# ------------------------------------------------- procedural PBR textures
# Original textures generated in this script with numpy and embedded in the
# GLB files. No external image files are used. Array row 0 is the top of
# the image; make_image flips rows because Blender image pixels start at
# the bottom left.

import numpy as _np

TEXTURE_INVENTORY = {}


def _rng(seed):
    return _np.random.default_rng(seed)


def _value_noise(w, h, cells, rng):
    grid = rng.random((cells + 1, cells + 1)).astype(_np.float32)
    ys = _np.linspace(0, cells, h, endpoint=False)
    xs = _np.linspace(0, cells, w, endpoint=False)
    y0 = _np.floor(ys).astype(int)
    x0 = _np.floor(xs).astype(int)
    fy = (ys - y0)[:, None]
    fx = (xs - x0)[None, :]
    top = grid[y0][:, x0] * (1 - fx) + grid[y0][:, x0 + 1] * fx
    bot = grid[y0 + 1][:, x0] * (1 - fx) + grid[y0 + 1][:, x0 + 1] * fx
    return (top * (1 - fy) + bot * fy).astype(_np.float32)


def _fbm(w, h, seed, octaves=(4, 8, 16, 32, 64)):
    rng = _rng(seed)
    total = _np.zeros((h, w), dtype=_np.float32)
    amp = 0.55
    norm = 0.0
    for cells in octaves:
        if cells > min(w, h):
            break
        total += _value_noise(w, h, cells, rng) * amp
        norm += amp
        amp *= 0.55
    return total / max(norm, 1e-6)


def make_image(name, arr, colorspace="sRGB"):
    """arr: float array h x w x 4, row 0 at the top, values 0..1."""
    h, w = arr.shape[0], arr.shape[1]
    img = bpy.data.images.new(name, w, h, alpha=True)
    # Colorspace first: assigning it after writing pixels regenerates
    # the image and wipes the data in Blender 5.3.
    img.colorspace_settings.name = colorspace
    flipped = _np.ascontiguousarray(arr[::-1], dtype=_np.float32)
    img.pixels.foreach_set(flipped.ravel())
    img.update()
    # Opaque textures embed as JPEG, which keeps the GLB files light on
    # Android; alpha leaf cards stay PNG. The blend file packs the image
    # either way, so no external texture files ship with the game.
    fmt = "PNG" if float(arr[..., 3].min()) < 0.999 else "JPEG"
    if fmt == "JPEG":
        tex_dir = "/tmp/starboy_textures"
        os.makedirs(tex_dir, exist_ok=True)
        scene = bpy.context.scene
        old_quality = scene.render.image_settings.quality
        scene.render.image_settings.quality = 90
        img.filepath_raw = os.path.join(tex_dir, name + ".jpg")
        img.file_format = "JPEG"
        img.save()
        scene.render.image_settings.quality = old_quality
    img.pack()
    TEXTURE_INVENTORY[name] = {"width": w, "height": h,
                               "colorspace": colorspace, "format": fmt}
    return img


def _normal_from_height(height, strength=2.2):
    gy, gx = _np.gradient(height.astype(_np.float32))
    nx = -gx * strength
    ny = gy * strength
    nz = _np.ones_like(height)
    length = _np.sqrt(nx * nx + ny * ny + nz * nz)
    arr = _np.stack([nx / length * 0.5 + 0.5,
                     ny / length * 0.5 + 0.5,
                     nz / length * 0.5 + 0.5,
                     _np.ones_like(height)], axis=2)
    return arr.astype(_np.float32)


def _rough_image(name, rough_field, size=None):
    if size and rough_field.shape[0] != size:
        step = rough_field.shape[0] // size
        rough_field = rough_field[::step, ::step][:size, :size]
    h, w = rough_field.shape
    arr = _np.zeros((h, w, 4), dtype=_np.float32)
    arr[..., 1] = _np.clip(rough_field, 0.03, 1.0)
    arr[..., 3] = 1.0
    return make_image(name, arr, "Non-Color")


def tex_mat(name, image, roughness=0.85, metallic=0.0, normal=None,
            rough_image=None, emission_image=None, emission_strength=1.0,
            alpha_mask=False, normal_strength=0.45, clearcoat=0.0,
            clearcoat_roughness=0.12):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if clearcoat and "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = clearcoat
        bsdf.inputs["Coat Roughness"].default_value = clearcoat_roughness
    tex = m.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = image
    tex.extension = "REPEAT"
    m.node_tree.links.new(tex.outputs["Color"],
                          bsdf.inputs["Base Color"])
    if alpha_mask:
        clip = m.node_tree.nodes.new("ShaderNodeMath")
        clip.operation = "GREATER_THAN"
        clip.inputs[1].default_value = 0.42
        m.node_tree.links.new(tex.outputs["Alpha"], clip.inputs[0])
        m.node_tree.links.new(clip.outputs[0], bsdf.inputs["Alpha"])
        m.surface_render_method = "DITHERED"
    if normal is not None:
        ntex = m.node_tree.nodes.new("ShaderNodeTexImage")
        ntex.image = normal
        ntex.extension = "REPEAT"
        nmap = m.node_tree.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = normal_strength
        m.node_tree.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        m.node_tree.links.new(nmap.outputs["Normal"],
                              bsdf.inputs["Normal"])
    if rough_image is not None:
        rtex = m.node_tree.nodes.new("ShaderNodeTexImage")
        rtex.image = rough_image
        rtex.extension = "REPEAT"
        m.node_tree.links.new(rtex.outputs["Color"],
                              bsdf.inputs["Roughness"])
        bsdf.inputs["Roughness"].default_value = 1.0
    if emission_image is not None:
        etex = m.node_tree.nodes.new("ShaderNodeTexImage")
        etex.image = emission_image
        etex.extension = "REPEAT"
        m.node_tree.links.new(etex.outputs["Color"],
                              bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return m


def monster_skin_textures(prefix, base, dark, light, seed, size=1024):
    """Cracked scale hide: jittered voronoi cells with dark grooves."""
    rng = _rng(seed)
    cells = 8
    pts = []
    ids = []
    for cy in range(-1, cells + 1):
        for cx in range(-1, cells + 1):
            pts.append(((cx + 0.5 + rng.uniform(-0.32, 0.32)) / cells,
                        (cy + 0.5 + rng.uniform(-0.32, 0.32)) / cells))
            ids.append(rng.random())
    pts = _np.array(pts, dtype=_np.float32)
    ids = _np.array(ids, dtype=_np.float32)
    ys, xs = _np.mgrid[0:size, 0:size].astype(_np.float32) / size
    f1 = _np.full((size, size), 9.0, dtype=_np.float32)
    f2 = _np.full((size, size), 9.0, dtype=_np.float32)
    owner = _np.zeros((size, size), dtype=_np.float32)
    for i in range(len(pts)):
        d = (xs - pts[i, 0]) ** 2 + (ys - pts[i, 1]) ** 2
        closer = d < f1
        f2 = _np.where(closer, f1, _np.minimum(f2, d))
        owner = _np.where(closer, ids[i], owner)
        f1 = _np.minimum(f1, d)
    edge = _np.sqrt(f2) - _np.sqrt(f1)
    groove = _np.clip(1.0 - edge * size / 11.0, 0.0, 1.0) ** 1.8
    dome = _np.clip(1.0 - _np.sqrt(f1) * cells * 1.15, 0.0, 1.0)
    grain = _fbm(size, size, seed + 7)
    speckle = (rng.random((size, size)) > 0.985).astype(_np.float32)
    tone = 0.82 + owner * 0.28 + (grain - 0.5) * 0.22 + dome * 0.10
    arr = _np.zeros((size, size, 4), dtype=_np.float32)
    for c in range(3):
        col = base[c] * tone
        col = col * (1 - groove * 0.48) + dark[c] * groove * 0.48
        col = col * (1 - speckle * 0.35) + light[c] * speckle * 0.35
        arr[..., c] = _np.clip(col, 0.0, 1.0)
    arr[..., 3] = 1.0
    height = dome * 0.35 - groove * 0.55 + grain * 0.14
    rough = 0.80 + groove * 0.10 - dome * 0.07 + (grain - 0.5) * 0.06
    return {
        "albedo": make_image(prefix + "_albedo", arr),
        "normal": make_image(prefix + "_normal",
                             _normal_from_height(height, 1.15),
                             "Non-Color"),
        "rough": _rough_image(prefix + "_rough", rough, size=512),
    }


def belly_textures(size=512):
    """Segmented pale belly plates with dark seams."""
    rng = _rng(41)
    grain = _fbm(size, size, 43)
    ys = _np.linspace(0, 1, size)[:, None] * _np.ones((1, size))
    band = _np.abs(((ys * 7.0) % 1.0) - 0.5) * 2.0
    seam = _np.clip(1.0 - (1.0 - band) * 9.0, 0, 1)
    scale = monster_skin_textures("belly_scale_tmp", (0.62, 0.57, 0.44),
                                  (0.30, 0.27, 0.20), (0.78, 0.72, 0.56),
                                  47, size=size)
    # Reuse the scale albedo and darken the plate seams into it.
    px = _np.empty(size * size * 4, dtype=_np.float32)
    scale["albedo"].pixels.foreach_get(px)
    arr = px.reshape(size, size, 4)[::-1].copy()
    for c in range(3):
        arr[..., c] *= (1.0 - seam * 0.55)
        arr[..., c] *= 0.92 + grain * 0.16
    arr[..., 3] = 1.0
    TEXTURE_INVENTORY.pop("belly_scale_tmp_albedo", None)
    for old, new in (("belly_scale_tmp_normal", "monster_belly_normal"),
                     ("belly_scale_tmp_rough", "monster_belly_rough")):
        scale["normal" if "normal" in old else "rough"].name = new
        TEXTURE_INVENTORY[new] = TEXTURE_INVENTORY.pop(old)
        TEXTURE_INVENTORY[new]["name"] = new
    return {"albedo": make_image("monster_belly_albedo", arr),
            "normal": scale["normal"], "rough": scale["rough"]}


def glass_facade_textures(prefix, cols, rows, seed, lit_ratio=0.16,
                          tint=(0.36, 0.52, 0.66), size=1024):
    """Curtain wall: blue grey reflective panes, dark mullions, lit rooms.

    Returns albedo, emissive (lit panes only) and roughness images. The
    texture is one full facade, so box UVs map it per building face.
    """
    rng = _rng(seed)
    arr = _np.zeros((size, size, 4), dtype=_np.float32)
    emis = _np.zeros((size, size, 4), dtype=_np.float32)
    rough = _np.full((size, size), 0.55, dtype=_np.float32)
    arr[..., 0], arr[..., 1], arr[..., 2] = 0.13, 0.16, 0.19
    arr[..., 3] = 1.0
    emis[..., 3] = 1.0
    cw, ch = size / cols, size / rows
    streak = _fbm(size, size, seed + 3, octaves=(2, 4, 8))
    for r in range(rows):
        for c in range(cols):
            x0, x1 = int(c * cw + cw * 0.10), int((c + 1) * cw - cw * 0.10)
            y0, y1 = int(r * ch + ch * 0.14), int((r + 1) * ch - ch * 0.10)
            lit = rng.random() < lit_ratio
            blind = rng.random() < 0.16
            shade = rng.uniform(0.82, 1.06)
            grad = _np.linspace(1.08, 0.82, y1 - y0)[:, None]
            pane = _np.zeros((y1 - y0, x1 - x0, 3), dtype=_np.float32)
            if lit:
                warm = (0.98, 0.76, 0.42)
                for i in range(3):
                    pane[..., i] = warm[i] * shade * (0.75 + 0.25 * grad)
                emis[y0:y1, x0:x1, 0] = 1.0 * shade
                emis[y0:y1, x0:x1, 1] = 0.62 * shade
                emis[y0:y1, x0:x1, 2] = 0.22 * shade
            else:
                for i in range(3):
                    pane[..., i] = tint[i] * shade * grad
                pane *= (0.90 + streak[y0:y1, x0:x1][..., None] * 0.20)
            if blind:
                lines = (_np.arange(y1 - y0) % 7 < 3)[:, None]
                pane = _np.where(lines[..., None], pane * 0.62, pane)
                if lit:
                    emis[y0:y1, x0:x1, :3] *= _np.where(
                        lines[..., None], 0.55, 1.0)
            arr[y0:y1, x0:x1, :3] = _np.clip(pane, 0, 1)
            rough[y0:y1, x0:x1] = 0.12 if not lit else 0.35
    # Spandrel shadow line under each floor.
    for r in range(rows + 1):
        y = min(size - 3, int(r * ch))
        arr[y:y + 3, :, :3] *= 0.55
    return {"albedo": make_image(prefix + "_albedo", arr),
            "emissive": make_image(prefix + "_emissive", emis),
            "rough": _rough_image(prefix + "_rough", rough, size=512)}


def storefront_texture(seed=97, w=1024, h=512):
    """Ground floor glass: doors, warm interior, shelves and counters."""
    rng = _rng(seed)
    arr = _np.zeros((h, w, 4), dtype=_np.float32)
    arr[..., 0], arr[..., 1], arr[..., 2] = 0.10, 0.13, 0.16
    arr[..., 3] = 1.0
    emis = _np.zeros((h, w, 4), dtype=_np.float32)
    emis[..., 3] = 1.0
    bays = 5
    bw = w / bays
    for b in range(bays):
        x0, x1 = int(b * bw + 10), int((b + 1) * bw - 10)
        door = b in (1, 3)
        grad = _np.linspace(0.95, 0.55, h - 70)[:, None]
        interior = _np.zeros((h - 70, x1 - x0, 3), dtype=_np.float32)
        base = (0.55, 0.62, 0.70) if door else (0.86, 0.66, 0.42)
        for i in range(3):
            interior[..., i] = base[i] * grad
        if not door:
            for shelf in range(4):
                sy = 70 + shelf * 78
                interior[sy:sy + 10, :, :] *= 0.35
                for item in range(9):
                    ix = int(rng.uniform(8, x1 - x0 - 34))
                    col = [(0.75, 0.30, 0.22), (0.20, 0.55, 0.60),
                           (0.90, 0.72, 0.25), (0.35, 0.60, 0.35)][
                        rng.integers(0, 4)]
                    interior[sy - 46:sy, ix:ix + 24, :] = col
            emis[30:h - 40, x0:x1, 0] = 0.55
            emis[30:h - 40, x0:x1, 1] = 0.34
            emis[30:h - 40, x0:x1, 2] = 0.12
        arr[30:h - 40, x0:x1, :3] = interior
        if door:
            mid = (x0 + x1) // 2
            arr[30:h - 40, mid - 4:mid + 4, :3] = (0.08, 0.10, 0.12)
            arr[h // 2 - 40:h // 2 + 40, mid - 26:mid - 16, :3] = (
                0.75, 0.78, 0.80)
            arr[h // 2 - 40:h // 2 + 40, mid + 16:mid + 26, :3] = (
                0.75, 0.78, 0.80)
    arr[:26, :, :3] = (0.16, 0.20, 0.24)
    arr[h - 36:, :, :3] = (0.22, 0.23, 0.25)
    return {"albedo": make_image("storefront_albedo", arr),
            "emissive": make_image("storefront_emissive", emis)}


def masonry_texture(prefix, base, mortar, seed, rows=10, cols=5,
                    size=512):
    rng = _rng(seed)
    grain = _fbm(size, size, seed + 1)
    arr = _np.zeros((size, size, 4), dtype=_np.float32)
    for i in range(3):
        arr[..., i] = mortar[i]
    arr[..., 3] = 1.0
    bh, bw = size / rows, size / cols
    for r in range(rows):
        offset = (r % 2) * bw * 0.5
        for c in range(-1, cols + 1):
            x0 = int(c * bw + offset + 3)
            x1 = int((c + 1) * bw + offset - 3)
            y0, y1 = int(r * bh + 3), int((r + 1) * bh - 3)
            shade = rng.uniform(0.82, 1.12)
            sx0, sx1 = max(0, x0), min(size, x1)
            if sx1 <= sx0:
                continue
            for i in range(3):
                arr[y0:y1, sx0:sx1, i] = base[i] * shade * (
                    0.88 + grain[y0:y1, sx0:sx1] * 0.24)
    height = grain * 0.4
    return {"albedo": make_image(prefix + "_albedo",
                                 _np.clip(arr, 0, 1)),
            "normal": make_image(prefix + "_normal",
                                 _normal_from_height(height, 1.4),
                                 "Non-Color")}


def concrete_texture(prefix, base, seed, size=512, panels=2):
    grain = _fbm(size, size, seed)
    fine = _rng(seed + 5).random((size, size)).astype(_np.float32)
    tone = 0.86 + grain * 0.26 + (fine - 0.5) * 0.07
    arr = _np.zeros((size, size, 4), dtype=_np.float32)
    for i in range(3):
        arr[..., i] = base[i] * tone
    arr[..., 3] = 1.0
    step = size // panels
    for k in range(panels + 1):
        p = min(size - 2, k * step)
        arr[p:p + 2, :, :3] *= 0.55
        arr[:, p:p + 2, :3] *= 0.55
    stains = _fbm(size, size, seed + 9, octaves=(2, 4))
    arr[..., :3] *= (1.0 - _np.clip(stains - 0.62, 0, 1)[..., None] * 0.35)
    return {"albedo": make_image(prefix + "_albedo",
                                 _np.clip(arr, 0, 1)),
            "normal": make_image(prefix + "_normal",
                                 _normal_from_height(grain * 0.3, 1.2),
                                 "Non-Color")}


def asphalt_texture(size=1024):
    rng = _rng(131)
    grain = _fbm(size, size, 137)
    agg = rng.random((size, size)).astype(_np.float32)
    base = 0.055 + grain * 0.045 + (agg > 0.93) * 0.16 + (
        agg < 0.04) * 0.05
    arr = _np.zeros((size, size, 4), dtype=_np.float32)
    arr[..., 0] = base * 0.96
    arr[..., 1] = base
    arr[..., 2] = base * 1.10
    arr[..., 3] = 1.0
    # Repair patches and oil stains.
    for _ in range(7):
        x0, y0 = rng.integers(0, size - 260, 2)
        w0, h0 = rng.integers(120, 300, 2)
        arr[y0:y0 + h0, x0:x0 + w0, :3] *= rng.uniform(0.62, 0.85)
    ys, xs = _np.mgrid[0:size, 0:size].astype(_np.float32)
    for _ in range(9):
        cx, cy = rng.uniform(0, size, 2)
        rad = rng.uniform(45, 150)
        d = ((xs - cx) / rad) ** 2 + ((ys - cy) / (rad * 0.62)) ** 2
        arr[..., :3] *= (1.0 - _np.clip(1 - d, 0, 1)[..., None] * 0.45)
    # Jagged cracks drawn as dark polylines.
    for _ in range(14):
        x, y = rng.uniform(0, size, 2)
        ang = rng.uniform(0, 6.28)
        for _step in range(46):
            ang += rng.uniform(-0.55, 0.55)
            x += math.cos(ang) * 7
            y += math.sin(ang) * 7
            ix, iy = int(x) % size, int(y) % size
            arr[max(0, iy - 1):iy + 2, max(0, ix - 1):ix + 2, :3] *= 0.35
    rough = 0.92 + (grain - 0.5) * 0.08
    return {"albedo": make_image("asphalt_albedo", _np.clip(arr, 0, 1)),
            "normal": make_image("asphalt_normal",
                                 _normal_from_height(grain * 0.35, 1.6),
                                 "Non-Color"),
            "rough": _rough_image("asphalt_rough", rough, size=512)}


def bark_texture(size=512):
    rng = _rng(149)
    grain = _fbm(size, size, 151, octaves=(8, 16, 32, 64))
    xs = _np.linspace(0, 1, size)[None, :] * _np.ones((size, 1))
    furrow = _np.abs(_np.sin((xs * 14 + grain * 1.6) * math.pi))
    tone = 0.45 + furrow * 0.75 + (grain - 0.5) * 0.4
    arr = _np.zeros((size, size, 4), dtype=_np.float32)
    arr[..., 0] = 0.30 * tone
    arr[..., 1] = 0.21 * tone
    arr[..., 2] = 0.14 * tone
    arr[..., 3] = 1.0
    return {"albedo": make_image("bark_albedo", _np.clip(arr, 0, 1)),
            "normal": make_image("bark_normal",
                                 _normal_from_height(furrow, 2.4),
                                 "Non-Color")}


def leaf_card_texture(prefix, palette, seed, size=512, count=520,
                      needle=False):
    """Alpha leaf cluster card. Palette is a list of RGB tuples."""
    rng = _rng(seed)
    arr = _np.zeros((size, size, 4), dtype=_np.float32)
    ys, xs = _np.mgrid[0:size, 0:size].astype(_np.float32)
    cx, cy = size / 2, size / 2
    for _ in range(count):
        ang = rng.uniform(0, 6.283)
        rad = (rng.random() ** 0.55) * size * 0.46
        lx, ly = cx + math.cos(ang) * rad, cy + math.sin(ang) * rad * 0.92
        length = rng.uniform(26, 58) if not needle else rng.uniform(38, 74)
        width = length * (0.30 if not needle else 0.10)
        rot = rng.uniform(0, 6.283)
        dx, dy = xs - lx, ys - ly
        u = dx * math.cos(rot) + dy * math.sin(rot)
        v = -dx * math.sin(rot) + dy * math.cos(rot)
        taper = _np.clip(1.0 - _np.abs(u) / (length / 2), 0, 1)
        mask = (_np.abs(u) < length / 2) & (
            _np.abs(v) < width / 2 * (0.25 + taper * 0.75))
        col = palette[rng.integers(0, len(palette))]
        shade = rng.uniform(0.82, 1.06)
        vein = _np.abs(v) < 1.4
        for i in range(3):
            arr[..., i] = _np.where(mask, col[i] * shade, arr[..., i])
            arr[..., i] = _np.where(mask & vein, col[i] * shade * 0.62,
                                    arr[..., i])
        arr[..., 3] = _np.where(mask, 1.0, arr[..., 3])
    return make_image(prefix + "_albedo", _np.clip(arr, 0, 1))


def leaf_clump_texture(size=256):
    grain = _fbm(size, size, 167, octaves=(16, 32, 64))
    arr = _np.zeros((size, size, 4), dtype=_np.float32)
    arr[..., 0] = 0.10 + grain * 0.16
    arr[..., 1] = 0.30 + grain * 0.34
    arr[..., 2] = 0.10 + grain * 0.12
    arr[..., 3] = 1.0
    return make_image("leaf_clump_albedo", arr)


def vehicle_paint_textures(prefix, color, seed, size=512):
    """Car paint with panel seams, door outline and metallic flake.

    The albedo carries subtle tone variation and dark seam lines, the
    normal map grooves the seams, and the roughness map keeps panels
    glossy while seams and lower grime read rougher. Box projected UVs
    repeat the sheet about every four meters on vehicle bodies.
    """
    rng = _rng(seed)
    grain = _fbm(size, size, seed + 1, octaves=(4, 8, 16, 32))
    flake = (rng.random((size, size)) > 0.992).astype(_np.float32)
    seam = _np.zeros((size, size), dtype=_np.float32)
    for frac in (0.015, 0.5, 0.985):
        x = int(frac * size)
        seam[:, max(0, x - 2):x + 2] = 1.0
    for frac in (0.16, 0.84):
        y = int(frac * size)
        seam[max(0, y - 2):y + 2, :] = 1.0
    # Door shut outline inside the sheet.
    x0, x1 = int(size * 0.56), int(size * 0.94)
    y0, y1 = int(size * 0.22), int(size * 0.80)
    seam[y0:y0 + 4, x0:x1] = 1.0
    seam[y1 - 4:y1, x0:x1] = 1.0
    seam[y0:y1, x0:x0 + 4] = 1.0
    seam[y0:y1, x1 - 4:x1] = 1.0
    # Hood and trunk shut lines near the sheet edges.
    for frac in (0.08, 0.30, 0.70, 0.92):
        x = int(frac * size)
        seam[int(size * 0.16):int(size * 0.84), max(0, x - 1):x + 2] = \
            _np.maximum(seam[int(size * 0.16):int(size * 0.84),
                             max(0, x - 1):x + 2], 0.7)
    tone = 0.90 + grain * 0.18 + flake * 0.35
    arr = _np.zeros((size, size, 4), dtype=_np.float32)
    for c in range(3):
        arr[..., c] = color[c] * tone * (1.0 - seam * 0.42)
    arr[..., 3] = 1.0
    height = grain * 0.10 - seam * 0.55
    rough = 0.24 + grain * 0.10 + seam * 0.30
    return {"albedo": make_image(prefix + "_albedo", _np.clip(arr, 0, 1)),
            "normal": make_image(prefix + "_normal",
                                 _normal_from_height(height, 1.8),
                                 "Non-Color"),
            "rough": _rough_image(prefix + "_rough", rough)}


def finish(obj, material, group=None, smooth=False, bevel=0.0):
    if material:
        obj.data.materials.append(material)
    if smooth or bevel > 0:
        for poly in obj.data.polygons:
            poly.use_smooth = True
    if bevel > 0:
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new("soft_edges", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
        bpy.ops.object.modifier_apply(modifier=mod.name)
        weighted = obj.modifiers.new("weighted_normals", "WEIGHTED_NORMAL")
        weighted.keep_sharp = True
        bpy.ops.object.modifier_apply(modifier=weighted.name)
    if group:
        vg = obj.vertex_groups.new(name=group)
        vg.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
    return obj


def box(name, loc, size, material, rot=(0, 0, 0), group=None, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.dimensions = size
    obj.rotation_euler = Euler(rot)
    return finish(obj, material, group, bevel=bevel)


def sphere(name, loc, scale, material, group=None, seg=14, rings=10,
           rot=(0, 0, 0), rough=0.0, rough_seed=1):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings,
                                         location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    obj.rotation_euler = Euler(rot)
    obj = finish(obj, material, group, smooth=True)
    if rough:
        roughen(obj, rough, rough_seed)
    return obj


def segment(name, p1, p2, r1, r2, material, group=None, verts=10):
    """Tapered cylinder from p1 (radius r1) to p2 (radius r2)."""
    a, b = Vector(p1), Vector(p2)
    direction = b - a
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2,
                                    depth=direction.length,
                                    location=(a + b) / 2)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = direction.to_track_quat("Z", "Y")
    return finish(obj, material, group, smooth=True)


def spike(name, base, tip, radius, material, group=None, verts=8):
    return segment(name, base, tip, radius, 0.008, material, group, verts)


def cyl_y(name, loc, radius, length, material, group=None, verts=14,
          radius2=None):
    return segment(name, (loc[0], loc[1] + length / 2, loc[2]),
                   (loc[0], loc[1] - length / 2, loc[2]),
                   radius, radius if radius2 is None else radius2,
                   material, group, verts)


def cyl_x(name, loc, radius, length, material, group=None, verts=14):
    return segment(name, (loc[0] - length / 2, loc[1], loc[2]),
                   (loc[0] + length / 2, loc[1], loc[2]),
                   radius, radius, material, group, verts)


def torus(name, loc, major, minor, material, group=None, rot=(D(90), 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_segments=18, minor_segments=6,
                                     major_radius=major, minor_radius=minor,
                                     location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = Euler(rot)
    return finish(obj, material, group, smooth=True)


def custom_mesh(name, verts, faces, material, group=None, loc=(0, 0, 0),
                smooth=False):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = loc
    # Box projected UVs so textured materials work on custom geometry.
    uv = mesh.uv_layers.new(name="UVMap")
    for poly in mesh.polygons:
        n = poly.normal
        axis = max(range(3), key=lambda i: abs(n[i]))
        others = [i for i in range(3) if i != axis]
        for loop_index in poly.loop_indices:
            vert = mesh.vertices[mesh.loops[loop_index].vertex_index]
            uv.data[loop_index].uv = (vert.co[others[0]] * 0.25 + 0.5,
                                      vert.co[others[1]] * 0.25 + 0.5)
    return finish(obj, material, group, smooth=smooth)


def star_prism(name, loc, radius, depth, material, group=None, rot_z=0.0):
    """Five point star in the XZ plane, extruded along Y."""
    pts = []
    for i in range(10):
        r = radius if i % 2 == 0 else radius * 0.46
        a = math.pi / 2 + i * math.pi / 5 + rot_z
        pts.append((r * math.cos(a), r * math.sin(a)))
    verts = [(x, -depth / 2, z) for x, z in pts] + \
            [(x, depth / 2, z) for x, z in pts]
    faces = [tuple(range(9, -1, -1)), tuple(range(10, 20))]
    for i in range(10):
        j = (i + 1) % 10
        faces.append((i, j, j + 10, i + 10))
    return custom_mesh(name, verts, faces, material, group, loc=loc)


def tapered_box(name, loc, size_bottom, size_top, height, material,
                group=None, top_offset=(0, 0)):
    bw, bd = size_bottom
    tw, td = size_top
    ox, oy = top_offset
    h = height / 2
    verts = [(-bw/2, -bd/2, -h), (bw/2, -bd/2, -h), (bw/2, bd/2, -h),
             (-bw/2, bd/2, -h),
             (-tw/2+ox, -td/2+oy, h), (tw/2+ox, -td/2+oy, h),
             (tw/2+ox, td/2+oy, h), (-tw/2+ox, td/2+oy, h)]
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5),
             (2, 3, 7, 6), (3, 0, 4, 7)]
    return custom_mesh(name, verts, faces, material, group, loc=loc)


def profile_prism(name, profile, width, material, group=None, bevel=0.035):
    """Extrude a vehicle side profile (y,z points) across x width."""
    half = width / 2
    verts = [(-half, y, z) for y, z in profile] + [(half, y, z) for y, z in profile]
    count = len(profile)
    faces = [tuple(range(count - 1, -1, -1)), tuple(range(count, count * 2))]
    for i in range(count):
        j = (i + 1) % count
        faces.append((i, j, j + count, i + count))
    obj = custom_mesh(name, verts, faces, material, group=group, smooth=True)
    if bevel > 0:
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        mod = obj.modifiers.new("panel_soft_edges", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
        bpy.ops.object.modifier_apply(modifier=mod.name)
        weighted = obj.modifiers.new("weighted_normals", "WEIGHTED_NORMAL")
        weighted.keep_sharp = True
        bpy.ops.object.modifier_apply(modifier=weighted.name)
        obj.select_set(False)
    return obj


def join_parts(parts, name):
    for obj in parts:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.transform_apply(location=False, rotation=True,
                                       scale=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = name
    joined.data.name = name
    bpy.ops.object.select_all(action="DESELECT")
    joined.select_set(True)
    bpy.context.view_layer.objects.active = joined
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return joined



def roughen(obj, amp, seed):
    """Deterministic vertex jitter along normals, breaks balloon forms."""
    rng = _rng(seed)
    mesh = obj.data
    mesh.calc_loop_triangles()
    for vert in mesh.vertices:
        n = vert.normal
        d = float(rng.uniform(-amp, amp))
        vert.co = (vert.co.x + n.x * d, vert.co.y + n.y * d,
                   vert.co.z + n.z * d)
    mesh.update()
    return obj


def quad(name, center, right, up, material, group=None, wind=0.0):
    """Single UV quad from center plus right and up half vectors."""
    c, r, u = Vector(center), Vector(right), Vector(up)
    verts = [tuple(c - r - u), tuple(c + r - u), tuple(c + r + u),
             tuple(c - r + u)]
    obj = custom_mesh(name, verts, [(0, 1, 2, 3)], material, group=group)
    uv = obj.data.uv_layers.active
    if uv is None:
        uv = obj.data.uv_layers.new(name="UVMap")
    for loop, coord in zip(obj.data.loops,
                           [(0, 0), (1, 0), (1, 1), (0, 1)]):
        uv.data[loop.index].uv = coord
    if wind:
        set_wind_color(obj, wind, wind_tip=wind)
    return obj


def set_wind_color(obj, base_wind, wind_tip=None):
    """COLOR_0 red channel is the wind sway weight, 0 at trunk, 1 at tips.

    Green and blue carry a soft tint near 1 so the attribute stays safe
    if a shader multiplies vertex color into albedo.
    """
    mesh = obj.data
    attr = mesh.color_attributes.get("Wind")
    if attr is None:
        attr = mesh.color_attributes.new(name="Wind", type="FLOAT_COLOR",
                                         domain="POINT")
    tip = base_wind if wind_tip is None else wind_tip
    zs = [v.co.z for v in mesh.vertices]
    z0, z1 = min(zs), max(zs)
    for i, vert in enumerate(mesh.vertices):
        t = 0.0 if z1 - z0 < 1e-6 else (vert.co.z - z0) / (z1 - z0)
        w = base_wind + (tip - base_wind) * t
        attr.data[i].color = (w, 0.92 + 0.08 * w, 0.92 + 0.08 * w, 1.0)
    mesh.color_attributes.active_color = attr
    return obj


def leaf_cluster(P, center, radius, material, seed, cards=4):
    """Crossed alpha cards around a branch end, wind weighted to tips."""
    rng = _rng(seed)
    cx, cy, cz = center
    for i in range(cards):
        yaw = i * math.pi / cards + float(rng.uniform(-0.25, 0.25))
        tilt = float(rng.uniform(-0.35, 0.35))
        r = radius * float(rng.uniform(0.82, 1.08))
        right = (math.cos(yaw) * r, math.sin(yaw) * r, tilt * r * 0.4)
        up = (-math.sin(yaw) * tilt * r * 0.5,
              math.cos(yaw) * tilt * r * 0.5, r * 0.82)
        card = quad("LeafCard", (cx + float(rng.uniform(-0.14, 0.14)),
                                 cy + float(rng.uniform(-0.14, 0.14)),
                                 cz + float(rng.uniform(-0.10, 0.16))),
                    right, up, material, wind=0.85)
        set_wind_color(card, 0.45, wind_tip=1.0)
        P.append(card)



def build_armature(name, bones):
    data = bpy.data.armatures.new(name)
    arm = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for bone_name, head, tail, parent in bones:
        bone = data.edit_bones.new(bone_name)
        bone.head = head
        bone.tail = tail
        bone.use_connect = False
        if parent:
            bone.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    arm.data.pose_position = "POSE"
    return arm


def add_clips(arm, clips, root_bone="Hips"):
    """clips: {name: [(frame, {bone: (rx, ry, rz) degrees}, hips_offset)]}.

    Rotations are world-axis deltas from rest, converted into bone local
    space. Sign guide: Rx positive leans an upright bone forward and swings
    a downward limb backward, so limbs raise forward with negative Rx.
    """
    rest = {pb.name: pb.bone.matrix_local.to_quaternion()
            for pb in arm.pose.bones}
    if not arm.animation_data:
        arm.animation_data_create()
    info = {}
    for clip_name, keys in clips.items():
        action = bpy.data.actions.new(clip_name)
        action.use_fake_user = True
        arm.animation_data.action = action
        for frame, pose, offset in keys:
            for pb in arm.pose.bones:
                pb.rotation_quaternion = Quaternion()
                pb.location = (0, 0, 0)
            for bone_name, (rx, ry, rz) in pose.items():
                pb = arm.pose.bones[bone_name]
                q_world = (Quaternion((0, 0, 1), D(rz)) @
                           Quaternion((0, 1, 0), D(ry)) @
                           Quaternion((1, 0, 0), D(rx)))
                r = rest[bone_name]
                pb.rotation_quaternion = r.inverted() @ q_world @ r
            dx, dy, dz = offset
            arm.pose.bones[root_bone].location = (dx, dz, -dy)
            # No frame_set here: evaluating the scene would overwrite the
            # pose just set with interpolation from keys already inserted.
            for pb in arm.pose.bones:
                pb.keyframe_insert("rotation_quaternion", frame=frame)
            arm.pose.bones[root_bone].keyframe_insert("location",
                                                      frame=frame)
        frames = [k[0] for k in keys]
        info[clip_name] = {"frames": [min(frames), max(frames)],
                           "seconds": round((max(frames) - min(frames)) / 24, 3)}
    return info


def smooth_skin(body, arm, blend_scale=0.42, min_radius=0.035,
                max_radius=0.18):
    """Blend rigid part weights across major joints.

    Every part starts assigned to one primary bone. Vertices near a joint
    shared with a parent or child bone gain that bone as a second, third
    or fourth influence with a smooth falloff, so elbows, knees, hips,
    shoulders, spine, neck, wrists, ankles, jaw and tail roots deform
    instead of folding at a hard seam. Accessories far from a joint keep
    their single rigid weight. Weights are pruned, capped at four
    influences and normalized for glTF JOINTS_0 and WEIGHTS_0.
    """
    bones = {b.name: b for b in arm.data.bones}
    children = {name: [] for name in bones}
    for bone in arm.data.bones:
        if bone.parent:
            children[bone.parent.name].append(bone.name)
    lengths = {name: max((b.tail_local - b.head_local).length, 0.01)
               for name, b in bones.items()}
    group_names = [vg.name for vg in body.vertex_groups]
    assignments = {}
    multi = 0
    total_influences = 0
    max_influences = 0
    for vert in body.data.vertices:
        primary = None
        best = -1.0
        for element in vert.groups:
            name = group_names[element.group]
            if name in bones and element.weight > best:
                primary = name
                best = element.weight
        if primary is None:
            continue
        weights = {primary: 1.0}
        neighbours = []
        parent = bones[primary].parent
        if parent:
            neighbours.append((parent.name, bones[primary].head_local, 1.0))
            # Siblings and the grandparent share the same joint area, so
            # shoulder, hip and spine vertices can reach three or four
            # influences instead of stopping at two.
            for sibling in children[parent.name]:
                if sibling != primary:
                    neighbours.append((sibling,
                                       bones[primary].head_local, 0.55))
            if parent.parent:
                neighbours.append((parent.parent.name,
                                   bones[parent.name].head_local, 0.6))
        for child in children[primary]:
            neighbours.append((child, bones[child].head_local, 1.0))
            for grandchild in children[child]:
                neighbours.append((grandchild,
                                   bones[child].head_local, 0.5))
        major = ("UpperArm", "Forearm", "Thigh", "Shin", "Spine",
                 "Chest", "Head", "Hips")
        for other, joint, strength in neighbours:
            # Never blend across the body midline. Sibling shoulders
            # and thighs used to steal opposite side influence and
            # drag deltoids and hips across the torso.
            if (primary.endswith(".L") and other.endswith(".R")) or \
                    (primary.endswith(".R") and other.endswith(".L")):
                continue
            # Shoulder, elbow, hip and knee seams get a wider, softer
            # blend than wrists, ankles, jaw and tail roots, so the
            # big joints fold like flesh instead of hinged parts.
            is_major = (primary.startswith(major)
                        and other.startswith(major))
            radius_scale = 1.38 if is_major else 1.0
            weight_scale = 0.66 if is_major else 0.52
            falloff_power = 1.12 if is_major else 1.35
            radius = min(max(blend_scale * radius_scale
                             * min(lengths[primary], lengths[other]),
                             min_radius), max_radius)
            dist = (vert.co - joint).length
            if dist < radius:
                falloff = 1.0 - dist / radius
                weights[other] = max(weights.get(other, 0.0),
                                     strength * weight_scale
                                     * falloff ** falloff_power)
        # Keep the primary plus the three strongest neighbours.
        ranked = sorted(weights.items(),
                        key=lambda item: (item[0] != primary, -item[1]))
        kept = dict(ranked[:4])
        kept = {k: v for k, v in kept.items() if v >= 0.02 or k == primary}
        total = sum(kept.values())
        kept = {k: v / total for k, v in kept.items()}
        if len(kept) > 1:
            multi += 1
        total_influences += len(kept)
        max_influences = max(max_influences, len(kept))
        for name, weight in kept.items():
            assignments.setdefault(name, []).append((vert.index, weight))
    all_indices = list(range(len(body.data.vertices)))
    for vg in body.vertex_groups:
        vg.remove(all_indices)
    for name, entries in assignments.items():
        vg = body.vertex_groups.get(name)
        if vg is None:
            vg = body.vertex_groups.new(name=name)
        by_weight = {}
        for index, weight in entries:
            by_weight.setdefault(round(weight, 4), []).append(index)
        for weight, indices in by_weight.items():
            vg.add(indices, weight, "REPLACE")
    stats = {
        "vertices": len(body.data.vertices),
        "multi_influence_vertices": multi,
        "multi_influence_fraction": round(
            multi / max(len(body.data.vertices), 1), 4),
        "average_influences": round(
            total_influences / max(len(body.data.vertices), 1), 3),
        "max_influences": max_influences,
    }
    body["skinning_stats"] = json.dumps(stats)
    print("SMOOTH_SKIN", body.name, stats)
    return stats


def with_secondary(clips, specs, valid_bones):
    """Add lagged secondary bone keys to every clip.

    specs maps bone name to (source bone, pitch factor, yaw factor, sway
    degrees, sway frequency, base pitch, base yaw). The secondary bone
    follows the source bone rotation from the previous key, so scarves,
    backpacks, hair, ears, bags and hands trail the body instead of
    moving as one rigid block. Bones already keyed by a clip, such as
    the monster jaw and tail, are left alone.
    """
    active = {k: v for k, v in specs.items() if k in valid_bones}
    for keys in clips.values():
        previous = {}
        for frame, pose, offset in keys:
            for bone, spec in active.items():
                if bone in pose:
                    continue
                source, pitch_f, yaw_f, sway, freq, base_p, base_y = spec
                prev = previous.get(bone, (0.0, 0.0, 0.0))
                pose[bone] = (
                    base_p + prev[0] * pitch_f
                    + math.sin(frame * freq) * sway,
                    prev[1] * pitch_f * 0.5,
                    base_y + prev[2] * yaw_f
                    + math.cos(frame * freq * 0.83) * sway * 0.7)
            for bone, spec in active.items():
                previous[bone] = pose.get(spec[0], (0.0, 0.0, 0.0))
    return clips


def _cycle_table(phase, table):
    """Smooth cyclic interpolation through golden pose values.

    table is a list of (phase, value) sorted by phase in [0, 1). Cosine
    easing between keys gives anticipation and settle instead of the
    constant velocity sine joints that read as wooden blocks.
    """
    p = phase % 1.0
    for i in range(len(table)):
        p0, v0 = table[i]
        p1, v1 = table[(i + 1) % len(table)]
        span = (p1 - p0) % 1.0
        if span == 0:
            span = 1.0
        local = (p - p0) % 1.0
        if local <= span:
            t = local / span
            eased = 0.5 - 0.5 * math.cos(math.pi * t)
            return v0 + (v1 - v0) * eased
    return table[0][1]


def _leg_gait(phase, thigh_amp, shin_bend, reverse=False):
    """One leg through contact, down, passing, up and toe off.

    Phase 0 is heel contact with the thigh forward. The knee loads,
    extends through midstance, flexes for heel rise and toe off, peaks
    in swing for clearance, then extends before the next contact. The
    foot rolls heel strike to flat to heel rise to toe off instead of
    staying locked to the shin.
    """
    sign = -1.0 if reverse else 1.0
    thigh = -thigh_amp * math.cos(2 * math.pi * phase) * sign
    shin_table = [
        (0.00, 0.16), (0.10, 0.34), (0.25, 0.12), (0.40, 0.42),
        (0.50, 0.62), (0.68, 1.00), (0.82, 0.72), (0.93, 0.24),
    ]
    shin = 4.0 + shin_bend * _cycle_table(phase, shin_table)
    foot_table = [
        (0.00, 13.0), (0.10, 1.0), (0.25, 3.0), (0.40, -17.0),
        (0.50, -34.0), (0.66, 4.0), (0.82, 10.0), (0.93, 14.0),
    ]
    foot = _cycle_table(phase, foot_table) * sign
    if reverse:
        foot = _cycle_table(1.0 - phase, foot_table) * -1.0
    return thigh, shin, foot


def gait_keys(duration_frames, thigh_amp=34, shin_bend=46, arm_amp=30,
              arm_bend=34, lean=6, bob=0.03, roll=3.0, sway=0.0,
              reverse=False, arms_up=0, head_yaw=0, steps=16):
    """Pose to pose biped gait with weight shift and counter rotation.

    Sixteen samples per cycle capture contact, loading, passing, heel
    rise, toe off and swing clearance for both legs. Pelvis yaw and
    roll lead, chest counter rotates with a small lag, arms swing
    against the legs with forearm follow through, and the head stays
    steadier than the chest. The last key repeats the first.
    """
    keys = []
    for i in range(steps + 1):
        t = (i % steps) / steps
        frame = 1 + round(duration_frames * i / steps)
        swing = math.sin(2 * math.pi * t)
        swing_lag = math.sin(2 * math.pi * (t - 0.045))
        # Left contact at t 0.25, right contact at t 0.75.
        thigh_l, shin_l, foot_l = _leg_gait(t - 0.25, thigh_amp,
                                            shin_bend, reverse)
        thigh_r, shin_r, foot_r = _leg_gait(t - 0.75, thigh_amp,
                                            shin_bend, reverse)
        if reverse:
            thigh_l, thigh_r = -thigh_l, -thigh_r
        # Pelvis is lowest in double support, highest in midstance.
        bob_z = -bob * (0.55 + 0.45 * math.cos(4 * math.pi * t))
        weight_shift = sway * swing + 0.012 * swing
        arm_l = arm_amp * swing_lag - arms_up
        arm_r = -arm_amp * swing_lag - arms_up
        pose = {
            "Hips": (lean * 0.55, roll * 0.45 * swing, roll * swing),
            "Spine": (lean * 0.45, -roll * 0.35 * swing_lag,
                      -roll * 0.55 * swing_lag),
            "Chest": (lean * 0.65, -roll * 0.85 * swing_lag,
                      -roll * 1.55 * swing_lag),
            "Head": (-lean * 0.9, roll * 0.45 * swing_lag,
                     head_yaw + roll * 0.75 * swing_lag),
            "Thigh.L": (thigh_l, 0, 2.5),
            "Shin.L": (shin_l, 0, 0),
            "Foot.L": (foot_l, 0, 0),
            "Thigh.R": (thigh_r, 0, -2.5),
            "Shin.R": (shin_r, 0, 0),
            "Foot.R": (foot_r, 0, 0),
            "UpperArm.L": (arm_l, -6 - arms_up * 0.35, 0),
            "Forearm.L": (-arm_bend - 18 * max(0.0, swing_lag)
                          - arms_up * 0.3, 0, 0),
            "UpperArm.R": (arm_r, 6 + arms_up * 0.35, 0),
            "Forearm.R": (-arm_bend - 18 * max(0.0, -swing_lag)
                          - arms_up * 0.3, 0, 0),
        }
        keys.append((frame, pose, (weight_shift, 0, bob_z)))
    return keys


def strafe_keys(direction, duration_frames=16, steps=16):
    """Sideways shuffle with lead and trail leg roles.

    The lead leg reaches, plants and pulls; the trail leg pushes and
    recovers. Torso leans into travel, chest counter rotates, and the
    weapon arms stay up instead of swinging like a walk cycle.
    """
    keys = []
    for i in range(steps + 1):
        t = (i % steps) / steps
        frame = 1 + round(duration_frames * i / steps)
        swing = math.sin(2 * math.pi * t)
        swing_lag = math.sin(2 * math.pi * (t - 0.05))
        lead_phase = t - 0.25
        trail_phase = t - 0.75
        _, shin_lead, foot_lead = _leg_gait(lead_phase, 20, 42)
        _, shin_trail, foot_trail = _leg_gait(trail_phase, 20, 42)
        shin_l = shin_lead if direction > 0 else shin_trail
        shin_r = shin_trail if direction > 0 else shin_lead
        foot_l = foot_lead if direction > 0 else foot_trail
        foot_r = foot_trail if direction > 0 else foot_lead
        pose = {
            "Hips": (4, direction * 7, direction * 4 * swing),
            "Spine": (3, direction * 5, -direction * 3 * swing_lag),
            "Chest": (6, direction * 8, -direction * 14),
            "Head": (-6, -direction * 6, direction * 12),
            "Thigh.L": (-8, -27 * swing * direction, 3),
            "Shin.L": (shin_l, 0, 0),
            "Foot.L": (foot_l * 0.55, -10 * swing * direction, 0),
            "Thigh.R": (-8, 27 * swing * direction, -3),
            "Shin.R": (shin_r, 0, 0),
            "Foot.R": (foot_r * 0.55, 10 * swing * direction, 0),
            "UpperArm.L": (-42 - 12 * swing_lag, -16, 0),
            "Forearm.L": (-58 - 10 * max(0.0, swing_lag), 0, 0),
            "UpperArm.R": (-42 + 12 * swing_lag, 16, 0),
            "Forearm.R": (-58 - 10 * max(0.0, -swing_lag), 0, 0),
        }
        bob_z = -0.035 * (0.55 + 0.45 * math.cos(4 * math.pi * t))
        keys.append((frame, pose,
                     (direction * 0.04 * swing, 0, bob_z)))
    return keys


def mesh_tris(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def bbox(objects):
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for obj in objects:
        if obj.type != "MESH":
            continue
        for vert in obj.data.vertices:
            world = obj.matrix_world @ vert.co
            lo = Vector(map(min, lo, world))
            hi = Vector(map(max, hi, world))
    return [round(v, 3) for v in lo], [round(v, 3) for v in hi]


def _with_descendants(objects):
    """Top level pieces plus every child, for selection and budgets.

    Vehicle wheel and fender child nodes must export with their body
    piece so Godot extraction by duplicate() keeps them.
    """
    out = []
    stack = list(objects)
    while stack:
        obj = stack.pop(0)
        if obj in out:
            continue
        out.append(obj)
        stack.extend(obj.children)
    return out


def _clean_node_name(name):
    # Blender forces unique object names, so the second vehicle wheel
    # becomes Wheel_FL.001 in Blender. The GLB contract wants the exact
    # name Wheel_FL inside every vehicle subtree, and glTF node names
    # may repeat across subtrees.
    return re.sub(r"^((?:Wheel|Fender)_(?:FL|FR|RL|RR))\.\d+$", r"\1",
                  name)


def _rename_glb_vehicle_nodes(filepath):
    with open(filepath, "rb") as fh:
        data = fh.read()
    json_len = struct.unpack("<I", data[12:16])[0]
    gltf = json.loads(data[20:20 + json_len])
    changed = False
    for node in gltf.get("nodes", []):
        cleaned = _clean_node_name(node.get("name", ""))
        if cleaned != node.get("name", ""):
            node["name"] = cleaned
            changed = True
    for mesh in gltf.get("meshes", []):
        cleaned = _clean_node_name(mesh.get("name", ""))
        if cleaned != mesh.get("name", ""):
            mesh["name"] = cleaned
            changed = True
    if not changed:
        return
    payload = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    payload += b" " * ((4 - len(payload) % 4) % 4)
    rest = data[20 + json_len:]
    total = 12 + 8 + len(payload) + len(rest)
    with open(filepath, "wb") as fh:
        fh.write(b"glTF" + struct.pack("<II", 2, total))
        fh.write(struct.pack("<I", len(payload)) + b"JSON" + payload)
        fh.write(rest)


def export_glb(key, objects, filepath, armature=None, clips=None,
               blend_name=None, forward_godot=None, child_yaw_rad=None):
    bpy.context.view_layer.update()
    all_objects = _with_descendants(objects)
    lo, hi = bbox(all_objects)
    entry = {
        "file": os.path.relpath(filepath, ROOT),
        "objects": [o.name for o in objects],
        "nodes": [_clean_node_name(o.name) for o in all_objects],
        "object_triangles": {o.name: mesh_tris(o) for o in all_objects
                             if o.type == "MESH"},
        "triangles": sum(mesh_tris(o) for o in all_objects
                         if o.type == "MESH"),
        "bbox_min": lo, "bbox_max": hi,
        "size_m": [round(hi[i] - lo[i], 3) for i in range(3)],
    }
    if armature:
        entry["bones"] = [b.name for b in armature.data.bones]
        entry["clips"] = clips or {}
        armature.data.pose_position = "POSE"
        for obj in all_objects:
            if obj.type == "MESH" and "skinning_stats" in obj:
                entry["skinning"] = json.loads(obj["skinning_stats"])
    if blend_name and not SKIP_BLEND:
        bpy.ops.wm.save_as_mainfile(
            filepath=os.path.join(BLEND_DIR, blend_name))
    bpy.ops.object.select_all(action="DESELECT")
    for obj in all_objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = armature or objects[0]
    bpy.ops.export_scene.gltf(
        filepath=filepath, export_format="GLB", export_yup=True,
        export_apply=False, export_animations=bool(armature),
        export_animation_mode="ACTIONS", export_skins=bool(armature),
        export_morph=False, export_cameras=False, export_lights=False,
        # Active vertex color only: tree Wind weights land in COLOR_0
        # instead of a fake white COLOR_0 plus COLOR_1.
        export_vertex_color="ACTIVE", export_all_vertex_colors=False,
        use_selection=True)
    _rename_glb_vehicle_nodes(filepath)
    entry["bytes"] = os.path.getsize(filepath)
    if forward_godot is not None:
        entry["forward_godot"] = forward_godot
        entry["child_yaw_rad"] = child_yaw_rad
    # Embedded texture inventory straight from the exported file.
    with open(filepath, "rb") as fh:
        data = fh.read()
    json_len = struct.unpack("<I", data[12:16])[0]
    gltf = json.loads(data[20:20 + json_len])
    images = []
    for image in gltf.get("images", []):
        view = gltf["bufferViews"][image["bufferView"]]
        info = dict(TEXTURE_INVENTORY.get(image.get("name", ""), {}))
        info.update({"name": image.get("name", ""),
                     "mime": image.get("mimeType", ""),
                     "embedded_bytes": view["byteLength"]})
        images.append(info)
        METRICS["textures"][image.get("name", "")] = info
    if images:
        entry["images"] = images
        entry["embedded_texture_bytes"] = sum(
            i["embedded_bytes"] for i in images)
    entry["materials"] = [m.get("name", "")
                          for m in gltf.get("materials", [])]
    METRICS["assets"][key] = entry
    print("ASSET", key, entry["triangles"], "tris", entry["bytes"], "bytes")
    return entry


# ------------------------------------------------------------------ Starboy

def build_starboy():
    clear_scene()
    skin = mat("Skin", (0.72, 0.45, 0.30), 0.62)
    hair = mat("Hair", (0.045, 0.055, 0.10), 0.5)
    hair_tip = mat("HairTip", (0.0, 0.55, 0.62), 0.45)
    hoodie = mat("Hoodie", (0.05, 0.22, 0.72), 0.8)
    hoodie_dark = mat("HoodieDark", (0.03, 0.13, 0.45), 0.85)
    star_yellow = mat("StarYellow", (1.0, 0.72, 0.05), 0.55)
    shorts = mat("Shorts", (0.85, 0.22, 0.16), 0.8)
    white = mat("White", (0.94, 0.94, 0.92), 0.6)
    shoe_red = mat("ShoeRed", (0.78, 0.08, 0.10), 0.55)
    dark = mat("Dark", (0.05, 0.05, 0.07), 0.5)
    glass_frame = mat("Glasses", (0.95, 0.45, 0.05), 0.35, metallic=0.25)
    lens = mat("Lens", (0.55, 0.85, 1.0), 0.12, alpha=0.30)
    cheek = mat("Cheek", (0.92, 0.45, 0.38), 0.7)
    teal = mat("JacketTeal", (0.02, 0.62, 0.66), 0.72)
    coral = mat("Coral", (0.96, 0.36, 0.22), 0.72)
    pack_red = mat("BackpackRed", (0.80, 0.14, 0.16), 0.78)
    pack_dark = mat("BackpackDark", (0.16, 0.17, 0.24), 0.85)
    scarf = mat("ScarfYellow", (1.0, 0.66, 0.06), 0.85)
    gadget = mat("GadgetCyan", (0.15, 0.85, 0.95), 0.25,
                 emission=(0.05, 0.75, 1.0), emission_strength=2.6)
    glove = mat("Glove", (0.10, 0.11, 0.16), 0.8)

    bones = [
        ("Hips", (0, 0, 0.72), (0, 0, 0.87), None),
        ("Spine", (0, 0, 0.87), (0, 0, 0.99), "Hips"),
        ("Chest", (0, 0, 0.99), (0, 0, 1.11), "Spine"),
        ("Head", (0, 0, 1.08), (0, 0, 1.36), "Chest"),
    ]
    bones += [
        ("Hair", (0, 0.03, 1.34), (0, 0.02, 1.62), "Head"),
        ("Scarf", (0.10, 0.16, 1.08), (0.14, 0.24, 0.86), "Chest"),
        ("ScarfTip", (0.14, 0.24, 0.86), (0.17, 0.28, 0.68), "Scarf"),
        ("Backpack", (0, 0.22, 1.05), (0, 0.34, 0.78), "Chest"),
    ]
    for side, s in (("L", 1), ("R", -1)):
        bones += [
            ("UpperArm." + side, (0.20*s, 0, 1.04), (0.34*s, 0.01, 0.82),
             "Chest"),
            ("Forearm." + side, (0.34*s, 0.01, 0.82), (0.40*s, 0.02, 0.62),
             "UpperArm." + side),
            ("Hand." + side, (0.40*s, 0.02, 0.62), (0.43*s, 0.02, 0.46),
             "Forearm." + side),
            ("Ear." + side, (0.19*s, 0.01, 1.20), (0.28*s, 0.01, 1.25),
             "Head"),
            ("Thigh." + side, (0.11*s, 0, 0.70), (0.13*s, 0, 0.40), "Hips"),
            ("Shin." + side, (0.13*s, 0, 0.40), (0.13*s, 0, 0.10),
             "Thigh." + side),
            ("Foot." + side, (0.13*s, 0, 0.10), (0.13*s, -0.16, 0.05),
             "Shin." + side),
        ]
    arm = build_armature("StarboyRig", bones)
    P = []

    # Torso: hoodie, hood, pocket, zipper, star emblem, drawstrings.
    P.append(box("HoodieBody", (0, 0, 0.94), (0.44, 0.29, 0.44), hoodie,
                 group="Chest", bevel=0.055))
    P.append(sphere("HoodieBelly", (0, -0.015, 0.84), (0.215, 0.145, 0.19),
                    hoodie, group="Spine"))
    P.append(sphere("Hood", (0, 0.145, 1.10), (0.19, 0.11, 0.17),
                    hoodie_dark, group="Chest"))
    P.append(torus("HoodRim", (0, 0.045, 1.13), 0.155, 0.035, hoodie_dark,
                   group="Chest", rot=(D(72), 0, 0)))
    P.append(box("Pocket", (0, -0.155, 0.80), (0.26, 0.045, 0.15),
                 hoodie_dark, group="Spine", bevel=0.02))
    P.append(box("Zipper", (0, -0.152, 1.02), (0.028, 0.02, 0.30), white,
                 group="Chest"))
    P.append(star_prism("ChestStar", (0, -0.158, 1.045), 0.105, 0.025,
                        star_yellow, group="Chest"))
    for s in (1, -1):
        P.append(segment("Drawstring", (0.055*s, -0.15, 1.10),
                         (0.075*s, -0.17, 0.96), 0.011, 0.011, white,
                         group="Chest", verts=6))
        P.append(sphere("StringTip", (0.075*s, -0.17, 0.95),
                        (0.018, 0.018, 0.018), star_yellow, group="Chest",
                        seg=8, rings=6))
    # Shorts and belt.
    P.append(box("ShortsPelvis", (0, 0, 0.705), (0.37, 0.26, 0.24), shorts,
                 group="Hips", bevel=0.045))
    P.append(box("Belt", (0, 0, 0.815), (0.39, 0.28, 0.055), dark,
                 group="Hips", bevel=0.015))
    P.append(star_prism("BeltStar", (0, -0.148, 0.815), 0.042, 0.02,
                        star_yellow, group="Hips"))

    for side, s in (("L", 1), ("R", -1)):
        shoulder = (0.20*s, 0, 1.04)
        elbow = (0.34*s, 0.01, 0.82)
        wrist = (0.40*s, 0.02, 0.62)
        P.append(sphere("ShoulderPad", shoulder, (0.105, 0.105, 0.105),
                        hoodie, group="UpperArm." + side))
        P.append(segment("Sleeve", shoulder, elbow, 0.088, 0.072, hoodie,
                         group="UpperArm." + side))
        P.append(segment("Cuff", (0.325*s, 0.009, 0.845), elbow, 0.078,
                         0.078, star_yellow, group="Forearm." + side))
        P.append(segment("ForearmSkin", elbow, wrist, 0.056, 0.048, skin,
                         group="Forearm." + side))
        P.append(sphere("Hand", (0.415*s, 0.02, 0.565), (0.058, 0.052, 0.075),
                        skin, group="Hand." + side))
        # Legs, shorts legs, socks, chunky shoes.
        hip = (0.11*s, 0, 0.70)
        knee = (0.13*s, 0, 0.40)
        ankle = (0.13*s, 0, 0.10)
        P.append(segment("ShortsLeg", (0.115*s, 0, 0.68), (0.125*s, 0, 0.50),
                         0.115, 0.105, shorts, group="Thigh." + side))
        P.append(segment("ThighSkin", (0.125*s, 0, 0.52), knee, 0.078, 0.066,
                         skin, group="Thigh." + side))
        P.append(segment("ShinSkin", knee, ankle, 0.064, 0.050, skin,
                         group="Shin." + side))
        P.append(segment("Sock", (0.13*s, 0, 0.19), (0.13*s, 0, 0.10), 0.058,
                         0.055, white, group="Shin." + side))
        P.append(box("ShoeSole", (0.13*s, -0.045, 0.028), (0.155, 0.31, 0.055),
                     white, group="Foot." + side, bevel=0.02))
        P.append(box("ShoeBody", (0.13*s, -0.03, 0.085), (0.145, 0.27, 0.085),
                     shoe_red, group="Foot." + side, bevel=0.03))
        P.append(sphere("ShoeToe", (0.13*s, -0.165, 0.07),
                        (0.073, 0.06, 0.05), white, group="Foot." + side))
        P.append(box("ShoeStrap", (0.13*s, -0.055, 0.132), (0.15, 0.07, 0.025),
                     star_yellow, group="Foot." + side))

    # Head, face, big round glasses.
    P.append(segment("Neck", (0, 0, 1.06), (0, 0, 1.16), 0.062, 0.058, skin,
                     group="Head"))
    P.append(sphere("HeadMesh", (0, -0.005, 1.215), (0.205, 0.19, 0.215),
                    skin, group="Head", seg=18, rings=12))
    for s in (1, -1):
        P.append(sphere("Ear", (0.205*s, 0.01, 1.20), (0.04, 0.05, 0.06),
                        skin, group="Ear." + ("L" if s > 0 else "R"),
                        seg=10, rings=8))
        P.append(sphere("Eye", (0.082*s, -0.182, 1.225), (0.026, 0.016, 0.038),
                        dark, group="Head", seg=10, rings=8))
        P.append(sphere("EyeShine", (0.074*s, -0.196, 1.24),
                        (0.008, 0.006, 0.011), white, group="Head",
                        seg=8, rings=6))
        P.append(box("Brow", (0.085*s, -0.185, 1.305), (0.085, 0.018, 0.02),
                     hair, rot=(0, 0, D(-10*s)), group="Head"))
        P.append(sphere("Cheek", (0.135*s, -0.165, 1.145),
                        (0.038, 0.014, 0.026), cheek, group="Head",
                        seg=10, rings=8))
        P.append(torus("GlassesRing", (0.092*s, -0.20, 1.23), 0.088, 0.0135,
                       glass_frame, group="Head"))
        P.append(cyl_y("Lens", (0.092*s, -0.198, 1.23), 0.080, 0.006, lens,
                       group="Head", verts=18))
        P.append(segment("GlassesTemple", (0.18*s, -0.20, 1.26),
                         (0.205*s, 0.03, 1.24), 0.010, 0.010, glass_frame,
                         group="Head", verts=6))
    P.append(segment("GlassesBridge", (-0.02, -0.205, 1.255),
                     (0.02, -0.205, 1.255), 0.011, 0.011, glass_frame,
                     group="Head", verts=6))
    P.append(sphere("Nose", (0, -0.195, 1.175), (0.028, 0.03, 0.032), skin,
                    group="Head", seg=10, rings=8))
    P.append(box("Mouth", (0.012, -0.188, 1.105), (0.075, 0.014, 0.016),
                 mat("Mouth", (0.35, 0.10, 0.10), 0.6), rot=(0, 0, D(-7)),
                 group="Head"))
    # Tall original spiky hair: cap plus swept spikes with teal tips.
    P.append(sphere("HairCap", (0, 0.045, 1.315), (0.222, 0.205, 0.20), hair,
                    group="Head", seg=18, rings=12))
    spikes = [
        ((0.0, 0.02, 1.44), (-0.03, -0.06, 1.74), 0.105),
        ((-0.10, 0.03, 1.42), (-0.24, -0.03, 1.68), 0.095),
        ((0.10, 0.03, 1.42), (0.26, -0.02, 1.66), 0.095),
        ((-0.16, 0.06, 1.34), (-0.34, 0.05, 1.52), 0.085),
        ((0.16, 0.06, 1.34), (0.35, 0.06, 1.50), 0.085),
        ((0.0, -0.10, 1.40), (0.05, -0.24, 1.60), 0.080),
        ((-0.07, 0.12, 1.42), (-0.13, 0.22, 1.66), 0.085),
        ((0.08, 0.12, 1.42), (0.15, 0.23, 1.63), 0.085),
        ((-0.19, -0.02, 1.28), (-0.30, -0.10, 1.40), 0.070),
        ((0.19, -0.02, 1.28), (0.31, -0.09, 1.38), 0.070),
    ]
    for i, (base, tip, radius) in enumerate(spikes):
        P.append(spike("HairSpike", base, tip, radius, hair, group="Hair",
                       verts=7))
        if i < 5:
            mid = tuple(base[k] + (tip[k] - base[k]) * 0.68 for k in range(3))
            P.append(spike("HairTip", mid, tip, radius * 0.38, hair_tip,
                           group="Hair", verts=7))

    # 0.2.0 outfit layer: open jacket panels, scarf, gadget backpack,
    # pads, gloves, and chunkier shoe detail for a clearer silhouette.
    for s in (1, -1):
        P.append(box("JacketPanel", (0.175*s, -0.135, 0.96),
                     (0.13, 0.07, 0.40), teal, rot=(0, D(14*s), D(4*s)),
                     group="Chest", bevel=0.025))
        P.append(box("JacketStripe", (0.205*s, -0.165, 0.96),
                     (0.035, 0.03, 0.36), scarf, rot=(0, D(14*s), D(4*s)),
                     group="Chest"))
        P.append(sphere("ShoulderCap", (0.215*s, 0, 1.075),
                        (0.115, 0.115, 0.085), coral,
                        group="UpperArm." + ("L" if s > 0 else "R")))
        P.append(sphere("ElbowPad", (0.355*s, 0.045, 0.82),
                        (0.075, 0.075, 0.075), pack_dark,
                        group="Forearm." + ("L" if s > 0 else "R"),
                        seg=10, rings=8))
        P.append(box("GloveBack", (0.415*s, 0.005, 0.585),
                     (0.105, 0.10, 0.09), glove,
                     group="Hand." + ("L" if s > 0 else "R"), bevel=0.025))
        for f in range(3):
            P.append(segment("Finger", (0.415*s + (f-1)*0.034, -0.01, 0.535),
                             (0.415*s + (f-1)*0.036, -0.035, 0.465),
                             0.016, 0.013, skin,
                             group="Hand." + ("L" if s > 0 else "R"),
                             verts=6))
        P.append(sphere("KneePad", (0.13*s, -0.075, 0.40),
                        (0.085, 0.05, 0.095), teal,
                        group="Shin." + ("L" if s > 0 else "R"),
                        seg=12, rings=9))
        P.append(box("KneePadStar", (0.13*s, -0.125, 0.40),
                     (0.055, 0.02, 0.055), scarf,
                     group="Shin." + ("L" if s > 0 else "R")))
        P.append(box("ShoeSideStripe", (0.205*s, -0.03, 0.085),
                     (0.02, 0.20, 0.045), teal,
                     group="Foot." + ("L" if s > 0 else "R")))
        for i in range(3):
            P.append(box("ShoeLace", (0.13*s, -0.115 + i*0.055, 0.135),
                         (0.10, 0.028, 0.018), white,
                         group="Foot." + ("L" if s > 0 else "R")))
            P.append(box("SoleTread", (0.13*s, -0.14 + i*0.10, 0.012),
                         (0.16, 0.055, 0.028), coral,
                         group="Foot." + ("L" if s > 0 else "R")))
        # Backpack straps over the shoulders.
        P.append(segment("PackStrap", (0.14*s, 0.20, 1.08),
                         (0.15*s, -0.14, 0.88), 0.038, 0.038, pack_dark,
                         group="Chest", verts=8))
        P.append(box("StrapBuckle", (0.15*s, -0.155, 0.92),
                     (0.07, 0.03, 0.06), gadget, group="Chest"))
    # Wrist gadget on the left forearm.
    P.append(box("WristGadget", (0.395, -0.045, 0.70), (0.11, 0.05, 0.13),
                 pack_dark, group="Forearm.L", bevel=0.02))
    P.append(box("WristScreen", (0.395, -0.075, 0.70), (0.085, 0.015, 0.10),
                 gadget, group="Forearm.L"))
    # Scarf ring and flowing tail.
    P.append(torus("ScarfRing", (0, 0.01, 1.115), 0.145, 0.048, scarf,
                   group="Chest", rot=(D(84), 0, 0)))
    P.append(box("ScarfTail", (0.13, 0.20, 0.94), (0.13, 0.045, 0.42),
                 scarf, rot=(D(18), 0, D(-9)), group="Scarf", bevel=0.02))
    P.append(box("ScarfTailStripe", (0.155, 0.245, 0.78), (0.135, 0.05, 0.07),
                 coral, rot=(D(18), 0, D(-9)), group="ScarfTip"))
    # Gadget backpack: body, flap, glowing core, pockets, antenna, bedroll.
    P.append(box("Backpack", (0, 0.265, 0.94), (0.40, 0.20, 0.50), pack_red,
                 group="Backpack", bevel=0.07))
    P.append(box("BackpackFlap", (0, 0.285, 1.13), (0.42, 0.22, 0.16),
                 coral, group="Backpack", bevel=0.05))
    P.append(star_prism("BackpackStar", (0, 0.375, 0.96), 0.115, 0.03,
                        scarf, group="Backpack"))
    P.append(sphere("BackpackCore", (0, 0.39, 0.96), (0.045, 0.03, 0.045),
                    gadget, group="Backpack", seg=10, rings=8))
    for s in (1, -1):
        P.append(box("BackpackPocket", (0.225*s, 0.26, 0.86),
                     (0.09, 0.16, 0.24), pack_dark, group="Backpack",
                     bevel=0.03))
        P.append(cyl_y("BackpackCell", (0.225*s, 0.35, 0.86), 0.032, 0.05,
                       gadget, group="Backpack", verts=10))
    P.append(segment("Bedroll", (-0.17, 0.27, 1.26), (0.17, 0.27, 1.26),
                     0.075, 0.075, teal, group="Backpack", verts=12))
    P.append(segment("Antenna", (0.16, 0.30, 1.16), (0.30, 0.36, 1.58),
                     0.012, 0.008, pack_dark, group="Backpack", verts=6))
    P.append(sphere("AntennaTip", (0.30, 0.36, 1.60), (0.032, 0.032, 0.032),
                    gadget, group="Backpack", seg=10, rings=8))
    # Extra hair spikes front and back so the silhouette reads from behind.
    for base, tip, radius in (
            ((-0.13, -0.10, 1.36), (-0.26, -0.22, 1.56), 0.075),
            ((0.13, -0.10, 1.36), (0.27, -0.21, 1.54), 0.075),
            ((0.0, 0.16, 1.34), (-0.04, 0.34, 1.56), 0.085),
            ((-0.15, 0.13, 1.30), (-0.30, 0.28, 1.46), 0.075),
            ((0.15, 0.13, 1.30), (0.31, 0.27, 1.44), 0.075)):
        P.append(spike("HairSpikeExtra", base, tip, radius, hair,
                       group="Hair", verts=7))
    # Earpiece gadget on the right ear.
    P.append(sphere("Earpiece", (-0.225, 0.01, 1.21), (0.035, 0.045, 0.05),
                    pack_dark, group="Head", seg=10, rings=8))
    P.append(sphere("EarpieceLight", (-0.255, -0.01, 1.23),
                    (0.016, 0.016, 0.016), gadget, group="Head",
                    seg=8, rings=6))

    body = join_parts(P, "Starboy")
    smooth_skin(body, arm, blend_scale=0.62, min_radius=0.05,
                max_radius=0.21)
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    body.parent = arm

    def pose(**kw):
        return kw
    idle = [(1, pose(Chest=(2, 0, 0), Head=(0, 0, 2),
                     **{"UpperArm.L": (-4, 0, 0), "UpperArm.R": (4, 0, 0),
                        "Forearm.L": (-10, 0, 0), "Forearm.R": (-10, 0, 0)}),
             (0, 0, 0)),
            (13, pose(Chest=(4, 0, 0), Head=(-2, 0, -2),
                      **{"UpperArm.L": (4, 0, 0), "UpperArm.R": (-4, 0, 0),
                         "Forearm.L": (-14, 0, 0), "Forearm.R": (-7, 0, 0)}),
             (0, 0, -0.018)),
            (25, pose(Chest=(2, 0, 0), Head=(0, 0, 2),
                      **{"UpperArm.L": (-4, 0, 0), "UpperArm.R": (4, 0, 0),
                         "Forearm.L": (-10, 0, 0), "Forearm.R": (-10, 0, 0)}),
             (0, 0, 0))]
    walk_keys = gait_keys(24, thigh_amp=30, shin_bend=38, arm_amp=24,
                          arm_bend=22, lean=4, bob=0.022, roll=3.2)
    run_keys = gait_keys(20, thigh_amp=56, shin_bend=82, arm_amp=50,
                         arm_bend=66, lean=13, bob=0.055, roll=4.5)
    backpedal = gait_keys(20, thigh_amp=34, shin_bend=52, arm_amp=34,
                          arm_bend=48, lean=-5, bob=0.035, roll=3.5,
                          reverse=True)
    hurt_keys = [(1, pose(Chest=(2, 0, 0)), (0, 0, 0)),
                 (4, pose(Hips=(-10, 0, 8), Spine=(-8, 0, 5),
                          Chest=(-14, 0, 10), Head=(-26, 0, -12),
                          **{"UpperArm.L": (-96, -34, 0),
                             "Forearm.L": (-40, 0, 0),
                             "UpperArm.R": (-70, 38, 0),
                             "Forearm.R": (-58, 0, 0),
                             "Thigh.L": (-24, 0, 4), "Shin.L": (34, 0, 0),
                             "Thigh.R": (26, 0, -5), "Shin.R": (20, 0, 0)}),
                  (-0.04, 0.14, 0.05)),
                 (9, pose(Hips=(12, 0, -6), Chest=(18, 0, -8),
                          Head=(16, 0, 8),
                          **{"UpperArm.L": (34, -18, 0),
                             "Forearm.L": (-30, 0, 0),
                             "UpperArm.R": (26, 20, 0),
                             "Forearm.R": (-36, 0, 0),
                             "Thigh.L": (-38, 0, 0), "Shin.L": (52, 0, 0),
                             "Thigh.R": (-30, 0, 0), "Shin.R": (44, 0, 0)}),
                  (0.02, 0.10, -0.09)),
                 (14, pose(Chest=(-5, 0, 4), Head=(-12, 0, -5),
                           **{"UpperArm.L": (-42, -20, 0),
                              "UpperArm.R": (-34, 22, 0),
                              "Forearm.L": (-44, 0, 0),
                              "Forearm.R": (-40, 0, 0)}),
                  (0, 0.06, -0.02)),
                 (19, pose(Chest=(2, 0, 0)), (0, 0.03, 0))]
    jump = [(1, pose(), (0, 0, 0)),
            (7, pose(Hips=(16, 0, 0), Chest=(20, 0, 0), Head=(-14, 0, 0),
                     **{"Thigh.L": (-52, 0, 0), "Thigh.R": (-52, 0, 0),
                        "Shin.L": (82, 0, 0), "Shin.R": (82, 0, 0),
                        "UpperArm.L": (38, 0, 0), "UpperArm.R": (38, 0, 0)}),
             (0, 0, -0.20)),
            (13, pose(Hips=(-4, 0, 0), Chest=(-6, 0, 0), Head=(4, 0, 0),
                      **{"Thigh.L": (18, 0, 0), "Thigh.R": (24, 0, 0),
                         "Shin.L": (22, 0, 0), "Shin.R": (30, 0, 0),
                         "Foot.L": (34, 0, 0), "Foot.R": (34, 0, 0),
                         "UpperArm.L": (-158, 0, 0),
                         "UpperArm.R": (-166, 0, 0),
                         "Forearm.L": (-12, 0, 0), "Forearm.R": (-8, 0, 0)}),
             (0, -0.05, 0.34)),
            (19, pose(Chest=(8, 0, 0), Head=(-6, 0, 0),
                      **{"Thigh.L": (-64, 0, 0), "Thigh.R": (-48, 0, 0),
                         "Shin.L": (88, 0, 0), "Shin.R": (96, 0, 0),
                         "UpperArm.L": (-72, -18, 0),
                         "UpperArm.R": (-58, 18, 0),
                         "Forearm.L": (-24, 0, 0), "Forearm.R": (-30, 0, 0)}),
             (0, -0.08, 0.30)),
            (25, pose(Hips=(14, 0, 0), Chest=(18, 0, 0), Head=(-12, 0, 0),
                      **{"Thigh.L": (-48, 0, 0), "Thigh.R": (-48, 0, 0),
                         "Shin.L": (76, 0, 0), "Shin.R": (76, 0, 0),
                         "UpperArm.L": (-38, 0, 0),
                         "UpperArm.R": (-38, 0, 0)}),
             (0, 0, -0.17)),
            (31, pose(), (0, 0, 0))]
    dash = [(1, pose(Chest=(6, 0, 0), **{"Thigh.L": (-24, 0, 0),
                     "Thigh.R": (18, 0, 0)}), (0, 0, -0.03)),
            (5, pose(Hips=(24, 0, 0), Spine=(10, 0, 0), Chest=(16, 0, -8),
                     Head=(-30, 0, 0),
                     **{"Thigh.L": (-78, 0, 0), "Shin.L": (64, 0, 0),
                        "Thigh.R": (56, 0, 0), "Shin.R": (18, 0, 0),
                        "Foot.R": (38, 0, 0),
                        "UpperArm.L": (64, -14, 0),
                        "UpperArm.R": (70, 14, 0),
                        "Forearm.L": (-16, 0, 0), "Forearm.R": (-10, 0, 0)}),
             (0, -0.22, -0.07)),
            (11, pose(Hips=(24, 0, 0), Spine=(10, 0, 0), Chest=(16, 0, 8),
                      Head=(-30, 0, 0),
                      **{"Thigh.L": (52, 0, 0), "Shin.L": (24, 0, 0),
                         "Thigh.R": (-72, 0, 0), "Shin.R": (70, 0, 0),
                         "UpperArm.L": (70, -14, 0),
                         "UpperArm.R": (64, 14, 0),
                         "Forearm.L": (-10, 0, 0), "Forearm.R": (-16, 0, 0)}),
             (0, -0.30, -0.05)),
            (17, pose(Chest=(6, 0, 0), **{"Thigh.L": (-18, 0, 0),
                      "Thigh.R": (14, 0, 0)}), (0, -0.32, -0.02))]
    aim_pose = pose(Hips=(0, 0, -14), Spine=(2, 0, -6), Chest=(4, 0, -12),
                    Head=(0, 0, 16),
                    **{"Thigh.L": (-16, 0, 5), "Shin.L": (14, 0, 0),
                       "Thigh.R": (20, 0, -6), "Shin.R": (10, 0, 0),
                       "UpperArm.R": (-88, 0, 12), "Forearm.R": (-4, 0, 0),
                       "UpperArm.L": (-74, 0, -20), "Forearm.L": (-22, 0, 0)})
    aim = [(1, aim_pose, (0, 0, -0.035)),
           (13, pose(Hips=(0, 0, -14), Spine=(3, 0, -6), Chest=(5, 0, -12),
                     Head=(-2, 0, 16),
                     **{"Thigh.L": (-16, 0, 5), "Shin.L": (14, 0, 0),
                        "Thigh.R": (20, 0, -6), "Shin.R": (10, 0, 0),
                        "UpperArm.R": (-90, 0, 12), "Forearm.R": (-4, 0, 0),
                        "UpperArm.L": (-76, 0, -20),
                        "Forearm.L": (-22, 0, 0)}), (0, 0, -0.045)),
           (25, aim_pose, (0, 0, -0.035))]
    recoil = pose(Hips=(-4, 0, -14), Spine=(-3, 0, -6), Chest=(-5, 0, -12),
                  Head=(-9, 0, 16),
                  **{"Thigh.L": (-18, 0, 5), "Shin.L": (16, 0, 0),
                     "Thigh.R": (24, 0, -6), "Shin.R": (12, 0, 0),
                     "UpperArm.R": (-74, 0, 12), "Forearm.R": (-18, 0, 0),
                     "UpperArm.L": (-62, 0, -20), "Forearm.L": (-34, 0, 0)})
    shoot = [(1, aim_pose, (0, 0, -0.035)),
             (3, recoil, (0, 0.055, -0.02)),
             (7, aim_pose, (0, 0, -0.035)),
             (9, recoil, (0, 0.055, -0.02)),
             (13, aim_pose, (0, 0, -0.035))]
    reload_keys = [
        (1, aim_pose, (0, 0, -0.035)),
        (6, pose(Hips=(2, 0, -10), Chest=(10, 0, -4), Head=(18, 0, 10),
                 **{"UpperArm.R": (-52, 0, 16), "Forearm.R": (-64, 0, 0),
                    "UpperArm.L": (-38, 0, -34), "Forearm.L": (-92, 0, 0),
                    "Thigh.L": (-16, 0, 5), "Shin.L": (16, 0, 0),
                    "Thigh.R": (20, 0, -6), "Shin.R": (12, 0, 0)}),
         (0, 0.02, -0.06)),
        (12, pose(Hips=(0, 0, -12), Chest=(6, 0, -8), Head=(14, 0, 14),
                  **{"UpperArm.R": (-70, 0, 14), "Forearm.R": (-30, 0, 0),
                     "UpperArm.L": (-58, 0, -26), "Forearm.L": (-70, 0, 0),
                     "Thigh.L": (-16, 0, 5), "Shin.L": (14, 0, 0),
                     "Thigh.R": (20, 0, -6), "Shin.R": (10, 0, 0)}),
         (0, 0, -0.05)),
        (18, pose(Hips=(-3, 0, -14), Chest=(-2, 0, -12), Head=(6, 0, 16),
                  **{"UpperArm.R": (-84, 0, 12), "Forearm.R": (-12, 0, 0),
                     "UpperArm.L": (-80, 0, -18), "Forearm.L": (-34, 0, 0),
                     "Thigh.L": (-16, 0, 5), "Shin.L": (14, 0, 0),
                     "Thigh.R": (20, 0, -6), "Shin.R": (10, 0, 0)}),
         (0, -0.02, -0.04)),
        (25, aim_pose, (0, 0, -0.035))]
    equip_keys = [
        (1, pose(Chest=(4, 0, 18), Head=(0, 0, -18),
                 **{"UpperArm.R": (58, 0, 42), "Forearm.R": (-118, 0, 0),
                    "UpperArm.L": (-18, 0, -24), "Forearm.L": (-36, 0, 0)}),
         (0, 0, -0.02)),
        (7, pose(Hips=(6, 0, 10), Chest=(12, 0, 24), Head=(-8, 0, -24),
                 **{"UpperArm.R": (-118, 0, 58), "Forearm.R": (-128, 0, 0),
                    "UpperArm.L": (-44, 0, -30), "Forearm.L": (-54, 0, 0),
                    "Thigh.L": (-22, 0, 4), "Shin.L": (28, 0, 0),
                    "Thigh.R": (14, 0, -4), "Shin.R": (16, 0, 0)}),
         (0, 0.04, -0.08)),
        (13, pose(Hips=(0, 0, -8), Chest=(6, 0, -6), Head=(4, 0, 10),
                  **{"UpperArm.R": (-96, 0, 20), "Forearm.R": (-42, 0, 0),
                     "UpperArm.L": (-72, 0, -22), "Forearm.L": (-40, 0, 0)}),
         (0, 0, -0.05)),
        (19, aim_pose, (0, 0, -0.035))]
    landing_keys = [
        (1, pose(Hips=(-4, 0, 0), Chest=(-6, 0, 0), Head=(6, 0, 0),
                 **{"Thigh.L": (-38, 0, 4), "Shin.L": (58, 0, 0),
                    "Thigh.R": (-30, 0, -4), "Shin.R": (66, 0, 0),
                    "Foot.L": (28, 0, 0), "Foot.R": (28, 0, 0),
                    "UpperArm.L": (-72, -24, 0), "UpperArm.R": (-72, 24, 0)}),
         (0, 0, 0.16)),
        (6, pose(Hips=(24, 0, 0), Spine=(12, 0, 0), Chest=(20, 0, 0),
                 Head=(-16, 0, 0),
                 **{"Thigh.L": (-78, 0, 7), "Shin.L": (104, 0, 0),
                    "Thigh.R": (-70, 0, -7), "Shin.R": (112, 0, 0),
                    "Foot.L": (-18, 0, 0), "Foot.R": (-18, 0, 0),
                    "UpperArm.L": (44, -30, 0), "Forearm.L": (-24, 0, 0),
                    "UpperArm.R": (44, 30, 0), "Forearm.R": (-24, 0, 0)}),
         (0, -0.06, -0.30)),
        (12, pose(Hips=(14, 0, 0), Chest=(12, 0, 0), Head=(-8, 0, 0),
                  **{"Thigh.L": (-48, 0, 5), "Shin.L": (64, 0, 0),
                     "Thigh.R": (-42, 0, -5), "Shin.R": (70, 0, 0),
                     "UpperArm.L": (-24, -18, 0), "UpperArm.R": (-24, 18, 0)}),
         (0, -0.03, -0.16)),
        (19, pose(Chest=(2, 0, 0)), (0, 0, 0))]

    def turn_keys(direction):
        keys = []
        for frame, yaw, step in ((1, 0, 0), (6, 14, 1), (11, 30, -1),
                                 (16, 44, 1), (21, 54, 0)):
            keys.append((frame, pose(
                Hips=(6, direction * 5, direction * yaw),
                Spine=(3, 0, direction * yaw * 0.35),
                Chest=(5, 0, direction * yaw * 0.55),
                Head=(-4, 0, direction * 16),
                **{"Thigh.L": (-34 * step, 0, direction * 8),
                   "Shin.L": (42 if step > 0 else 14, 0, 0),
                   "Thigh.R": (30 * step, 0, direction * 8),
                   "Shin.R": (14 if step > 0 else 46, 0, 0),
                   "UpperArm.L": (-42, -18, direction * 10),
                   "Forearm.L": (-48, 0, 0),
                   "UpperArm.R": (-30, 18, direction * 10),
                   "Forearm.R": (-58, 0, 0)}),
                (direction * 0.03 * step, 0, -0.05 + 0.03 * abs(step))))
        return keys

    death_keys = [
        (1, pose(Chest=(2, 0, 0)), (0, 0, 0)),
        (7, pose(Hips=(-16, 8, 14), Spine=(-12, 0, 8), Chest=(-22, 0, 18),
                 Head=(-34, 0, -16),
                 **{"UpperArm.L": (-128, -52, 0), "Forearm.L": (-30, 0, 0),
                    "UpperArm.R": (-96, 58, 0), "Forearm.R": (-44, 0, 0),
                    "Thigh.L": (-30, 0, 8), "Shin.L": (38, 0, 0),
                    "Thigh.R": (28, 0, -8), "Shin.R": (24, 0, 0)}),
         (-0.06, 0.20, 0.04)),
        (15, pose(Hips=(-42, 18, 30), Spine=(-18, 0, 14),
                  Chest=(-28, 0, 26), Head=(-42, 0, -22),
                  **{"UpperArm.L": (-150, -70, 0), "Forearm.L": (-18, 0, 0),
                     "UpperArm.R": (-62, 76, 0), "Forearm.R": (-30, 0, 0),
                     "Thigh.L": (-18, 0, 16), "Shin.L": (52, 0, 0),
                     "Thigh.R": (36, 0, -18), "Shin.R": (44, 0, 0)}),
         (-0.12, 0.34, -0.34)),
        (25, pose(Hips=(-72, 24, 38), Spine=(-14, 0, 16),
                  Chest=(-20, 0, 30), Head=(-48, 0, -26),
                  **{"UpperArm.L": (-162, -82, 0), "Forearm.L": (-10, 0, 0),
                     "UpperArm.R": (-38, 88, 0), "Forearm.R": (-16, 0, 0),
                     "Thigh.L": (-10, 0, 22), "Shin.L": (34, 0, 0),
                     "Thigh.R": (24, 0, -26), "Shin.R": (58, 0, 0)}),
         (-0.16, 0.42, -0.56)),
        (37, pose(Hips=(-76, 24, 40), Spine=(-12, 0, 16),
                  Chest=(-18, 0, 30), Head=(-50, 0, -28),
                  **{"UpperArm.L": (-164, -84, 0), "Forearm.L": (-8, 0, 0),
                     "UpperArm.R": (-34, 90, 0), "Forearm.R": (-12, 0, 0),
                     "Thigh.L": (-8, 0, 24), "Shin.L": (30, 0, 0),
                     "Thigh.R": (22, 0, -28), "Shin.R": (54, 0, 0)}),
         (-0.16, 0.44, -0.58))]
    hero_clips = {"Idle": idle, "Walk": walk_keys, "Run": run_keys,
                            "StrafeLeft": strafe_keys(1),
                            "StrafeRight": strafe_keys(-1),
                            "Backpedal": backpedal, "Jump": jump,
                            "Dash": dash, "Aim": aim, "Shoot": shoot,
                            "Hurt": hurt_keys, "Reload": reload_keys,
                            "Equip": equip_keys, "Landing": landing_keys,
                            "TurnLeft": turn_keys(1),
                            "TurnRight": turn_keys(-1),
                            "Death": death_keys}
    with_secondary(hero_clips, {
        "Scarf": ("Chest", -1.35, -1.7, 5.0, 0.32, 8.0, 0.0),
        "ScarfTip": ("Scarf", -1.15, -1.25, 6.0, 0.38, 6.0, 0.0),
        "Backpack": ("Chest", -0.55, -0.8, 1.4, 0.30, 0.0, 0.0),
        "Hair": ("Head", -0.65, -0.85, 3.0, 0.42, 0.0, 0.0),
        "Ear.L": ("Head", -0.5, -1.0, 2.0, 0.5, 0.0, 0.0),
        "Ear.R": ("Head", -0.5, -1.0, 2.0, 0.5, 0.0, 0.0),
        "Hand.L": ("Forearm.L", -0.32, -0.4, 1.6, 0.45, 0.0, 0.0),
        "Hand.R": ("Forearm.R", -0.32, -0.4, 1.6, 0.45, 0.0, 0.0),
    }, [b.name for b in arm.data.bones])
    clips = add_clips(arm, hero_clips)
    arm.animation_data.action = bpy.data.actions["Idle"]
    bpy.context.scene.frame_set(1)
    export_glb("starboy", [arm, body], os.path.join(MODELS, "starboy.glb"),
               armature=arm, clips=clips, blend_name="starboy.blend",
               forward_godot="+Z", child_yaw_rad=math.pi)


# ------------------------------------------------------------- Giant monster

def build_monster():
    """Original kaiju with a T rex body plan, not a robot and not Godzilla.

    Forward is -Y in Blender, which is +Z in Godot. That matches the
    monster steering code, which yaws with atan2(x, z) and places weak
    points at positive Z. Do not flip this model. Native height is about
    11.4 m including dorsal plates; the game scales it to 27 m. Weak
    point centers are documented in docs/ASSETS.md from the exported
    mesh so runtime markers can sit on the glowing geometry.
    """
    clear_scene()
    skin = monster_skin_textures("monster_skin", (0.24, 0.30, 0.24),
                                 (0.08, 0.11, 0.09), (0.42, 0.46, 0.36),
                                 seed=211)
    skin_dark = monster_skin_textures("monster_skin_dark",
                                      (0.15, 0.19, 0.16),
                                      (0.06, 0.08, 0.07),
                                      (0.38, 0.42, 0.34), seed=223)
    belly_tex = belly_textures()
    hide = tex_mat("MonsterHide", skin["albedo"], roughness=0.82,
                   normal=skin["normal"], rough_image=skin["rough"])
    hide_dark = tex_mat("MonsterHideDark", skin_dark["albedo"],
                        roughness=0.86, normal=skin_dark["normal"],
                        rough_image=skin_dark["rough"])
    belly = tex_mat("MonsterBelly", belly_tex["albedo"], roughness=0.88,
                    normal=belly_tex["normal"],
                    rough_image=belly_tex["rough"])
    bone_mat = mat("MonsterBone", (0.80, 0.74, 0.58), 0.72)
    thorn_mat = mat("MonsterThorn", (0.16, 0.17, 0.15), 0.62)
    core = mat("ChestCore", (0.95, 0.42, 0.05), 0.28,
               emission=(0.95, 0.34, 0.02), emission_strength=1.6)
    weak = mat("WeakPoint", (0.95, 0.46, 0.06), 0.3,
               emission=(0.95, 0.36, 0.03), emission_strength=1.5)
    eye = mat("MonsterEye", (1.0, 0.62, 0.08), 0.25,
              emission=(1.0, 0.45, 0.03), emission_strength=2.6)
    mouth_mat = mat("MonsterMouth", (0.30, 0.05, 0.07), 0.85)
    tongue_mat = mat("MonsterTongue", (0.55, 0.16, 0.18), 0.55)
    scar = mat("MonsterScar", (0.66, 0.55, 0.44), 0.9)
    dorsal_ember = mat("DorsalEmber", (0.92, 0.38, 0.05), 0.35,
                       emission=(0.92, 0.30, 0.02), emission_strength=1.5)

    bones = [
        ("Hips", (0, 0.15, 5.05), (0, -0.20, 6.15), None),
        ("Spine", (0, -0.20, 6.15), (0, -0.55, 7.15), "Hips"),
        ("Chest", (0, -0.55, 7.15), (0, -1.05, 8.25), "Spine"),
        ("Neck", (0, -1.05, 8.25), (0, -1.65, 9.00), "Chest"),
        ("Head", (0, -1.65, 9.00), (0, -3.95, 9.30), "Neck"),
        ("Jaw", (0, -1.45, 8.72), (0, -3.85, 8.55), "Head"),
        ("Tail", (0, 0.85, 5.15), (0, 3.00, 4.45), "Hips"),
        ("TailMid", (0, 3.00, 4.45), (0, 5.40, 3.50), "Tail"),
        ("TailMid2", (0, 5.40, 3.50), (0, 7.80, 2.55), "TailMid"),
        ("TailTip", (0, 7.80, 2.55), (0, 10.30, 1.85), "TailMid2"),
    ]
    for side, s in (("L", 1), ("R", -1)):
        bones += [
            ("UpperArm." + side, (1.95*s, -0.85, 7.95),
             (2.60*s, -0.35, 6.05), "Chest"),
            ("Forearm." + side, (2.60*s, -0.35, 6.05),
             (2.45*s, -1.30, 4.75), "UpperArm." + side),
            ("Hand." + side, (2.45*s, -1.30, 4.75),
             (2.40*s, -2.15, 4.05), "Forearm." + side),
            ("Thigh." + side, (1.15*s, 0.05, 5.00), (1.42*s, -0.38, 2.85),
             "Hips"),
            ("Shin." + side, (1.42*s, -0.38, 2.85), (1.50*s, 0.38, 1.18),
             "Thigh." + side),
            ("Foot." + side, (1.50*s, 0.38, 1.18), (1.50*s, -0.85, 0.34),
             "Shin." + side),
            ("Toe." + side, (1.50*s, -0.85, 0.30), (1.50*s, -1.80, 0.16),
             "Foot." + side),
            ("Ear." + side, (0.80*s, -1.35, 9.30), (1.50*s, -0.75, 9.80),
             "Head"),
        ]
    arm = build_armature("GiantMonsterRig", bones)
    P = []
    seed = [300]

    def hide_sphere(name, loc, scale, material, group, seg=22, rings=16,
                    rough=0.012):
        seed[0] += 1
        obj = sphere(name, loc, scale, material, group=group, seg=seg,
                     rings=rings)
        if rough:
            roughen(obj, rough, seed[0])
        P.append(obj)
        return obj

    def loft(name, rings, material, group, sides=18, flat=1.0):
        """Continuous tapered loft through elliptical profile rings.

        rings are (center, radius_x, radius_2, axis). Axis "z" is a
        torso section across X and Y, axis "y" is a skull section
        across X and Z. A flat exponent below 1 squares the section
        off, which keeps the skull angular instead of balloon round.
        Sections for neighbouring bones overlap so smooth skinning
        blends one continuous animal instead of stacked spheres.
        """
        verts = []
        for center, rx, r2, axis in rings:
            cx, cy, cz = center
            for i in range(sides):
                a = 2 * math.pi * i / sides
                c, sn = math.cos(a), math.sin(a)
                if flat != 1.0:
                    c = math.copysign(abs(c) ** flat, c)
                    sn = math.copysign(abs(sn) ** flat, sn)
                if axis == "z":
                    verts.append((cx + rx * c, cy + r2 * sn,
                                  cz - sn * r2 * 0.26))
                else:
                    verts.append((cx + rx * c, cy, cz + r2 * sn))
        faces = []
        for r in range(len(rings) - 1):
            for i in range(sides):
                j = (i + 1) % sides
                faces.append((r * sides + i, r * sides + j,
                              (r + 1) * sides + j, (r + 1) * sides + i))
        # End caps as fans around each ring center.
        first_center = len(verts)
        verts.append(rings[0][0])
        last_center = len(verts)
        verts.append(rings[-1][0])
        last = (len(rings) - 1) * sides
        for i in range(sides):
            j = (i + 1) % sides
            faces.append((first_center, j, i))
            faces.append((last_center, last + i, last + j))
        obj = custom_mesh(name, verts, faces, material, group=group,
                          smooth=True)
        P.append(obj)
        return obj

    def dorsal_plate(y, z, height, length, thickness, group, x=0.0):
        """Jagged leaf shaped dorsal plate in the YZ plane."""
        profile = [(-0.50, 0.0), (-0.30, 0.42), (-0.10, 0.78),
                   (0.02, 1.0), (0.18, 0.70), (0.34, 0.86),
                   (0.50, 0.22), (0.44, 0.0)]
        verts = []
        for side_x in (-0.5, 0.5):
            for dy, dz in profile:
                taper = 1.0 - dz * 0.55
                verts.append((x + side_x * thickness * taper,
                              y + dy * length + dz * height * 0.34,
                              z + dz * height))
        count = len(profile)
        faces = [tuple(range(count - 1, -1, -1)),
                 tuple(range(count, count * 2))]
        for i in range(count):
            j = (i + 1) % count
            faces.append((i, j, j + count, i + count))
        obj = custom_mesh("DorsalPlate", verts, faces, thorn_mat,
                          group=group, smooth=True)
        P.append(obj)
        # Ember edge along the rear rim, hotter read in Enrage poses.
        P.append(segment("DorsalPlateEdge",
                         (x, y + length * 0.44, z + height * 0.06),
                         (x, y + length * 0.02 + height * 0.34,
                          z + height * 0.96),
                         0.045, 0.02, dorsal_ember, group=group, verts=5))
        return obj

    # Continuous tapered torso leaning forward about 25 degrees from
    # the hips, counterbalanced by the tail. Four overlapping loft
    # sections carry Hips, Spine, Chest and Neck weights.
    loft("PelvisLoft", [((0, 0.55, 4.45), 1.30, 1.02, "z"),
                        ((0, 0.32, 5.30), 1.78, 1.38, "z"),
                        ((0, 0.02, 6.05), 1.74, 1.40, "z")],
         hide, "Hips", sides=20)
    loft("SpineLoft", [((0, 0.02, 6.05), 1.74, 1.40, "z"),
                       ((0, -0.30, 6.75), 1.82, 1.46, "z"),
                       ((0, -0.58, 7.40), 1.88, 1.48, "z")],
         hide, "Spine", sides=20)
    loft("ChestLoft", [((0, -0.58, 7.40), 1.88, 1.48, "z"),
                       ((0, -0.85, 8.05), 1.96, 1.50, "z"),
                       ((0, -1.08, 8.62), 1.70, 1.30, "z")],
         hide, "Chest", sides=20)
    loft("NeckLoft", [((0, -1.08, 8.62), 1.70, 1.30, "z"),
                      ((0, -1.38, 9.02), 1.22, 1.02, "z"),
                      ((0, -1.62, 9.32), 0.92, 0.84, "z")],
         hide, "Neck", sides=18)
    # Flattened muscle ridges embedded in the loft, not ball lobes.
    for s in (1, -1):
        hide_sphere("Pec", (1.02*s, -1.72, 8.02), (0.82, 0.44, 0.70),
                    hide, "Chest")
        hide_sphere("Trap", (0.95*s, -0.22, 8.58), (0.80, 0.72, 0.56),
                    hide, "Chest")
        hide_sphere("Lat", (1.66*s, -0.05, 7.12), (0.42, 0.74, 1.28),
                    hide_dark, "Chest")
        hide_sphere("Glute", (0.86*s, 0.88, 5.18), (0.68, 0.50, 0.76),
                    hide, "Hips")
        hide_sphere("Oblique", (1.58*s, -0.72, 6.30), (0.40, 0.62, 0.95),
                    hide_dark, "Spine")
        for j in range(2):
            P.append(spike("ShoulderThorn",
                           (1.88*s, -0.42 + j*0.46, 8.42 - j*0.14),
                           (2.42*s, 0.08 + j*0.48, 9.12 - j*0.20),
                           0.18 - j*0.03, thorn_mat, group="Chest",
                           verts=7))
    # Segmented scute belly plates wrapping the sternum and abdomen.
    scutes = [(5.02, -1.34, 1.72), (5.52, -1.52, 1.80), (6.02, -1.66, 1.82),
              (6.52, -1.80, 1.78), (7.02, -1.92, 1.68), (7.50, -2.00, 1.54),
              (7.96, -2.04, 1.38)]
    for i, (z, y, width) in enumerate(scutes):
        P.append(box("BellyScute", (0, y + 0.07, z),
                     (width * 0.88, 0.18, 0.44), belly,
                     rot=(D(-20 + i * 2), 0, 0),
                     group="Spine" if i < 4 else "Chest", bevel=0.11))
    # Chest core: recessed amber fissure in torn hide and bone shards,
    # seated in the sternum scutes.
    hide_sphere("ChestCoreMesh", (0, -2.06, 7.48), (0.42, 0.24, 0.54),
                core, "Chest", seg=16, rings=12, rough=0.0)
    for i in range(8):
        a = i * math.pi / 4 + 0.2
        P.append(spike("CoreShard",
                       (0.76*math.cos(a), -2.18, 7.48 + 0.80*math.sin(a)),
                       (1.04*math.cos(a), -2.24, 7.48 + 1.08*math.sin(a)),
                       0.11, thorn_mat, group="Chest", verts=6))
    for a, b in (((-0.62, -2.24, 8.28), (-0.30, -2.30, 7.88)),
                 ((0.66, -2.22, 8.18), (0.34, -2.28, 7.84)),
                 ((-0.55, -2.14, 6.68), (-0.22, -2.20, 7.08))):
        P.append(segment("CoreScar", a, b, 0.055, 0.04, scar,
                         group="Chest", verts=6))

    # Jagged dorsal plates from the skull to the tail tip, tallest at
    # the mid back, asymmetric by a small alternating offset. Original
    # leaf profile, not a copied silhouette.
    plate_row = [
        (-1.45, 10.02, 0.52, 0.68, "Head"), (-0.75, 9.32, 0.78, 0.92, "Neck"),
        (-0.15, 8.92, 1.02, 1.12, "Chest"), (0.35, 8.32, 1.24, 1.32, "Chest"),
        (0.75, 7.58, 1.18, 1.26, "Spine"), (1.05, 6.78, 1.05, 1.16, "Spine"),
        (1.35, 5.98, 0.92, 1.06, "Hips"), (2.20, 5.12, 0.80, 0.96, "Tail"),
        (3.55, 4.52, 0.68, 0.86, "Tail"), (4.85, 3.92, 0.58, 0.78, "TailMid"),
        (6.15, 3.38, 0.48, 0.70, "TailMid"),
        (7.45, 2.88, 0.40, 0.62, "TailMid2"),
        (8.75, 2.42, 0.32, 0.55, "TailMid2"),
        (9.95, 2.02, 0.25, 0.48, "TailTip"),
    ]
    for i, (y, z, h, length, group) in enumerate(plate_row):
        dorsal_plate(y, z, h, length, max(0.12, 0.22 - i * 0.008), group,
                     x=0.05 if i % 2 else -0.05)

    # Long angular theropod skull: lofted, squared off sections, heavy
    # brow over recessed amber eyes, flared nostrils, interlocking
    # fangs and a hinged jaw that opens past 50 degrees in clips.
    loft("SkullLoft", [((0, -1.35, 9.50), 0.86, 0.80, "y"),
                       ((0, -2.05, 9.55), 0.80, 0.74, "y"),
                       ((0, -2.75, 9.45), 0.66, 0.62, "y"),
                       ((0, -3.40, 9.36), 0.54, 0.50, "y"),
                       ((0, -3.92, 9.28), 0.40, 0.38, "y"),
                       ((0, -4.18, 9.22), 0.26, 0.27, "y")],
         hide, "Head", sides=16, flat=0.72)
    P.append(box("SnoutBridge", (0, -3.05, 9.86), (0.66, 1.85, 0.30),
                 hide_dark, rot=(D(6), 0, 0), group="Head", bevel=0.09))
    for s in (1, -1):
        P.append(box("BrowRidge", (0.52*s, -2.30, 10.00), (0.68, 0.64, 0.32),
                     hide_dark, rot=(D(10), 0, D(-18*s)), group="Head",
                     bevel=0.08))
        hide_sphere("EyeSocket", (0.60*s, -2.42, 9.72), (0.18, 0.15, 0.18),
                    mouth_mat, "Head", seg=10, rings=8, rough=0.0)
        hide_sphere("MonsterEyeMesh", (0.65*s, -2.50, 9.70),
                    (0.105, 0.09, 0.105), eye, "Head", seg=10, rings=8,
                    rough=0.0)
        hide_sphere("Nostril", (0.30*s, -4.02, 9.52), (0.13, 0.10, 0.11),
                    thorn_mat, "Head", seg=9, rings=7, rough=0.0)
        P.append(torus("NostrilRim", (0.30*s, -4.06, 9.52), 0.15, 0.05,
                       hide_dark, group="Head", rot=(D(74), 0, 0)))
        hide_sphere("CheekMuscle", (0.82*s, -1.62, 9.08),
                    (0.40, 0.62, 0.56), hide, "Head")
        P.append(spike("CheekThorn", (0.86*s, -1.32, 9.38),
                       (1.44*s, -0.88, 9.60), 0.15, bone_mat, group="Head",
                       verts=6))
        ear_side = "Ear.L" if s > 0 else "Ear.R"
        hide_sphere("EarFrill", (1.04*s, -0.92, 9.48), (0.42, 0.16, 0.58),
                    hide_dark, ear_side, seg=12, rings=9, rough=0.02)
        for j in range(3):
            P.append(spike("EarFrillThorn",
                           (1.10*s, -0.82 + j * 0.16, 9.10 + j * 0.34),
                           (1.64*s, -0.50 + j * 0.20, 9.40 + j * 0.42),
                           0.09, thorn_mat, group=ear_side, verts=6))
        P.append(spike("BrowThorn", (0.56*s, -2.02, 10.16),
                       (0.80*s, -1.62, 10.82), 0.14, thorn_mat,
                       group="Head", verts=6))
        # Upper fangs, longest at the front, interlocking outside the
        # lower row.
        for j in range(8):
            ty = -3.95 + j * 0.30
            tlen = 0.58 - abs(j - 1) * 0.045
            P.append(spike("UpperTooth", (0.40*s, ty, 9.02),
                           (0.42*s, ty - 0.05, 9.02 - tlen), 0.082,
                           bone_mat, group="Head", verts=6))
        P.append(spike("FrontFang", (0.20*s, -4.12, 9.05),
                       (0.21*s, -4.20, 8.36), 0.095, bone_mat,
                       group="Head", verts=6))
    P.append(segment("FaceScar", (-0.66, -2.45, 10.05),
                     (-0.38, -2.78, 9.58), 0.045, 0.035, scar,
                     group="Head", verts=6))
    # Hinged lower jaw, narrower than the skull, teeth up, tongue in.
    loft("JawLoft", [((0, -1.45, 8.62), 0.62, 0.36, "y"),
                     ((0, -2.20, 8.58), 0.56, 0.34, "y"),
                     ((0, -3.00, 8.60), 0.46, 0.30, "y"),
                     ((0, -3.70, 8.66), 0.34, 0.25, "y"),
                     ((0, -4.02, 8.70), 0.22, 0.19, "y")],
         hide_dark, "Jaw", sides=14, flat=0.78)
    P.append(box("MouthCavity", (0, -2.78, 8.90), (0.84, 2.25, 0.20),
                 mouth_mat, group="Jaw"))
    hide_sphere("Tongue", (0, -2.88, 8.86), (0.32, 0.88, 0.13),
                tongue_mat, "Jaw", seg=12, rings=9, rough=0.0)
    for s in (1, -1):
        hide_sphere("JawMuscle", (0.58*s, -1.62, 8.66), (0.34, 0.52, 0.42),
                    hide, "Jaw")
        for j in range(7):
            ty = -3.80 + j * 0.30
            P.append(spike("LowerTooth", (0.30*s, ty, 8.84),
                           (0.31*s, ty - 0.03, 9.16 - abs(j - 1) * 0.035),
                           0.068, bone_mat, group="Jaw", verts=6))

    for side, s in (("L", 1), ("R", -1)):
        # Arms with real Hand bones and four grabbing claws per hand.
        shoulder = (1.95*s, -0.85, 7.95)
        elbow = (2.60*s, -0.35, 6.05)
        wrist = (2.45*s, -1.30, 4.75)
        hide_sphere("Deltoid", shoulder, (0.90, 0.86, 0.94), hide,
                    "UpperArm." + side)
        P.append(segment("UpperArmMesh", shoulder, elbow, 0.68, 0.54, hide,
                         group="UpperArm." + side, verts=13))
        hide_sphere("Bicep", (2.46*s, -0.72, 7.02), (0.52, 0.48, 0.86),
                    hide, "UpperArm." + side)
        hide_sphere("Elbow", elbow, (0.54, 0.54, 0.54), hide_dark,
                    "Forearm." + side, seg=12, rings=10)
        P.append(spike("ElbowThorn", elbow, (3.12*s, 0.32, 6.42), 0.20,
                       thorn_mat, group="Forearm." + side, verts=6))
        P.append(segment("ForearmMesh", elbow, wrist, 0.60, 0.46, hide,
                         group="Forearm." + side, verts=13))
        hide_sphere("ForearmBulge", (2.58*s, -0.78, 5.42),
                    (0.48, 0.46, 0.80), hide, "Forearm." + side)
        hide_sphere("Palm", (2.42*s, -1.58, 4.42), (0.52, 0.64, 0.56),
                    hide_dark, "Hand." + side)
        for f in range(4):
            fx = 2.42*s + (f - 1.5) * 0.30
            P.append(segment("Finger", (fx, -1.98, 4.16),
                             (fx, -2.40, 3.70), 0.145, 0.11, hide_dark,
                             group="Hand." + side, verts=8))
            P.append(spike("Claw", (fx, -2.40, 3.72), (fx, -2.82, 3.28),
                           0.115, bone_mat, group="Hand." + side, verts=6))
        # Massive thighs, digitigrade shin and metatarsal, wide
        # semi plantigrade foot with four splayed toe claws, sole at
        # z 0.01 so grounded clips start clear of the floor.
        hip = (1.15*s, 0.05, 5.00)
        knee = (1.42*s, -0.38, 2.85)
        ankle = (1.50*s, 0.38, 1.18)
        P.append(segment("ThighMesh", hip, knee, 1.08, 0.78, hide,
                         group="Thigh." + side, verts=15))
        hide_sphere("Quad", (1.34*s, -0.72, 4.02), (0.72, 0.50, 1.16),
                    hide, "Thigh." + side)
        hide_sphere("Hamstring", (1.34*s, 0.62, 4.08), (0.60, 0.44, 1.00),
                    hide_dark, "Thigh." + side)
        hide_sphere("KneeMesh", knee, (0.72, 0.68, 0.72), hide_dark,
                    "Shin." + side, seg=14, rings=11)
        P.append(segment("ShinMesh", knee, ankle, 0.66, 0.46, hide,
                         group="Shin." + side, verts=13))
        hide_sphere("Calf", (1.52*s, 0.64, 1.98), (0.58, 0.52, 0.84),
                    hide_dark, "Shin." + side)
        hide_sphere("KneeWeakPoint", (1.42*s, -1.00, 2.88),
                    (0.26, 0.13, 0.30), weak, "Shin." + side, seg=12,
                    rings=10, rough=0.0)
        hide_sphere("ShinWeakPoint", (1.48*s, -0.42, 1.74),
                    (0.21, 0.11, 0.26), weak, "Shin." + side, seg=12,
                    rings=10, rough=0.0)
        for j in range(6):
            a = j * math.pi / 3 + 0.3
            P.append(spike("WeakRimShard",
                           (1.42*s + 0.38*math.cos(a), -1.08,
                            2.88 + 0.38*math.sin(a)),
                           (1.42*s + 0.52*math.cos(a), -1.20,
                            2.88 + 0.52*math.sin(a)),
                           0.07, thorn_mat, group="Shin." + side, verts=5))
        for j in range(3):
            P.append(spike("ShinThorn", (1.50*s, 0.72, 2.42 - j*0.58),
                           (1.50*s, 1.18, 2.68 - j*0.58), 0.17, thorn_mat,
                           group="Shin." + side, verts=6))
        P.append(segment("Metatarsal", ankle, (1.50*s, -0.75, 0.38),
                         0.44, 0.36, hide_dark, group="Foot." + side,
                         verts=12))
        hide_sphere("Heel", (1.50*s, 0.44, 0.44), (0.50, 0.42, 0.40),
                    hide_dark, "Foot." + side)
        P.append(box("FootMesh", (1.50*s, -0.55, 0.17), (1.24, 1.88, 0.32),
                     hide_dark, group="Foot." + side, bevel=0.13))
        for f in range(4):
            fx = 1.50*s + (f - 1.5) * 0.34
            hide_sphere("Toe", (fx, -1.42, 0.24), (0.19, 0.34, 0.20),
                        hide_dark, "Toe." + side, seg=10, rings=8)
            P.append(spike("ToeClaw", (fx, -1.68, 0.22),
                           (fx + (f - 1.5) * 0.09, -2.24, 0.07), 0.13,
                           bone_mat, group="Toe." + side, verts=6))
        P.append(spike("DewClaw", (1.08*s, 0.52, 0.58), (0.84*s, 0.88, 0.32),
                       0.11, bone_mat, group="Foot." + side, verts=6))
        P.append(segment("ThighScar", (0.98*s, -1.38, 4.52),
                         (1.48*s, -1.42, 3.82), 0.06, 0.045, scar,
                         group="Thigh." + side, verts=6))
        P.append(segment("ArmScar", (2.92*s, -1.12, 5.82),
                         (2.68*s, -1.28, 5.18), 0.05, 0.04, scar,
                         group="Forearm." + side, verts=6))

    # Heavy four bone tail, curve length close to body height,
    # tapering to a bladed whip tip.
    tail_runs = [
        ([(0, 0.85, 5.15), (0, 1.95, 4.82), (0, 3.00, 4.45)], "Tail",
         (0.95, 0.80, 0.66)),
        ([(0, 3.00, 4.45), (0, 4.20, 3.95), (0, 5.40, 3.50)], "TailMid",
         (0.66, 0.55, 0.45)),
        ([(0, 5.40, 3.50), (0, 6.60, 3.00), (0, 7.80, 2.55)], "TailMid2",
         (0.45, 0.36, 0.28)),
        ([(0, 7.80, 2.55), (0, 9.05, 2.18), (0, 10.30, 1.85)], "TailTip",
         (0.28, 0.20, 0.12)),
    ]
    for pts, group, radii in tail_runs:
        for i in range(len(pts) - 1):
            P.append(segment("TailMesh", pts[i], pts[i + 1], radii[i],
                             radii[i + 1], hide, group=group, verts=13))
    P.append(spike("TailBlade", (0, 10.28, 1.85), (0, 11.28, 2.18), 0.16,
                   thorn_mat, group="TailTip", verts=6))

    body = join_parts(P, "GiantMonster")
    smooth_skin(body, arm, blend_scale=0.88, min_radius=0.26,
                max_radius=1.75)
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    body.parent = arm

    # Heavy 2.2 s walk with weight: hip drop on each plant, spine
    # roll, head counter bob, jaw breathing, tail lag through four
    # bones. A small root lift keeps planted soles clear of z 0.
    walk = []
    for frame, pose, offset in gait_keys(
            53, thigh_amp=13, shin_bend=19, arm_amp=15, arm_bend=16,
            lean=9, bob=0.13, roll=4.6, sway=0.17):
        t = (frame - 1) / 53
        swing = math.sin(2 * math.pi * t)
        lag = math.sin(2 * math.pi * t - 0.85)
        pose["Jaw"] = (6 + 3.5 * math.cos(4 * math.pi * t), 0, 0)
        pose["Neck"] = (-6 + 3 * math.cos(4 * math.pi * t), 0, 2 * swing)
        pose["Head"] = (-7 + 3.5 * math.cos(4 * math.pi * t), 0,
                        2.5 * swing)
        pose["Tail"] = (2 * math.cos(4 * math.pi * t), 0, 8 * swing)
        pose["TailMid"] = (0, 0, 11 * lag)
        pose["TailMid2"] = (0, 0, 13 * math.sin(2 * math.pi * t - 1.25))
        pose["TailTip"] = (0, 0, 16 * math.sin(2 * math.pi * t - 1.6))
        # Flatten the long metatarsal foot against the ground: cancel
        # most of the compounded hip, thigh and shin pitch, keeping a
        # quarter of the gait foot roll for heel to toe motion.
        for side in ("L", "R"):
            leg_pitch = (pose["Hips"][0] + pose["Thigh." + side][0]
                         + pose["Shin." + side][0])
            pose["Foot." + side] = (-leg_pitch * 0.86
                                    + pose["Foot." + side][0] * 0.25, 0, 0)
        walk.append((frame, pose,
                     (offset[0], offset[1], offset[2] + 0.25)))

    def with_tail(keys):
        out = []
        for frame, pose, offset in keys:
            pose = dict(pose)
            rz = pose.get("Tail", (0, 0, 0))[2]
            pose.setdefault("TailMid", (0, 0, rz * 1.35))
            pose.setdefault("TailMid2", (0, 0, rz * 1.55))
            pose.setdefault("TailTip", (0, 0, rz * 1.8))
            pose.setdefault("Neck", (pose.get("Head", (0, 0, 0))[0] * 0.45,
                                     0, pose.get("Head", (0, 0, 0))[2]
                                     * 0.5))
            # Keep soles grounded in crouches and lunges: cancel most
            # compounded leg pitch at the foot unless a clip keys the
            # foot itself, as Kneel does.
            for side in ("L", "R"):
                if "Foot." + side not in pose and (
                        "Thigh." + side in pose or "Shin." + side in pose
                        or "Hips" in pose):
                    leg_pitch = (pose.get("Hips", (0, 0, 0))[0]
                                 + pose.get("Thigh." + side, (0, 0, 0))[0]
                                 + pose.get("Shin." + side, (0, 0, 0))[0])
                    pose["Foot." + side] = (-leg_pitch * 0.72, 0, 0)
            # Toe claws fold with the foot instead of spearing the
            # ground when the foot counter rotation is large.
            for side in ("L", "R"):
                if "Toe." + side not in pose and "Foot." + side in pose:
                    pose["Toe." + side] = (
                        pose["Foot." + side][0] * 0.45, 0, 0)
            out.append((frame, pose, offset))
        return out

    # Death: recoil, knee buckle, then a grounded roll onto one side.
    # Hips drop is matched to the rolled pelvis radius so the body
    # settles on the ground instead of sinking through it, and the
    # foot counter rotation in with_tail keeps soles from digging in.
    death = with_tail([
        (1, {"Chest": (7, 0, 0), "Head": (-8, 0, 0), "Jaw": (10, 0, 0)},
         (0, 0, 0.06)),
        (12, {"Hips": (-6, 0, 6), "Spine": (-6, 0, 4),
              "Chest": (-10, 0, 8), "Head": (-22, 0, -9),
              "Jaw": (44, 0, 0), "Tail": (-7, 0, -14),
              "Thigh.L": (-22, 0, 7), "Shin.L": (34, 0, 0),
              "Thigh.R": (22, 0, -8), "Shin.R": (24, 0, 0),
              "UpperArm.L": (-84, -42, 0), "Forearm.L": (-38, 0, 0),
              "UpperArm.R": (-66, 46, 0), "Forearm.R": (-48, 0, 0)},
         (-0.30, 0.55, 0.22)),
        (26, {"Hips": (16, 10, -5), "Spine": (8, 6, -3),
              "Chest": (11, 9, -6), "Head": (14, 4, 6),
              "Jaw": (32, 0, 0), "Tail": (5, 0, 12),
              "Thigh.L": (-52, 0, 8), "Shin.L": (72, 0, 0),
              "Foot.L": (-34, 0, 0),
              "Thigh.R": (-30, 0, -9), "Shin.R": (84, 0, 0),
              "Foot.R": (-26, 0, 0),
              "UpperArm.L": (-58, -38, 0), "Forearm.L": (-26, 0, 0),
              "UpperArm.R": (26, 40, 0), "Forearm.R": (-34, 0, 0)},
         (0.25, 0.10, -1.02)),
        (40, {"Hips": (26, 34, -8), "Spine": (7, 16, -4),
              "Chest": (9, 20, -7), "Head": (16, 10, 8),
              "Jaw": (34, 0, 0), "Tail": (-8, 0, 16),
              "Thigh.L": (-74, 0, 38), "Shin.L": (102, 0, 0),
              "Foot.L": (-86, -30, 0), "Toe.L": (-58, 0, 0),
              "Thigh.R": (-46, 0, -27), "Shin.R": (64, 0, 0),
              "Foot.R": (-48, -24, 0), "Toe.R": (-36, 0, 0),
              "UpperArm.L": (-82, -48, 0), "Forearm.L": (-22, 0, 0),
              "UpperArm.R": (-88, 54, 0), "Forearm.R": (-28, 0, 0)},
         (0.55, -0.45, -1.60)),
        (54, {"Hips": (28, 38, -10), "Spine": (8, 17, -5),
              "Chest": (10, 20, -8), "Head": (18, 12, 10),
              "Jaw": (28, 0, 0), "Tail": (-12, 0, 14),
              "Thigh.L": (-80, 0, 52), "Shin.L": (108, 0, 0),
              "Foot.L": (-92, -36, 0), "Toe.L": (-66, 0, 0),
              "Thigh.R": (-48, 0, -30), "Shin.R": (66, 0, 0),
              "Foot.R": (-52, -28, 0), "Toe.R": (-40, 0, 0),
              "UpperArm.L": (-94, -52, 0), "Forearm.L": (-18, 0, 0),
              "UpperArm.R": (-98, 58, 0), "Forearm.R": (-24, 0, 0)},
         (0.68, -0.60, -1.64)),
        (68, {"Hips": (29, 40, -10), "Spine": (8, 18, -5),
              "Chest": (10, 21, -8), "Head": (19, 13, 10),
              "Jaw": (25, 0, 0), "Tail": (-13, 0, 13),
              "Thigh.L": (-81, 0, 54), "Shin.L": (106, 0, 0),
              "Foot.L": (-94, -38, 0), "Toe.L": (-72, 0, 0),
              "Thigh.R": (-49, 0, -31), "Shin.R": (64, 0, 0),
              "Foot.R": (-54, -30, 0), "Toe.R": (-42, 0, 0),
              "UpperArm.L": (-96, -53, 0), "Forearm.L": (-17, 0, 0),
              "UpperArm.R": (-100, 59, 0), "Forearm.R": (-23, 0, 0)},
         (0.70, -0.62, -1.66))])
    stagger = with_tail([
        (1, {"Chest": (7, 0, 0), "Head": (-7, 0, 0)}, (0, 0, 0)),
        (9, {"Hips": (-8, 0, 6), "Spine": (-8, 0, 4),
             "Chest": (-13, 0, 8), "Head": (-24, 0, -8), "Jaw": (34, 0, 0),
             "Tail": (-6, 0, -12),
             "Thigh.L": (-34, 0, 6), "Shin.L": (30, 0, 0),
             "Thigh.R": (26, 0, -8), "Shin.R": (18, 0, 0),
             "UpperArm.L": (-56, -32, 0), "Forearm.L": (-40, 0, 0),
             "UpperArm.R": (40, 36, 0), "Forearm.R": (-26, 0, 0)},
         (-0.35, 0.85, 0.12)),
        (19, {"Hips": (7, 0, -5), "Chest": (11, 0, -7),
              "Head": (11, 0, 6), "Jaw": (18, 0, 0), "Tail": (5, 0, 10),
              "Thigh.L": (20, 0, 0), "Shin.L": (34, 0, 0),
              "Thigh.R": (-30, 0, 0), "Shin.R": (24, 0, 0),
              "UpperArm.L": (28, -16, 0), "Forearm.L": (-22, 0, 0),
              "UpperArm.R": (-34, 18, 0), "Forearm.R": (-32, 0, 0)},
         (0.25, 1.15, -0.28)),
        (29, {"Chest": (-6, 0, 4), "Head": (-14, 0, -4), "Jaw": (24, 0, 0),
              "Tail": (0, 0, -6),
              "UpperArm.L": (-28, -20, 0), "UpperArm.R": (20, 22, 0)},
         (0, 1.30, -0.05)),
        (37, {"Chest": (6, 0, 0), "Head": (-6, 0, 0), "Jaw": (8, 0, 0)},
         (0, 1.35, -0.02))])
    kneel_pose = {"Hips": (14, 0, 0), "Spine": (10, 0, 0),
                  "Chest": (16, 0, 0), "Head": (24, 0, 0), "Jaw": (16, 0, 0),
                  "Tail": (6, 0, 6),
                  "Thigh.L": (-82, 0, 4), "Shin.L": (72, 0, 0),
                  "Foot.L": (8, 0, 0),
                  "Thigh.R": (28, 0, -5), "Shin.R": (112, 0, 0),
                  "Foot.R": (52, 0, 0),
                  "UpperArm.L": (-44, -8, 0), "Forearm.L": (-20, 0, 0),
                  "UpperArm.R": (16, 10, 0), "Forearm.R": (-28, 0, 0)}
    kneel = with_tail([
        (1, {"Chest": (7, 0, 0)}, (0, 0, 0)),
        (13, {"Hips": (8, 0, 4), "Chest": (12, 0, 0), "Head": (12, 0, 0),
              "Thigh.L": (-44, 0, 0), "Shin.L": (52, 0, 0),
              "Thigh.R": (16, 0, 0), "Shin.R": (66, 0, 0),
              "UpperArm.L": (-28, -10, 0), "UpperArm.R": (12, 12, 0)},
         (0, 0.25, -1.15)),
        (25, kneel_pose, (0, 0.45, -2.35)),
        (37, dict(kneel_pose, Chest=(19, 0, 0), Head=(29, 0, 0),
                  Jaw=(22, 0, 0)), (0, 0.45, -2.45)),
        (49, dict(kneel_pose, Chest=(17, 0, 0), Head=(26, 0, 0)),
         (0, 0.45, -2.40))])
    hurt = with_tail([
        (1, {"Chest": (7, 0, 0), "Head": (-7, 0, 0)}, (0, 0, 0)),
        (5, {"Hips": (-5, 0, 7), "Spine": (-7, 0, 5),
             "Chest": (-11, 0, 9), "Head": (-26, 0, -10), "Jaw": (38, 0, 0),
             "Tail": (-6, 0, -14),
             "UpperArm.L": (-64, -28, 0), "Forearm.L": (-46, 0, 0),
             "UpperArm.R": (-46, 32, 0), "Forearm.R": (-54, 0, 0),
             "Thigh.L": (-18, 0, 0), "Shin.L": (26, 0, 0)},
         (-0.2, 0.38, 0.10)),
        (11, {"Chest": (13, 0, -8), "Head": (16, 0, 8), "Jaw": (14, 0, 0),
              "Tail": (4, 0, 8),
              "UpperArm.L": (24, -12, 0), "UpperArm.R": (18, 14, 0),
              "Forearm.L": (-30, 0, 0), "Forearm.R": (-26, 0, 0)},
         (0.1, 0.30, -0.22)),
        (17, {"Chest": (-4, 0, 5), "Head": (-15, 0, -5), "Jaw": (26, 0, 0),
              "Tail": (0, 0, -7),
              "UpperArm.L": (-32, -18, 0), "UpperArm.R": (-24, 20, 0)},
         (0, 0.34, -0.04)),
        (25, {"Chest": (7, 0, 0), "Head": (-7, 0, 0), "Jaw": (7, 0, 0)},
         (0, 0.36, 0))])
    throw = with_tail([
        (1, {"Chest": (7, 0, 0), "Head": (-8, 0, 0), "Jaw": (10, 0, 0)},
         (0, 0, 0)),
        (10, {"Hips": (18, 0, -8), "Spine": (14, 0, -6),
              "Chest": (22, 0, -12), "Head": (20, 0, 10), "Jaw": (30, 0, 0),
              "Tail": (8, 0, 14),
              "Thigh.L": (-42, 0, 6), "Shin.L": (56, 0, 0),
              "Thigh.R": (20, 0, -7), "Shin.R": (34, 0, 0),
              "UpperArm.R": (-18, 10, 0), "Forearm.R": (-24, 0, 0),
              "UpperArm.L": (36, -30, 0), "Forearm.L": (-36, 0, 0)},
         (0.3, -0.55, -0.85)),
        (19, {"Hips": (-8, 0, 8), "Spine": (-8, 0, 6),
              "Chest": (-14, 0, 14), "Head": (-28, 0, -12),
              "Jaw": (46, 0, 0), "Tail": (-8, 0, -16),
              "Thigh.L": (-26, 0, 6), "Shin.L": (38, 0, 0),
              "Thigh.R": (30, 0, -8), "Shin.R": (24, 0, 0),
              "UpperArm.R": (-168, 26, 0), "Forearm.R": (-52, 0, 0),
              "UpperArm.L": (48, -36, 0), "Forearm.L": (-28, 0, 0)},
         (-0.3, 0.15, 0.35)),
        (26, {"Hips": (22, 0, -10), "Spine": (18, 0, -8),
              "Chest": (28, 0, -18), "Head": (26, 0, 14), "Jaw": (18, 0, 0),
              "Tail": (12, 0, 20),
              "Thigh.L": (-52, 0, 7), "Shin.L": (64, 0, 0),
              "Thigh.R": (16, 0, -8), "Shin.R": (40, 0, 0),
              "UpperArm.R": (-58, 8, 0), "Forearm.R": (-6, 0, 0),
              "UpperArm.L": (-70, -40, 0), "Forearm.L": (-54, 0, 0)},
         (0.4, -1.05, -1.0)),
        (34, {"Hips": (14, 0, -5), "Chest": (18, 0, -8),
              "Head": (12, 0, 6), "Jaw": (26, 0, 0), "Tail": (6, 0, 10),
              "UpperArm.R": (-34, 14, 0), "Forearm.R": (-30, 0, 0),
              "UpperArm.L": (-38, -26, 0), "Forearm.L": (-40, 0, 0)},
         (0.2, -0.75, -0.55)),
        (43, {"Chest": (7, 0, 0), "Head": (-8, 0, 0), "Jaw": (9, 0, 0)},
         (0, -0.3, -0.05))])
    climb = with_tail([
        (1, {"Chest": (4, 0, 0), "Head": (-18, 0, 0), "Jaw": (14, 0, 0),
             "UpperArm.L": (-128, -30, 0), "Forearm.L": (-36, 0, 0),
             "UpperArm.R": (-96, 34, 0), "Forearm.R": (-58, 0, 0),
             "Thigh.L": (-58, 0, 6), "Shin.L": (72, 0, 0),
             "Thigh.R": (24, 0, -7), "Shin.R": (30, 0, 0),
             "Tail": (-14, 0, -8)}, (0, -0.5, -0.7)),
        (13, {"Hips": (-6, 0, 7), "Chest": (-8, 0, 9), "Head": (-26, 0, -8),
              "Jaw": (24, 0, 0),
              "UpperArm.L": (-88, -26, 0), "Forearm.L": (-76, 0, 0),
              "UpperArm.R": (-142, 30, 0), "Forearm.R": (-30, 0, 0),
              "Thigh.L": (-30, 0, 6), "Shin.L": (44, 0, 0),
              "Thigh.R": (-66, 0, -7), "Shin.R": (88, 0, 0),
              "Tail": (-18, 0, 12)}, (-0.3, -0.65, -0.35)),
        (25, {"Hips": (8, 0, -7), "Chest": (6, 0, -9), "Head": (-20, 0, 8),
              "Jaw": (18, 0, 0),
              "UpperArm.L": (-146, -32, 0), "Forearm.L": (-28, 0, 0),
              "UpperArm.R": (-84, 28, 0), "Forearm.R": (-80, 0, 0),
              "Thigh.L": (-70, 0, 7), "Shin.L": (94, 0, 0),
              "Thigh.R": (-24, 0, -7), "Shin.R": (40, 0, 0),
              "Tail": (-16, 0, -14)}, (0.3, -0.8, -0.1)),
        (37, {"Hips": (-5, 0, 6), "Chest": (-6, 0, 8), "Head": (-28, 0, -7),
              "Jaw": (28, 0, 0),
              "UpperArm.L": (-92, -28, 0), "Forearm.L": (-72, 0, 0),
              "UpperArm.R": (-140, 32, 0), "Forearm.R": (-34, 0, 0),
              "Thigh.L": (-34, 0, 6), "Shin.L": (48, 0, 0),
              "Thigh.R": (-62, 0, -7), "Shin.R": (84, 0, 0),
              "Tail": (-18, 0, 10)}, (-0.25, -0.95, 0.15)),
        (49, {"Chest": (2, 0, 0), "Head": (-24, 0, 0), "Jaw": (20, 0, 0),
              "UpperArm.L": (-132, -30, 0), "Forearm.L": (-40, 0, 0),
              "UpperArm.R": (-104, 34, 0), "Forearm.R": (-62, 0, 0),
              "Thigh.L": (-54, 0, 6), "Shin.L": (68, 0, 0),
              "Thigh.R": (-8, 0, -7), "Shin.R": (52, 0, 0),
              "Tail": (-15, 0, -6)}, (0, -1.05, 0.35))])
    enrage = with_tail([
        (1, {"Chest": (7, 0, 0), "Head": (-8, 0, 0), "Jaw": (10, 0, 0)},
         (0, 0, 0)),
        (9, {"Hips": (-12, 0, 0), "Spine": (-12, 0, 0),
             "Chest": (-18, 0, 0), "Head": (-38, 0, 0), "Jaw": (58, 0, 0),
             "Tail": (-12, 0, 0),
             "Ear.L": (-34, -42, 0), "Ear.R": (-34, 42, 0),
             "Thigh.L": (-24, 0, 9), "Shin.L": (34, 0, 0),
             "Thigh.R": (-24, 0, -9), "Shin.R": (34, 0, 0),
             "UpperArm.L": (-96, -78, 0), "Forearm.L": (-46, 0, 0),
             "UpperArm.R": (-96, 78, 0), "Forearm.R": (-46, 0, 0)},
         (0, 0.45, 0.55)),
        (16, {"Hips": (-8, 0, 9), "Chest": (-14, 0, 12),
              "Head": (-30, 0, -24), "Jaw": (50, 0, 0), "Tail": (-8, 0, -18),
              "Ear.L": (-40, -48, 0), "Ear.R": (-28, 48, 0),
              "UpperArm.L": (-122, -84, 0), "Forearm.L": (-30, 0, 0),
              "UpperArm.R": (-72, 84, 0), "Forearm.R": (-62, 0, 0),
              "Thigh.L": (-38, 0, 8), "Shin.L": (48, 0, 0),
              "Thigh.R": (18, 0, -8), "Shin.R": (26, 0, 0)},
         (-0.35, 0.35, 0.42)),
        (23, {"Hips": (-8, 0, -9), "Chest": (-14, 0, -12),
              "Head": (-30, 0, 24), "Jaw": (54, 0, 0), "Tail": (-8, 0, 18),
              "Ear.L": (-28, -48, 0), "Ear.R": (-40, 48, 0),
              "UpperArm.L": (-72, -84, 0), "Forearm.L": (-62, 0, 0),
              "UpperArm.R": (-122, 84, 0), "Forearm.R": (-30, 0, 0),
              "Thigh.L": (18, 0, 8), "Shin.L": (26, 0, 0),
              "Thigh.R": (-38, 0, -8), "Shin.R": (48, 0, 0)},
         (0.35, 0.35, 0.42)),
        (31, {"Hips": (16, 0, 0), "Spine": (12, 0, 0), "Chest": (20, 0, 0),
              "Head": (18, 0, 0), "Jaw": (34, 0, 0), "Tail": (10, 0, 0),
              "Ear.L": (-18, -30, 0), "Ear.R": (-18, 30, 0),
              "UpperArm.L": (-52, -52, 0), "Forearm.L": (-18, 0, 0),
              "UpperArm.R": (-52, 52, 0), "Forearm.R": (-18, 0, 0),
              "Thigh.L": (-44, 0, 7), "Shin.L": (58, 0, 0),
              "Thigh.R": (-44, 0, -7), "Shin.R": (58, 0, 0)},
         (0, -0.55, -0.65)),
        (40, {"Chest": (7, 0, 0), "Head": (-10, 0, 0), "Jaw": (14, 0, 0),
              "Ear.L": (-8, -14, 0), "Ear.R": (-8, 14, 0)},
         (0, -0.25, -0.1))])
    def swipe(sign, active, passive):
        """Building swipe. Impact at frame 17 drives the real Hand
        bone ahead of the snout while the head pulls back, so claws
        contact the facade and the jaw stays clear of it."""
        return with_tail([
            (1, {"Chest": (7, 0, 0), "Head": (-8, 0, 0), "Jaw": (8, 0, 0)},
             (0, 0, 0.04)),
            (10, {"Hips": (-5, 0, -8 * -sign), "Spine": (-5, 0, -7 * -sign),
                  "Chest": (-8, 0, -12 * -sign), "Head": (-16, 0, 7 * -sign),
                  "Jaw": (34, 0, 0), "Tail": (-6, 0, -16 * -sign),
                  "Thigh." + active: (-26, 0, 6 * -sign),
                  "Shin." + active: (34, 0, 0),
                  "Thigh." + passive: (22, 0, -6 * -sign),
                  "Shin." + passive: (20, 0, 0),
                  "UpperArm." + active: (-146, -32 * -sign, 0),
                  "Forearm." + active: (-50, 0, 0),
                  "Hand." + active: (-24, 0, 0),
                  "UpperArm." + passive: (42, 30 * -sign, 0),
                  "Forearm." + passive: (-30, 0, 0)},
             (-0.22 * -sign, 0.30, 0.30)),
            (17, {"Hips": (6, 0, 8 * -sign), "Spine": (5, 0, 7 * -sign),
                  "Chest": (8, 0, 11 * -sign), "Neck": (-15, 0, -4 * -sign),
                  "Head": (-24, 0, -6 * -sign), "Jaw": (17, 0, 0),
                  "Tail": (7, 0, 15 * -sign),
                  "Thigh." + active: (-36, 0, 6 * -sign),
                  "Shin." + active: (44, 0, 0),
                  "Thigh." + passive: (20, 0, -7 * -sign),
                  "Shin." + passive: (28, 0, 0),
                  "UpperArm." + active: (-86, -14 * -sign, 0),
                  "Forearm." + active: (-8, 0, 0),
                  "Hand." + active: (-28, 0, 0),
                  "UpperArm." + passive: (38, 34 * -sign, 0),
                  "Forearm." + passive: (-42, 0, 0)},
             (0.20 * -sign, -0.58, -0.40)),
            (23, {"Hips": (10, 0, 12 * -sign), "Chest": (13, 0, 15 * -sign),
                  "Head": (-15, 0, -8 * -sign), "Jaw": (22, 0, 0),
                  "Tail": (9, 0, 19 * -sign),
                  "Thigh." + active: (-40, 0, 6 * -sign),
                  "Shin." + active: (48, 0, 0),
                  "Thigh." + passive: (18, 0, -7 * -sign),
                  "Shin." + passive: (26, 0, 0),
                  "UpperArm." + active: (-52, -30 * -sign, 0),
                  "Forearm." + active: (-16, 0, 0),
                  "Hand." + active: (-26, 0, 0),
                  "UpperArm." + passive: (30, 30 * -sign, 0),
                  "Forearm." + passive: (-36, 0, 0)},
             (0.26 * -sign, -0.66, -0.50)),
            (31, {"Hips": (8, 0, 5 * -sign), "Chest": (12, 0, 7 * -sign),
                  "Head": (-4, 0, -4 * -sign), "Jaw": (14, 0, 0),
                  "Tail": (3, 0, 7 * -sign),
                  "Thigh." + active: (-20, 0, 6 * -sign),
                  "Shin." + active: (28, 0, 0),
                  "Thigh." + passive: (12, 0, -6 * -sign),
                  "Shin." + passive: (18, 0, 0),
                  "UpperArm." + active: (-62, -18 * -sign, 0),
                  "Forearm." + active: (-30, 0, 0),
                  "UpperArm." + passive: (8, 16 * -sign, 0),
                  "Forearm." + passive: (-26, 0, 0)},
             (0.08 * -sign, -0.30, -0.18)),
            (39, {"Chest": (7, 0, 0), "Head": (-8, 0, 0), "Jaw": (8, 0, 0)},
             (0, -0.08, 0.02))])

    swipe_l = swipe(1, "L", "R")
    swipe_r = swipe(-1, "R", "L")
    stomp = with_tail([
        (1, {"Chest": (7, 0, 0), "Head": (-8, 0, 0), "Jaw": (8, 0, 0)},
         (0, 0, 0.04)),
        (12, {"Hips": (-6, 0, -6), "Chest": (-10, 0, -9),
              "Head": (-18, 0, 6), "Jaw": (30, 0, 0),
              "Tail": (-8, 0, -12),
              "Thigh.R": (-64, 0, -8), "Shin.R": (82, 0, 0),
              "Foot.R": (26, 0, 0),
              "Thigh.L": (-14, 0, 6), "Shin.L": (22, 0, 0),
              "UpperArm.L": (-72, -42, 0), "Forearm.L": (-36, 0, 0),
              "UpperArm.R": (-48, 48, 0), "Forearm.R": (-44, 0, 0)},
         (-0.18, 0.18, 0.34)),
        (18, {"Hips": (16, 0, 5), "Chest": (20, 0, 8),
              "Head": (14, 0, -6), "Jaw": (26, 0, 0),
              "Tail": (8, 0, 13),
              "Thigh.R": (-16, 0, -6), "Shin.R": (12, 0, 0),
              "Foot.R": (-8, 0, 0),
              "Thigh.L": (-30, 0, 6), "Shin.L": (40, 0, 0),
              "UpperArm.L": (-38, -30, 0), "Forearm.L": (-24, 0, 0),
              "UpperArm.R": (-58, 26, 0), "Forearm.R": (-20, 0, 0)},
         (0.16, -0.42, -0.34)),
        (24, {"Hips": (13, 0, 4), "Chest": (16, 0, 6),
              "Head": (8, 0, -4), "Jaw": (20, 0, 0), "Tail": (6, 0, 10),
              "Thigh.R": (-20, 0, -6), "Shin.R": (18, 0, 0),
              "UpperArm.L": (-44, -32, 0), "UpperArm.R": (-50, 30, 0)},
         (0.12, -0.36, -0.26)),
        (34, {"Chest": (7, 0, 0), "Head": (-8, 0, 0), "Jaw": (8, 0, 0)},
         (0, -0.10, 0.02))])
    bite = with_tail([
        (1, {"Chest": (7, 0, 0), "Head": (-8, 0, 0), "Jaw": (10, 0, 0)},
         (0, 0, 0.04)),
        (10, {"Hips": (-8, 0, 0), "Spine": (-9, 0, 0), "Chest": (-14, 0, 0),
              "Neck": (-16, 0, 0), "Head": (-30, 0, 0), "Jaw": (52, 0, 0),
              "Tail": (-8, 0, 0),
              "Thigh.L": (-24, 0, 6), "Shin.L": (32, 0, 0),
              "Thigh.R": (20, 0, -6), "Shin.R": (22, 0, 0),
              "UpperArm.L": (36, -30, 0), "Forearm.L": (-34, 0, 0),
              "UpperArm.R": (36, 30, 0), "Forearm.R": (-34, 0, 0)},
         (0, 0.42, 0.34)),
        (17, {"Hips": (10, 0, 0), "Spine": (8, 0, 0), "Chest": (12, 0, 0),
              "Neck": (8, 0, 0), "Head": (12, 0, 0), "Jaw": (7, 0, 0),
              "Tail": (9, 0, 0),
              "Thigh.L": (-44, 0, 6), "Shin.L": (54, 0, 0),
              "Thigh.R": (18, 0, -7), "Shin.R": (34, 0, 0),
              "UpperArm.L": (-52, -36, 0), "Forearm.L": (-44, 0, 0),
              "UpperArm.R": (-52, 36, 0), "Forearm.R": (-44, 0, 0)},
         (0, -1.02, -0.58)),
        (21, {"Hips": (12, 0, 0), "Chest": (14, 0, 0), "Head": (16, 0, 0),
              "Jaw": (2, 0, 0), "Tail": (10, 0, 0),
              "UpperArm.L": (-60, -38, 0), "UpperArm.R": (-60, 38, 0)},
         (0, -1.10, -0.64)),
        (32, {"Chest": (7, 0, 0), "Head": (-8, 0, 0), "Jaw": (10, 0, 0)},
         (0, -0.24, 0.0))])
    tail_sweep = with_tail([
        (1, {"Chest": (7, 0, 0), "Head": (-8, 0, 0), "Jaw": (8, 0, 0)},
         (0, 0, 0.04)),
        (12, {"Hips": (-5, 0, -38), "Spine": (-6, 0, -28),
              "Chest": (-10, 0, -24), "Head": (-16, 0, 22),
              "Jaw": (26, 0, 0), "Tail": (-6, 0, -34),
              "TailMid": (0, 0, -40), "TailMid2": (0, 0, -44),
              "TailTip": (0, 0, -48),
              "Thigh.L": (-30, 0, 10), "Shin.L": (38, 0, 0),
              "Thigh.R": (24, 0, -12), "Shin.R": (26, 0, 0),
              "UpperArm.L": (-66, -48, 0), "Forearm.L": (-38, 0, 0),
              "UpperArm.R": (34, 42, 0), "Forearm.R": (-30, 0, 0)},
         (-0.30, 0.22, 0.22)),
        (24, {"Hips": (10, 0, 52), "Spine": (8, 0, 38),
              "Chest": (13, 0, 32), "Head": (-10, 0, -30),
              "Jaw": (30, 0, 0), "Tail": (5, 0, 46),
              "TailMid": (0, 0, 56), "TailMid2": (0, 0, 62),
              "TailTip": (0, 0, 68),
              "Thigh.L": (22, 0, 12), "Shin.L": (28, 0, 0),
              "Thigh.R": (-38, 0, -12), "Shin.R": (46, 0, 0),
              "UpperArm.L": (30, -44, 0), "Forearm.L": (-32, 0, 0),
              "UpperArm.R": (-78, 50, 0), "Forearm.R": (-40, 0, 0)},
         (0.34, -0.30, -0.30)),
        (33, {"Hips": (7, 0, 30), "Chest": (11, 0, 18),
              "Head": (-8, 0, -16), "Jaw": (20, 0, 0),
              "Tail": (4, 0, 28), "TailMid": (0, 0, 36),
              "TailMid2": (0, 0, 42), "TailTip": (0, 0, 48),
              "UpperArm.L": (-20, -36, 0), "UpperArm.R": (-52, 40, 0)},
         (0.20, -0.22, -0.18)),
        (44, {"Chest": (7, 0, 0), "Head": (-8, 0, 0), "Jaw": (8, 0, 0)},
         (0, -0.06, 0.02))])
    roar = with_tail([
        (1, {"Chest": (7, 0, 0), "Head": (-8, 0, 0), "Jaw": (10, 0, 0)},
         (0, 0, 0.04)),
        (14, {"Hips": (-7, 0, 0), "Spine": (-7, 0, 0),
              "Chest": (-10, 0, 0), "Neck": (-10, 0, 0),
              "Head": (-22, 0, 0), "Jaw": (56, 0, 0),
              "Tail": (-11, 0, 0),
              "Ear.L": (-34, -42, 0), "Ear.R": (-34, 42, 0),
              "Thigh.L": (-24, 0, 9), "Shin.L": (34, 0, 0),
              "Thigh.R": (-24, 0, -9), "Shin.R": (34, 0, 0),
              "UpperArm.L": (-98, 80, 0), "Forearm.L": (-46, 0, 0),
              "Hand.L": (-30, 0, 0),
              "UpperArm.R": (-98, -80, 0), "Forearm.R": (-46, 0, 0),
              "Hand.R": (-30, 0, 0)},
         (0, 0.40, 0.52)),
        (27, {"Hips": (-6, 0, 6), "Chest": (-10, 0, 8),
              "Head": (-20, 0, -14), "Jaw": (50, 0, 0),
              "Tail": (-8, 0, -14),
              "Ear.L": (-38, -46, 0), "Ear.R": (-30, 46, 0),
              "UpperArm.L": (-118, 84, 0), "Forearm.L": (-34, 0, 0),
              "UpperArm.R": (-76, -84, 0), "Forearm.R": (-58, 0, 0)},
         (-0.24, 0.34, 0.44)),
        (40, {"Hips": (10, 0, 0), "Chest": (15, 0, 0), "Head": (-6, 0, 0),
              "Jaw": (28, 0, 0), "Tail": (6, 0, 0),
              "UpperArm.L": (-56, 52, 0), "Forearm.L": (-24, 0, 0),
              "UpperArm.R": (-56, -52, 0), "Forearm.R": (-24, 0, 0)},
         (0, -0.30, -0.30)),
        (54, {"Chest": (7, 0, 0), "Head": (-8, 0, 0), "Jaw": (10, 0, 0)},
         (0, -0.08, 0.02))])
    # Attack stays as a compatibility alias of the right swipe.
    attack = [(frame, dict(pose), offset) for frame, pose, offset in swipe_r]
    idle = with_tail([
        (1, {"Hips": (0, 0, 1), "Spine": (2, 0, 0), "Chest": (4, 0, 1),
             "Neck": (-3, 0, 3), "Head": (-5, 0, 7), "Jaw": (6, 0, 0),
             "Tail": (-4, 0, -7), "TailMid": (0, 0, -9),
             "TailMid2": (0, 0, -11), "TailTip": (0, 0, -13),
             "UpperArm.L": (7, -13, 0), "Forearm.L": (-24, 0, 0),
             "UpperArm.R": (-5, 13, 0), "Forearm.R": (-18, 0, 0),
             "Thigh.L": (-3, 0, 6), "Shin.L": (6, 0, 0),
             "Thigh.R": (3, 0, -6), "Shin.R": (5, 0, 0)}, (0, 0, 0.02)),
        (22, {"Hips": (1, 0, -1), "Spine": (4, 0, -1), "Chest": (8, 0, -2),
              "Neck": (-5, 0, -4), "Head": (-8, 0, -9), "Jaw": (14, 0, 0),
              "Tail": (-7, 0, 6), "TailMid": (0, 0, 9),
              "TailMid2": (0, 0, 12), "TailTip": (0, 0, 15),
              "UpperArm.L": (-4, -16, 0), "Forearm.L": (-31, 0, 0),
              "UpperArm.R": (6, 16, 0), "Forearm.R": (-25, 0, 0),
              "Thigh.L": (-2, 0, 6), "Shin.L": (6, 0, 0),
              "Thigh.R": (3, 0, -6), "Shin.R": (5, 0, 0)},
         (0.07, 0.04, 0.04)),
        (43, {"Hips": (0, 0, 2), "Spine": (3, 0, 1), "Chest": (6, 0, 2),
              "Neck": (-4, 0, 6), "Head": (-6, 0, 12), "Jaw": (9, 0, 0),
              "Tail": (-5, 0, -10), "TailMid": (0, 0, -13),
              "TailMid2": (0, 0, -16), "TailTip": (0, 0, -19),
              "UpperArm.L": (10, -14, 0), "Forearm.L": (-21, 0, 0),
              "UpperArm.R": (-8, 14, 0), "Forearm.R": (-27, 0, 0),
              "Thigh.L": (-3, 0, 6), "Shin.L": (6, 0, 0),
              "Thigh.R": (2, 0, -6), "Shin.R": (5, 0, 0)},
         (-0.07, 0.02, 0.03)),
        (64, {"Hips": (1, 0, -1), "Spine": (4, 0, -1), "Chest": (8, 0, -2),
              "Neck": (-5, 0, -3), "Head": (-9, 0, -6), "Jaw": (15, 0, 0),
              "Tail": (-7, 0, 8), "TailMid": (0, 0, 11),
              "TailMid2": (0, 0, 14), "TailTip": (0, 0, 17),
              "UpperArm.L": (-6, -17, 0), "Forearm.L": (-33, 0, 0),
              "UpperArm.R": (8, 17, 0), "Forearm.R": (-23, 0, 0),
              "Thigh.L": (-2, 0, 6), "Shin.L": (6, 0, 0),
              "Thigh.R": (3, 0, -6), "Shin.R": (5, 0, 0)},
         (0.06, 0.05, 0.04)),
        (85, {"Hips": (0, 0, 1), "Spine": (2, 0, 0), "Chest": (4, 0, 1),
              "Neck": (-3, 0, 3), "Head": (-5, 0, 7), "Jaw": (6, 0, 0),
              "Tail": (-4, 0, -7), "TailMid": (0, 0, -9),
              "TailMid2": (0, 0, -11), "TailTip": (0, 0, -13),
              "UpperArm.L": (7, -13, 0), "Forearm.L": (-24, 0, 0),
              "UpperArm.R": (-5, 13, 0), "Forearm.R": (-18, 0, 0),
              "Thigh.L": (-3, 0, 6), "Shin.L": (6, 0, 0),
              "Thigh.R": (3, 0, -6), "Shin.R": (5, 0, 0)}, (0, 0, 0.02))])
    monster_clips = {"Idle": idle, "Walk": walk, "Stagger": stagger,
                     "Kneel": kneel, "Hurt": hurt, "Attack": attack,
                     "Attack_Swipe_L": swipe_l, "Attack_Swipe_R": swipe_r,
                     "Attack_Stomp": stomp, "Attack_Bite": bite,
                     "Attack_TailSweep": tail_sweep, "Roar": roar,
                     "Death": death, "Throw": throw, "Climb": climb,
                     "Enrage": enrage}
    with_secondary(monster_clips, {
        "Ear.L": ("Head", -0.8, -1.1, 3.0, 0.22, -6.0, 0.0),
        "Ear.R": ("Head", -0.8, -1.1, 3.0, 0.22, -6.0, 0.0),
        "Toe.L": ("Foot.L", -0.4, -0.3, 1.5, 0.3, 0.0, 0.0),
        "Toe.R": ("Foot.R", -0.4, -0.3, 1.5, 0.3, 0.0, 0.0),
        "Hand.L": ("Forearm.L", -0.30, -0.35, 1.4, 0.28, 0.0, 0.0),
        "Hand.R": ("Forearm.R", -0.30, -0.35, 1.4, 0.28, 0.0, 0.0),
    }, [b.name for b in arm.data.bones])
    clips = add_clips(arm, monster_clips)
    arm.animation_data.action = bpy.data.actions["Walk"]
    bpy.context.scene.frame_set(1)
    export_glb("giant_monster", [arm, body],
               os.path.join(MODELS, "giant_monster.glb"),
               armature=arm, clips=clips, blend_name="giant_monster.blend",
               forward_godot="+Z", child_yaw_rad=0.0)


# ------------------------------------------------------------- Rigged NPCs

def npc_clips():
    idle = [(1, {"Chest": (2, 0, 0), "Head": (0, 0, 3),
                 "UpperArm.L": (-3, -4, 0), "UpperArm.R": (3, 4, 0),
                 "Forearm.L": (-12, 0, 0), "Forearm.R": (-9, 0, 0)},
             (0, 0, 0)),
            (17, {"Chest": (4, 0, 0), "Head": (-2, 0, -4),
                  "UpperArm.L": (4, -4, 0), "UpperArm.R": (-4, 4, 0),
                  "Forearm.L": (-8, 0, 0), "Forearm.R": (-14, 0, 0)},
             (0.012, 0, -0.014)),
            (33, {"Chest": (2, 0, 0), "Head": (0, 0, 3),
                  "UpperArm.L": (-3, -4, 0), "UpperArm.R": (3, 4, 0),
                  "Forearm.L": (-12, 0, 0), "Forearm.R": (-9, 0, 0)},
             (0, 0, 0))]
    fall = [(1, {"Chest": (4, 0, 0),
                 "Thigh.L": (-26, 0, 0), "Shin.L": (30, 0, 0),
                 "Thigh.R": (20, 0, 0), "Shin.R": (18, 0, 0),
                 "UpperArm.L": (24, -14, 0), "UpperArm.R": (-30, 14, 0)},
             (0, 0, 0)),
            (7, {"Hips": (18, 0, 7), "Chest": (24, 0, -8),
                 "Head": (-18, 0, 10),
                 "Thigh.L": (-48, 0, 6), "Shin.L": (66, 0, 0),
                 "Thigh.R": (34, 0, -7), "Shin.R": (24, 0, 0),
                 "UpperArm.L": (-128, -44, 0), "Forearm.L": (-30, 0, 0),
                 "UpperArm.R": (-96, 48, 0), "Forearm.R": (-44, 0, 0)},
             (0.05, -0.16, -0.10)),
            (13, {"Hips": (52, 0, 5), "Spine": (12, 0, -4),
                  "Chest": (16, 0, -6), "Head": (-24, 0, 8),
                  "Thigh.L": (-20, 0, 8), "Shin.L": (36, 0, 0),
                  "Thigh.R": (26, 0, -8), "Shin.R": (48, 0, 0),
                  "UpperArm.L": (-104, -52, 0), "Forearm.L": (-16, 0, 0),
                  "UpperArm.R": (-112, 54, 0), "Forearm.R": (-20, 0, 0)},
             (0.06, -0.34, -0.42)),
            (19, {"Hips": (74, 0, 4), "Spine": (8, 0, -3),
                  "Chest": (10, 0, -5), "Head": (-30, 0, 9),
                  "Thigh.L": (-12, 0, 9), "Shin.L": (28, 0, 0),
                  "Thigh.R": (30, 0, -9), "Shin.R": (40, 0, 0),
                  "UpperArm.L": (-96, -58, 0), "Forearm.L": (-12, 0, 0),
                  "UpperArm.R": (-100, 60, 0), "Forearm.R": (-14, 0, 0)},
             (0.06, -0.48, -0.62)),
            (27, {"Hips": (78, 0, 4), "Spine": (7, 0, -3),
                  "Chest": (9, 0, -5), "Head": (-34, 0, 11),
                  "Thigh.L": (-10, 0, 9), "Shin.L": (24, 0, 0),
                  "Thigh.R": (34, 0, -9), "Shin.R": (36, 0, 0),
                  "UpperArm.L": (-90, -60, 0), "Forearm.L": (-10, 0, 0),
                  "UpperArm.R": (-94, 62, 0), "Forearm.R": (-12, 0, 0)},
             (0.06, -0.52, -0.66))]
    phone = [(1, {"Chest": (10, 0, 0), "Head": (26, 0, -4),
                  "UpperArm.R": (-42, 8, 0), "Forearm.R": (-96, 0, 0),
                  "UpperArm.L": (-8, -6, 0), "Forearm.L": (-18, 0, 0)},
              (0, 0, -0.01)),
             (15, {"Chest": (12, 0, 2), "Head": (30, 0, 5),
                   "UpperArm.R": (-46, 8, 0), "Forearm.R": (-102, 0, 0),
                   "UpperArm.L": (-20, -10, 0), "Forearm.L": (-64, 0, 0)},
              (0.01, 0, -0.02)),
             (29, {"Chest": (10, 0, 0), "Head": (26, 0, -4),
                   "UpperArm.R": (-42, 8, 0), "Forearm.R": (-96, 0, 0),
                   "UpperArm.L": (-8, -6, 0), "Forearm.L": (-18, 0, 0)},
              (0, 0, -0.01))]
    chat = [(1, {"Chest": (3, 0, -6), "Head": (0, 0, 10),
                 "UpperArm.L": (-34, -22, 0), "Forearm.L": (-58, 0, 0),
                 "UpperArm.R": (-12, 14, 0), "Forearm.R": (-30, 0, 0)},
             (0, 0, 0)),
            (9, {"Chest": (5, 0, 6), "Head": (-4, 0, -12),
                 "UpperArm.L": (-14, -16, 0), "Forearm.L": (-34, 0, 0),
                 "UpperArm.R": (-44, 26, 0), "Forearm.R": (-72, 0, 0)},
             (0.015, 0, -0.015)),
            (17, {"Chest": (2, 0, -4), "Head": (8, 0, 14),
                  "UpperArm.L": (-52, -30, 0), "Forearm.L": (-44, 0, 0),
                  "UpperArm.R": (-20, 18, 0), "Forearm.R": (-52, 0, 0)},
             (-0.01, 0, -0.01)),
            (25, {"Chest": (3, 0, -6), "Head": (0, 0, 10),
                  "UpperArm.L": (-34, -22, 0), "Forearm.L": (-58, 0, 0),
                  "UpperArm.R": (-12, 14, 0), "Forearm.R": (-30, 0, 0)},
             (0, 0, 0))]
    wave = [(1, {"Chest": (2, 0, 0), "Head": (-6, 0, 0),
                 "UpperArm.L": (-156, -38, 0), "Forearm.L": (-18, 0, 0),
                 "UpperArm.R": (-156, 38, 0), "Forearm.R": (-18, 0, 0)},
             (0, 0, 0.02)),
            (7, {"Chest": (0, 0, -8), "Head": (-8, 0, 10),
                 "UpperArm.L": (-166, -58, 0), "Forearm.L": (-42, 0, 0),
                 "UpperArm.R": (-146, 20, 0), "Forearm.R": (-8, 0, 0),
                 "Thigh.L": (-18, 0, 4), "Shin.L": (26, 0, 0)},
             (0.03, 0, 0.07)),
            (13, {"Chest": (0, 0, 8), "Head": (-8, 0, -10),
                  "UpperArm.L": (-146, -20, 0), "Forearm.L": (-8, 0, 0),
                  "UpperArm.R": (-166, 58, 0), "Forearm.R": (-42, 0, 0),
                  "Thigh.R": (-18, 0, -4), "Shin.R": (26, 0, 0)},
             (-0.03, 0, 0.07)),
            (19, {"Chest": (2, 0, 0), "Head": (-6, 0, 0),
                  "UpperArm.L": (-156, -38, 0), "Forearm.L": (-18, 0, 0),
                  "UpperArm.R": (-156, 38, 0), "Forearm.R": (-18, 0, 0)},
             (0, 0, 0.02)),
            (25, {"Chest": (2, 0, 0), "Head": (-6, 0, 0),
                  "UpperArm.L": (-156, -38, 0), "Forearm.L": (-18, 0, 0),
                  "UpperArm.R": (-156, 38, 0), "Forearm.R": (-18, 0, 0)},
             (0, 0, 0.02))]
    point = [(1, {"Chest": (6, 0, -18), "Head": (-4, 0, 24),
                  "UpperArm.R": (-92, 6, 0), "Forearm.R": (-4, 0, 0),
                  "UpperArm.L": (28, -30, 0), "Forearm.L": (-24, 0, 0),
                  "Thigh.L": (-24, 0, 5), "Shin.L": (30, 0, 0),
                  "Thigh.R": (22, 0, -5), "Shin.R": (18, 0, 0)},
              (0, 0, -0.04)),
             (9, {"Chest": (8, 0, -22), "Head": (-6, 0, 28),
                  "UpperArm.R": (-98, 6, 0), "Forearm.R": (-2, 0, 0),
                  "UpperArm.L": (36, -36, 0), "Forearm.L": (-30, 0, 0)},
              (0.02, 0, -0.05)),
             (17, {"Chest": (6, 0, -18), "Head": (-4, 0, 24),
                   "UpperArm.R": (-92, 6, 0), "Forearm.R": (-4, 0, 0),
                   "UpperArm.L": (28, -30, 0), "Forearm.L": (-24, 0, 0)},
              (0, 0, -0.04))]
    return {
        "Idle": idle,
        "Walk": gait_keys(26, thigh_amp=30, shin_bend=40, arm_amp=26,
                          arm_bend=24, lean=5, bob=0.024, roll=3.4),
        "Run": gait_keys(19, thigh_amp=52, shin_bend=78, arm_amp=46,
                         arm_bend=62, lean=12, bob=0.05, roll=4.4),
        "Panic": gait_keys(17, thigh_amp=58, shin_bend=86, arm_amp=38,
                           arm_bend=30, lean=15, bob=0.065, roll=6.0,
                           arms_up=118, head_yaw=34),
        "Fall": fall,
        "Phone": phone,
        "Chat": chat,
        "Wave": wave,
        "Point": point,
    }


def build_npc(key, label, height, width, skin_c, top_c, bottom_c, hair_c,
              style):
    """One rigged civilian. style: cap, bun, headphones, hood, or vest."""
    clear_scene()
    skin = mat(label + "Skin", skin_c, 0.62)
    top = mat(label + "Top", top_c, 0.82)
    bottom = mat(label + "Bottom", bottom_c, 0.85)
    hair_m = mat(label + "Hair", hair_c, 0.72)
    white = mat(label + "White", (0.94, 0.94, 0.92), 0.65)
    dark = mat(label + "Dark", (0.07, 0.07, 0.09), 0.6)
    accent = mat(label + "Accent", (0.96, 0.42, 0.14), 0.7)
    h = height
    hip_z, chest_z = 0.50 * h, 0.68 * h
    shoulder_z, head_z = 0.76 * h, 0.88 * h
    head_r = 0.095 * h * (1.18 if style == "headphones" else 1.0)
    sx = 0.145 * h * width
    lx = 0.068 * h * width
    bones = [
        ("Hips", (0, 0, hip_z), (0, 0, hip_z + 0.09 * h), None),
        ("Spine", (0, 0, hip_z + 0.09 * h), (0, 0, chest_z), "Hips"),
        ("Chest", (0, 0, chest_z), (0, 0, shoulder_z + 0.03 * h), "Spine"),
        ("Head", (0, 0, shoulder_z), (0, 0, head_z + head_r), "Chest"),
    ]
    for side, s in (("L", 1), ("R", -1)):
        elbow = (sx + 0.055 * h * s, 0.01, shoulder_z - 0.17 * h)
        wrist = (sx + 0.085 * h * s, 0.02, shoulder_z - 0.33 * h)
        knee_z, ankle_z = 0.27 * h, 0.055 * h
        bones += [
            ("UpperArm." + side, (sx * s, 0, shoulder_z), elbow, "Chest"),
            ("Forearm." + side, elbow, wrist, "UpperArm." + side),
            ("Hand." + side, wrist,
             (wrist[0], wrist[1], wrist[2] - 0.09 * h),
             "Forearm." + side),
            ("Thigh." + side, (lx * s, 0, hip_z - 0.02 * h),
             (lx * s, 0, knee_z), "Hips"),
            ("Shin." + side, (lx * s, 0, knee_z), (lx * s, 0, ankle_z),
             "Thigh." + side),
            ("Foot." + side, (lx * s, 0, ankle_z),
             (lx * s, -0.10 * h, 0.03 * h), "Shin." + side),
        ]
    if style in ("cap", "vest"):
        bones.append(("Bag", (0.10 * h, 0.03, hip_z + 0.12 * h),
                      (0.17 * h, 0.04, hip_z - 0.08 * h), "Hips"))
        bones.append(("CapBrim", (0, -head_r * 0.55,
                                  head_z + head_r * 0.55),
                      (0, -head_r * 1.45, head_z + head_r * 0.42), "Head"))
    if style in ("headphones", "hood"):
        bones.append(("Backpack", (0, 0.10 * h, chest_z + 0.10 * h),
                      (0, 0.16 * h, chest_z - 0.10 * h), "Chest"))
    if style in ("bun", "hood"):
        bones.append(("HairTail", (0, head_r * 0.55, head_z + head_r * 0.75),
                      (0, head_r * 0.95, head_z - head_r * 0.85), "Head"))
    arm = build_armature(label + "Rig", bones)
    P = []
    torso_w = 0.27 * h * width
    P.append(box("Torso", (0, 0, (hip_z + shoulder_z) / 2 + 0.02 * h),
                 (torso_w, 0.155 * h, 0.34 * h), top, group="Chest",
                 bevel=0.035 * h))
    P.append(box("Pelvis", (0, 0, hip_z), (torso_w * 0.92, 0.145 * h,
                 0.15 * h), bottom, group="Hips", bevel=0.03 * h))
    if style == "bun":
        # Flared skirt cone over leggings: a clearly different silhouette.
        P.append(segment("Skirt", (0, 0, hip_z + 0.10 * h),
                         (0, 0, hip_z - 0.16 * h), 0.115 * h, 0.20 * h,
                         accent, group="Hips", verts=14))
        P.append(torus("Scarf", (0, 0, shoulder_z + 0.015 * h), 0.075 * h,
                       0.026 * h, white, group="Chest", rot=(D(86), 0, 0)))
        P.append(box("ScarfTail", (0.06 * h, 0.09 * h, chest_z),
                     (0.07 * h, 0.025 * h, 0.24 * h), white,
                     rot=(D(14), 0, D(-8)), group="HairTail",
                     bevel=0.012 * h))
    if style == "cap":
        P.append(box("JacketZip", (0, -0.082 * h, chest_z + 0.03 * h),
                     (0.018 * h, 0.014 * h, 0.24 * h), white, group="Chest"))
        P.append(box("MessengerBag", (0.16 * h, 0.03, hip_z + 0.02 * h),
                     (0.07 * h, 0.20 * h, 0.24 * h), accent, group="Bag",
                     bevel=0.02 * h))
        P.append(segment("BagStrap", (-0.10 * h, -0.085 * h,
                                      shoulder_z - 0.02 * h),
                         (0.15 * h, -0.06 * h, hip_z + 0.10 * h),
                         0.020 * h, 0.020 * h, dark, group="Chest", verts=6))
    if style == "headphones":
        P.append(box("Backpack", (0, 0.135 * h, chest_z + 0.02 * h),
                     (0.24 * h, 0.11 * h, 0.30 * h), accent,
                     group="Backpack", bevel=0.035 * h))
        P.append(box("HoodiePocket", (0, -0.085 * h, hip_z + 0.10 * h),
                     (0.16 * h, 0.03 * h, 0.09 * h), bottom, group="Spine",
                     bevel=0.015 * h))
    if style == "hood":
        P.append(box("Backpack", (0, 0.135 * h, chest_z + 0.02 * h),
                     (0.25 * h, 0.12 * h, 0.32 * h), accent,
                     group="Backpack", bevel=0.035 * h))
        P.append(box("HoodiePocket", (0, -0.085 * h, hip_z + 0.10 * h),
                     (0.17 * h, 0.03 * h, 0.10 * h), bottom, group="Spine",
                     bevel=0.015 * h))
        P.append(segment("HoodDrawstring", (-0.035 * h, -0.085 * h,
                                            shoulder_z - 0.02 * h),
                         (-0.045 * h, -0.095 * h, chest_z + 0.02 * h),
                         0.012 * h, 0.012 * h, white, group="Chest", verts=6))
        P.append(segment("HoodDrawstring", (0.035 * h, -0.085 * h,
                                            shoulder_z - 0.02 * h),
                         (0.045 * h, -0.095 * h, chest_z + 0.02 * h),
                         0.012 * h, 0.012 * h, white, group="Chest", verts=6))
    if style == "vest":
        for s in (1, -1):
            P.append(box("VestPanel", (0.068 * h * s, -0.082 * h,
                                       chest_z + 0.02 * h),
                         (0.115 * h, 0.025 * h, 0.30 * h), accent,
                         group="Chest", bevel=0.012 * h))
            P.append(box("VestStripe", (0.068 * h * s, -0.098 * h,
                                        chest_z - 0.02 * h),
                         (0.115 * h, 0.012 * h, 0.035 * h), white,
                         group="Chest"))
        P.append(box("Satchel", (0.16 * h, 0.03, hip_z + 0.02 * h),
                     (0.07 * h, 0.20 * h, 0.24 * h), bottom, group="Bag",
                     bevel=0.02 * h))
        P.append(segment("SatchelStrap", (-0.10 * h, -0.085 * h,
                                          shoulder_z - 0.02 * h),
                         (0.15 * h, -0.06 * h, hip_z + 0.10 * h),
                         0.020 * h, 0.020 * h, dark, group="Chest", verts=6))
    for side, s in (("L", 1), ("R", -1)):
        shoulder = (sx * s, 0, shoulder_z)
        elbow = (sx + 0.055 * h * s, 0.01, shoulder_z - 0.17 * h)
        wrist = (sx + 0.085 * h * s, 0.02, shoulder_z - 0.33 * h)
        P.append(sphere("Shoulder", shoulder, (0.058 * h,) * 3, top,
                        group="UpperArm." + side, seg=10, rings=8))
        P.append(segment("UpperArmMesh", shoulder, elbow, 0.048 * h,
                         0.040 * h, top, group="UpperArm." + side, verts=9))
        forearm_mat = skin if style != "cap" else top
        P.append(segment("ForearmMesh", elbow, wrist, 0.038 * h, 0.032 * h,
                         forearm_mat, group="Forearm." + side, verts=9))
        P.append(sphere("Hand", (wrist[0], wrist[1], wrist[2] - 0.035 * h),
                        (0.038 * h, 0.034 * h, 0.05 * h), skin,
                        group="Hand." + side, seg=9, rings=7))
        hip = (lx * s, 0, hip_z - 0.02 * h)
        knee = (lx * s, 0, 0.27 * h)
        ankle = (lx * s, 0, 0.055 * h)
        if style == "headphones":
            P.append(segment("ShortsLeg", hip, (lx * s, 0, 0.36 * h),
                             0.068 * h, 0.060 * h, bottom,
                             group="Thigh." + side, verts=9))
            P.append(segment("ThighSkin", (lx * s, 0, 0.38 * h), knee,
                             0.048 * h, 0.042 * h, skin,
                             group="Thigh." + side, verts=9))
        else:
            P.append(segment("ThighMesh", hip, knee, 0.062 * h, 0.050 * h,
                             bottom, group="Thigh." + side, verts=9))
        shin_mat = skin if style == "headphones" else bottom
        P.append(segment("ShinMesh", knee, ankle, 0.046 * h, 0.036 * h,
                         shin_mat, group="Shin." + side, verts=9))
        shoe_c = accent if style == "headphones" else white
        P.append(box("Shoe", (lx * s, -0.035 * h, 0.032 * h),
                     (0.085 * h, 0.17 * h, 0.06 * h), shoe_c,
                     group="Foot." + side, bevel=0.018 * h))
        P.append(box("Sole", (lx * s, -0.035 * h, 0.010 * h),
                     (0.09 * h, 0.18 * h, 0.022 * h), white,
                     group="Foot." + side))
    # Head, face, and per-variant hair or headgear.
    P.append(segment("Neck", (0, 0, shoulder_z), (0, 0, head_z - head_r * 0.6),
                     0.038 * h, 0.036 * h, skin, group="Head", verts=9))
    P.append(sphere("HeadMesh", (0, -0.004 * h, head_z),
                    (head_r * 0.92, head_r * 0.88, head_r), skin,
                    group="Head", seg=14, rings=11))
    for s in (1, -1):
        P.append(sphere("Eye", (head_r * 0.38 * s, -head_r * 0.84,
                                head_z + head_r * 0.08),
                        (0.013 * h, 0.009 * h, 0.018 * h), dark,
                        group="Head", seg=8, rings=6))
        P.append(sphere("Ear", (head_r * 0.92 * s, 0, head_z),
                        (0.022 * h, 0.028 * h, 0.034 * h), skin,
                        group="Head", seg=8, rings=6))
    P.append(box("Mouth", (0, -head_r * 0.86, head_z - head_r * 0.42),
                 (0.045 * h, 0.010 * h, 0.012 * h), dark, group="Head"))
    if style == "cap":
        P.append(sphere("Hair", (0, head_r * 0.22, head_z + head_r * 0.42),
                        (head_r * 0.96, head_r * 0.92, head_r * 0.72),
                        hair_m, group="Head", seg=14, rings=11))
        P.append(sphere("CapTop", (0, head_r * 0.05, head_z + head_r * 0.72),
                        (head_r * 1.0, head_r * 0.98, head_r * 0.55),
                        accent, group="Head", seg=14, rings=11))
        P.append(box("CapBrim", (0, -head_r * 1.25, head_z + head_r * 0.55),
                     (head_r * 1.5, head_r * 0.85, 0.016 * h), accent,
                     group="CapBrim", bevel=0.01 * h))
    elif style == "bun":
        P.append(sphere("Hair", (0, head_r * 0.30, head_z + head_r * 0.34),
                        (head_r * 1.0, head_r * 0.96, head_r * 0.94),
                        hair_m, group="Head", seg=14, rings=11))
        P.append(sphere("HairBun", (0, head_r * 0.78, head_z + head_r * 0.95),
                        (head_r * 0.48,) * 3, hair_m, group="HairTail",
                        seg=11, rings=9))
        for s in (1, -1):
            P.append(segment("HairFall", (head_r * 0.88 * s, head_r * 0.25,
                                          head_z + head_r * 0.5),
                             (head_r * 0.95 * s, head_r * 0.35,
                              head_z - head_r * 1.15), 0.030 * h, 0.024 * h,
                             hair_m, group="HairTail", verts=8))
            P.append(sphere("Earring", (head_r * 0.95 * s, -0.01,
                                        head_z - head_r * 0.38),
                            (0.014 * h,) * 3, accent, group="Head",
                            seg=8, rings=6))
    elif style == "hood":
        P.append(sphere("Hair", (0, head_r * 0.18, head_z + head_r * 0.40),
                        (head_r * 0.98, head_r * 0.94, head_r * 0.78),
                        hair_m, group="Head", seg=14, rings=11))
        P.append(torus("HoodRim", (0, head_r * 0.30, head_z + head_r * 0.10),
                       head_r * 1.02, 0.030 * h, top, group="Head",
                       rot=(D(78), 0, 0)))
        P.append(sphere("HoodBack", (0, head_r * 0.72, head_z + head_r * 0.28),
                        (head_r * 0.92, head_r * 0.62, head_r * 1.0),
                        top, group="HairTail", seg=12, rings=9))
        P.append(box("HoodTail", (0, head_r * 0.95, head_z - head_r * 0.75),
                     (head_r * 1.15, 0.035 * h, head_r * 1.25), top,
                     rot=(D(12), 0, 0), group="HairTail",
                     bevel=0.014 * h))
    elif style == "vest":
        P.append(sphere("Hair", (0, head_r * 0.20, head_z + head_r * 0.42),
                        (head_r * 0.96, head_r * 0.92, head_r * 0.70),
                        hair_m, group="Head", seg=14, rings=11))
        P.append(sphere("HardHat", (0, 0, head_z + head_r * 0.62),
                        (head_r * 1.08, head_r * 1.05, head_r * 0.62),
                        accent, group="Head", seg=14, rings=10))
        P.append(box("HardHatBrim", (0, -head_r * 0.95,
                                     head_z + head_r * 0.48),
                     (head_r * 1.9, head_r * 1.15, 0.018 * h), accent,
                     group="CapBrim", bevel=0.01 * h))
        P.append(box("HardHatRidge", (0, 0, head_z + head_r * 1.18),
                     (0.035 * h, head_r * 1.5, 0.030 * h), accent,
                     group="Head"))
    else:
        # Curly hair puffs plus chunky headphones.
        for dx, dy, dz, r in ((0, 0.1, 0.95, 0.62), (-0.62, 0.05, 0.72, 0.5),
                              (0.62, 0.05, 0.72, 0.5), (-0.35, -0.42, 0.78, 0.46),
                              (0.35, -0.42, 0.78, 0.46), (0, 0.62, 0.72, 0.52)):
            P.append(sphere("HairPuff", (head_r * dx, head_r * dy,
                                         head_z + head_r * dz),
                            (head_r * r,) * 3, hair_m, group="Head",
                            seg=10, rings=8))
        band = torus("HeadphoneBand", (0, 0, head_z + head_r * 0.18),
                     head_r * 1.08, 0.020 * h, dark, group="Head",
                     rot=(0, D(90), 0))
        P.append(band)
        for s in (1, -1):
            P.append(segment("HeadphoneCup", (head_r * 1.02 * s, 0, head_z),
                             (head_r * 1.22 * s, 0, head_z), head_r * 0.52,
                             head_r * 0.52, accent, group="Head", verts=12))
    body = join_parts(P, label)
    smooth_skin(body, arm, blend_scale=0.62, min_radius=0.05,
                max_radius=0.19)
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    body.parent = arm
    npc_clip_map = npc_clips()
    with_secondary(npc_clip_map, {
        "Bag": ("Hips", -1.1, -1.4, 4.0, 0.36, 4.0, 0.0),
        "Backpack": ("Chest", -0.55, -0.8, 1.4, 0.30, 0.0, 0.0),
        "HairTail": ("Head", -0.9, -1.2, 4.5, 0.40, 4.0, 0.0),
        "CapBrim": ("Head", -0.35, -0.5, 1.2, 0.5, 0.0, 0.0),
        "Hand.L": ("Forearm.L", -0.32, -0.4, 1.6, 0.45, 0.0, 0.0),
        "Hand.R": ("Forearm.R", -0.32, -0.4, 1.6, 0.45, 0.0, 0.0),
    }, [b.name for b in arm.data.bones])
    clips = add_clips(arm, npc_clip_map)
    arm.animation_data.action = bpy.data.actions["Idle"]
    bpy.context.scene.frame_set(1)
    export_glb(key, [arm, body], os.path.join(MODELS, key + ".glb"),
               armature=arm, clips=clips, blend_name=key + ".blend",
               forward_godot="+Z", child_yaw_rad=math.pi)


def build_npcs():
    build_npc("npc_a", "NPC_A_Rigged", 1.78, 1.02, (0.72, 0.45, 0.30),
              (0.08, 0.42, 0.78), (0.14, 0.16, 0.30), (0.08, 0.06, 0.05),
              "cap")
    build_npc("npc_b", "NPC_B_Rigged", 1.66, 0.94, (0.45, 0.28, 0.18),
              (0.88, 0.62, 0.10), (0.20, 0.22, 0.28), (0.05, 0.04, 0.04),
              "bun")
    build_npc("npc_c", "NPC_C_Rigged", 1.42, 1.08, (0.82, 0.56, 0.38),
              (0.16, 0.72, 0.42), (0.85, 0.30, 0.22), (0.10, 0.07, 0.05),
              "headphones")
    build_npc("npc_d", "NPC_D_Rigged", 1.70, 0.92, (0.58, 0.38, 0.26),
              (0.42, 0.24, 0.72), (0.18, 0.20, 0.30), (0.12, 0.08, 0.16),
              "hood")
    build_npc("npc_e", "NPC_E_Rigged", 1.74, 1.14, (0.86, 0.62, 0.44),
              (0.20, 0.34, 0.52), (0.30, 0.30, 0.34), (0.42, 0.28, 0.16),
              "vest")


# ------------------------------------------------------------------ Weapons

def weapon_materials():
    return {
        "gunmetal": mat("Gunmetal", (0.13, 0.14, 0.16), 0.42, metallic=0.65),
        "steel": mat("Steel", (0.55, 0.58, 0.62), 0.32, metallic=0.8),
        "olive": mat("Olive", (0.28, 0.34, 0.18), 0.75),
        "tan": mat("Tan", (0.62, 0.48, 0.30), 0.8),
        "wood": mat("Wood", (0.42, 0.24, 0.11), 0.82),
        "dark": mat("WeaponDark", (0.05, 0.05, 0.06), 0.55),
        "red": mat("WeaponRed", (0.78, 0.10, 0.10), 0.55),
        "yellow": mat("WeaponYellow", (1.0, 0.72, 0.05), 0.55),
        "blue": mat("WeaponBlue", (0.06, 0.24, 0.72), 0.55),
        "cyan": mat("LaserCyan", (0.1, 0.85, 0.95), 0.2,
                    emission=(0.05, 0.8, 1.0), emission_strength=3.5),
        "orange": mat("WeaponOrange", (0.95, 0.45, 0.05), 0.55),
        "white": mat("WeaponWhite", (0.92, 0.92, 0.90), 0.6),
        "violet": mat("RailViolet", (0.42, 0.22, 0.95), 0.25,
                      emission=(0.45, 0.2, 1.0), emission_strength=2.8),
        "ice": mat("CryoIce", (0.55, 0.88, 1.0), 0.18,
                   emission=(0.25, 0.75, 1.0), emission_strength=2.2),
        "green": mat("GrenadeGreen", (0.24, 0.62, 0.22), 0.6),
    }


def grip(P, m, loc=(0, 0.02, -0.10), tilt=D(18)):
    P.append(box("Grip", loc, (0.055, 0.075, 0.20), m["dark"],
                 rot=(tilt, 0, 0), bevel=0.015))
    P.append(torus("TriggerGuard", (0, -0.055, -0.055), 0.045, 0.008,
                   m["gunmetal"], rot=(0, D(90), 0)))


def build_bazooka(m):
    P = []
    P.append(cyl_y("Tube", (0, -0.22, 0.06), 0.095, 1.12, m["olive"],
                   verts=16))
    P.append(cyl_y("MuzzleFlare", (0, -0.82, 0.06), 0.095, 0.14,
                   m["gunmetal"], verts=16, radius2=0.135))
    P.append(cyl_y("RearCone", (0, 0.40, 0.06), 0.13, 0.16, m["gunmetal"],
                   verts=16, radius2=0.095))
    P.append(cyl_y("Warhead", (0, -0.86, 0.06), 0.062, 0.10, m["orange"],
                   verts=12, radius2=0.012))
    for y in (-0.55, -0.05, 0.28):
        P.append(torus("TubeBand", (0, y, 0.06), 0.10, 0.016, m["tan"]))
    P.append(box("Sight", (0, -0.28, 0.20), (0.045, 0.16, 0.07),
                 m["gunmetal"], bevel=0.01))
    P.append(box("SightGlass", (0, -0.37, 0.20), (0.05, 0.015, 0.045),
                 m["cyan"]))
    P.append(box("ShoulderPad", (0, 0.18, -0.045), (0.13, 0.30, 0.05),
                 m["dark"], bevel=0.015))
    P.append(star_prism("SideStar", (0.098, -0.22, 0.06), 0.062, 0.015,
                        m["yellow"]))
    # Rotate the star to lie on the tube side.
    P[-1].rotation_euler = Euler((0, D(90), 0))
    grip(P, m, (0, 0.05, -0.10))
    P.append(box("FrontGrip", (0, -0.42, -0.07), (0.05, 0.06, 0.16),
                 m["dark"], rot=(D(-14), 0, 0), bevel=0.012))
    return join_parts(P, "Bazooka")


def build_rocket_launcher(m):
    P = []
    P.append(box("LauncherBody", (0, -0.18, 0.08), (0.30, 0.92, 0.34),
                 m["gunmetal"], bevel=0.035))
    P.append(box("TopRail", (0, -0.20, 0.29), (0.10, 0.70, 0.06), m["dark"]))
    for sx in (1, -1):
        for sz in (1, -1):
            x, z = 0.082*sx, 0.08 + 0.088*sz
            P.append(cyl_y("RocketTube", (x, -0.62, z), 0.068, 0.22,
                           m["steel"], verts=14))
            P.append(cyl_y("RocketTip", (x, -0.74, z), 0.052, 0.13,
                           m["red"], verts=12, radius2=0.010))
            P.append(cyl_y("RocketBody", (x, -0.66, z), 0.052, 0.08,
                           m["white"], verts=12))
    P.append(box("RearPlate", (0, 0.30, 0.08), (0.34, 0.06, 0.38), m["olive"],
                 bevel=0.02))
    P.append(box("SideBox", (0.19, -0.05, 0.02), (0.07, 0.34, 0.20),
                 m["olive"], bevel=0.015))
    P.append(box("AmmoLight", (0.23, -0.18, 0.10), (0.015, 0.05, 0.05),
                 m["cyan"]))
    P.append(box("Scope", (0, -0.34, 0.37), (0.07, 0.24, 0.09),
                 m["gunmetal"], bevel=0.015))
    grip(P, m, (0, 0.10, -0.16))
    P.append(box("CarryHandle", (0, 0.08, 0.34), (0.05, 0.34, 0.05),
                 m["dark"]))
    return join_parts(P, "RocketLauncher")


def build_laser(m):
    P = []
    P.append(tapered_box("LaserBody", (0, -0.18, 0.05), (0.13, 0.20),
                         (0.09, 0.14), 0.62, m["white"],
                         top_offset=(0, -0.02)))
    # tapered_box tapers in Z; rotate so the taper runs along the barrel.
    P[-1].rotation_euler = Euler((D(90), 0, 0))
    P.append(box("LaserCore", (0, -0.20, 0.05), (0.145, 0.34, 0.07),
                 m["cyan"], bevel=0.015))
    P.append(cyl_y("Emitter", (0, -0.58, 0.05), 0.075, 0.20, m["blue"],
                   verts=14, radius2=0.045))
    P.append(sphere("EmitterOrb", (0, -0.70, 0.05), (0.052, 0.052, 0.052),
                    m["cyan"], seg=12, rings=10))
    P.append(torus("EmitterRing", (0, -0.64, 0.05), 0.085, 0.014,
                   m["yellow"]))
    for s in (1, -1):
        P.append(box("Fin", (0.10*s, 0.10, 0.10), (0.02, 0.24, 0.20),
                     m["blue"], rot=(0, 0, D(24*s)), bevel=0.008))
        P.append(cyl_y("PowerCell", (0.075*s, -0.02, -0.045), 0.032, 0.30,
                       m["cyan"], verts=10))
    P.append(box("TopFin", (0, -0.05, 0.20), (0.025, 0.36, 0.10), m["blue"],
                 bevel=0.008))
    P.append(star_prism("LaserStar", (0.072, -0.28, 0.08), 0.045, 0.012,
                        m["yellow"]))
    P[-1].rotation_euler = Euler((0, D(90), 0))
    grip(P, m, (0, 0.08, -0.12))
    return join_parts(P, "LaserBlaster")


def build_sniper(m):
    P = []
    P.append(box("Receiver", (0, -0.05, 0.02), (0.085, 0.52, 0.13),
                 m["gunmetal"], bevel=0.02))
    P.append(cyl_y("Barrel", (0, -0.72, 0.055), 0.026, 0.85, m["steel"],
                   verts=12))
    P.append(cyl_y("MuzzleBrake", (0, -1.16, 0.055), 0.042, 0.14,
                   m["gunmetal"], verts=12))
    P.append(box("Handguard", (0, -0.42, 0.01), (0.095, 0.42, 0.11),
                 m["olive"], bevel=0.02))
    P.append(cyl_y("Scope", (0, -0.08, 0.16), 0.038, 0.34, m["dark"],
                   verts=12))
    P.append(cyl_y("ScopeLens", (0, -0.26, 0.16), 0.042, 0.03, m["cyan"],
                   verts=12))
    P.append(box("ScopeMount", (0, -0.08, 0.105), (0.04, 0.16, 0.05),
                 m["gunmetal"]))
    P.append(box("Stock", (0, 0.34, -0.015), (0.075, 0.34, 0.16), m["olive"],
                 rot=(D(8), 0, 0), bevel=0.025))
    P.append(box("CheekRest", (0, 0.28, 0.075), (0.09, 0.24, 0.05),
                 m["dark"], bevel=0.015))
    P.append(box("Magazine", (0, -0.16, -0.11), (0.06, 0.11, 0.20),
                 m["gunmetal"], rot=(D(-12), 0, 0), bevel=0.012))
    for s in (1, -1):
        P.append(segment("BipodLeg", (0.03*s, -0.55, -0.04),
                         (0.16*s, -0.62, -0.34), 0.014, 0.011, m["steel"],
                         verts=8))
    grip(P, m, (0, 0.10, -0.11))
    return join_parts(P, "SniperRifle")


def build_shotgun(m):
    P = []
    P.append(cyl_y("ShotgunBarrel", (0, -0.48, 0.075), 0.042, 0.78,
                   m["steel"], verts=14))
    P.append(cyl_y("MagTube", (0, -0.42, 0.005), 0.032, 0.68,
                   m["gunmetal"], verts=12))
    P.append(cyl_y("Pump", (0, -0.40, 0.005), 0.052, 0.30, m["wood"],
                   verts=12))
    for i in range(4):
        P.append(torus("PumpGroove", (0, -0.51 + i*0.075, 0.005), 0.054,
                       0.007, m["dark"]))
    P.append(box("ShotgunReceiver", (0, 0.02, 0.03), (0.095, 0.34, 0.15),
                  m["gunmetal"], bevel=0.02))
    P.append(box("ShotgunStock", (0, 0.36, -0.02), (0.085, 0.38, 0.19),
                  m["wood"], rot=(D(10), 0, 0), bevel=0.03))
    P.append(sphere("BeadSight", (0, -0.84, 0.13), (0.016, 0.016, 0.016),
                    m["orange"], seg=8, rings=6))
    for i in range(4):
        P.append(cyl_y("Shell", (0.062, 0.10 - i*0.055, -0.02), 0.020, 0.045,
                       m["red"], verts=8))
    grip(P, m, (0, 0.14, -0.11))
    return join_parts(P, "Shotgun")


def build_bow(m):
    P = []
    # Curved limbs in the XZ plane, belly toward +Y, tips swept forward.
    pts = [(0, -0.30, 0.78), (0, -0.16, 0.58), (0, -0.05, 0.34),
           (0, 0.0, 0.10), (0, 0.0, -0.10), (0, -0.05, -0.34),
           (0, -0.16, -0.58), (0, -0.30, -0.78)]
    radii = [0.020, 0.030, 0.038, 0.042, 0.042, 0.038, 0.030, 0.020]
    for i in range(len(pts) - 1):
        P.append(segment("BowLimb", pts[i], pts[i+1], radii[i], radii[i+1],
                         m["wood"], verts=8))
    P.append(cyl_y("BowGrip", (0, 0, 0), 0.048, 0.10, m["dark"], verts=10))
    P[-1].rotation_euler = Euler((D(90), 0, 0))
    for tip in (pts[0], pts[-1]):
        P.append(sphere("BowTip", tip, (0.035, 0.035, 0.035), m["yellow"],
                        seg=8, rings=6))
        P.append(segment("BowString", tip, (0, 0.16, 0), 0.006, 0.006,
                         m["white"], verts=5))
    # Nocked arrow pointing -Y.
    P.append(cyl_y("ArrowShaft", (0.035, -0.28, 0), 0.011, 0.85, m["tan"],
                   verts=8))
    P.append(cyl_y("ArrowHead", (0.035, -0.75, 0), 0.030, 0.11, m["steel"],
                   verts=8, radius2=0.004))
    for a in (0, 120, 240):
        P.append(box("Fletching", (0.035, 0.10, 0), (0.006, 0.13, 0.075),
                     m["red"], rot=(D(a), 0, 0)))
    P.append(star_prism("BowStar", (0.05, 0, 0.16), 0.045, 0.012,
                        m["yellow"]))
    P[-1].rotation_euler = Euler((0, D(90), 0))
    return join_parts(P, "Bow")


def build_sword(m):
    P = []
    # Blade along -Y: tapered flat prism with a glowing edge.
    verts = [(-0.055, 0, -0.012), (0.055, 0, -0.012), (0.055, 0, 0.012),
             (-0.055, 0, 0.012),
             (-0.038, -0.78, -0.008), (0.038, -0.78, -0.008),
             (0.038, -0.78, 0.008), (-0.038, -0.78, 0.008),
             (0, -0.98, 0)]
    faces = [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7),
             (4, 5, 8), (5, 6, 8), (6, 7, 8), (7, 4, 8), (0, 3, 2, 1)]
    P.append(custom_mesh("Blade", verts, faces, m["steel"]))
    P.append(box("BladeFuller", (0, -0.38, 0.014), (0.018, 0.70, 0.006),
                 m["cyan"]))
    P.append(box("Guard", (0, 0.035, 0), (0.30, 0.045, 0.055), m["yellow"],
                 bevel=0.012))
    for s in (1, -1):
        P.append(sphere("GuardTip", (0.16*s, 0.035, 0), (0.032, 0.032, 0.032),
                        m["yellow"], seg=8, rings=6))
    P.append(cyl_y("SwordGrip", (0, 0.16, 0), 0.034, 0.22, m["blue"],
                   verts=10))
    for i in range(3):
        P.append(torus("GripWrap", (0, 0.09 + i*0.07, 0), 0.037, 0.008,
                       m["dark"]))
    P.append(star_prism("PommelStar", (0, 0.32, 0), 0.065, 0.035,
                        m["yellow"]))
    return join_parts(P, "StarSword")


def build_minigun(m):
    P = []
    P.append(box("MinigunBody", (0, -0.08, 0.04), (0.30, 0.62, 0.34),
                 m["gunmetal"], bevel=0.035))
    P.append(cyl_y("BarrelHub", (0, -0.48, 0.04), 0.17, 0.18, m["dark"],
                   verts=16))
    for i in range(6):
        a = math.tau * i / 6.0
        x, z = math.sin(a) * 0.105, 0.04 + math.cos(a) * 0.105
        P.append(cyl_y("MinigunBarrel", (x, -0.82, z), 0.030, 0.72,
                       m["steel"], verts=10))
        P.append(cyl_y("MinigunMuzzle", (x, -1.18, z), 0.040, 0.10,
                       m["gunmetal"], verts=10))
    for y in (-0.58, -0.98):
        P.append(torus("BarrelRing", (0, y, 0.04), 0.155, 0.020, m["yellow"]))
    P.append(box("AmmoDrum", (0.27, 0.02, -0.18), (0.24, 0.42, 0.36),
                 m["olive"], bevel=0.035))
    P.append(box("BeltGuide", (0.17, -0.08, 0.02), (0.16, 0.34, 0.10),
                 m["dark"], rot=(0, 0, D(-18)), bevel=0.015))
    for i in range(5):
        P.append(cyl_y("BeltRound", (0.20, -0.20 + i * 0.07, -0.03),
                       0.026, 0.11, m["yellow"], verts=8))
    P.append(box("TopHandle", (0, -0.02, 0.29), (0.07, 0.42, 0.06), m["dark"]))
    P.append(box("MotorBox", (0, 0.28, 0.02), (0.34, 0.24, 0.36),
                 m["red"], bevel=0.03))
    grip(P, m, (0, 0.16, -0.18))
    P.append(box("FrontGrip", (0, -0.34, -0.20), (0.06, 0.07, 0.24),
                 m["dark"], rot=(D(-12), 0, 0), bevel=0.012))
    return join_parts(P, "Minigun")


def build_grenade_launcher(m):
    P = []
    P.append(cyl_y("GrenadeTube", (0, -0.34, 0.08), 0.125, 0.82, m["olive"],
                   verts=16))
    P.append(cyl_y("GrenadeMuzzle", (0, -0.78, 0.08), 0.145, 0.13,
                   m["gunmetal"], verts=16, radius2=0.125))
    P.append(sphere("LoadedGrenade", (0, -0.82, 0.08), (0.085, 0.10, 0.085),
                    m["green"], seg=12, rings=10))
    drum = cyl_y("GrenadeDrum", (0, -0.02, -0.13), 0.25, 0.20, m["gunmetal"],
                 verts=18)
    drum.rotation_euler = Euler((0, D(90), 0))
    P.append(drum)
    for i in range(6):
        a = math.tau * i / 6.0
        P.append(sphere("DrumGrenade", (0.115, -0.02 + math.sin(a) * 0.16,
                                        -0.13 + math.cos(a) * 0.16),
                        (0.055, 0.055, 0.055), m["green"], seg=10, rings=8))
    P.append(box("GrenadeReceiver", (0, 0.18, 0.02), (0.18, 0.42, 0.28),
                 m["gunmetal"], bevel=0.03))
    P.append(box("LeafSight", (0, -0.48, 0.27), (0.035, 0.05, 0.20), m["dark"]))
    P.append(box("SightBar", (0, -0.48, 0.36), (0.20, 0.035, 0.035),
                 m["yellow"]))
    P.append(box("Stock", (0, 0.48, -0.02), (0.11, 0.34, 0.22), m["tan"],
                 rot=(D(8), 0, 0), bevel=0.03))
    grip(P, m, (0, 0.22, -0.18))
    return join_parts(P, "GrenadeLauncher")


def build_railgun(m):
    P = []
    P.append(box("RailBody", (0, -0.16, 0.03), (0.20, 0.88, 0.26),
                 m["gunmetal"], bevel=0.035))
    for s in (1, -1):
        P.append(box("Rail", (0.085 * s, -0.72, 0.08), (0.035, 0.78, 0.07),
                     m["steel"], bevel=0.01))
        P.append(box("RailGlow", (0.085 * s, -0.72, 0.03), (0.018, 0.72, 0.025),
                     m["violet"]))
    for i in range(4):
        P.append(torus("RailCoil", (0, -0.92 + i * 0.24, 0.05), 0.17, 0.028,
                       m["violet"]))
    P.append(cyl_y("RailSlug", (0, -1.12, 0.05), 0.045, 0.24, m["white"],
                   verts=10, radius2=0.012))
    P.append(sphere("Capacitor", (0, 0.18, 0.22), (0.13, 0.13, 0.13),
                    m["violet"], seg=14, rings=10))
    for s in (1, -1):
        P.append(cyl_y("SideCell", (0.17 * s, -0.05, -0.08), 0.055, 0.48,
                       m["violet"], verts=12))
    P.append(box("RailScope", (0, -0.28, 0.25), (0.07, 0.30, 0.09), m["dark"],
                 bevel=0.015))
    P.append(box("RailStock", (0, 0.42, -0.02), (0.13, 0.36, 0.24), m["dark"],
                 rot=(D(7), 0, 0), bevel=0.03))
    grip(P, m, (0, 0.18, -0.18))
    return join_parts(P, "Railgun")


def build_cryo_cannon(m):
    P = []
    P.append(box("CryoBody", (0, -0.12, 0.03), (0.27, 0.72, 0.34),
                 m["white"], bevel=0.045))
    P.append(cyl_y("CryoNozzle", (0, -0.62, 0.05), 0.17, 0.34, m["steel"],
                   verts=16, radius2=0.10))
    P.append(torus("FrostRing", (0, -0.78, 0.05), 0.14, 0.025, m["ice"]))
    for i in range(6):
        a = math.tau * i / 6.0
        P.append(spike("IceFin", (math.sin(a) * 0.15, -0.52,
                                  0.05 + math.cos(a) * 0.15),
                       (math.sin(a) * 0.24, -0.82, 0.05 + math.cos(a) * 0.24),
                       0.035, m["ice"], verts=7))
    for s in (1, -1):
        P.append(cyl_y("CryoTank", (0.22 * s, 0.02, -0.05), 0.105, 0.58,
                       m["ice"], verts=14))
        P.append(sphere("TankCap", (0.22 * s, -0.30, -0.05),
                        (0.105, 0.105, 0.105), m["steel"], seg=12, rings=8))
        P.append(segment("CryoPipe", (0.18 * s, -0.28, -0.02),
                         (0.07 * s, -0.48, 0.04), 0.028, 0.028, m["steel"],
                         verts=8))
    P.append(box("CryoGauge", (0.15, -0.24, 0.16), (0.025, 0.16, 0.10),
                 m["cyan"]))
    P.append(box("CryoStock", (0, 0.42, -0.02), (0.15, 0.34, 0.26), m["blue"],
                 rot=(D(7), 0, 0), bevel=0.03))
    grip(P, m, (0, 0.18, -0.20))
    return join_parts(P, "CryoCannon")


def build_weapons():
    builders = [("bazooka", build_bazooka),
                ("rocket_launcher", build_rocket_launcher),
                ("laser", build_laser),
                ("sniper", build_sniper),
                ("shotgun", build_shotgun),
                ("bow", build_bow),
                ("sword", build_sword),
                ("minigun", build_minigun),
                ("grenade_launcher", build_grenade_launcher),
                ("railgun", build_railgun),
                ("cryo_cannon", build_cryo_cannon)]
    for key, builder in builders:
        clear_scene()
        m = weapon_materials()
        obj = builder(m)
        export_glb("weapon_" + key, [obj],
                   os.path.join(WEAPONS, key + ".glb"),
                   blend_name="weapon_" + key + ".blend",
                   forward_godot="+Z muzzle", child_yaw_rad=math.pi)


# ----------------------------------------------------------------- City kit

def city_materials():
    glass_tall = glass_facade_textures("glass_tower", 8, 16, seed=307,
                                       lit_ratio=0.08)
    glass_mid = glass_facade_textures("glass_midrise", 7, 10, seed=313,
                                      lit_ratio=0.11,
                                      tint=(0.42, 0.56, 0.66))
    store = storefront_texture()
    stone = masonry_texture("stone_facade", (0.52, 0.55, 0.58),
                            (0.34, 0.36, 0.39), seed=317, rows=12, cols=5)
    brick = masonry_texture("brick_muted", (0.46, 0.32, 0.27),
                            (0.55, 0.53, 0.50), seed=331, rows=22, cols=6)
    concrete = concrete_texture("concrete_panel", (0.58, 0.59, 0.60),
                                seed=337, panels=2)
    concrete_dark = concrete_texture("concrete_dark", (0.36, 0.37, 0.39),
                                     seed=347, panels=2)
    sidewalk = concrete_texture("sidewalk_slab", (0.56, 0.56, 0.55),
                                seed=353, panels=4)
    asphalt = asphalt_texture()
    bark = bark_texture()
    leaves = leaf_card_texture(
        "leaves_broadleaf",
        [(0.13, 0.42, 0.16), (0.20, 0.55, 0.20), (0.30, 0.64, 0.24),
         (0.10, 0.34, 0.14), (0.42, 0.68, 0.26)], seed=359)
    leaves_light = leaf_card_texture(
        "leaves_light",
        [(0.24, 0.58, 0.22), (0.36, 0.70, 0.28), (0.16, 0.48, 0.18),
         (0.52, 0.74, 0.30)], seed=367, count=460)
    blossom = leaf_card_texture(
        "leaves_blossom",
        [(0.96, 0.62, 0.74), (0.98, 0.76, 0.84), (0.92, 0.48, 0.62),
         (0.35, 0.62, 0.30), (0.98, 0.88, 0.90)], seed=373, count=560)
    pine = leaf_card_texture(
        "leaves_pine",
        [(0.08, 0.30, 0.16), (0.12, 0.40, 0.20), (0.18, 0.48, 0.24),
         (0.06, 0.24, 0.13)], seed=379, count=700, needle=True)
    palm = leaf_card_texture(
        "leaves_palm",
        [(0.16, 0.52, 0.24), (0.26, 0.64, 0.28), (0.12, 0.42, 0.20),
         (0.44, 0.70, 0.30)], seed=383, count=420, needle=True)
    panel_paint = vehicle_paint_textures("vehicle_panel_paint",
                                         (1.0, 1.0, 1.0), seed=401)

    def paint_mat(name, prefix, tint, seed):
        albedo = vehicle_paint_textures(prefix, tint, seed=seed)["albedo"]
        return tex_mat(name, albedo, 0.28, metallic=0.45,
                       normal=panel_paint["normal"],
                       rough_image=panel_paint["rough"],
                       normal_strength=0.40, clearcoat=0.7,
                       clearcoat_roughness=0.12)

    return {
        "car_paint": paint_mat("CarPaint", "vehicle_car_paint",
                               (0.88, 0.30, 0.20), 401),
        "taxi_paint": paint_mat("TaxiPaint", "vehicle_taxi_paint",
                                (0.96, 0.62, 0.06), 409),
        "van_paint": paint_mat("VanPaint", "vehicle_van_paint",
                               (0.90, 0.91, 0.92), 419),
        "bus_paint": paint_mat("BusPaint", "vehicle_bus_paint",
                               (0.10, 0.42, 0.80), 431),
        "tire": mat("TireRubber", (0.030, 0.030, 0.035), 0.94),
        "rim": mat("WheelMetal", (0.55, 0.58, 0.62), 0.32, metallic=0.85),
        "well": mat("WheelWellDark", (0.018, 0.018, 0.022), 0.96),
        "concrete": tex_mat("Concrete", concrete["albedo"], 0.9,
                            normal=concrete["normal"]),
        "concrete_dark": tex_mat("ConcreteDark", concrete_dark["albedo"],
                                 0.92, normal=concrete_dark["normal"]),
        "glass_tower": tex_mat("GlassCurtainTower", glass_tall["albedo"],
                               0.32, metallic=0.55,
                               rough_image=glass_tall["rough"],
                               emission_image=glass_tall["emissive"],
                               emission_strength=0.42),
        "glass_mid": tex_mat("GlassCurtainMidrise", glass_mid["albedo"],
                             0.32, metallic=0.55,
                             rough_image=glass_mid["rough"],
                             emission_image=glass_mid["emissive"],
                             emission_strength=0.42),
        "glass": mat("BuildingGlass", (0.16, 0.34, 0.50), 0.18,
                     metallic=0.35),
        "vehicle_glass": mat("VehicleGlass", (0.05, 0.16, 0.28), 0.24,
                             metallic=0.0, alpha=0.66),
        "glass_lit": mat("WindowLit", (0.95, 0.78, 0.42), 0.4,
                         emission=(0.9, 0.65, 0.25), emission_strength=0.7),
        "storefront": tex_mat("StorefrontGlass", store["albedo"], 0.30,
                              metallic=0.25,
                              emission_image=store["emissive"],
                              emission_strength=0.8),
        "stone": tex_mat("StoneFacade", stone["albedo"], 0.88,
                         normal=stone["normal"]),
        "brick": tex_mat("BrickMuted", brick["albedo"], 0.92,
                         normal=brick["normal"]),
        "cream": tex_mat("StoneLight", stone["albedo"], 0.88,
                         normal=stone["normal"]),
        "roof": mat("RoofSlate", (0.20, 0.24, 0.30), 0.9),
        "teal": mat("CityTeal", (0.08, 0.42, 0.48), 0.7),
        "coral": mat("CityCoral", (0.85, 0.34, 0.24), 0.7),
        "yellow": mat("CityYellow", (0.95, 0.70, 0.12), 0.65),
        "asphalt": tex_mat("AsphaltBlack", asphalt["albedo"], 0.95,
                           normal=asphalt["normal"],
                           rough_image=asphalt["rough"]),
        "sidewalk": tex_mat("SidewalkConcrete", sidewalk["albedo"], 0.95,
                            normal=sidewalk["normal"]),
        "white": mat("CityWhite", (0.92, 0.92, 0.90), 0.7),
        "road_white": mat("RoadPaintWhite", (0.88, 0.88, 0.84), 0.9),
        "dark": mat("CityDark", (0.08, 0.09, 0.11), 0.55, metallic=0.35),
        "trunk": tex_mat("Bark", bark["albedo"], 0.95,
                         normal=bark["normal"]),
        "leaf": tex_mat("LeavesWindAlpha", leaves, 0.9, alpha_mask=True),
        "leaf_light": tex_mat("LeavesLightWindAlpha", leaves_light, 0.9,
                              alpha_mask=True),
        "leaf_clump": tex_mat("LeafClump", leaf_clump_texture(), 0.92),
        "lamp_glow": mat("LampGlow", (1.0, 0.85, 0.55), 0.3,
                         emission=(1.0, 0.8, 0.45), emission_strength=2.2),
        "red_light": mat("TrafficRed", (0.9, 0.1, 0.08), 0.3,
                         emission=(0.9, 0.08, 0.05), emission_strength=2.0),
        "amber_light": mat("TrafficAmber", (0.95, 0.6, 0.08), 0.3,
                          emission=(0.95, 0.55, 0.05),
                          emission_strength=1.2),
        "green_light": mat("TrafficGreen", (0.1, 0.85, 0.3), 0.3,
                         emission=(0.05, 0.8, 0.25),
                         emission_strength=2.0),
        "skin_a": mat("NpcSkinA", (0.72, 0.45, 0.30), 0.65),
        "skin_b": mat("NpcSkinB", (0.45, 0.28, 0.18), 0.65),
        "hair": mat("NpcHair", (0.08, 0.06, 0.05), 0.7),
        "glass_cool": mat("WindowCool", (0.45, 0.72, 0.88), 0.18,
                          metallic=0.4, emission=(0.22, 0.50, 0.72),
                          emission_strength=0.45),
        "sign_pink": mat("SignPink", (1.0, 0.35, 0.72), 0.4,
                         emission=(1.0, 0.25, 0.62), emission_strength=1.6),
        "sign_cyan": mat("SignCyan", (0.20, 0.85, 1.0), 0.4,
                         emission=(0.10, 0.75, 1.0), emission_strength=1.6),
        "sign_green": mat("SignGreen", (0.35, 1.0, 0.55), 0.4,
                          emission=(0.20, 0.95, 0.42), emission_strength=1.4),
        "taxi": mat("TaxiYellow", (0.88, 0.55, 0.04), 0.46, metallic=0.05),
        "van": mat("VanWhite", (0.88, 0.89, 0.90), 0.42, metallic=0.15),
        "metal": mat("CityMetal", (0.52, 0.56, 0.60), 0.34, metallic=0.75),
        "leaf_dark": mat("LeavesDark", (0.09, 0.32, 0.15), 0.92),
        "blossom": tex_mat("BlossomWindAlpha", blossom, 0.9,
                           alpha_mask=True),
        "pine": tex_mat("PineNeedlesWindAlpha", pine, 0.92,
                        alpha_mask=True),
        "palm": tex_mat("PalmFrondsWindAlpha", palm, 0.9, alpha_mask=True),
        "flower": mat("Flowers", (0.95, 0.42, 0.24), 0.8),
        "soil": mat("Soil", (0.22, 0.15, 0.10), 0.98),
        "hydrant": mat("HydrantRed", (0.82, 0.12, 0.10), 0.55),
    }


def storefront_front(P, m, face_y, width, z_center=1.75, height=3.5):
    """Textured ground floor glass plane facing -Y in Blender."""
    P.append(quad("StorefrontGlass", (0, face_y, z_center),
                  (width / 2, 0, 0), (0, 0, height / 2), m["storefront"]))
    for x in (-width / 2, width / 2):
        P.append(box("StorefrontPier", (x, face_y + 0.05, z_center),
                     (0.42, 0.30, height + 0.3), m["stone"]))


def facade_fins(P, m, face_y, width, height, count, z0=3.6):
    for i in range(count + 1):
        x = -width / 2 + i * width / count
        P.append(box("CurtainMullion", (x, face_y, z0 + height / 2),
                     (0.14, 0.16, height), m["dark"]))
    for f in range(int(height / 2.9) + 1):
        P.append(box("CurtainTransom", (0, face_y, z0 + f * 2.9),
                     (width, 0.14, 0.13), m["dark"]))


def window_grid(P, m, face_y, width, floors, cols, z0, floor_h,
                lit_every=5):
    for f in range(floors):
        for c in range(cols):
            x = -width/2 + (c + 0.5) * width / cols
            material = m["glass_lit"] if (f * cols + c) % lit_every == 0 \
                else m["glass"]
            P.append(box("Window", (x, face_y, z0 + f * floor_h),
                         (width/cols*0.58, 0.08, floor_h*0.55), material))


def ac_unit(P, m, loc, scale=1.0):
    x, y, z = loc
    P.append(box("ACUnit", loc, (1.15*scale, 0.85*scale, 0.85*scale),
                 m["metal"], bevel=0.05*scale))
    P.append(torus("ACFanRing", (x, y - 0.45*scale, z), 0.30*scale,
                   0.035*scale, m["dark"]))
    for i in range(3):
        P.append(box("ACGrille", (x, y - 0.46*scale,
                                  z - 0.22*scale + i*0.22*scale),
                     (0.72*scale, 0.03, 0.07*scale), m["dark"]))


def striped_awning(P, m, center, width, depth, color_a, color_b, tilt=-16):
    stripes = max(4, int(width / 0.9))
    sw = width / stripes
    for i in range(stripes):
        x = center[0] - width/2 + (i + 0.5) * sw
        P.append(box("AwningStripe", (x, center[1], center[2]),
                     (sw * 0.98, depth, 0.14),
                     color_a if i % 2 == 0 else color_b,
                     rot=(D(tilt), 0, 0)))
    P.append(box("AwningValance", (center[0], center[1] - depth*0.46,
                                   center[2] - 0.28),
                 (width, 0.08, 0.42), color_a))


def sign_board(P, m, center, width, height, board_mat, letter_mat,
               letters=6):
    P.append(box("SignBoard", center, (width, 0.20, height), board_mat,
                 bevel=0.05))
    lw = width * 0.72 / letters
    for i in range(letters):
        x = center[0] - width*0.36 + (i + 0.5) * lw
        h = height * (0.52 if i % 3 else 0.38)
        P.append(box("SignLetter", (x, center[1] - 0.13, center[2]),
                     (lw*0.62, 0.05, h), letter_mat))


def building_a(m):
    P = [box("TowerBody", (0, 0, 13), (11, 11, 26), m["glass_tower"],
             bevel=0.12)]
    facade_fins(P, m, -5.56, 11.0, 22.2, 8)
    facade_fins(P, m, 5.56, 11.0, 22.2, 8)
    P.append(box("TowerBase", (0, 0, 1.1), (12.2, 12.2, 2.2),
                 m["concrete_dark"], bevel=0.1))
    storefront_front(P, m, -6.16, 9.6, z_center=1.35, height=2.7)
    P.append(box("Canopy", (0, -6.45, 2.95), (4.4, 1.5, 0.22), m["metal"]))
    P.append(box("RoofSlab", (0, 0, 26.35), (11.7, 11.7, 0.7),
                 m["concrete_dark"]))
    P.append(box("RoofUnit", (-2.6, 1.8, 27.4), (3.2, 2.6, 1.4),
                 m["concrete_dark"], bevel=0.08))
    P.append(box("RoofUnit2", (2.8, -1.6, 27.15), (2.2, 2.0, 0.9),
                 m["concrete"], bevel=0.08))
    P.append(segment("Antenna", (3.6, 3.4, 26.7), (3.6, 3.4, 30.6), 0.07,
                     0.03, m["dark"], verts=6))
    P.append(sphere("AntennaLight", (3.6, 3.4, 30.7), (0.16, 0.16, 0.16),
                    m["red_light"], seg=8, rings=6))
    P.append(box("TowerSign", (0, -5.62, 24.6), (5.6, 0.18, 1.1), m["teal"]))
    P.append(star_prism("TowerStar", (0, -5.76, 24.6), 0.42, 0.1,
                        m["yellow"]))
    # Entrance columns, roof clutter, helipad.
    for x in (-2.6, 2.6):
        P.append(segment("EntranceColumn", (x, -6.55, 0), (x, -6.55, 3.0),
                         0.22, 0.22, m["stone"], verts=10))
    P.append(box("EntranceSteps", (0, -6.6, 0.16), (5.2, 1.5, 0.32),
                 m["concrete_dark"]))
    sign_board(P, m, (0, -6.18, 3.75), 5.4, 0.85, m["dark"],
               m["sign_cyan"], letters=7)
    ac_unit(P, m, (-3.9, -3.4, 27.15), 1.15)
    ac_unit(P, m, (0.6, 3.9, 27.15), 1.0)
    P.append(torus("HelipadRing", (2.7, 2.6, 26.78), 1.85, 0.09,
                   m["yellow"], rot=(0, 0, 0)))
    P.append(box("HelipadH", (2.7, 2.6, 26.76), (0.28, 1.7, 0.06),
                 m["white"]))
    for x in (-4.9, 4.9):
        P.append(segment("RoofPipe", (x, 4.6, 26.7), (x, 4.6, 28.3),
                         0.16, 0.16, m["metal"], verts=8))
    return join_parts(P, "Building_A_Tower")


def building_b(m):
    P = [box("MidBody", (0, 0, 7.5), (13, 10, 15), m["glass_mid"],
             bevel=0.1)]
    facade_fins(P, m, -5.06, 13.0, 10.8, 7, z0=4.0)
    storefront_front(P, m, -5.22, 11.4, z_center=1.7, height=3.2)
    for x in (-4.4, -2.2, 0, 2.2, 4.4):
        P.append(box("StoreMullion", (x, -5.36, 1.7), (0.16, 0.1, 3.2),
                     m["dark"]))
    P.append(box("Awning", (0, -5.85, 3.65), (12.0, 1.7, 0.18), m["coral"],
                 rot=(D(-16), 0, 0)))
    P.append(box("ShopSign", (0, -5.18, 4.35), (7.5, 0.22, 0.85),
                 m["yellow"]))
    P.append(box("Cornice", (0, 0, 15.25), (13.7, 10.7, 0.55), m["stone"]))
    P.append(box("RoofBox", (-3.4, 1.5, 16.1), (3.4, 2.8, 1.2),
                 m["concrete_dark"], bevel=0.08))
    P.append(segment("WaterTankLegs", (3.8, 2.2, 15.5), (3.8, 2.2, 17.0),
                     0.5, 0.5, m["dark"], verts=8))
    P.append(segment("WaterTank", (3.8, 2.2, 17.0), (3.8, 2.2, 19.0), 1.25,
                     1.05, m["trunk"], verts=12))
    P.append(spike("TankRoof", (3.8, 2.2, 19.0), (3.8, 2.2, 19.9), 1.3,
                   m["roof"], verts=12))
    # Detail: fire escape, window AC units, striped awning, sign.
    for f in range(4):
        z = 4.6 + f*2.7
        P.append(box("FireEscapeDeck", (-4.6, -5.75, z), (3.4, 1.15, 0.14),
                     m["dark"]))
        P.append(box("FireEscapeRail", (-4.6, -6.30, z + 0.55),
                     (3.4, 0.07, 0.09), m["metal"]))
        for x in (-6.2, -4.6, -3.0):
            P.append(segment("FireEscapePost", (x, -6.30, z),
                             (x, -6.30, z + 1.05), 0.035, 0.035, m["metal"],
                             verts=6))
        if f < 3:
            P.append(segment("FireEscapeStair", (-5.9, -5.75, z + 0.1),
                             (-3.3, -5.75, z + 2.6), 0.09, 0.09, m["metal"],
                             verts=6))
    for x, z in ((2.0, 8.1), (4.0, 10.8), (-1.0, 13.5), (5.0, 5.4)):
        ac_unit(P, m, (x, -5.45, z), 0.62)
    striped_awning(P, m, (2.8, -5.95, 3.85), 6.4, 1.7, m["coral"],
                   m["white"])
    sign_board(P, m, (2.8, -5.30, 4.55), 6.2, 0.9, m["dark"],
               m["sign_pink"], letters=6)
    P.append(box("Parapet", (0, 0, 15.65), (13.4, 10.4, 0.35),
                 m["concrete_dark"]))
    ac_unit(P, m, (-4.6, -2.8, 16.25), 1.2)
    return join_parts(P, "Building_B_Midrise")


def building_c(m):
    P = [box("ShopBody", (0, 0, 2.6), (9, 7.5, 5.2), m["stone"],
             bevel=0.08)]
    # Pitched roof prism.
    verts = [(-5.0, -4.3, 5.2), (5.0, -4.3, 5.2), (5.0, 4.3, 5.2),
             (-5.0, 4.3, 5.2), (-5.0, 0, 7.6), (5.0, 0, 7.6)]
    faces = [(0, 1, 5, 4), (2, 3, 4, 5), (0, 4, 3), (1, 2, 5),
             (0, 3, 2, 1)]
    P.append(custom_mesh("ShopRoof", verts, faces, m["roof"]))
    P.append(quad("StorefrontGlass", (-1.9, -3.84, 1.75), (2.3, 0, 0),
                  (0, 0, 1.45), m["storefront"]))
    P.append(box("ShopDoor", (2.7, -3.82, 1.55), (1.5, 0.18, 3.1),
                 m["teal"]))
    P.append(box("ShopSignBoard", (0, -3.95, 4.15), (6.8, 0.2, 1.0),
                 m["coral"]))
    P.append(star_prism("ShopStar", (-2.7, -4.08, 4.15), 0.36, 0.1,
                        m["yellow"]))
    for x in (-3.1, 3.1):
        P.append(box("UpperWindow", (x, -3.82, 3.1), (1.3, 0.16, 1.1),
                     m["glass_lit"]))
    P.append(box("Planter", (-1.9, -4.35, 0.35), (4.8, 0.7, 0.7),
                 m["concrete_dark"], bevel=0.05))
    for x in (-3.6, -1.9, -0.2):
        shrub = sphere("Shrub", (x, -4.35, 0.95), (0.55, 0.45, 0.42),
                       m["leaf_clump"], seg=10, rings=8)
        roughen(shrub, 0.09, 900 + int(x * 10))
        P.append(shrub)
    # Detail: striped awning, glowing sign, chimney, roof ridge.
    striped_awning(P, m, (-1.9, -4.45, 3.55), 5.6, 1.6, m["teal"],
                   m["white"])
    sign_board(P, m, (0.4, -4.02, 4.62), 6.4, 0.85, m["dark"],
               m["sign_green"], letters=6)
    P.append(box("Chimney", (3.2, 1.6, 7.3), (0.85, 0.85, 2.2), m["brick"],
                 bevel=0.06))
    P.append(box("ChimneyCap", (3.2, 1.6, 8.5), (1.1, 1.1, 0.25),
                 m["concrete_dark"]))
    P.append(segment("RoofRidge", (-5.0, 0, 7.62), (5.0, 0, 7.62), 0.14,
                     0.14, m["concrete_dark"], verts=8))
    for x in (-3.4, 0.0, 3.4):
        P.append(box("RoofTileLine", (x, -2.18, 6.42), (0.16, 4.75, 0.10),
                     m["concrete_dark"], rot=(D(29), 0, 0)))
    P.append(box("SideWindow", (4.56, 0.6, 2.9), (0.14, 1.7, 1.5),
                 m["glass_lit"]))
    P.append(box("DoorStep", (2.7, -4.25, 0.14), (2.0, 0.9, 0.28),
                 m["concrete_dark"]))
    return join_parts(P, "Building_C_Shop")


def building_d(m):
    """Glass office tower with banded floors and a lit crown."""
    P = [tapered_box("GlassTowerBody", (0, 0, 12.5), (12.5, 11.5),
                     (10.0, 9.5), 25.0, m["glass_tower"])]
    for f in range(9):
        z = 3.4 + f * 2.45
        w = 12.55 - f * 0.24
        P.append(box("GlassBand", (0, -5.62 + f*0.10, z), (w, 0.18, 0.30),
                     m["dark"]))
    for c in range(9):
        x = -5.4 + c * 1.35
        P.append(box("CurtainFin", (x, -5.35, 14.2), (0.16, 0.55, 21.6),
                     m["metal"], rot=(D(2.3), 0, 0)))
    for x in (-4.4, -2.2, 0, 2.2, 4.4):
        P.append(segment("LobbyColumn", (x, -6.35, 0), (x, -6.35, 3.6),
                         0.20, 0.20, m["metal"], verts=10))
    storefront_front(P, m, -5.92, 11.0, z_center=1.8, height=3.6)
    P.append(box("LobbyCanopy", (0, -6.7, 3.85), (11.8, 2.0, 0.28),
                 m["dark"], bevel=0.06))
    sign_board(P, m, (0, -6.05, 4.75), 7.2, 0.95, m["dark"],
               m["sign_cyan"], letters=8)
    P.append(box("Crown", (0, 0, 25.55), (10.6, 10.1, 1.1), m["dark"],
                 bevel=0.08))
    P.append(box("CrownGlow", (0, -5.12, 25.55), (10.7, 0.14, 0.42),
                 m["sign_cyan"]))
    P.append(box("CrownGlowSide", (5.37, 0, 25.55), (0.14, 10.2, 0.42),
                 m["sign_cyan"]))
    ac_unit(P, m, (-3.0, 2.4, 26.55), 1.25)
    ac_unit(P, m, (2.6, -2.2, 26.55), 1.05)
    P.append(segment("BeaconMast", (0, 0, 26.1), (0, 0, 29.4), 0.09, 0.045,
                     m["dark"], verts=7))
    P.append(sphere("Beacon", (0, 0, 29.55), (0.20, 0.20, 0.20),
                    m["red_light"], seg=9, rings=7))
    return join_parts(P, "Building_D_GlassTower")


def building_e(m):
    """Brick walkup with balconies, bay windows, and a rooftop water tower."""
    P = [box("WalkupBody", (0, 0, 8.5), (12, 9.5, 17), m["brick"],
             bevel=0.10)]
    window_grid(P, m, -4.79, 11.0, 5, 5, 4.6, 2.75, lit_every=4)
    for f in range(5):
        z = 3.35 + f * 2.75
        P.append(box("WalkupBand", (0, -4.82, z), (12.2, 0.14, 0.34),
                     m["stone"]))
        for x in (-3.6, 3.6):
            P.append(box("BalconySlab", (x, -5.55, z + 0.55),
                         (3.0, 1.5, 0.16), m["concrete_dark"]))
            P.append(box("BalconyRail", (x, -6.28, z + 1.15),
                         (3.0, 0.07, 0.10), m["metal"]))
            for px in (-1.4, -0.7, 0, 0.7, 1.4):
                P.append(segment("BalconyPost", (x + px, -6.28, z + 0.6),
                                 (x + px, -6.28, z + 1.2), 0.03, 0.03,
                                 m["metal"], verts=5))
            plant = sphere("BalconyPlant", (x - 1.05, -5.95, z + 0.95),
                           (0.34, 0.30, 0.34), m["leaf_clump"], seg=9,
                           rings=7)
            roughen(plant, 0.06, 950 + int(z * 10))
            P.append(plant)
    storefront_front(P, m, -4.92, 10.6, z_center=1.6, height=3.0)
    for x in (-3.9, -1.3, 1.3, 3.9):
        P.append(box("WalkupMullion", (x, -5.14, 1.6), (0.16, 0.10, 3.0),
                     m["dark"]))
    striped_awning(P, m, (0, -5.75, 3.45), 10.8, 1.7, m["teal"],
                   m["white"])
    sign_board(P, m, (0, -4.95, 4.25), 7.6, 0.9, m["dark"],
               m["sign_pink"], letters=7)
    P.append(box("WalkupCornice", (0, 0, 17.3), (12.7, 10.2, 0.6),
                 m["stone"]))
    for x, y in ((-4.2, 2.6), (-2.6, 2.6), (-4.2, 4.0), (-2.6, 4.0)):
        P.append(segment("TankLeg", (x, y, 17.6), (x, y, 19.2), 0.11, 0.11,
                         m["dark"], verts=7))
    P.append(segment("RoofTank", (-3.4, 3.3, 19.2), (-3.4, 3.3, 21.5), 1.45,
                     1.25, m["trunk"], verts=13))
    P.append(spike("RoofTankRoof", (-3.4, 3.3, 21.5), (-3.4, 3.3, 22.6),
                   1.55, m["roof"], verts=13))
    ac_unit(P, m, (3.4, 2.2, 18.05), 1.15)
    ac_unit(P, m, (4.7, -1.8, 18.05), 0.95)
    return join_parts(P, "Building_E_BrickWalkup")


def building_f(m):
    """Low cafe block with terrace umbrellas and a big glass front."""
    P = [box("CafeBody", (0, 0, 2.3), (10.5, 8, 4.6), m["stone"],
             bevel=0.09),
         box("CafeRoofSlab", (0, 0, 4.85), (11.2, 8.7, 0.5), m["teal"]),
         box("CafeDoor", (3.1, -4.06, 1.6), (1.6, 0.18, 3.2), m["coral"])]
    P.append(quad("StorefrontGlass", (-1.6, -4.08, 1.75), (3.1, 0, 0),
                  (0, 0, 1.55), m["storefront"]))
    for x in (-4.2, -2.6, -1.0, 0.6):
        P.append(box("CafeMullion", (x, -4.18, 1.75), (0.15, 0.08, 3.1),
                     m["dark"]))
    striped_awning(P, m, (-1.6, -4.85, 3.75), 7.2, 1.8, m["coral"],
                   m["white"])
    sign_board(P, m, (0, -4.12, 4.35), 7.8, 0.95, m["dark"],
               m["sign_green"], letters=6)
    for x in (-3.6, -0.6, 2.4):
        P.append(segment("UmbrellaPole", (x, -6.1, 0), (x, -6.1, 2.5),
                         0.045, 0.045, m["dark"], verts=7))
        P.append(spike("Umbrella", (x, -6.1, 2.35), (x, -6.1, 3.05), 1.25,
                       m["yellow"] if x < 0 else m["teal"], verts=10))
        P.append(segment("CafeTable", (x, -6.1, 0.72), (x, -6.1, 0.82),
                         0.55, 0.55, m["white"], verts=12))
        P.append(segment("TableLeg", (x, -6.1, 0), (x, -6.1, 0.72), 0.06,
                         0.06, m["dark"], verts=7))
        for dx in (-0.85, 0.85):
            P.append(box("CafeChair", (x + dx, -6.1, 0.45),
                         (0.45, 0.45, 0.09), m["coral"], bevel=0.03))
            P.append(box("CafeChairBack", (x + dx*1.18, -6.1, 0.78),
                         (0.09, 0.45, 0.62), m["coral"]))
    ac_unit(P, m, (3.6, 2.4, 5.55), 1.0)
    P.append(box("CafePlanter", (4.4, -4.6, 0.4), (2.2, 0.8, 0.8),
                 m["concrete_dark"], bevel=0.05))
    for x in (3.8, 4.4, 5.0):
        shrub = sphere("CafeShrub", (x, -4.6, 1.05), (0.42, 0.38, 0.40),
                       m["leaf_clump"], seg=9, rings=7)
        roughen(shrub, 0.07, 980 + int(x * 10))
        P.append(shrub)
    return join_parts(P, "Building_F_Cafe")


def _fender_band(radius, width, x_center, material):
    """Thin top half fender flare, local origin at the axle hub.

    Radial thickness is 0.025 m and the band covers only the top
    180 degrees, so it never reads as a second black tire ring.
    """
    inner = radius + 0.055
    outer = inner + 0.025
    segments = 10
    verts = []
    for i in range(segments + 1):
        a = math.pi * i / segments
        cy, cz = -math.cos(a), math.sin(a)
        for x, r in ((x_center - width / 2, inner),
                     (x_center + width / 2, inner),
                     (x_center + width / 2, outer),
                     (x_center - width / 2, outer)):
            verts.append((x, cy * r, cz * r))
    faces = []
    for i in range(segments):
        a, b = i * 4, (i + 1) * 4
        faces.append((a + 3, a + 2, b + 2, b + 3))  # outer skin
        faces.append((a + 1, a + 0, b + 0, b + 1))  # inner skin
        faces.append((a + 0, a + 3, b + 3, b + 0))  # inboard edge
        faces.append((a + 2, a + 1, b + 1, b + 2))  # outboard edge
    faces.append((0, 1, 2, 3))
    last = segments * 4
    faces.append((last + 3, last + 2, last + 1, last + 0))
    return custom_mesh("FenderBand", verts, faces, material, smooth=True)


def _wheel_node(name, m, radius, width):
    """One complete wheel as a single mesh, origin on the axle hub.

    Local axes in Blender: X is the axle, the wheel rolls in the YZ
    plane. In Godot that becomes X axle, Y up, Z forward, so runtime
    spin is rotation around local X and steering yaw is around the
    vehicle Y axis applied by a parent pivot or composed rotation.
    """
    parts = [
        cyl_x("Tire", (0, 0, 0), radius, width, m["tire"], verts=20),
        cyl_x("Sidewall", (0, 0, 0), radius * 0.84, width * 0.94,
              m["tire"], verts=20),
        cyl_x("Rim", (0, 0, 0), radius * 0.57, width + 0.015, m["rim"],
              verts=16),
        cyl_x("Hub", (0, 0, 0), radius * 0.20, width + 0.05, m["dark"],
              verts=10),
    ]
    for i in range(5):
        a = i * 2 * math.pi / 5
        parts.append(box("Spoke", (0, 0, 0),
                         (width + 0.03, radius * 1.02, radius * 0.20),
                         m["rim"], rot=(a, 0, 0)))
    for i in range(12):
        a = i * 2 * math.pi / 12
        parts.append(box(
            "TreadBlock",
            (0, -math.cos(a) * radius * 0.99, math.sin(a) * radius * 0.99),
            (width * 0.92, radius * 0.20, radius * 0.10), m["tire"],
            rot=(a + math.pi / 2, 0, 0)))
    return join_parts(parts, name)


def _attach_wheels(body, m, xs, ys, radius, paint, width=0.26):
    """Parent exactly four named wheel nodes plus fender nodes to body.

    Blender front is -Y and left is +X, which exports to Godot front
    +Z and left +X. Wheel_FL is therefore (+xs, -ys) in Blender and
    (+xs, radius, +ys) in Godot local space. Origins sit on the axle
    hubs at ground contact height radius. Extraction by duplicate()
    in Godot keeps these children under the extracted piece.
    """
    corners = (("FL", 1, -1), ("FR", -1, -1), ("RL", 1, 1), ("RR", -1, 1))
    for label, sx, sy in corners:
        wheel = _wheel_node("Wheel_" + label, m, radius, width)
        wheel.location = (xs * sx, ys * sy, radius)
        wheel.parent = body
        well = cyl_x("WheelWell", (-sx * (width / 2 + 0.05), 0, 0),
                     radius + 0.06, 0.08, m["well"], verts=16)
        band = _fender_band(radius, 0.12, sx * (width / 2 - 0.02), paint)
        fender = join_parts([well, band], "Fender_" + label)
        fender.location = (xs * sx, ys * sy, radius)
        fender.parent = body
    return body


def _door_seams(P, m, x, seams_y, z0, z1, handles_y):
    """Geometric panel seams and handles on both vehicle sides."""
    for s in (1, -1):
        for y in seams_y:
            P.append(box("DoorSeam", (x * s, y, (z0 + z1) / 2),
                         (0.025, 0.035, z1 - z0), m["dark"]))
        P.append(box("SillSeam", (x * s, sum(seams_y) / len(seams_y), z0),
                     (0.025, max(seams_y) - min(seams_y), 0.035),
                     m["dark"]))
        P.append(box("CreaseLine", (x * s, 0, z1 - 0.10),
                     (0.02, max(seams_y) - min(seams_y) + 0.9, 0.03),
                     m["dark"]))
        for y in handles_y:
            P.append(box("DoorHandle", ((x + 0.01) * s, y, z1 - 0.04),
                         (0.04, 0.30, 0.07), m["dark"]))


def car(m):
    P = []
    # Locked sedan proportions: 4.62 m long, 1.86 m wide, 1.46 m tall,
    # 2.84 m wheelbase. Side profile first, detail after silhouette.
    P.append(profile_prism("CarBody", [(-2.31, 0.30), (-2.34, 0.58),
        (-2.08, 0.82), (-1.25, 0.92), (1.55, 0.94), (2.18, 0.88),
        (2.31, 0.62), (2.28, 0.30)], 1.86, m["car_paint"], bevel=0.055))
    P.append(box("CarInterior", (0, 0.18, 1.02), (1.48, 2.0, 0.42),
                 m["dark"], bevel=0.08))
    for sx in (1, -1):
        P.append(box("FrontSeat", (0.42*sx, -0.18, 1.08), (0.52, 0.18, 0.62),
                     m["dark"], bevel=0.06))
        P.append(box("RearSeat", (0.42*sx, 0.82, 1.05), (0.52, 0.18, 0.56),
                     m["dark"], bevel=0.06))
    P.append(torus("SteeringWheel", (-0.42, -0.62, 1.12), 0.19, 0.025,
                   m["dark"], rot=(D(72), 0, 0)))
    P.append(profile_prism("CarCabin", [(-1.12, 0.90), (-0.48, 1.42),
        (0.72, 1.46), (1.38, 0.92)], 1.64, m["vehicle_glass"], bevel=0.045))
    P.append(profile_prism("CarRoof", [(-0.52, 1.40), (0.76, 1.44),
        (0.82, 1.50), (-0.42, 1.50)], 1.54, m["car_paint"], bevel=0.035))
    for sx in (1, -1):
        P.append(segment("APillar", (0.80*sx, -1.08, 0.92),
                         (0.76*sx, -0.50, 1.43), 0.045, 0.040,
                         m["car_paint"], verts=7))
        P.append(segment("BPillar", (0.82*sx, 0.18, 0.92),
                         (0.80*sx, 0.18, 1.44), 0.040, 0.038, m["dark"],
                         verts=7))
        P.append(segment("CPillar", (0.80*sx, 1.34, 0.94),
                         (0.76*sx, 0.78, 1.44), 0.055, 0.045,
                         m["car_paint"], verts=7))
        P.append(box("HeadlightHousing", (0.58*sx, -2.30, 0.62),
                     (0.42, 0.08, 0.24), m["dark"]))
        P.append(sphere("Headlight", (0.58*sx, -2.33, 0.62),
                        (0.17, 0.07, 0.13), m["lamp_glow"], seg=10, rings=8))
        P.append(box("TailLight", (0.58*sx, 2.28, 0.68), (0.38, 0.07, 0.15),
                     m["red_light"]))
        P.append(segment("MirrorStalk", (0.86*sx, -0.74, 1.08),
                         (1.00*sx, -0.74, 1.14), 0.03, 0.03, m["dark"],
                         verts=6))
        P.append(box("Mirror", (1.03*sx, -0.72, 1.14), (0.16, 0.10, 0.16),
                     m["dark"]))
        P.append(box("MirrorGlass", (1.03*sx, -0.66, 1.14),
                     (0.13, 0.03, 0.13), m["vehicle_glass"]))
        P.append(box("SideSkirt", (0.92*sx, 0, 0.22), (0.06, 1.9, 0.18),
                     m["dark"]))
    P.append(box("FrontBumper", (0, -2.32, 0.34), (1.84, 0.18, 0.30),
                 m["car_paint"], bevel=0.05))
    P.append(box("RearBumper", (0, 2.30, 0.36), (1.84, 0.18, 0.32),
                 m["car_paint"], bevel=0.05))
    P.append(box("Grille", (0, -2.38, 0.52), (0.98, 0.06, 0.20), m["dark"]))
    for i in range(3):
        P.append(box("GrilleSlat", (0, -2.42, 0.45 + i * 0.07),
                     (0.90, 0.03, 0.03), m["metal"]))
    P.append(box("Plate", (0, -2.42, 0.24), (0.52, 0.04, 0.16), m["white"]))
    P.append(box("RearPlate", (0, 2.41, 0.42), (0.52, 0.04, 0.16),
                 m["white"]))
    _door_seams(P, m, 0.935, (-0.82, 0.16, 1.10), 0.42, 0.90,
                (-0.30, 0.62))
    for s in (1, -1):
        P.append(box("HoodSeam", (0.64*s, -1.68, 0.90), (0.035, 1.15, 0.03),
                     m["dark"], rot=(D(4), 0, 0)))
        P.append(box("TrunkSeam", (0.64*s, 1.82, 0.92), (0.035, 0.85, 0.03),
                     m["dark"]))
    P.append(cyl_x("FuelFlap", (0.94, 1.62, 0.80), 0.09, 0.025,
                   m["car_paint"], verts=12))
    P.append(box("Spoiler", (0, 2.02, 1.28), (1.65, 0.42, 0.09), m["dark"],
                 rot=(D(10), 0, 0), bevel=0.03))
    for s in (1, -1):
        P.append(box("SpoilerPost", (0.62*s, 1.95, 1.08), (0.09, 0.12, 0.34),
                     m["dark"]))
        P.append(cyl_y("Exhaust", (0.58*s, 2.34, 0.20), 0.065, 0.22,
                       m["metal"], verts=10))
    P.append(box("WindshieldBanner", (0, -0.92, 1.28), (1.45, 0.05, 0.20),
                 m["teal"], rot=(D(-24), 0, 0)))
    body = join_parts(P, "Car")
    return _attach_wheels(body, m, 0.88, 1.42, 0.36, m["car_paint"])


def taxi(m):
    P = [profile_prism("TaxiBody", [(-2.36, 0.30), (-2.38, 0.60),
             (-2.12, 0.84), (-1.30, 0.94), (1.62, 0.96), (2.24, 0.90),
             (2.36, 0.62), (2.32, 0.30)], 1.88, m["taxi_paint"],
             bevel=0.055),
         box("TaxiInterior", (0, 0.22, 1.04), (1.50, 2.1, 0.42),
             m["dark"], bevel=0.08),
         profile_prism("TaxiCabin", [(-1.16, 0.92), (-0.52, 1.46),
             (0.80, 1.50), (1.46, 0.94)], 1.66, m["vehicle_glass"],
             bevel=0.045),
         profile_prism("TaxiRoof", [(-0.56, 1.44), (0.84, 1.48),
             (0.90, 1.55), (-0.46, 1.55)], 1.56, m["taxi_paint"],
             bevel=0.035),
         box("TaxiSignBase", (0, 0.22, 1.66), (0.85, 0.42, 0.10), m["dark"]),
         box("TaxiSign", (0, 0.22, 1.80), (0.72, 0.28, 0.22),
             m["lamp_glow"], bevel=0.04)]
    for sx in (1, -1):
        P.append(box("TaxiFrontSeat", (0.42*sx, -0.12, 1.10),
                     (0.52, 0.18, 0.62), m["dark"], bevel=0.06))
        P.append(segment("TaxiAPillar", (0.81*sx, -1.12, 0.94),
                         (0.77*sx, -0.54, 1.47), 0.045, 0.040,
                         m["taxi_paint"], verts=7))
        P.append(segment("TaxiBPillar", (0.83*sx, 0.22, 0.94),
                         (0.81*sx, 0.22, 1.48), 0.040, 0.038, m["dark"],
                         verts=7))
        P.append(segment("TaxiCPillar", (0.81*sx, 1.42, 0.96),
                         (0.77*sx, 0.86, 1.48), 0.055, 0.045,
                         m["taxi_paint"], verts=7))
    for s in (1, -1):
        for i in range(7):
            P.append(box("Checker", (0.945*s, -1.55 + i*0.46, 0.52),
                         (0.03, 0.24, 0.20),
                         m["dark"] if i % 2 == 0 else m["white"]))
        P.append(box("TaxiHeadlightHousing", (0.60*s, -2.34, 0.66),
                     (0.44, 0.08, 0.26), m["dark"]))
        P.append(sphere("TaxiHeadlight", (0.60*s, -2.37, 0.66),
                        (0.18, 0.07, 0.13), m["lamp_glow"], seg=10, rings=8))
        P.append(box("TaxiTail", (0.60*s, 2.34, 0.70), (0.38, 0.07, 0.15),
                     m["red_light"]))
        P.append(segment("TaxiMirrorStalk", (0.88*s, -0.80, 1.12),
                         (1.01*s, -0.80, 1.18), 0.03, 0.03, m["dark"],
                         verts=6))
        P.append(box("TaxiMirror", (1.04*s, -0.78, 1.18), (0.16, 0.10, 0.16),
                     m["dark"]))
        P.append(box("TaxiSideSkirt", (0.93*s, 0, 0.22), (0.06, 2.0, 0.18),
                     m["dark"]))
    P.append(box("TaxiFrontBumper", (0, -2.36, 0.34), (1.86, 0.18, 0.30),
                 m["taxi_paint"], bevel=0.05))
    P.append(box("TaxiRearBumper", (0, 2.34, 0.36), (1.86, 0.18, 0.32),
                 m["taxi_paint"], bevel=0.05))
    P.append(box("TaxiGrille", (0, -2.42, 0.52), (1.0, 0.06, 0.22),
                 m["dark"]))
    for i in range(3):
        P.append(box("TaxiGrilleSlat", (0, -2.46, 0.45 + i * 0.07),
                     (0.92, 0.03, 0.03), m["metal"]))
    P.append(box("TaxiPlate", (0, 2.45, 0.42), (0.55, 0.04, 0.18),
                 m["white"]))
    _door_seams(P, m, 0.945, (-0.86, 0.20, 1.14), 0.42, 0.92,
                (-0.32, 0.66))
    body = join_parts(P, "Car_B_Taxi")
    return _attach_wheels(body, m, 0.90, 1.52, 0.36, m["taxi_paint"])


def van(m):
    P = [profile_prism("VanBody", [(-2.72, 0.32), (-2.76, 0.78),
             (-2.42, 1.08), (-1.92, 1.96), (-1.62, 2.12), (2.48, 2.12),
             (2.68, 1.92), (2.68, 0.32)], 2.0, m["van_paint"], bevel=0.06),
         box("VanInterior", (0, -1.55, 1.48), (1.66, 1.15, 0.85),
             m["dark"], bevel=0.08),
         box("VanWindshield", (0, -2.08, 1.58), (1.72, 0.10, 0.92),
             m["vehicle_glass"], rot=(D(-24), 0, 0)),
         box("VanRoofRack", (0, 0.45, 2.20), (1.65, 3.2, 0.10), m["dark"])]
    for s in (1, -1):
        P.append(box("VanSideWindow", (1.015*s, -1.55, 1.68),
                     (0.04, 1.15, 0.72), m["vehicle_glass"]))
        P.append(box("VanStripe", (1.015*s, 0.25, 0.78),
                     (0.04, 4.55, 0.30), m["teal"]))
        P.append(box("VanSlidingRail", (1.025*s, 0.72, 1.24),
                     (0.035, 2.35, 0.055), m["dark"]))
        P.append(box("VanCargoWindow", (1.02*s, 0.65, 1.68),
                     (0.04, 2.3, 0.72), m["vehicle_glass"]))
        P.append(box("VanHandle", (1.03*s, -0.85, 1.12), (0.04, 0.30, 0.07),
                     m["dark"]))
        P.append(box("VanHeadlightHousing", (0.64*s, -2.76, 0.78),
                     (0.46, 0.08, 0.30), m["dark"]))
        P.append(sphere("VanHeadlight", (0.64*s, -2.80, 0.78),
                        (0.19, 0.07, 0.14), m["lamp_glow"], seg=10, rings=8))
        P.append(box("VanTail", (0.78*s, 2.73, 1.05), (0.24, 0.06, 0.62),
                     m["red_light"]))
        P.append(segment("VanMirrorArm", (0.98*s, -1.95, 1.62),
                         (1.12*s, -1.95, 1.62), 0.03, 0.03, m["dark"],
                         verts=6))
        P.append(box("VanMirror", (1.14*s, -1.95, 1.55), (0.12, 0.22, 0.34),
                     m["dark"]))
        P.append(box("VanSideSkirt", (0.99*s, 0, 0.24), (0.06, 2.2, 0.20),
                     m["dark"]))
    P.append(box("VanFrontBumper", (0, -2.78, 0.36), (1.98, 0.18, 0.34),
                 m["van_paint"], bevel=0.05))
    P.append(box("VanRearBumper", (0, 2.72, 0.38), (1.98, 0.18, 0.36),
                 m["van_paint"], bevel=0.05))
    P.append(box("VanGrille", (0, -2.84, 0.58), (1.15, 0.06, 0.28),
                 m["dark"]))
    for i in range(3):
        P.append(box("VanGrilleSlat", (0, -2.88, 0.50 + i * 0.08),
                     (1.05, 0.03, 0.03), m["metal"]))
    P.append(box("VanPlate", (0, -2.88, 0.30), (0.58, 0.04, 0.18),
                 m["white"]))
    P.append(box("VanRearWindow", (0, 2.72, 1.72), (1.45, 0.06, 0.78),
                 m["vehicle_glass"]))
    P.append(box("VanRearDoorSeam", (0, 2.73, 1.05), (0.04, 0.05, 1.9),
                 m["dark"]))
    _door_seams(P, m, 1.015, (-2.05, -0.95, 0.55, 1.85), 0.45, 1.95,
                (-1.25, -0.65))
    for i in range(4):
        P.append(box("RoofRackBar", (0, -0.95 + i*0.95, 2.30),
                     (1.72, 0.09, 0.07), m["metal"]))
    body = join_parts(P, "Car_C_Van")
    return _attach_wheels(body, m, 0.94, 1.68, 0.40, m["van_paint"],
                          width=0.28)


def evacuation_bus(m):
    """Dedicated boxy shuttle bus, 8.8 m long, four wheels.

    Replaces scaling the van for the evacuation bus event. Front is
    Blender -Y, Godot +Z, origin at ground center, same contract as
    the other vehicles.
    """
    P = [profile_prism("BusBody", [(-4.40, 0.38), (-4.46, 1.05),
             (-4.30, 2.72), (-4.02, 3.08), (4.18, 3.08), (4.40, 2.86),
             (4.40, 0.38)], 2.55, m["bus_paint"], bevel=0.07),
         box("BusRoofBand", (0, 0.05, 3.02), (2.58, 8.30, 0.34),
             m["white"], bevel=0.06),
         box("BusRoofPod", (0, 0.55, 3.28), (1.55, 3.40, 0.22),
             m["white"], bevel=0.06),
         box("BusWindshield", (0, -4.42, 2.12), (2.24, 0.10, 1.28),
             m["vehicle_glass"], rot=(D(-7), 0, 0)),
         box("BusDestinationSign", (0, -4.48, 2.92), (1.85, 0.08, 0.34),
             m["dark"]),
         box("BusDestinationGlow", (0, -4.54, 2.92), (1.62, 0.04, 0.20),
             m["sign_cyan"]),
         box("BusFrontBumper", (0, -4.50, 0.48), (2.52, 0.22, 0.44),
             m["dark"], bevel=0.06),
         box("BusRearBumper", (0, 4.46, 0.50), (2.52, 0.22, 0.46),
             m["dark"], bevel=0.06),
         box("BusGrille", (0, -4.52, 1.02), (1.35, 0.07, 0.42), m["dark"]),
         box("BusRearWindow", (0, 4.44, 2.28), (1.85, 0.07, 0.92),
             m["vehicle_glass"])]
    for i in range(4):
        P.append(box("BusGrilleSlat", (0, -4.57, 0.88 + i * 0.10),
                     (1.24, 0.03, 0.04), m["metal"]))
    for s in (1, -1):
        # Window band with pillars, stripe, skirt and marker lights.
        for i in range(6):
            y = -3.05 + i * 1.22
            P.append(box("BusWindow", (1.29*s, y, 2.18),
                         (0.05, 1.02, 0.92), m["vehicle_glass"]))
            P.append(box("BusWindowPillar", (1.30*s, y + 0.58, 2.18),
                         (0.05, 0.14, 1.02), m["bus_paint"]))
        P.append(box("BusStripe", (1.29*s, 0.10, 1.34),
                     (0.05, 8.45, 0.34), m["white"]))
        P.append(box("BusSkirt", (1.26*s, 0, 0.42), (0.08, 4.15, 0.34),
                     m["dark"]))
        P.append(box("BusHeadlightHousing", (0.86*s, -4.50, 1.10),
                     (0.52, 0.09, 0.34), m["dark"]))
        P.append(sphere("BusHeadlight", (0.86*s, -4.55, 1.10),
                        (0.20, 0.07, 0.15), m["lamp_glow"], seg=10, rings=8))
        P.append(box("BusTailLight", (1.02*s, 4.47, 1.25),
                     (0.26, 0.07, 0.72), m["red_light"]))
        P.append(segment("BusMirrorArm", (1.24*s, -4.18, 2.52),
                         (1.46*s, -4.30, 2.52), 0.035, 0.035, m["dark"],
                         verts=6))
        P.append(box("BusMirror", (1.48*s, -4.32, 2.34), (0.12, 0.20, 0.48),
                     m["dark"]))
        for y, mat_key in ((-3.95, "amber_light"), (3.95, "red_light")):
            P.append(box("BusMarkerLight", (1.31*s, y, 0.92),
                         (0.05, 0.20, 0.12), m[mat_key]))
        for sy in (1, -1):
            P.append(box("BusMudflap", (1.10*s, 2.85*sy + 0.62*sy, 0.30),
                         (0.38, 0.07, 0.52), m["dark"]))
    # Double entry doors on the left side near the front, glass panels
    # with a center seam and step well.
    for dy in (-0.34, 0.34):
        P.append(box("BusDoorGlass", (1.30, -3.62 + dy, 1.72),
                     (0.05, 0.62, 1.95), m["vehicle_glass"]))
    P.append(box("BusDoorSeam", (1.32, -3.62, 1.62), (0.05, 0.06, 2.15),
                 m["dark"]))
    P.append(box("BusDoorStep", (1.34, -3.62, 0.30), (0.30, 1.30, 0.16),
                 m["dark"]))
    P.append(box("BusPlate", (0, -4.63, 0.48), (0.62, 0.04, 0.20),
                 m["white"]))
    _door_seams(P, m, 1.29, (-2.55, 0.65, 3.55), 0.62, 1.58, (-2.85,))
    body = join_parts(P, "EvacuationBus")
    return _attach_wheels(body, m, 1.08, 2.85, 0.48, m["bus_paint"],
                          width=0.34)


def npc(m, name, skin_key, shirt, pants, hair_style):
    P = []
    for s in (1, -1):
        P.append(segment("NpcLeg", (0.11*s, 0, 0.82), (0.12*s, 0, 0.10),
                         0.085, 0.065, pants, verts=8))
        P.append(box("NpcShoe", (0.12*s, -0.05, 0.05), (0.13, 0.27, 0.10),
                     m["white"], bevel=0.03))
        P.append(segment("NpcArm", (0.27*s, 0, 1.34), (0.36*s, 0.02, 0.86),
                         0.065, 0.052, shirt, verts=8))
        P.append(sphere("NpcHand", (0.37*s, 0.02, 0.80), (0.055, 0.05, 0.07),
                        m[skin_key], seg=8, rings=6))
    P.append(box("NpcTorso", (0, 0, 1.12), (0.46, 0.27, 0.62), shirt,
                 bevel=0.07))
    P.append(sphere("NpcHead", (0, 0, 1.62), (0.155, 0.145, 0.17),
                    m[skin_key], seg=12, rings=10))
    if hair_style == "cap":
        P.append(sphere("NpcHair", (0, 0.025, 1.70), (0.165, 0.155, 0.13),
                        m["hair"], seg=12, rings=10))
        P.append(box("CapBrim", (0, -0.19, 1.72), (0.24, 0.16, 0.035),
                     m["coral"]))
    else:
        P.append(sphere("NpcHair", (0, 0.04, 1.68), (0.17, 0.16, 0.17),
                        m["hair"], seg=12, rings=10))
        P.append(sphere("HairBun", (0, 0.16, 1.80), (0.09, 0.09, 0.09),
                        m["hair"], seg=10, rings=8))
    for s in (1, -1):
        P.append(sphere("NpcEye", (0.055*s, -0.14, 1.64), (0.016, 0.01, 0.022),
                        m["dark"], seg=8, rings=6))
    return join_parts(P, name)


def _tree_trunk(P, m, top, radius=0.30, lean=(0.12, 0.05)):
    """Tapered trunk with root flares and a bark texture."""
    base = (0, 0, -0.05)
    mid = (lean[0] * 0.4, lean[1] * 0.4, top * 0.55)
    tip = (lean[0], lean[1], top)
    P.append(segment("Trunk", base, mid, radius, radius * 0.72, m["trunk"],
                     verts=11))
    P.append(segment("TrunkUpper", mid, tip, radius * 0.72, radius * 0.48,
                     m["trunk"], verts=10))
    for i in range(6):
        a = i * math.pi / 3 + 0.35
        P.append(segment("RootFlare",
                         (math.cos(a) * radius * 0.55,
                          math.sin(a) * radius * 0.55, 0.34),
                         (math.cos(a) * (radius + 0.42),
                          math.sin(a) * (radius + 0.42), -0.02),
                         radius * 0.42, 0.045, m["trunk"], verts=7))
    P.append(segment("PlanterRing", (0, 0, 0.0), (0, 0, 0.26), 0.88, 0.98,
                     m["concrete_dark"], verts=16))
    P.append(segment("PlanterSoil", (0, 0, 0.24), (0, 0, 0.30), 0.82, 0.82,
                     m["soil"], verts=16))
    return tip


def _branch_canopy(P, m, trunk_tip, ends, leaf_keys, seed, radius=1.25):
    """Two levels of branches ending in layered alpha leaf clusters."""
    for i, end in enumerate(ends):
        mid = ((trunk_tip[0] + end[0]) / 2 + (0.18 if i % 2 else -0.14),
               (trunk_tip[1] + end[1]) / 2,
               (trunk_tip[2] + end[2]) / 2 - 0.12)
        P.append(segment("Branch", trunk_tip, mid, 0.13, 0.085, m["trunk"],
                         verts=8))
        P.append(segment("BranchOuter", mid, end, 0.085, 0.045, m["trunk"],
                         verts=7))
        for j, off in enumerate(((0.55, 0.25, 0.42), (-0.48, -0.30, 0.36))):
            twig_end = (end[0] + off[0], end[1] + off[1], end[2] + off[2])
            P.append(segment("Twig", end, twig_end, 0.042, 0.022,
                             m["trunk"], verts=6))
            leaf_cluster(P, twig_end, radius * 0.86,
                         m[leaf_keys[(i + j) % len(leaf_keys)]],
                         seed + i * 17 + j * 7, cards=3)
        leaf_cluster(P, (end[0], end[1], end[2] + 0.28), radius * 1.18,
                     m[leaf_keys[i % len(leaf_keys)]], seed + i * 31,
                     cards=4)
    # Inner dark clump gives the canopy depth behind the alpha cards.
    core = sphere("CanopyCore", (trunk_tip[0], trunk_tip[1],
                                 trunk_tip[2] + 1.55),
                  (radius * 0.76, radius * 0.68, radius * 0.62),
                  m["leaf_clump"], seg=11, rings=8)
    roughen(core, 0.07, seed + 99)
    for poly in core.data.polygons:
        poly.use_smooth = True
    P.append(core)


def _finish_tree(P, name):
    for part in P:
        if part.data.color_attributes.get("Wind") is None:
            weight = 0.35 if part.name.startswith(
                ("CanopyCore", "PineCore")) else 0.0
            set_wind_color(part, weight, wind_tip=weight)
    obj = join_parts(P, name)
    # Keep only the Wind attribute so it exports as COLOR_0. A default
    # all white color attribute would otherwise take COLOR_0 and push
    # the wind weights to COLOR_1, where a Godot shader cannot read
    # them through the standard COLOR input.
    for attr in list(obj.data.color_attributes):
        if attr.name != "Wind":
            obj.data.color_attributes.remove(attr)
    attr = obj.data.color_attributes.get("Wind")
    if attr is None:
        set_wind_color(obj, 0.0, wind_tip=0.85)
    else:
        obj.data.color_attributes.active_color = attr
    return obj


def tree(m):
    """Broadleaf street tree: roots, branch hierarchy, layered canopy."""
    P = []
    tip = _tree_trunk(P, m, 2.45, radius=0.31)
    ends = [(-1.35, -0.45, 3.75), (1.45, 0.35, 3.95), (0.20, -1.15, 4.25),
            (-0.35, 1.20, 4.10), (0.75, -0.55, 4.75), (-0.85, 0.55, 4.80)]
    _branch_canopy(P, m, tip, ends, ("leaf", "leaf_light"), seed=401,
                   radius=1.28)
    return _finish_tree(P, "Tree")


def tree_b(m):
    """Blossom tree with pink and green alpha clusters."""
    P = []
    tip = _tree_trunk(P, m, 2.60, radius=0.27, lean=(-0.18, 0.08))
    ends = [(-1.45, -0.50, 3.90), (1.30, 0.45, 4.10), (0.10, -1.20, 4.35),
            (-0.45, 1.15, 4.25), (0.55, 0.10, 4.95)]
    _branch_canopy(P, m, tip, ends, ("blossom", "leaf_light", "blossom"),
                   seed=503, radius=1.22)
    for i in range(12):
        a = i * 2.4
        P.append(sphere("FallenPetal", (1.45*math.cos(a), 1.45*math.sin(a),
                                        0.05), (0.24, 0.19, 0.045),
                        m["flower"], seg=8, rings=6))
    return _finish_tree(P, "Tree_B_Blossom")


def tree_c(m):
    """Pine: straight trunk, tiered needle card whorls, cone core."""
    P = []
    tip = _tree_trunk(P, m, 5.6, radius=0.24, lean=(0.05, 0.02))
    core = spike("PineCore", (0.02, 0.01, 1.55), (0.06, 0.03, 6.35), 1.28,
                 m["leaf_clump"], verts=10)
    roughen(core, 0.08, 601)
    for poly in core.data.polygons:
        poly.use_smooth = True
    P.append(core)
    for tier in range(6):
        z = 2.05 + tier * 0.72
        r = 1.72 - tier * 0.235
        for i in range(5):
            a = i * math.pi * 2 / 5 + tier * 0.65
            end = (math.cos(a) * r, math.sin(a) * r, z + 0.18)
            P.append(segment("PineBranch", (0.03, 0.01, z), end, 0.055,
                             0.028, m["trunk"], verts=6))
            leaf_cluster(P, end, r * 0.66, m["pine"],
                         607 + tier * 23 + i * 5, cards=3)
    leaf_cluster(P, (0.06, 0.03, 6.30), 0.62, m["pine"], 701, cards=4)
    return _finish_tree(P, "Tree_C_Pine")


def tree_d(m):
    """Palm: curved ringed trunk, arcing frond cards, coconut cluster."""
    P = []
    pts = [(0, 0, -0.05), (0.10, 0.03, 1.5), (0.30, 0.08, 3.0),
           (0.62, 0.14, 4.35), (1.02, 0.20, 5.45)]
    for i in range(len(pts) - 1):
        P.append(segment("PalmTrunk", pts[i], pts[i + 1],
                         0.26 - i * 0.035, 0.225 - i * 0.035, m["trunk"],
                         verts=10))
    for i in range(7):
        z = 0.55 + i * 0.72
        x = 0.04 + z * z * 0.030
        P.append(torus("PalmRing", (x, 0.02 + z * 0.03, z), 0.255 - i*0.012,
                       0.028, m["soil"], rot=(0, 0, 0)))
    for i in range(6):
        a = i * math.pi / 3 + 0.4
        P.append(segment("RootFlare", (math.cos(a) * 0.14,
                                       math.sin(a) * 0.14, 0.32),
                         (math.cos(a) * 0.62, math.sin(a) * 0.62, -0.02),
                         0.11, 0.04, m["trunk"], verts=7))
    P.append(segment("PlanterRing", (0, 0, 0.0), (0, 0, 0.26), 0.88, 0.98,
                     m["concrete_dark"], verts=16))
    crown = pts[-1]
    for i in range(9):
        a = i * math.pi * 2 / 9 + 0.22
        droop = 0.55 + (i % 3) * 0.28
        mid = (crown[0] + math.cos(a) * 1.15, crown[1] + math.sin(a) * 1.15,
               crown[2] + 0.72)
        end = (crown[0] + math.cos(a) * 2.35, crown[1] + math.sin(a) * 2.35,
               crown[2] + 0.72 - droop)
        P.append(segment("FrondStem", crown, mid, 0.045, 0.030, m["trunk"],
                         verts=6))
        P.append(segment("FrondStemOuter", mid, end, 0.030, 0.016,
                         m["trunk"], verts=6))
        for t in (0.45, 0.78, 1.0):
            pos = (mid[0] + (end[0] - mid[0]) * t,
                   mid[1] + (end[1] - mid[1]) * t,
                   mid[2] + (end[2] - mid[2]) * t)
            leaf_cluster(P, pos, 0.98 - t * 0.26, m["palm"],
                         809 + i * 19 + int(t * 10), cards=2)
    for dx, dy in ((-0.24, 0.10), (0.22, -0.14), (0.02, 0.28)):
        P.append(sphere("Coconut", (crown[0] + dx, crown[1] + dy,
                                    crown[2] - 0.28), (0.17, 0.17, 0.19),
                        m["soil"], seg=10, rings=8))
    return _finish_tree(P, "Tree_D_Palm")


def lamp(m):
    P = [segment("LampPole", (0, 0, 0), (0, 0, 5.6), 0.11, 0.08, m["dark"],
                 verts=10),
         segment("LampBase", (0, 0, 0), (0, 0, 0.55), 0.24, 0.16, m["dark"],
                 verts=10),
         segment("LampArm", (0, 0, 5.55), (0, -1.55, 5.95), 0.07, 0.055,
                 m["dark"], verts=8),
         box("LampHead", (0, -1.75, 5.92), (0.42, 0.85, 0.18), m["dark"],
             bevel=0.05),
         box("LampBulb", (0, -1.75, 5.80), (0.32, 0.68, 0.08),
             m["lamp_glow"])]
    P.append(segment("LampBannerArm", (0, 0, 4.9), (1.05, 0, 4.9), 0.04,
                     0.04, m["dark"], verts=7))
    P.append(box("LampBanner", (0.62, 0, 4.05), (0.78, 0.06, 1.65),
                 m["coral"], bevel=0.03))
    P.append(star_prism("LampBannerStar", (0.62, -0.055, 4.25), 0.26, 0.04,
                        m["yellow"]))
    P.append(box("LampBannerStripe", (0.62, -0.055, 3.62), (0.58, 0.04, 0.16),
                 m["white"]))
    return join_parts(P, "StreetLamp")


def sign(m):
    P = [segment("SignPole", (0, 0, 0), (0, 0, 3.4), 0.07, 0.06, m["dark"],
                 verts=8),
         box("SignBoard", (0, 0, 3.05), (2.3, 0.12, 0.95), m["teal"],
             bevel=0.05),
         box("SignStripe", (0.25, -0.075, 3.05), (1.45, 0.03, 0.34),
             m["white"]),
         star_prism("SignStar", (-0.82, -0.09, 3.05), 0.30, 0.05,
                    m["yellow"]),
         box("SignArrow", (0.62, -0.08, 2.42), (1.15, 0.08, 0.34),
             m["yellow"], bevel=0.03)]
    P.append(spike("ArrowTip", (1.2, -0.08, 2.42), (1.62, -0.08, 2.42), 0.24,
                   m["yellow"], verts=4))
    return join_parts(P, "CitySign")


def traffic_light(m):
    P = [segment("TrafficPole", (0, 0, 0), (0, 0, 5.4), 0.10, 0.08,
                 m["dark"], verts=10),
         segment("TrafficArm", (0, 0, 5.35), (0, -3.1, 5.55), 0.07, 0.06,
                 m["dark"], verts=8),
         box("TrafficBox", (0, -3.1, 4.85), (0.42, 0.34, 1.15), m["dark"],
             bevel=0.05)]
    for i, key in enumerate(("red_light", "amber_light", "green_light")):
        P.append(cyl_y("TrafficLamp", (0, -3.30, 5.22 - i*0.38), 0.125, 0.07,
                       m[key], verts=12))
        P.append(box("TrafficVisor", (0, -3.38, 5.36 - i*0.38),
                     (0.36, 0.30, 0.06), m["dark"], rot=(D(18), 0, 0)))
    P.append(box("PedSignalBox", (0.42, 0, 3.15), (0.52, 0.30, 0.72),
                 m["dark"], bevel=0.05))
    P.append(box("PedSignalHand", (0.42, -0.17, 3.32), (0.30, 0.04, 0.24),
                 m["amber_light"]))
    P.append(box("PedSignalWalk", (0.42, -0.17, 2.98), (0.30, 0.04, 0.24),
                 m["green_light"]))
    P.append(box("StreetNameSign", (0, -1.5, 5.72), (0.08, 2.1, 0.42),
                 m["teal"]))
    return join_parts(P, "TrafficLight")


def road(m):
    """Black asphalt segment, 9 m carriageway by 14 m, sidewalks included.

    Length runs along Blender Y, which is Godot Z, matching an avenue
    along Z. Tile it end to end; scale X by 2 for an 18 m carriageway.
    Cracks, patches and oil stains live in the asphalt texture, with
    geometry markings, curbs, drains and a manhole on top.
    """
    P = [box("RoadSlab", (0, 0, 0.03), (9, 14, 0.06), m["asphalt"]),
         box("SidewalkL", (-5.6, 0, 0.09), (2.2, 14, 0.18), m["sidewalk"]),
         box("SidewalkR", (5.6, 0, 0.09), (2.2, 14, 0.18), m["sidewalk"])]
    # Double yellow center line and white lane dashes.
    for x in (-0.22, 0.22):
        P.append(box("CenterLine", (x, 0, 0.072), (0.16, 14, 0.025),
                     m["yellow"]))
    for x in (-2.35, 2.35):
        for i in range(4):
            P.append(box("LaneDash", (x, -5.25 + i*3.5, 0.072),
                         (0.18, 1.7, 0.025), m["road_white"]))
    for s in (1, -1):
        # Edge line, concrete curb and gutter.
        P.append(box("EdgeLine", (4.18*s, 0, 0.070), (0.16, 14, 0.022),
                     m["road_white"]))
        P.append(box("Curb", (4.62*s, 0, 0.11), (0.30, 14, 0.22),
                     m["concrete"]))
        P.append(box("Gutter", (4.38*s, 0, 0.058), (0.34, 14, 0.018),
                     m["concrete_dark"]))
        # Parking ticks instead of the old green bike lane.
        for i in range(5):
            P.append(box("ParkingTick", (3.72*s, -5.6 + i*2.8, 0.068),
                         (0.85, 0.14, 0.02), m["road_white"]))
        for y in (-4.5, 0.5, 5.0):
            P.append(box("DrainGrate", (4.30*s, y, 0.082),
                         (0.52, 0.90, 0.03), m["dark"]))
            for slot in range(4):
                P.append(box("DrainSlot", (4.30*s, y - 0.30 + slot*0.20,
                                           0.100), (0.38, 0.07, 0.012),
                             m["metal"]))
    # Crosswalk and stop line at the south end.
    for i in range(6):
        P.append(box("CrosswalkStripe", (-3.6 + i*1.45, -6.05, 0.072),
                     (0.88, 1.15, 0.025), m["road_white"]))
    P.append(box("StopLine", (2.25, -4.85, 0.072), (4.1, 0.42, 0.025),
                 m["road_white"]))
    # Manhole with raised ring and lid ribs.
    P.append(segment("ManholeLid", (-1.6, 2.8, 0.06), (-1.6, 2.8, 0.105),
                     0.52, 0.52, m["dark"], verts=18))
    P.append(torus("ManholeRing", (-1.6, 2.8, 0.105), 0.42, 0.035,
                   m["metal"], rot=(0, 0, 0)))
    P.append(box("ManholeRib", (-1.6, 2.8, 0.108), (0.72, 0.09, 0.015),
                 m["metal"]))
    P.append(box("ManholeRibCross", (-1.6, 2.8, 0.108), (0.09, 0.72, 0.015),
                 m["metal"]))
    # Geometry crack strips and a tar patch over the textured asphalt.
    for x, y, rot, length in ((1.7, 4.4, 24, 2.6), (-2.9, -1.8, -38, 2.1),
                              (3.1, -3.2, 68, 1.7), (-0.8, 6.0, 12, 2.3)):
        P.append(box("RoadCrack", (x, y, 0.066), (length, 0.09, 0.014),
                     m["dark"], rot=(0, 0, D(rot))))
    P.append(box("TarPatch", (1.85, 1.15, 0.064), (2.3, 1.7, 0.016),
                 m["concrete_dark"], rot=(0, 0, D(6))))
    # Sidewalk expansion joints and tactile paving near the crosswalk.
    for s in (1, -1):
        for i in range(7):
            P.append(box("SidewalkJoint", (5.6*s, -6.0 + i*2.0, 0.185),
                         (2.2, 0.07, 0.012), m["concrete_dark"]))
        P.append(box("TactilePaving", (5.15*s, -6.05, 0.188),
                     (1.15, 1.15, 0.018), m["yellow"]))
    return join_parts(P, "RoadSegment")


def bus_stop(m):
    P = []
    for x in (-1.9, 1.9):
        P.append(segment("BusStopPost", (x, 0.55, 0), (x, 0.55, 2.75),
                         0.07, 0.07, m["dark"], verts=9))
        P.append(segment("BusStopFrontPost", (x, -0.75, 0), (x, -0.75, 2.75),
                         0.06, 0.06, m["dark"], verts=9))
    P.append(box("BusStopRoof", (0, -0.1, 2.88), (4.5, 1.95, 0.16),
                 m["teal"], rot=(D(5), 0, 0), bevel=0.05))
    P.append(box("BusStopGlass", (0, 0.60, 1.45), (4.0, 0.07, 2.2),
                 m["glass_cool"]))
    P.append(box("BusStopAd", (-1.25, 0.52, 1.45), (1.35, 0.06, 1.85),
                 m["sign_pink"]))
    P.append(star_prism("BusStopAdStar", (-1.25, 0.46, 1.75), 0.42, 0.06,
                        m["yellow"]))
    P.append(box("BusStopBench", (0.75, 0.28, 0.62), (2.5, 0.55, 0.12),
                 m["trunk"], bevel=0.04))
    for x in (-0.25, 1.75):
        P.append(box("BusStopBenchLeg", (x, 0.28, 0.30), (0.14, 0.5, 0.6),
                     m["dark"]))
    sign_board(P, m, (0, -0.92, 2.45), 3.4, 0.62, m["dark"],
               m["sign_cyan"], letters=5)
    P.append(segment("BusSignPole", (2.55, -0.7, 0), (2.55, -0.7, 3.3),
                     0.055, 0.055, m["dark"], verts=8))
    P.append(box("BusSign", (2.55, -0.7, 3.05), (0.85, 0.09, 0.85),
                 m["yellow"], bevel=0.05))
    P.append(box("BusSignBus", (2.55, -0.76, 3.02), (0.58, 0.04, 0.38),
                 m["dark"]))
    return join_parts(P, "BusStop")


def fire_hydrant(m):
    P = [segment("HydrantBase", (0, 0, 0), (0, 0, 0.14), 0.30, 0.26,
                 m["hydrant"], verts=12),
         segment("HydrantBody", (0, 0, 0.12), (0, 0, 0.72), 0.21, 0.18,
                 m["hydrant"], verts=12),
         sphere("HydrantDome", (0, 0, 0.78), (0.20, 0.20, 0.18),
                m["yellow"], seg=12, rings=9),
         segment("HydrantTopNut", (0, 0, 0.90), (0, 0, 1.02), 0.07, 0.07,
                 m["metal"], verts=6)]
    for s in (1, -1):
        P.append(segment("HydrantCap", (0.16*s, 0, 0.55), (0.34*s, 0, 0.55),
                         0.11, 0.11, m["yellow"], verts=10))
        P.append(torus("HydrantChain", (0.30*s, -0.10, 0.42), 0.11, 0.022,
                       m["metal"], rot=(0, D(70), 0)))
    P.append(segment("HydrantFrontCap", (0, -0.16, 0.48), (0, -0.34, 0.48),
                     0.13, 0.13, m["yellow"], verts=10))
    P.append(torus("HydrantRing", (0, 0, 0.30), 0.225, 0.035, m["yellow"],
                   rot=(0, 0, 0)))
    return join_parts(P, "FireHydrant")


def trash_bin(m):
    P = [segment("BinBody", (0, 0, 0.06), (0, 0, 1.02), 0.34, 0.40,
                 m["teal"], verts=14),
         segment("BinRim", (0, 0, 1.0), (0, 0, 1.12), 0.44, 0.44,
                 m["dark"], verts=14),
         sphere("BinLid", (0, 0, 1.14), (0.40, 0.40, 0.16), m["dark"],
                seg=13, rings=9),
         box("BinSlot", (0, -0.42, 0.82), (0.44, 0.06, 0.16), m["dark"])]
    for i in range(8):
        a = i * math.pi / 4
        P.append(box("BinSlat", (0.40*math.cos(a), 0.40*math.sin(a), 0.55),
                     (0.07, 0.07, 0.86), m["dark"], rot=(0, 0, a)))
    P.append(star_prism("BinStar", (0, -0.43, 0.48), 0.15, 0.04,
                        m["yellow"]))
    return join_parts(P, "TrashBin")


def road_barrier(m):
    P = [box("BarrierBoard", (0, 0, 0.92), (2.6, 0.10, 0.42), m["white"],
             bevel=0.04)]
    for i in range(5):
        P.append(box("BarrierStripe", (-1.05 + i*0.52, -0.07, 0.92),
                     (0.30, 0.04, 0.44), m["coral"], rot=(0, 0, D(28))))
    for x in (-1.05, 1.05):
        P.append(segment("BarrierLeg", (x, 0.42, 0), (x, 0, 0.78), 0.055,
                         0.055, m["metal"], verts=8))
        P.append(segment("BarrierLegBack", (x, -0.42, 0), (x, 0, 0.78),
                         0.055, 0.055, m["metal"], verts=8))
        P.append(box("BarrierFoot", (x, 0, 0.05), (0.34, 1.05, 0.10),
                     m["dark"]))
    for x in (-0.85, 0, 0.85):
        P.append(sphere("BarrierLight", (x, -0.12, 1.28), (0.11, 0.09, 0.11),
                        m["amber_light"], seg=9, rings=7))
        P.append(segment("BarrierLightPost", (x, 0, 1.12), (x, -0.08, 1.24),
                         0.035, 0.035, m["dark"], verts=6))
    return join_parts(P, "RoadBarrier")


def bench(m):
    P = []
    for i in range(3):
        P.append(box("BenchSlat", (0, -0.28 + i*0.28, 0.62), (2.3, 0.22, 0.09),
                     m["trunk"], bevel=0.03))
    for i in range(2):
        P.append(box("BenchBackSlat", (0, 0.42 + i*0.07, 1.02 + i*0.34),
                     (2.3, 0.09, 0.26), m["trunk"], rot=(D(-12), 0, 0),
                     bevel=0.03))
    for x in (-0.95, 0.95):
        P.append(box("BenchLeg", (x, 0, 0.30), (0.14, 0.85, 0.60),
                     m["dark"]))
        P.append(segment("BenchBackPost", (x, 0.38, 0.55), (x, 0.55, 1.45),
                         0.055, 0.055, m["dark"], verts=8))
        P.append(box("BenchArm", (x, -0.05, 0.92), (0.10, 0.85, 0.08),
                     m["metal"]))
    return join_parts(P, "Bench")


def planter_box(m):
    P = [box("PlanterBody", (0, 0, 0.42), (2.6, 0.95, 0.84),
             m["concrete_dark"], bevel=0.07),
         box("PlanterSoil", (0, 0, 0.87), (2.42, 0.78, 0.08), m["soil"]),
         box("PlanterTrim", (0, -0.50, 0.72), (2.64, 0.06, 0.16),
             m["yellow"])]
    for x in (-0.95, -0.32, 0.32, 0.95):
        shrub = sphere("PlanterShrub", (x, 0, 1.22), (0.42, 0.40, 0.40),
                       m["leaf_clump"], seg=11, rings=9)
        roughen(shrub, 0.08, 990 + int((x + 2) * 10))
        P.append(shrub)
        for dx, dy in ((-0.22, -0.28), (0.18, -0.30), (0.0, 0.30)):
            P.append(sphere("PlanterFlower", (x + dx, dy, 1.38),
                            (0.09, 0.09, 0.09),
                            m["flower"] if dx < 0 else m["sign_pink"],
                            seg=8, rings=6))
    return join_parts(P, "PlanterBox")


def crosswalk_sign(m):
    P = [segment("CrosswalkPole", (0, 0, 0), (0, 0, 3.15), 0.06, 0.055,
                 m["metal"], verts=9),
         box("CrosswalkDiamond", (0, 0, 2.72), (1.05, 0.09, 1.05),
             m["yellow"], rot=(0, 0, D(45)), bevel=0.05),
         box("CrosswalkDiamondInner", (0, -0.06, 2.72), (0.88, 0.04, 0.88),
             m["white"], rot=(0, 0, D(45)))]
    # Simple walking figure from blocks on the diamond.
    P.append(sphere("WalkerHead", (0.05, -0.11, 3.02), (0.11, 0.05, 0.11),
                    m["dark"], seg=9, rings=7))
    P.append(segment("WalkerBody", (0.02, -0.11, 2.92), (-0.06, -0.11, 2.62),
                     0.055, 0.05, m["dark"], verts=7))
    P.append(segment("WalkerLegA", (-0.06, -0.11, 2.62), (0.20, -0.11, 2.34),
                     0.045, 0.04, m["dark"], verts=7))
    P.append(segment("WalkerLegB", (-0.06, -0.11, 2.62), (-0.28, -0.11, 2.40),
                     0.045, 0.04, m["dark"], verts=7))
    P.append(segment("WalkerArm", (0.0, -0.11, 2.86), (0.26, -0.11, 2.66),
                     0.04, 0.035, m["dark"], verts=7))
    for i in range(3):
        P.append(box("CrosswalkStripeMark", (-0.28 + i*0.28, -0.11, 2.28),
                     (0.16, 0.04, 0.07), m["dark"]))
    P.append(box("CrosswalkPlaque", (0, -0.02, 1.72), (0.95, 0.08, 0.42),
                 m["teal"], bevel=0.04))
    return join_parts(P, "CrosswalkSign")


def water_tower(m):
    P = []
    for x in (-1.7, 1.7):
        for y in (-1.7, 1.7):
            P.append(segment("TowerLeg", (x*1.25, y*1.25, 0), (x, y, 7.6),
                             0.16, 0.14, m["dark"], verts=8))
    for z in (2.2, 4.6, 7.0):
        P.append(box("TowerBraceX", (0, -1.95 + z*0.03, z), (4.4, 0.12, 0.12),
                     m["metal"]))
        P.append(box("TowerBraceBack", (0, 1.95 - z*0.03, z),
                     (4.4, 0.12, 0.12), m["metal"]))
    P.append(segment("TowerTank", (0, 0, 7.6), (0, 0, 11.2), 2.55, 2.30,
                     m["trunk"], verts=16))
    for z in (8.4, 9.6, 10.8):
        P.append(torus("TankBand", (0, 0, z), 2.52 - (z-8.4)*0.09, 0.07,
                       m["dark"], rot=(0, 0, 0)))
    P.append(spike("TowerRoof", (0, 0, 11.2), (0, 0, 12.9), 2.75, m["roof"],
                   verts=16))
    P.append(star_prism("TowerStar", (0, -2.52, 9.6), 0.85, 0.12,
                        m["yellow"]))
    P.append(segment("TowerLadder", (2.35, -0.6, 0), (2.05, -0.6, 8.2),
                     0.05, 0.05, m["metal"], verts=6))
    P.append(segment("TowerLadderRail", (2.35, -1.05, 0), (2.05, -1.05, 8.2),
                     0.05, 0.05, m["metal"], verts=6))
    for i in range(9):
        z = 0.7 + i*0.85
        P.append(box("TowerRung", (2.32 - i*0.033, -0.82, z),
                     (0.06, 0.48, 0.06), m["metal"]))
    P.append(sphere("TowerBeacon", (0, 0, 13.05), (0.17, 0.17, 0.17),
                    m["red_light"], seg=9, rings=7))
    return join_parts(P, "WaterTower")


def ac_unit_standalone(m):
    P = []
    ac_unit(P, m, (0, 0, 0.62), 1.45)
    P.append(box("ACStand", (0, 0, 0.10), (1.85, 1.35, 0.20),
                 m["concrete_dark"]))
    P.append(segment("ACPipe", (0.75, 0.45, 0.85), (1.25, 0.85, 1.55),
                     0.09, 0.09, m["metal"], verts=8))
    return join_parts(P, "ACUnit")


def traffic_cone(m):
    P = [box("ConeBase", (0, 0, 0.05), (0.62, 0.62, 0.10), m["coral"],
             bevel=0.03),
         spike("ConeBody", (0, 0, 0.08), (0, 0, 0.92), 0.30, m["coral"],
               verts=13),
         segment("ConeStripe", (0, 0, 0.42), (0, 0, 0.62), 0.205, 0.155,
                 m["white"], verts=13)]
    return join_parts(P, "TrafficCone")


def build_city():
    clear_scene()
    m = city_materials()
    shirt_a = mat("NpcShirtA", (0.10, 0.55, 0.75), 0.8)
    pants_a = mat("NpcPantsA", (0.16, 0.18, 0.30), 0.85)
    shirt_b = mat("NpcShirtB", (0.85, 0.55, 0.12), 0.8)
    pants_b = mat("NpcPantsB", (0.25, 0.45, 0.30), 0.85)
    pieces = [building_a(m), building_b(m), building_c(m), building_d(m),
              building_e(m), building_f(m), car(m), taxi(m), van(m),
              evacuation_bus(m),
              npc(m, "NPC_A", "skin_a", shirt_a, pants_a, "cap"),
              npc(m, "NPC_B", "skin_b", shirt_b, pants_b, "bun"),
              tree(m), tree_b(m), tree_c(m), tree_d(m), lamp(m), sign(m),
              traffic_light(m),
              road(m), bus_stop(m), fire_hydrant(m), trash_bin(m),
              road_barrier(m), bench(m), planter_box(m), crosswalk_sign(m),
              water_tower(m), ac_unit_standalone(m), traffic_cone(m)]
    # Compact preview grid. Each piece keeps its own ground-center origin,
    # so Godot code should extract nodes by name and place them; loading the
    # whole kit only makes sense as a distant backdrop.
    layout = {
        "Building_A_Tower": (-30, 16), "Building_D_GlassTower": (-15, 16),
        "Building_B_Midrise": (0, 15), "Building_E_BrickWalkup": (15, 15),
        "WaterTower": (28, 15),
        "Building_C_Shop": (-27, -2), "Building_F_Cafe": (-13, -2),
        "RoadSegment": (2, -2), "Car": (12.5, -4), "Car_B_Taxi": (17, -4),
        "Car_C_Van": (22.5, -4), "EvacuationBus": (34, -11),
        "Tree": (28.5, -3),
        "Tree_B_Blossom": (-33, -13), "Tree_C_Pine": (33, -3),
        "Tree_D_Palm": (-28.5, -3), "BusStop": (-26, -13),
        "StreetLamp": (-20, -13), "TrafficLight": (-15.5, -13),
        "CitySign": (-10.5, -13), "CrosswalkSign": (-6.5, -13),
        "Bench": (-2.5, -13), "PlanterBox": (1.5, -13),
        "RoadBarrier": (6, -13), "TrashBin": (9.5, -13),
        "FireHydrant": (12, -13), "TrafficCone": (14.5, -13),
        "ACUnit": (17.5, -13), "NPC_A": (21, -13), "NPC_B": (23, -13),
    }
    for obj in pieces:
        x, y = layout[obj.name]
        obj.location.x = x
        obj.location.y = y
    export_glb("city_kit", pieces, os.path.join(MODELS, "city_kit.glb"),
               blend_name="city_kit.blend",
               forward_godot="+Z all pieces, NPC_A NPC_B child yaw PI",
               child_yaw_rad=0.0)


def main():
    builders = {"starboy": build_starboy, "monster": build_monster,
                "npcs": build_npcs, "weapons": build_weapons,
                "city": build_city}
    if SELECTED:
        for name in SELECTED:
            if name not in builders:
                raise SystemExit("unknown asset group: " + name)
            builders[name]()
        print("SELECTIVE_METRICS", json.dumps(METRICS["assets"]))
        return
    build_starboy()
    build_monster()
    build_npcs()
    build_weapons()
    build_city()
    METRICS["total_triangles"] = sum(
        entry["triangles"] for entry in METRICS["assets"].values())
    METRICS["total_bytes"] = sum(
        entry["bytes"] for entry in METRICS["assets"].values())
    METRICS["npc_usage"] = (
        "Load npc_a.glb through npc_e.glb per civilian; each has its own "
        "rig, secondary bones and Idle Walk Run Panic Fall Phone Chat Wave "
        "Point clips. NPC_A and NPC_B inside city_kit.glb stay as static "
        "backdrop figures for compatibility.")
    METRICS["city_usage"] = (
        "Extract city_kit.glb nodes by name, reset the preview grid node "
        "translation to zero, then place the piece; every origin is its "
        "ground center. Buildings cars and props face +Z in Godot: east "
        "side of a Z avenue yaw -PI/2, west side yaw +PI/2. NPC_A and "
        "NPC_B face +Z, child yaw PI. Car, Car_B_Taxi, Car_C_Van and "
        "EvacuationBus each carry exactly four wheel child nodes "
        "Wheel_FL, Wheel_FR, Wheel_RL, Wheel_RR with origins on the "
        "axle hubs, front +Z and left +X in Godot local space, plus "
        "thin top half Fender_FL, Fender_FR, Fender_RL, Fender_RR "
        "nodes. Spin wheels around local X, steer around vehicle Y. "
        "Loading the whole kit shows the preview grid.")
    METRICS["orientation"] = {
        "starboy_npc_weapons": "face +Z in Godot, gameplay child yaw PI, "
                               "do not flip the GLB",
        "giant_monster": "faces +Z in Godot, child yaw 0, weak points +Z",
        "city_buildings_cars_props": "face +Z in Godot, east yaw -PI/2, "
                                     "west yaw +PI/2 on a Z avenue",
        "road_segment": "length along Godot Z, 9 m carriageway along X",
        "vehicle_wheels": "Wheel_FL front left, Wheel_FR front right, "
                          "Wheel_RL rear left, Wheel_RR rear right in "
                          "Godot local space: front +Z, left +X, up +Y, "
                          "axle along X, spin around local X",
    }
    METRICS["tree_wind"] = (
        "COLOR_0 red channel is wind sway weight, 0 at trunk and roots, "
        "1 at leaf card tips. Leaf materials are alpha MASK: "
        "LeavesWindAlpha, LeavesLightWindAlpha, BlossomWindAlpha, "
        "PineNeedlesWindAlpha, PalmFrondsWindAlpha.")
    METRICS["limitations"] = [
        "Smooth skinning blends two to four influences at major joints; "
        "parts are still joined primitives, so silhouettes stay stylized "
        "and extreme poses can pinch at elbows and knees.",
        "No facial blendshapes or cloth simulation; scarf, backpack, "
        "hair, ears, bags and hands ride secondary bones with keyed lag "
        "plus runtime spring motion in the actor factory.",
        "Monster and city textures are procedural and embedded in the GLB "
        "files; the largest texture is 1024 px, so Android VRAM stays "
        "bounded. Godot import compression still applies on export.",
        "Weapons are separate GLB files with grip origins and muzzles "
        "toward +Z in Godot; gameplay child yaw PI turns them to aim.",
        "City kit pieces arrive in a preview grid; extract, reset node "
        "translation, and reposition the named nodes when building.",
        "Monster Death is a grounded collapse keyed on the hips; "
        "verify_assets.py samples Idle, Walk and Death foot vertices "
        "and fails below z -0.06 m in native scale.",
        "Leaf cards are alpha MASK planes with COLOR_0 red wind weights; "
        "the Godot foliage wind shader reads them at runtime.",
    ]
    with open(os.path.join(DOCS, "asset_metrics.json"), "w") as fh:
        json.dump(METRICS, fh, indent=2)
    print("METRICS written", os.path.join(DOCS, "asset_metrics.json"))


main()
