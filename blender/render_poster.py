"""Render the Starboy poster and MC portrait icon from exported GLBs.

Run with system python; it calls Blender headless, then composes title
text and the icon background with PIL:
  python3 blender/render_poster.py
Outputs:
  docs/images/poster.png (1920x1080), ~/workspace/your_files/starboy-poster.png
  icon.png and docs/images/icon.png (512x512)
Everything pictured is an original asset from blender/build_starboy_assets.py.
"""

import math
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TMP = "/tmp/starboy_poster"
BLENDER = os.path.expanduser("~/workspace/tools/blender-5.3.1/blender")


def render_scenes():
    import bpy
    from mathutils import Quaternion, Vector

    os.makedirs(TMP, exist_ok=True)
    models = os.path.join(ROOT, "assets", "models")

    def clear(res_x, res_y, transparent=False):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        scene = bpy.context.scene
        scene.render.engine = "CYCLES"
        scene.cycles.samples = 32
        scene.cycles.use_denoising = True
        scene.cycles.max_bounces = 5
        scene.render.resolution_x = res_x
        scene.render.resolution_y = res_y
        scene.render.resolution_percentage = 100
        scene.render.film_transparent = transparent
        scene.view_settings.view_transform = "Standard"
        world = bpy.data.worlds.new("World")
        scene.world = world
        world.use_nodes = True
        bg = world.node_tree.nodes["Background"]
        bg.inputs[0].default_value = (0.34, 0.60, 0.95, 1)
        bg.inputs[1].default_value = 0.9
        sun_data = bpy.data.lights.new("Sun", "SUN")
        sun_data.energy = 3.6
        sun_data.angle = 0.5
        sun_data.color = (1.0, 0.88, 0.72)
        sun = bpy.data.objects.new("Sun", sun_data)
        scene.collection.objects.link(sun)
        sun.rotation_euler = (math.radians(50), math.radians(14),
                              math.radians(-38))
        fill_data = bpy.data.lights.new("Fill", "SUN")
        fill_data.energy = 0.85
        fill_data.color = (0.72, 0.84, 1.0)
        fill = bpy.data.objects.new("Fill", fill_data)
        scene.collection.objects.link(fill)
        fill.rotation_euler = (math.radians(70), 0, math.radians(140))
        return scene

    def material(name, color, emission=0.0):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (*color, 1)
        bsdf.inputs["Roughness"].default_value = 0.92
        if emission:
            bsdf.inputs["Emission Color"].default_value = (*color, 1)
            bsdf.inputs["Emission Strength"].default_value = emission
        return m

    def box(name, loc, size, color):
        bpy.ops.mesh.primitive_cube_add(location=loc)
        obj = bpy.context.active_object
        obj.name = name
        obj.dimensions = size
        obj.data.materials.append(material(name + "Mat", color))
        return obj

    def ball(name, loc, scale, color, emission=0.0):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=18, ring_count=12,
                                             location=loc)
        obj = bpy.context.active_object
        obj.name = name
        obj.scale = scale
        obj.data.materials.append(material(name + "Mat", color, emission))
        for poly in obj.data.polygons:
            poly.use_smooth = True
        return obj

    def import_glb(path):
        before = set(bpy.data.objects)
        before_actions = set(bpy.data.actions)
        bpy.ops.import_scene.gltf(filepath=path)
        objs = [o for o in bpy.data.objects if o not in before]
        for obj in list(objs):
            if obj.name.startswith("Icosphere"):
                bpy.data.objects.remove(obj, do_unlink=True)
                objs.remove(obj)
        actions = [a for a in bpy.data.actions if a not in before_actions]
        return objs, actions

    def place(objs, loc, rot_z=0, scale=1.0):
        for obj in objs:
            if obj.parent is None:
                obj.location = loc
                obj.scale = (scale, scale, scale)
                if rot_z:
                    obj.rotation_mode = "QUATERNION"
                    obj.rotation_quaternion = (
                        Quaternion((0, 0, 1), math.radians(rot_z))
                        @ obj.rotation_quaternion)

    def character(path, clip, frame, loc, rot_z=0, scale=1.0):
        objs, actions = import_glb(path)
        for obj in objs:
            if obj.type == "ARMATURE":
                for action in actions:
                    if action.name.split(".")[0] == clip:
                        if not obj.animation_data:
                            obj.animation_data_create()
                        obj.animation_data.action = action
        place(objs, loc, rot_z, scale)
        bpy.context.scene.frame_set(frame)
        bpy.context.view_layer.update()
        return objs

    def city_piece(name, loc, rot_z=0, scale=1.0):
        objs, _ = import_glb(os.path.join(models, "city_kit.glb"))
        kept = []
        for obj in list(objs):
            if obj.name.split(".")[0] == name and obj.parent is None:
                kept.append(obj)
            elif obj.parent is None:
                bpy.data.objects.remove(obj, do_unlink=True)
        place(kept, loc, rot_z, scale)
        return kept

    def camera(loc, target, lens=38):
        data = bpy.data.cameras.new("Cam")
        data.lens = lens
        cam = bpy.data.objects.new("Cam", data)
        bpy.context.collection.objects.link(cam)
        cam.location = loc
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat(
            "-Z", "Y").to_euler()
        bpy.context.scene.camera = cam
        return cam

    # ------------------------------------------------------------- poster
    scene = clear(1920, 1080)
    box("Ground", (0, 26, -0.32), (150, 150, 0.6), (0.38, 0.44, 0.42))
    box("SidewalkL", (-11.6, 14, 0.02), (5.6, 96, 0.24), (0.58, 0.59, 0.60))
    box("SidewalkR", (11.6, 14, 0.02), (5.6, 96, 0.24), (0.58, 0.59, 0.60))
    for y in (-20, -6, 8, 22, 36, 50):
        city_piece("RoadSegment", (0, y, 0))
    # Buildings line the avenue, fronts turned toward the street.
    city_piece("Building_C_Shop", (-17.5, -8, 0), rot_z=90)
    city_piece("Building_F_Cafe", (17.5, -4, 0), rot_z=-90)
    city_piece("Building_B_Midrise", (-18.5, 12, 0), rot_z=90)
    city_piece("Building_E_BrickWalkup", (18.5, 16, 0), rot_z=-90)
    city_piece("Building_A_Tower", (-19.5, 34, 0), rot_z=90)
    city_piece("Building_D_GlassTower", (19.5, 38, 0), rot_z=-90)
    city_piece("WaterTower", (-24, 52, 0), rot_z=24)
    city_piece("Building_B_Midrise", (21, 58, 0), rot_z=-90, scale=1.25)
    city_piece("Building_A_Tower", (-22, 64, 0), rot_z=90, scale=1.15)
    # Street props and traffic.
    city_piece("Car_B_Taxi", (4.6, 0, 0.06), rot_z=6)
    city_piece("Car_C_Van", (-5.0, 15, 0.06), rot_z=-4)
    city_piece("Car", (5.2, 24, 0.06), rot_z=168)
    for x, y, rot in ((-9.6, -12, -90), (9.6, -2, 90), (-9.6, 10, -90),
                      (9.6, 20, 90), (-9.6, 30, -90)):
        city_piece("StreetLamp", (x, y, 0.14), rot_z=rot)
    city_piece("Tree_B_Blossom", (-10.2, 2, 0.14))
    city_piece("Tree_D_Palm", (10.4, 9, 0.14))
    city_piece("Tree_C_Pine", (-10.4, 22, 0.14), scale=1.15)
    city_piece("Tree", (10.4, 26, 0.14))
    city_piece("BusStop", (10.6, -11, 0.14), rot_z=90)
    city_piece("TrafficLight", (9.8, 27, 0.14), rot_z=90)
    city_piece("RoadBarrier", (-2.6, -5.5, 0.06), rot_z=8)
    city_piece("RoadBarrier", (3.4, -6.5, 0.06), rot_z=-6)
    for x, y in ((-5.8, -4.6), (6.4, -5.2), (0.6, -7.4)):
        city_piece("TrafficCone", (x, y, 0.06))
    city_piece("FireHydrant", (8.9, -14, 0.14))
    city_piece("Bench", (-9.8, -5, 0.14), rot_z=90)
    city_piece("PlanterBox", (9.7, 4.5, 0.14), rot_z=90)
    # Titan mid avenue, arm raised for the smash.
    character(os.path.join(models, "giant_monster.glb"), "Attack", 10,
              (3.2, 36, 0), rot_z=7, scale=1.42)
    # Panicking civilians run toward the camera, fronts to -Y here.
    character(os.path.join(models, "npc_a.glb"), "Panic", 5,
              (6.8, -3.5, 0.06), rot_z=-14, scale=1.25)
    character(os.path.join(models, "npc_b.glb"), "Panic", 9,
              (-8.2, 4.5, 0.14), rot_z=16, scale=1.15)
    character(os.path.join(models, "npc_c.glb"), "Run", 6,
              (8.2, 5.5, 0.06), rot_z=-20, scale=1.05)
    # Hero foreground, back three quarter to camera, aiming down the
    # avenue at the monster. GLB faces +Z in Godot; gameplay child yaw
    # PI is a runtime transform, this staging rotates the import only.
    character(os.path.join(models, "starboy.glb"), "Aim", 1,
              (-6.8, -6.0, 0), rot_z=162, scale=2.20)
    laser, _ = import_glb(os.path.join(models, "weapons", "laser.glb"))
    place(laser, (-5.85, -5.05, 2.36), rot_z=162, scale=1.88)
    # Sky dressing: sun disc and chunky clouds.
    ball("SunDisc", (-34, 95, 46), (7, 2.2, 7), (1.0, 0.82, 0.42),
         emission=1.6)
    for i, (x, y, z, s) in enumerate(((-30, 80, 40, 6), (26, 88, 44, 7),
                                      (2, 100, 52, 8), (-46, 66, 34, 5),
                                      (44, 70, 36, 5.5))):
        ball("Cloud%d" % i, (x, y, z), (s, s*0.34, s*0.42),
             (0.97, 0.98, 1.0))
        ball("CloudPuff%d" % i, (x + s*0.55, y, z + s*0.22),
             (s*0.62, s*0.30, s*0.38), (0.97, 0.98, 1.0))
    # One shared scene frame: titan windup, NPC panic, hero aim.
    scene.frame_set(10)
    bpy.context.view_layer.update()
    camera((0.5, -29.5, 8.2), (0.6, 22, 6.8), lens=36)
    scene.render.filepath = os.path.join(TMP, "poster_raw.png")
    bpy.ops.render.render(write_still=True)
    print("POSTER_RAW", scene.render.filepath)

    # --------------------------------------------------------------- icon
    scene = clear(1024, 1024, transparent=True)
    character(os.path.join(models, "starboy.glb"), "Aim", 1,
              (0, 0, 0), rot_z=-14)
    laser, _ = import_glb(os.path.join(models, "weapons", "laser.glb"))
    place(laser, (0.42, -0.42, 1.02), rot_z=-14, scale=0.92)
    camera((0.62, -1.72, 1.34), (0.02, 0, 1.14), lens=52)
    scene.render.filepath = os.path.join(TMP, "icon_raw.png")
    bpy.ops.render.render(write_still=True)
    print("ICON_RAW", scene.render.filepath)


def compose():
    from PIL import Image, ImageDraw, ImageFont
    bold = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
    poster = Image.open(os.path.join(TMP, "poster_raw.png")).convert("RGB")
    draw = ImageDraw.Draw(poster, "RGBA")
    # Soft dark band at the bottom so the title stays readable.
    for i in range(330):
        alpha = int(185 * (1 - i / 330) ** 1.5)
        draw.line([(0, i), (1920, i)], fill=(8, 14, 30, alpha))
    title_font = ImageFont.truetype(bold, 168)
    sub_font = ImageFont.truetype(bold, 52)
    draw.text((84, 36), "STARBOY", font=title_font, fill=(255, 214, 64),
              stroke_width=10, stroke_fill=(16, 24, 52))
    draw.text((92, 222), "DEFEND THE AVENUE", font=sub_font,
              fill=(235, 244, 255), stroke_width=5,
              stroke_fill=(16, 24, 52))
    # Small star badge next to the subtitle.
    cx, cy, r = 760, 248, 34
    pts = []
    for i in range(10):
        rad = r if i % 2 == 0 else r * 0.46
        a = -math.pi / 2 + i * math.pi / 5
        pts.append((cx + rad * math.cos(a), cy + rad * math.sin(a)))
    draw.polygon(pts, fill=(255, 122, 64), outline=(255, 240, 210), width=4)
    small_font = ImageFont.truetype(bold, 30)
    label = "Software render staging"
    draw.text((1920 - 24 - draw.textlength(label, font=small_font),
               1080 - 52), label, font=small_font,
              fill=(200, 215, 235, 220))
    docs_images = os.path.join(ROOT, "docs", "images")
    os.makedirs(docs_images, exist_ok=True)
    poster.save(os.path.join(docs_images, "poster.png"))
    your_files = os.path.expanduser("~/workspace/your_files")
    os.makedirs(your_files, exist_ok=True)
    poster.save(os.path.join(your_files, "starboy-poster.png"))
    print("POSTER", poster.size)

    # Icon: radial blue backdrop, sun ring, hero portrait on top.
    size = 512
    icon = Image.new("RGB", (size, size), (18, 52, 110))
    px = icon.load()
    for y in range(size):
        for x in range(size):
            d = math.hypot(x - size*0.5, y - size*0.42) / (size*0.72)
            d = min(d, 1.0)
            px[x, y] = (int(52 + (10-52)*d), int(132 + (34-132)*d),
                        int(220 + (84-220)*d))
    draw = ImageDraw.Draw(icon, "RGBA")
    draw.ellipse([56, 30, 456, 430], fill=(255, 196, 64, 235))
    draw.ellipse([86, 60, 426, 400], fill=(255, 224, 130, 255))
    hero = Image.open(os.path.join(TMP, "icon_raw.png")).convert("RGBA")
    hero = hero.resize((size, size), Image.LANCZOS)
    icon.paste(hero, (0, 0), hero)
    icon.save(os.path.join(ROOT, "icon.png"))
    icon.save(os.path.join(docs_images, "icon.png"))
    print("ICON", icon.size)


if __name__ == "__main__":
    if "--scenes" in sys.argv:
        render_scenes()
    else:
        subprocess.run([BLENDER, "-b", "--factory-startup", "-noaudio",
                        "--python", os.path.abspath(__file__), "--",
                        "--scenes"], check=True)
        compose()
