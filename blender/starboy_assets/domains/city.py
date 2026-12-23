"""City domain: materials, buildings, the static backdrop npc figure, and kit assembly. Vehicles and props live in their own domains."""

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

from ..core.scene import clear_scene
from ..domains.props import ac_unit, ac_unit_standalone, bench, bus_stop, crosswalk_sign, fire_hydrant, lamp, planter_box, road, road_barrier, sign, sign_board, traffic_cone, traffic_light, trash_bin, tree, tree_b, tree_c, tree_d, water_tower
from ..domains.vehicles import evacuation_bus
from ..export import export_glb
from ..geometry import box, custom_mesh, join_parts, quad, roughen, segment, sphere, spike, star_prism, tapered_box, torus
from ..materials import asphalt_texture, bark_texture, concrete_texture, glass_facade_textures, leaf_card_texture, leaf_clump_texture, masonry_texture, mat, storefront_texture, tex_mat, vehicle_paint_textures
from ..core.config import D


def city_materials(ctx):
    glass_tall = glass_facade_textures(ctx, "glass_tower", 8, 16, seed=307,
                                       lit_ratio=0.08)
    glass_mid = glass_facade_textures(ctx, "glass_midrise", 7, 10, seed=313,
                                      lit_ratio=0.11,
                                      tint=(0.42, 0.56, 0.66))
    store = storefront_texture(ctx)
    stone = masonry_texture(ctx, "stone_facade", (0.52, 0.55, 0.58),
                            (0.34, 0.36, 0.39), seed=317, rows=12, cols=5)
    brick = masonry_texture(ctx, "brick_muted", (0.46, 0.32, 0.27),
                            (0.55, 0.53, 0.50), seed=331, rows=22, cols=6)
    concrete = concrete_texture(ctx, "concrete_panel", (0.58, 0.59, 0.60),
                                seed=337, panels=2)
    concrete_dark = concrete_texture(ctx, "concrete_dark", (0.36, 0.37, 0.39),
                                     seed=347, panels=2)
    sidewalk = concrete_texture(ctx, "sidewalk_slab", (0.56, 0.56, 0.55),
                                seed=353, panels=4)
    asphalt = asphalt_texture(ctx)
    bark = bark_texture(ctx)
    leaves = leaf_card_texture(ctx, 
        "leaves_broadleaf",
        [(0.13, 0.42, 0.16), (0.20, 0.55, 0.20), (0.30, 0.64, 0.24),
         (0.10, 0.34, 0.14), (0.42, 0.68, 0.26)], seed=359)
    leaves_light = leaf_card_texture(ctx, 
        "leaves_light",
        [(0.24, 0.58, 0.22), (0.36, 0.70, 0.28), (0.16, 0.48, 0.18),
         (0.52, 0.74, 0.30)], seed=367, count=460)
    blossom = leaf_card_texture(ctx, 
        "leaves_blossom",
        [(0.96, 0.62, 0.74), (0.98, 0.76, 0.84), (0.92, 0.48, 0.62),
         (0.35, 0.62, 0.30), (0.98, 0.88, 0.90)], seed=373, count=560)
    pine = leaf_card_texture(ctx, 
        "leaves_pine",
        [(0.08, 0.30, 0.16), (0.12, 0.40, 0.20), (0.18, 0.48, 0.24),
         (0.06, 0.24, 0.13)], seed=379, count=700, needle=True)
    palm = leaf_card_texture(ctx, 
        "leaves_palm",
        [(0.16, 0.52, 0.24), (0.26, 0.64, 0.28), (0.12, 0.42, 0.20),
         (0.44, 0.70, 0.30)], seed=383, count=420, needle=True)
    panel_paint = vehicle_paint_textures(ctx, "vehicle_panel_paint",
                                         (1.0, 1.0, 1.0), seed=401)

    def paint_mat(name, prefix, tint, seed):
        albedo = vehicle_paint_textures(ctx, prefix, tint, seed=seed)["albedo"]
        return tex_mat(name, albedo, 0.28, metallic=0.45,
                       normal=panel_paint["normal"],
                       rough_image=panel_paint["rough"],
                       normal_strength=0.40, clearcoat=0.7,
                       clearcoat_roughness=0.12)

    return {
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
        "leaf_clump": tex_mat("LeafClump", leaf_clump_texture(ctx), 0.92),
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


def build_city(ctx):
    clear_scene()
    m = city_materials(ctx)
    shirt_a = mat("NpcShirtA", (0.18, 0.34, 0.42), 0.85)
    pants_a = mat("NpcPantsA", (0.16, 0.18, 0.30), 0.85)
    shirt_b = mat("NpcShirtB", (0.48, 0.34, 0.20), 0.85)
    pants_b = mat("NpcPantsB", (0.25, 0.45, 0.30), 0.85)
    # Authored buildings are the hero avenue face. The clean fleet,
    # distant filler and road props merge in after export through
    # domains/external_clean.py, so no authored car, taxi or van is
    # generated here. The bus stays original because no clean CC0
    # bus was selected.
    pieces = [building_a(m), building_b(m), building_c(m), building_d(m),
              building_e(m), building_f(m),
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
        "RoadSegment": (2, -2), "EvacuationBus": (34, -11),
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
    export_glb(ctx, "city_kit", pieces, os.path.join(ctx.config.models_dir, "city_kit.glb"),
               blend_name="city_kit.blend",
               forward_godot="+Z all pieces, NPC_A NPC_B child yaw PI",
               child_yaw_rad=0.0)
