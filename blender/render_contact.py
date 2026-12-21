"""Render a contact sheet from the exported Starboy GLB files.

Run with system python; it calls Blender headless to render tiles, then
composes them with PIL:
  python3 blender/render_contact.py
Output: ~/workspace/your_files/starboy-assets-contact.png
"""

import math
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TILES = "/tmp/starboy_tiles"
OUT = os.path.expanduser("~/workspace/your_files/starboy-assets-contact.png")
BLENDER = os.path.expanduser("~/workspace/tools/blender-5.3.1/blender")
LABELS = [
    ("Starboy - Idle", "6.4k tris, 14 bones"),
    ("Starboy - Run", "clips: Idle Run Jump Dash Aim Shoot"),
    ("Giant Monster - Walk", "8.9k tris, glowing leg weak points"),
    ("Giant Monster - Kneel", "clips: Walk Stagger Kneel Hurt"),
    ("Weapons", "bazooka rocket laser sniper shotgun bow sword"),
    ("City Kit - Street", "buildings car NPCs tree lamp sign road"),
    ("Starboy - Aim + Laser", "grip-origin weapons attach to hand"),
    ("Starboy - Jump", "original spiky hair, round glasses"),
]


def render_tiles():
    import bpy
    from mathutils import Quaternion, Vector

    os.makedirs(TILES, exist_ok=True)
    models = os.path.join(ROOT, "assets", "models")

    def clear():
        bpy.ops.wm.read_factory_settings(use_empty=True)
        scene = bpy.context.scene
        scene.render.engine = "CYCLES"
        scene.cycles.samples = 20
        scene.cycles.use_denoising = True
        scene.cycles.max_bounces = 4
        scene.render.resolution_x = 640
        scene.render.resolution_y = 640
        scene.render.resolution_percentage = 100
        scene.view_settings.view_transform = "Standard"
        world = bpy.data.worlds.new("World")
        scene.world = world
        world.use_nodes = True
        bg = world.node_tree.nodes["Background"]
        bg.inputs[0].default_value = (0.62, 0.78, 0.94, 1)
        bg.inputs[1].default_value = 0.85
        sun_data = bpy.data.lights.new("Sun", "SUN")
        sun_data.energy = 3.2
        sun_data.angle = 0.6
        sun = bpy.data.objects.new("Sun", sun_data)
        scene.collection.objects.link(sun)
        sun.rotation_euler = (math.radians(52), math.radians(18),
                              math.radians(-35))
        return scene

    def ground(z=0.0, size=90, color=(0.45, 0.58, 0.50)):
        bpy.ops.mesh.primitive_plane_add(size=size, location=(0, 0, z))
        obj = bpy.context.active_object
        m = bpy.data.materials.new("Ground")
        m.use_nodes = True
        m.node_tree.nodes["Principled BSDF"].inputs[
            "Base Color"].default_value = (*color, 1)
        obj.data.materials.append(m)
        return obj

    def import_glb(path):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        return [o for o in bpy.data.objects if o not in before]

    def set_clip(objects, clip, frame):
        for obj in objects:
            if obj.type == "ARMATURE":
                for action in bpy.data.actions:
                    if action.name.startswith(clip):
                        obj.animation_data.action = action
                        break
        bpy.context.scene.frame_set(frame)
        bpy.context.view_layer.update()

    def rotate_z(obj, degrees):
        obj.rotation_mode = "QUATERNION"
        obj.rotation_quaternion = (Quaternion((0, 0, 1),
                                              math.radians(degrees)) @
                                   obj.rotation_quaternion)

    def shoot(index, center, distance, direction):
        scene = bpy.context.scene
        cam_data = bpy.data.cameras.new("Cam")
        cam_data.lens = 42
        cam = bpy.data.objects.new("Cam", cam_data)
        scene.collection.objects.link(cam)
        target = Vector(center)
        offset = Vector(direction).normalized() * distance
        cam.location = target + offset
        cam.rotation_euler = (target - cam.location).to_track_quat(
            "-Z", "Y").to_euler()
        scene.camera = cam
        scene.render.filepath = os.path.join(TILES, "tile_%d.png" % index)
        bpy.ops.render.render(write_still=True)
        print("TILE", index, scene.render.filepath)

    hero = os.path.join(models, "starboy.glb")
    monster = os.path.join(models, "giant_monster.glb")
    weapons_dir = os.path.join(models, "weapons")

    clear(); ground()
    objs = import_glb(hero); set_clip(objs, "Idle", 1)
    shoot(0, (0, 0, 0.85), 3.3, (0.55, -1, 0.30))

    clear(); ground()
    objs = import_glb(hero); set_clip(objs, "Run", 7)
    shoot(1, (0, 0, 0.85), 3.3, (1, -0.38, 0.24))

    clear(); ground()
    objs = import_glb(monster); set_clip(objs, "Walk", 13)
    shoot(2, (0, 0.4, 5.0), 24, (0.55, -1, 0.26))

    clear(); ground()
    objs = import_glb(monster); set_clip(objs, "Kneel", 37)
    shoot(3, (0, 0.2, 3.4), 21, (0.62, -1, 0.30))

    clear(); ground(z=-1.15, color=(0.50, 0.60, 0.68))
    order = ["bazooka", "rocket_launcher", "laser", "shotgun",
             "sniper", "bow", "sword"]
    spots = [(-2.4, 1.35), (-0.8, 1.35), (0.8, 1.35), (2.4, 1.35),
             (-1.6, -0.35), (0.0, -0.30), (1.6, -0.35)]
    for name, (x, z) in zip(order, spots):
        objs = import_glb(os.path.join(weapons_dir, name + ".glb"))
        for obj in objs:
            if obj.parent is None:
                obj.location = (x, 0, z)
                rotate_z(obj, 90)
    shoot(4, (0, 0, 0.50), 7.8, (0.16, -1, 0.20))

    clear(); ground(color=(0.42, 0.55, 0.46))
    objs = import_glb(os.path.join(models, "city_kit.glb"))
    keep = {"Building_B_Midrise": (-3.2, 8.6, 0),
            "Building_C_Shop": (6.8, 8.2, 0),
            "RoadSegment": (0, -1.5, 0),
            "Car": (2.1, -2.2, 0),
            "Tree": (-5.4, -2.6, 0),
            "StreetLamp": (5.5, -3.4, 0),
            "NPC_A": (-4.9, 1.2, 0.18),
            "NPC_B": (-4.1, 2.5, 0.18),
            "CitySign": (5.7, 2.2, 0.18),
            "TrafficLight": (5.5, -6.5, 0.18)}
    for obj in list(objs):
        if obj.name.split(".")[0] in keep and obj.parent is None:
            obj.location = keep[obj.name.split(".")[0]]
            if obj.name.startswith("StreetLamp"):
                rotate_z(obj, -90)
            if obj.name.startswith("TrafficLight"):
                rotate_z(obj, -90)
        elif obj.parent is None:
            bpy.data.objects.remove(obj, do_unlink=True)
    shoot(5, (0.4, 1.2, 4.2), 36, (0.42, -1, 0.34))

    clear(); ground()
    objs = import_glb(hero); set_clip(objs, "Aim", 1)
    laser = import_glb(os.path.join(weapons_dir, "laser.glb"))
    for obj in laser:
        if obj.parent is None:
            obj.location = (-0.36, -0.40, 1.00)
            rotate_z(obj, -20)
    shoot(6, (-0.1, -0.2, 0.88), 3.5, (0.75, -1, 0.30))

    clear(); ground()
    objs = import_glb(hero); set_clip(objs, "Jump", 13)
    shoot(7, (0, 0, 1.05), 3.5, (0.55, -1, 0.26))


def compose():
    from PIL import Image, ImageDraw, ImageFont
    tile, bar, cols, rows = 640, 78, 4, 2
    sheet = Image.new("RGB", (tile * cols, (tile + bar) * rows),
                      (16, 22, 34))
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.truetype(
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 34)
    small = ImageFont.truetype(
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 25)
    for i, (title, sub) in enumerate(LABELS):
        img = Image.open(os.path.join(TILES, "tile_%d.png" % i))
        x, y = (i % cols) * tile, (i // cols) * (tile + bar)
        sheet.paste(img, (x, y))
        draw.rectangle([x, y + tile, x + tile, y + tile + bar],
                       fill=(16, 22, 34))
        draw.text((x + 22, y + tile + 8), title, font=font,
                  fill=(255, 214, 64))
        draw.text((x + 22, y + tile + 46), sub, font=small,
                  fill=(205, 218, 235))
    sheet = sheet.resize((1920, int(sheet.height * 1920 / sheet.width)),
                         Image.LANCZOS)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    sheet.save(OUT)
    print("CONTACT", OUT, sheet.size)


if __name__ == "__main__":
    if "--tiles" in sys.argv:
        render_tiles()
    else:
        subprocess.run([BLENDER, "-b", "--factory-startup", "-noaudio",
                        "--python", os.path.abspath(__file__), "--",
                        "--tiles"], check=True)
        compose()
