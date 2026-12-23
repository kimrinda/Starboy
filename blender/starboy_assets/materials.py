"""Principled materials and procedural PBR textures. Texture generators take ctx for the texture inventory and the deterministic seed offset."""

import json
import math
import os
import re
import struct

try:
    import bpy
except ImportError:  # pure tests import this module without Blender
    bpy = None
try:
    from mathutils import Euler, Quaternion, Vector
except ImportError:
    Euler = Quaternion = Vector = None

import numpy as _np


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


def _fbm(ctx, w, h, seed, octaves=(4, 8, 16, 32, 64)):
    rng = ctx.rng(seed)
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


def make_image(ctx, name, arr, colorspace="sRGB"):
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
    ctx.texture_inventory[name] = {"width": w, "height": h,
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


def _rough_image(ctx, name, rough_field, size=None):
    if size and rough_field.shape[0] != size:
        step = rough_field.shape[0] // size
        rough_field = rough_field[::step, ::step][:size, :size]
    h, w = rough_field.shape
    arr = _np.zeros((h, w, 4), dtype=_np.float32)
    arr[..., 1] = _np.clip(rough_field, 0.03, 1.0)
    arr[..., 3] = 1.0
    return make_image(ctx, name, arr, "Non-Color")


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


def monster_skin_textures(ctx, prefix, base, dark, light, seed, size=1024):
    """Cracked scale hide: jittered voronoi cells with dark grooves."""
    rng = ctx.rng(seed)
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
    grain = _fbm(ctx, size, size, seed + 7)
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
        "albedo": make_image(ctx, prefix + "_albedo", arr),
        "normal": make_image(ctx, prefix + "_normal",
                             _normal_from_height(height, 1.15),
                             "Non-Color"),
        "rough": _rough_image(ctx, prefix + "_rough", rough, size=512),
    }


def belly_textures(ctx, size=512):
    """Segmented pale belly plates with dark seams."""
    rng = ctx.rng(41)
    grain = _fbm(ctx, size, size, 43)
    ys = _np.linspace(0, 1, size)[:, None] * _np.ones((1, size))
    band = _np.abs(((ys * 7.0) % 1.0) - 0.5) * 2.0
    seam = _np.clip(1.0 - (1.0 - band) * 9.0, 0, 1)
    scale = monster_skin_textures(ctx, "belly_scale_tmp", (0.62, 0.57, 0.44),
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
    ctx.texture_inventory.pop("belly_scale_tmp_albedo", None)
    for old, new in (("belly_scale_tmp_normal", "monster_belly_normal"),
                     ("belly_scale_tmp_rough", "monster_belly_rough")):
        scale["normal" if "normal" in old else "rough"].name = new
        ctx.texture_inventory[new] = ctx.texture_inventory.pop(old)
        ctx.texture_inventory[new]["name"] = new
    return {"albedo": make_image(ctx, "monster_belly_albedo", arr),
            "normal": scale["normal"], "rough": scale["rough"]}


def glass_facade_textures(ctx, prefix, cols, rows, seed, lit_ratio=0.16,
                          tint=(0.36, 0.52, 0.66), size=1024):
    """Curtain wall: blue grey reflective panes, dark mullions, lit rooms.

    Returns albedo, emissive (lit panes only) and roughness images. The
    texture is one full facade, so box UVs map it per building face.
    """
    rng = ctx.rng(seed)
    arr = _np.zeros((size, size, 4), dtype=_np.float32)
    emis = _np.zeros((size, size, 4), dtype=_np.float32)
    rough = _np.full((size, size), 0.55, dtype=_np.float32)
    arr[..., 0], arr[..., 1], arr[..., 2] = 0.13, 0.16, 0.19
    arr[..., 3] = 1.0
    emis[..., 3] = 1.0
    cw, ch = size / cols, size / rows
    streak = _fbm(ctx, size, size, seed + 3, octaves=(2, 4, 8))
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
    return {"albedo": make_image(ctx, prefix + "_albedo", arr),
            "emissive": make_image(ctx, prefix + "_emissive", emis),
            "rough": _rough_image(ctx, prefix + "_rough", rough, size=512)}


def storefront_texture(ctx, seed=97, w=1024, h=512):
    """Ground floor glass: doors, warm interior, shelves and counters."""
    rng = ctx.rng(seed)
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
    return {"albedo": make_image(ctx, "storefront_albedo", arr),
            "emissive": make_image(ctx, "storefront_emissive", emis)}


def masonry_texture(ctx, prefix, base, mortar, seed, rows=10, cols=5,
                    size=512):
    rng = ctx.rng(seed)
    grain = _fbm(ctx, size, size, seed + 1)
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
    return {"albedo": make_image(ctx, prefix + "_albedo",
                                 _np.clip(arr, 0, 1)),
            "normal": make_image(ctx, prefix + "_normal",
                                 _normal_from_height(height, 1.4),
                                 "Non-Color")}


def concrete_texture(ctx, prefix, base, seed, size=512, panels=2):
    grain = _fbm(ctx, size, size, seed)
    fine = ctx.rng(seed + 5).random((size, size)).astype(_np.float32)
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
    stains = _fbm(ctx, size, size, seed + 9, octaves=(2, 4))
    arr[..., :3] *= (1.0 - _np.clip(stains - 0.62, 0, 1)[..., None] * 0.35)
    return {"albedo": make_image(ctx, prefix + "_albedo",
                                 _np.clip(arr, 0, 1)),
            "normal": make_image(ctx, prefix + "_normal",
                                 _normal_from_height(grain * 0.3, 1.2),
                                 "Non-Color")}


def asphalt_texture(ctx, size=1024):
    rng = ctx.rng(131)
    grain = _fbm(ctx, size, size, 137)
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
    return {"albedo": make_image(ctx, "asphalt_albedo", _np.clip(arr, 0, 1)),
            "normal": make_image(ctx, "asphalt_normal",
                                 _normal_from_height(grain * 0.35, 1.6),
                                 "Non-Color"),
            "rough": _rough_image(ctx, "asphalt_rough", rough, size=512)}


def bark_texture(ctx, size=512):
    rng = ctx.rng(149)
    grain = _fbm(ctx, size, size, 151, octaves=(8, 16, 32, 64))
    xs = _np.linspace(0, 1, size)[None, :] * _np.ones((size, 1))
    furrow = _np.abs(_np.sin((xs * 14 + grain * 1.6) * math.pi))
    tone = 0.45 + furrow * 0.75 + (grain - 0.5) * 0.4
    arr = _np.zeros((size, size, 4), dtype=_np.float32)
    arr[..., 0] = 0.30 * tone
    arr[..., 1] = 0.21 * tone
    arr[..., 2] = 0.14 * tone
    arr[..., 3] = 1.0
    return {"albedo": make_image(ctx, "bark_albedo", _np.clip(arr, 0, 1)),
            "normal": make_image(ctx, "bark_normal",
                                 _normal_from_height(furrow, 2.4),
                                 "Non-Color")}


def leaf_card_texture(ctx, prefix, palette, seed, size=512, count=520,
                      needle=False):
    """Alpha leaf cluster card. Palette is a list of RGB tuples."""
    rng = ctx.rng(seed)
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
    return make_image(ctx, prefix + "_albedo", _np.clip(arr, 0, 1))


def leaf_clump_texture(ctx, size=256):
    grain = _fbm(ctx, size, size, 167, octaves=(16, 32, 64))
    arr = _np.zeros((size, size, 4), dtype=_np.float32)
    arr[..., 0] = 0.10 + grain * 0.16
    arr[..., 1] = 0.30 + grain * 0.34
    arr[..., 2] = 0.10 + grain * 0.12
    arr[..., 3] = 1.0
    return make_image(ctx, "leaf_clump_albedo", arr)


def vehicle_paint_textures(ctx, prefix, color, seed, size=512):
    """Car paint with panel seams, door outline and metallic flake.

    The albedo carries subtle tone variation and dark seam lines, the
    normal map grooves the seams, and the roughness map keeps panels
    glossy while seams and lower grime read rougher. Box projected UVs
    repeat the sheet about every four meters on vehicle bodies.
    """
    rng = ctx.rng(seed)
    grain = _fbm(ctx, size, size, seed + 1, octaves=(4, 8, 16, 32))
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
    return {"albedo": make_image(ctx, prefix + "_albedo", _np.clip(arr, 0, 1)),
            "normal": make_image(ctx, prefix + "_normal",
                                 _normal_from_height(height, 1.8),
                                 "Non-Color"),
            "rough": _rough_image(ctx, prefix + "_rough", rough)}
