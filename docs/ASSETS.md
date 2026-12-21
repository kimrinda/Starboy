# Starboy Assets 0.2.0

Original stylized Blender assets for the Godot game. Everything is modelled
from primitives in `blender/build_starboy_assets.py`; no external models,
textures, or copied character designs are used. Flat color materials with
emissive accents, no textures, sized in meters. Characters face -Y in
Blender with the origin on the ground between the feet. Armatures export
with pose_position POSE, which is required for the glTF exporter to keep
action motion instead of the frozen bind pose.

Total budget: 71,554 triangles and about 4.0 MiB across every GLB below,
so the full set stays light on a mid range Android phone. Exact sizes,
bones, per node triangles, and clip frame ranges live in
`docs/asset_metrics.json`. Blender sources are saved next to the build
script as `.blend` files.

## Files

| File | Contents | Triangles | Size |
| --- | --- | --- | --- |
| `assets/models/starboy.glb` | Rigged kid hero, 14 bones, 11 clips | 9,444 | 668 KiB |
| `assets/models/giant_monster.glb` | Rigged titan, 16 bones, 6 clips | 14,620 | 859 KiB |
| `assets/models/npc_a.glb` | Rigged civilian, cap and messenger bag | 2,276 | 203 KiB |
| `assets/models/npc_b.glb` | Rigged civilian, bun, skirt, scarf | 2,536 | 210 KiB |
| `assets/models/npc_c.glb` | Rigged teen, headphones, backpack | 2,892 | 232 KiB |
| `assets/models/weapons/bazooka.glb` | Shoulder tube launcher | 1,312 | 54 KiB |
| `assets/models/weapons/rocket_launcher.glb` | Quad tube launcher | 1,032 | 53 KiB |
| `assets/models/weapons/laser.glb` | Laser blaster, glowing core | 1,040 | 47 KiB |
| `assets/models/weapons/sniper.glb` | Long rifle with scope and bipod | 724 | 41 KiB |
| `assets/models/weapons/shotgun.glb` | Pump shotgun with shells | 1,544 | 56 KiB |
| `assets/models/weapons/bow.glb` | Recurve bow with nocked arrow | 552 | 30 KiB |
| `assets/models/weapons/sword.glb` | Star pommel sword, glowing fuller | 950 | 35 KiB |
| `assets/models/city_kit.glb` | 27 modular city nodes | 32,632 | 1,519 KiB |

## Hero

Starboy is about 1.43 m to the top of the head and 1.74 m to the hair tips:
tall original spiky hair with teal tips, big round orange glasses, blue star
hoodie under a teal jacket layer, coral shorts, chunky shoes with laces and
tread, knee pads, fingerless gloves, a yellow scarf, a red gadget backpack
with a glowing star core, antenna, bedroll and side cells, plus a wrist
gadget and earpiece. Clips at 24 fps:

- Loop: `Idle` (1.0 s), `Walk` (1.0 s), `Run` (0.83 s),
  `StrafeLeft` (0.67 s), `StrafeRight` (0.67 s), `Backpedal` (0.83 s),
  `Aim` (1.0 s).
- One shot: `Jump` (1.25 s), `Dash` (0.67 s), `Shoot` (0.5 s),
  `Hurt` (0.75 s).

Gaits are sampled through the cycle with contact, passing, and swing
phases, hip roll and bob, counter rotating chest, and a steadier head, so
they do not read as two flipped poses. Strafe clips scissor the legs
sideways and lean the torso into the travel direction; the character left
is +X in Blender space.

## Titan

The giant monster is about 11.5 m tall including horns, with muscle masses
(traps, lats, biceps, forearms, quads, calves), cracked skin with glowing
magma seams, rib arcs, dorsal plates, shoulder armor, a glowing cyan chest
core in a spiked ring, and glowing amber weak points ringed in dark plate
on both knees and shins, sized for leg targeting. Clips at 24 fps:

- Loop: `Walk` (2.0 s), heavy sampled gait with hip sway and drop on each
  foot plant, long arm swing, head bob, jaw and tail follow through.
- One shot: `Stagger` (1.5 s), `Kneel` (2.0 s), `Hurt` (1.0 s),
  `Attack` (1.75 s, raised fist windup into a ground smash),
  `Death` (2.79 s, recoil, knee buckle, forward collapse).

Both rigs use bones named `Hips`, `Spine`, `Chest`, `Head`, `UpperArm.L/R`,
`Forearm.L/R`, `Thigh.L/R`, `Shin.L/R`, `Foot.L/R`. The titan adds `Jaw`
and `Tail`. Skinning is rigid per body part, which keeps the chunky
stylized look and stays cheap on mobile, at the cost of smooth joint
deformation. There are no finger bones or facial blendshapes; the scarf
tail and backpack follow the chest rigidly. Titan `Death` is keyed on the
hips, so feet can clip the ground briefly at the end of the fall.

## NPCs

Three separate rigged civilians, same bone names as the hero, so one
animation state machine drives all of them:

- `npc_a.glb`: adult, 1.78 m, blue jacket, cap, messenger bag.
- `npc_b.glb`: adult, 1.69 m, yellow top, hair bun, coral skirt over
  leggings, scarf.
- `npc_c.glb`: teen, 1.50 m, green hoodie, curly hair, chunky headphones,
  backpack.

Clips in each file at 24 fps: `Idle` (1.33 s, loop), `Walk` (1.08 s,
loop), `Run` (0.79 s, loop), `Panic` (0.71 s, loop, arms up flailing with
the head turned back), `Fall` (1.08 s, one shot trip into a prone settle).

How code should use them: load one GLB per civilian instance, pick the
variant by file, and play clips by exact name on its AnimationPlayer. Set
loop mode for `Idle`, `Walk`, `Run`, and `Panic` in Godot; `Fall` should
play once and hold the last frame. Scale or tint per instance for more
variety; do not rename bones. `NPC_A` and `NPC_B` inside `city_kit.glb`
remain as static backdrop figures for compatibility with older code.

## Weapons

Each weapon is its own GLB with the origin at the main grip, muzzle or tip
toward -Y in Blender, up is +Z. Attach to a hand bone in Godot (for example
with a BoneAttachment3D on `Forearm.R`) and tune the offset per weapon; the
`Aim` and `Shoot` clips are posed for a two-handed hold in front.

## City kit

`city_kit.glb` holds 27 separate named nodes, each with its origin at the
ground center of the piece. How code should use it: instance the kit once,
extract or duplicate the named child nodes, and place those; every piece
can be reused many times. Loading the whole kit as one node shows the
preview grid, so that only makes sense as a distant backdrop. Buildings
face -Y in Blender space, so rotate a quarter turn to face an avenue that
runs along Z in Godot.

Buildings, with roof detail, emissive windows and signs, awnings, and AC
units:

- `Building_A_Tower` (about 31 m with antenna, helipad, entrance canopy)
- `Building_B_Midrise` (brick, fire escape, water tank, shopfront)
- `Building_C_Shop` (pitched roof, striped awning, planters)
- `Building_D_GlassTower` (tapered glass, lit crown, lobby columns)
- `Building_E_BrickWalkup` (balconies, rooftop water tower, shopfront)
- `Building_F_Cafe` (glass front, terrace umbrellas and tables)

Vehicles, all facing -Y with the origin at ground center:

- `Car` (coral hatchback, spoiler), `Car_B_Taxi` (checker stripe, roof
  sign), `Car_C_Van` (teal stripe, roof rack)

Street props:

- `Tree`, `Tree_B_Blossom`, `StreetLamp` (banner), `CitySign`,
  `TrafficLight` (pedestrian signal), `CrosswalkSign`, `BusStop`,
  `Bench`, `PlanterBox`, `RoadBarrier`, `TrafficCone`, `FireHydrant`,
  `TrashBin`, `WaterTower`, `ACUnit`, `RoadSegment` (9 m road with
  sidewalks, bike lanes, lane dashes, crosswalk, manhole, drain grates)
- `NPC_A`, `NPC_B` (static backdrop figures, see NPCs above)

Buildings and the road are good candidates for static collision shapes in
Godot; the titan leg weak points can be approximated with Area3D spheres
at the knees and shins.

## Poster and icon

- `docs/images/poster.png`: 1920x1080 cover rendered in Blender from the
  exported GLBs, hero aiming down the avenue at the titan.
- `icon.png` and `docs/images/icon.png`: 512x512 hero portrait render.
- `icon.svg`: matching vector portrait for the project icon.

## Rebuild and verify

```
blender -b --factory-startup -noaudio --python blender/build_starboy_assets.py
blender -b --factory-startup -noaudio --python blender/verify_assets.py
python3 blender/render_contact.py
python3 blender/render_poster.py
```

`verify_assets.py` reimports every GLB and fails if any clip is frozen.
The contact sheet and poster render from the exported GLBs, so they double
as import checks.
