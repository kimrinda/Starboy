# Starboy Assets

Original low-poly Blender assets for the Godot prototype. Everything is
modelled from primitives in `blender/build_starboy_assets.py`; no external
models or copied character designs are used. Flat color materials with
emissive accents, no textures, sized in meters.

## Files

| File | Contents | Triangles |
| --- | --- | --- |
| `assets/models/starboy.glb` | Rigged kid hero, 14 bones | 6,388 |
| `assets/models/giant_monster.glb` | Rigged giant monster, 16 bones | 8,896 |
| `assets/models/weapons/bazooka.glb` | Shoulder tube launcher | 1,312 |
| `assets/models/weapons/rocket_launcher.glb` | Quad tube launcher | 1,032 |
| `assets/models/weapons/laser.glb` | Laser blaster, glowing core | 1,040 |
| `assets/models/weapons/sniper.glb` | Long rifle with scope and bipod | 724 |
| `assets/models/weapons/shotgun.glb` | Pump shotgun with shells | 1,544 |
| `assets/models/weapons/bow.glb` | Recurve bow with nocked arrow | 552 |
| `assets/models/weapons/sword.glb` | Star pommel sword, glowing fuller | 950 |
| `assets/models/city_kit.glb` | 11 modular city pieces | 7,556 |

Exact sizes, bones, and clip frame ranges live in `docs/asset_metrics.json`.
Blender sources are saved next to the build script as `.blend` files.

## Characters

Starboy is about 1.43 m to the top of the head and 1.74 m to the hair tips:
tall original spiky hair with teal tips, big round orange glasses, blue star
hoodie, coral shorts, chunky shoes. Clips: `Idle`, `Run`, `Jump`, `Dash`,
`Aim`, `Shoot` at 24 fps. `Idle`, `Run`, and `Aim` loop cleanly.

The giant monster is about 11.3 m tall with long arms, a glowing cyan chest
core, and glowing amber weak points ringed in dark plate on both knees and
shins, sized for leg targeting. Clips: `Walk` (loops), `Stagger`, `Kneel`,
`Hurt`. It also has `Jaw` and `Tail` bones.

Both rigs use bones named `Hips`, `Spine`, `Chest`, `Head`, `UpperArm.L/R`,
`Forearm.L/R`, `Thigh.L/R`, `Shin.L/R`, `Foot.L/R`. Characters face -Y in
Blender with the origin on the ground between the feet. Skinning is rigid
per body part, which keeps the chunky stylized look and stays cheap on
mobile, at the cost of smooth joint deformation. There are no finger bones
or facial blendshapes.

## Weapons

Each weapon is its own GLB with the origin at the main grip, muzzle or tip
toward -Y in Blender, up is +Z. Attach to a hand bone in Godot (for example
with a BoneAttachment3D on `Forearm.R`) and tune the offset per weapon; the
`Aim` and `Shoot` clips are posed for a two-handed hold in front.

## City kit

`city_kit.glb` holds separate named nodes, each with its origin at the
ground center of the piece: `Building_A_Tower` (about 31 m with antenna),
`Building_B_Midrise`, `Building_C_Shop`, `Car`, `NPC_A`, `NPC_B` (static,
no rig), `Tree`, `StreetLamp`, `CitySign`, `TrafficLight`, `RoadSegment`
(9 m road with sidewalks, lane dashes, and a crosswalk). They arrive laid
out in a preview row along X; reposition the nodes when building streets.
Buildings and the road are good candidates for static collision shapes in
Godot; the monster leg weak points can be approximated with Area3D spheres
at the knees and shins.

## Rebuild

```
blender -b --factory-startup -noaudio --python blender/build_starboy_assets.py
python3 blender/render_contact.py
```

The contact sheet renders from the exported GLBs, so it doubles as an
import check. Armatures export with pose_position POSE, which is required
for the glTF exporter to keep action motion instead of the frozen bind pose.
