# Starboy Assets 0.7.0

Original Blender assets for the Godot game. Everything is modelled from
primitives in `blender/build_starboy_assets.py` and every texture is
generated procedurally in the same script and embedded in the GLB files.
No external models, textures, or copied character designs are used. The
monster is an original kaiju with a T rex body plan, general inspiration
only. Units are meters. Armatures export with pose_position POSE, which
is required for the glTF exporter to keep action motion instead of the
frozen bind pose.

Total budget: 112,738 triangles across every GLB below, verified by reimport.
Embedded textures total about 2.4 MiB of that. The largest texture is
1024 px, opaque textures embed as JPEG, and alpha leaf cards embed as
PNG, so the set stays light on a mid range Android phone while the
Windows build has plenty of headroom. Exact sizes, bones, per node
triangles, texture inventory, and clip frame ranges live in
`docs/asset_metrics.json`. Blender sources are saved next to the build
script as `.blend` files.

## 0.7.0 asset pass

Monster skinning blends wider and softer at shoulder, elbow, hip and
knee: 47.2 percent of vertices carry multiple influences, average
1.67, max four. Weak point torus rings are removed from the model;
recessed cores with dark rim shards plus the runtime fissure crystal
markers carry the read. The Death collapse settles higher with bent
knees so feet clear the ground. Asset metrics include all eleven
weapons and are synced to 0.7.0.

## 0.5.0 asset pass

Vehicles now start from locked side profiles in meters. The sedan is
about 4.62 m long, 1.86 m wide and 1.46 m tall with a 2.84 m wheelbase;
taxi and van keep their own length, cabin and wheelbase. Sloped hood,
windshield, roof and rear glass, A, B and C pillars, dark tinted glass,
interior seats, steering silhouette, panel lines, handles, mirrors,
grille, bumpers, lights and wheel arches are separate joined parts.
Runtime wheels no longer duplicate the kit tires: spokes and hubs spin
on one pivot while front steering uses a parent pivot.

Monster hide uses larger scale cells, weaker grooves, lower normal
strength and darker desaturated color. Torso, pec, trap, lat, glute,
quad, hamstring, bicep and forearm lobes are narrower or flatter so the
silhouette reads as one animal instead of stacked balls. Beveled parts
use two segment bevels and weighted normals. Tree canopy cores are
smaller, smoother and less roughened, daytime building glass is less
lit and less yellow, and sign boards attach labels to posts or facades.

These are still stylized joined primitive assets, not photoreal models.
Device screenshots remain the judge for silhouette, shading and motion.

## Orientation contract

Measured from the exported GLB files. Blender -Y forward becomes +Z in
Godot after glTF conversion. Gameplay code owns the correction, so do
not flip these models in the asset script or the facing bug returns.

| Asset | GLB forward in Godot | Gameplay child yaw |
| --- | --- | --- |
| `starboy.glb` | +Z, glasses at +Z, backpack at -Z | PI |
| `npc_a.glb`, `npc_b.glb`, `npc_c.glb` | +Z | PI |
| `weapons/*.glb` | muzzle or tip +Z, grip origin | PI |
| `giant_monster.glb` | +Z, core, eyes, weak points at +Z | 0 |
| City buildings, cars, props | front +Z | 0, then place |
| City `NPC_A`, `NPC_B` | +Z | PI |
| `RoadSegment` | length along Godot Z, width along X | 0 |

The monster steering code yaws with `atan2(x, z)`, which matches its +Z
forward and child yaw 0. A city building on the east side of an avenue
that runs along Z needs yaw -PI/2 so its +Z front faces the street; a
building on the west side needs yaw +PI/2. A car heading along a
direction vector needs yaw `atan2(dir.x, dir.z)`.

`blender/verify_assets.py` checks this contract from the GLB material
bounds and fails if a model gets flipped.

## Files

| File | Contents | Triangles | Size |
| --- | --- | --- | --- |
| `assets/models/starboy.glb` | Rigged kid hero, 22 bones, 17 clips, smooth skinning | 10,596 | 864 KiB |
| `assets/models/giant_monster.glb` | Rigged kaiju, 23 bones, 10 clips, skin PBR, smooth skinning | 28,776 | 2,333 KiB |
| `assets/models/npc_a.glb` | Rigged civilian, cap and messenger bag | 2,660 | 278 KiB |
| `assets/models/npc_b.glb` | Rigged civilian, bun, skirt, scarf | 2,900 | 281 KiB |
| `assets/models/npc_c.glb` | Rigged teen, headphones, backpack | 3,276 | 297 KiB |
| `assets/models/npc_d.glb` | Rigged civilian, hood variant | 2,904 | 288 KiB |
| `assets/models/npc_e.glb` | Rigged civilian, vest and hard hat | 2,872 | 288 KiB |
| `assets/models/weapons/bazooka.glb` | Shoulder tube launcher | 1,568 | 52 KiB |
| `assets/models/weapons/rocket_launcher.glb` | Quad tube launcher | 1,352 | 51 KiB |
| `assets/models/weapons/laser.glb` | Laser blaster, glowing core | 1,360 | 45 KiB |
| `assets/models/weapons/sniper.glb` | Long rifle with scope and bipod | 1,108 | 38 KiB |
| `assets/models/weapons/shotgun.glb` | Pump shotgun with shells | 1,736 | 55 KiB |
| `assets/models/weapons/bow.glb` | Recurve bow with nocked arrow | 552 | 30 KiB |
| `assets/models/weapons/sword.glb` | Star pommel sword, glowing fuller | 1,014 | 34 KiB |
| `assets/models/city_kit.glb` | 29 modular city nodes, PBR textures | 42,720 | 3,402 KiB |

## Hero

Starboy is about 1.43 m to the top of the head and 1.74 m to the hair
tips: tall original spiky hair with teal tips, big round orange glasses,
blue star hoodie under a teal jacket layer, coral shorts, chunky shoes
with laces and tread, knee pads, fingerless gloves, a yellow scarf, a
red gadget backpack with a glowing star core, antenna, bedroll and side
cells, plus a wrist gadget and earpiece. Clips at 24 fps:

- Loop: `Idle` (1.0 s), `Walk` (1.0 s), `Run` (0.83 s),
  `StrafeLeft` (0.67 s), `StrafeRight` (0.67 s), `Backpedal` (0.83 s),
  `Aim` (1.0 s).
- One shot: `Jump` (1.25 s), `Dash` (0.67 s), `Shoot` (0.5 s),
  `Hurt` (0.75 s), `Reload`, `Equip`, `Landing`, `TurnLeft`,
  `TurnRight`, `Death`.
- Smooth skinning: 27.0 percent of hero vertices carry two to four
  influences, average 1.472, max 4. Secondary bones cover hair,
  scarf, backpack and ears.

Gaits are sampled through the cycle with contact, passing, and swing
phases, hip roll and bob, counter rotating chest, and a steadier head.

## Monster

The giant monster is a total remodel: an original kaiju with a T rex
body plan, not a robot and not a copied design. The torso leans forward
from the hips and a long three bone tail counterbalances it. It has a
long skull with an angled brow ridge over amber eyes, nostrils with
raised rims, a full row of upper and lower teeth, a tongue, cheek and
crest thorns, irregular curved dorsal thorns down the neck, back and
tail, thick arms with three claws, massive thighs, and three toe claws
with a dewclaw per foot. There are no armor plates, horns, rib arcs, or
magma seams.

Skin is a procedural PBR set embedded in the GLB: a 1024 px cracked
scale albedo with matching normal and roughness maps, a darker variant
for the back and limbs, and a segmented pale belly set. Muscle masses
include traps, lats, pecs, biceps, forearm bulges, quads, hamstrings,
and calves, with pale scars on the face, chest, thighs, and arms.

Weak points read in amber: a chest core in a ring of bone shards, plus
ringed knee and shin points on both legs. Native height is 10.93 m.
When the game scales the model to 27 m tall, the scale factor is about
2.47 and the weak point centers land near these Godot positions in
monster local space, front at +Z:

- Chest core: `(0, 18.1, 4.7)`
- Knee weak points: `(+-3.3, 6.9, 2.0)`
- Shin weak points: `(+-3.5, 3.8, 1.6)`
- Eyes: height about 24.0 m

Gameplay weak point markers should sit on those centers so the glowing
mesh and the hit sphere agree.

Bones keep the old names `Hips`, `Spine`, `Chest`, `Head`, `Jaw`,
`UpperArm.L/R`, `Forearm.L/R`, `Thigh.L/R`, `Shin.L/R`, `Foot.L/R`,
`Tail`, and add `Neck`, `TailMid`, and `TailTip` for head and tail lag.
Clips at 24 fps:

- Loop: `Walk` (2.0 s), heavy sampled gait with hip drop on each foot
  plant, spine roll, head counter bob, jaw breathing, and tail lag
  through three bones.
- One shot: `Stagger` (1.5 s), `Kneel` (2.0 s, head bowed, core
  exposed), `Hurt` (1.0 s), `Attack` (1.75 s, roar windup into a bite
  lunge and claw smash), `Death` (2.79 s, recoil, knee buckle, forward
  collapse).

Skinning is rigid per body part, which keeps the stylized look and
stays cheap on mobile, at the cost of smooth joint deformation. Death
is keyed on the hips, so feet can clip the ground briefly at the end
of the fall.

## NPCs

Three separate rigged civilians, same bone names as the hero, so one
animation state machine drives all of them:

- `npc_a.glb`: adult, 1.78 m, blue jacket, cap, messenger bag.
- `npc_b.glb`: adult, 1.69 m, yellow top, hair bun, coral skirt over
  leggings, scarf.
- `npc_c.glb`: teen, 1.50 m, green hoodie, curly hair, chunky
  headphones, backpack.

Clips in each file at 24 fps: `Idle` (1.33 s, loop), `Walk` (1.08 s,
loop), `Run` (0.79 s, loop), `Panic` (0.71 s, loop, arms up flailing
with the head turned back), `Fall` (1.08 s, one shot trip into a prone
settle). Load one GLB per civilian, apply child yaw PI, and play clips
by exact name. `NPC_A` and `NPC_B` inside `city_kit.glb` remain as
static backdrop figures and follow the same +Z, child yaw PI contract.

## Weapons

Each weapon is its own GLB with the origin at the main grip and the
muzzle or tip toward +Z in Godot. Gameplay applies child yaw PI so the
muzzle follows the aim direction. The `Aim` and `Shoot` hero clips are
posed for a two handed hold in front.

## City kit

`city_kit.glb` holds 29 separate named nodes. How code should use it:
instance the kit once, extract or duplicate the named child nodes,
reset each node translation to zero because the kit ships in a preview
grid, then place the piece. Every origin is the ground center of the
piece, with a few bevels, wheels, and roots sinking 0.05 to 0.15 m
below ground. Loading the whole kit as one node shows the preview grid,
so that only makes sense as a distant backdrop. Register extracted
buildings, trees, and road segments as destructibles under the game
holder nodes, for example `Tree0`, `Building0`, `RoadSegment0`.

Buildings use procedural PBR textures: blue grey reflective glass
curtain walls with dark mullions, lit and unlit panes, blinds, and an
emissive map for lit rooms; textured storefront glass with doors and a
warm interior at ground level; stone, muted brick, and concrete panel
facades. The old dominant orange and cream palette is gone; coral and
yellow survive only as small sign and awning accents.

- `Building_A_Tower` (glass curtain tower, about 31 m with antenna,
  helipad, storefront lobby, canopy, roof AC units)
- `Building_B_Midrise` (glass midrise, fire escape, water tank,
  storefront, striped awning, sign)
- `Building_C_Shop` (stone shop, slate pitched roof, storefront,
  striped awning, planters)
- `Building_D_GlassTower` (tapered glass tower, mullion fins, lit
  crown, lobby columns, storefront)
- `Building_E_BrickWalkup` (muted brick, balconies, rooftop water
  tower, storefront)
- `Building_F_Cafe` (stone cafe, glass front, terrace umbrellas)

Trees come in four species. Each has a tapered bark textured trunk
with root flares, a two level branch hierarchy, and layered alpha leaf
cards around the branch ends over a darker inner clump, so no canopy is
a single ball. Leaf materials are alpha MASK with cutoff 0.42:
`LeavesWindAlpha`, `LeavesLightWindAlpha`, `BlossomWindAlpha`,
`PineNeedlesWindAlpha`, and `PalmFrondsWindAlpha`. Vertex color
`COLOR_0` red channel is the wind sway weight, 0 at the trunk and
roots and 1 at leaf card tips, ready for a Godot wind shader. No shader
ships inside the GLB.

- `Tree` (broadleaf street tree, about 6.3 m)
- `Tree_B_Blossom` (pink blossom clusters, fallen petals)
- `Tree_C_Pine` (tiered needle whorls, about 6.9 m)
- `Tree_D_Palm` (curved ringed trunk, arcing fronds, coconuts)

`RoadSegment` is black asphalt, 9 m carriageway by 14 m long, with
sidewalks for a 13.4 m total width. The asphalt texture carries
aggregate speckle, cracks, repair patches, and oil stains, with a
normal and roughness map. Geometry adds a double yellow center line,
lane dashes, edge lines, parking ticks, crosswalk, stop line, concrete
curbs and gutters, sidewalk slabs with expansion joints and tactile
paving, drain grates with slots, and a ribbed manhole. There is no
green bike lane or green road material. Tile segments end to end along
Z; scale X by 2 for an 18 m carriageway.

Vehicles face +Z with the origin at ground center: `Car` (coral
hatchback, spoiler), `Car_B_Taxi` (checker stripe, roof sign),
`Car_C_Van` (teal stripe, roof rack). Street props: `StreetLamp`
(banner), `CitySign`, `TrafficLight` (pedestrian signal),
`CrosswalkSign`, `BusStop`, `Bench`, `PlanterBox`, `RoadBarrier`,
`TrafficCone`, `FireHydrant`, `TrashBin`, `WaterTower`, `ACUnit`.

## Textures

All textures are generated in the build script; there are no external
image files to ship. Opaque textures embed as JPEG at quality 90 and
alpha leaf cards embed as PNG.

| Texture set | Size | Maps |
| --- | --- | --- |
| Monster skin and dark skin | 1024 | albedo, normal, roughness 512 |
| Monster belly | 512 | albedo, normal, roughness |
| Glass curtain tower and midrise | 1024 | albedo, emissive, roughness 512 |
| Storefront | 1024x512 | albedo, emissive |
| Asphalt | 1024 | albedo, normal, roughness 512 |
| Stone, brick, concrete, sidewalk, bark | 512 | albedo, normal |
| Leaf cards, five species sets | 512 | albedo with alpha |
| Leaf clump | 256 | albedo |

Texture memory stays bounded for Android: 38 embedded images, the
largest 1024 px, about 3.3 MiB embedded in total. Godot import
compression still applies on export.

## Poster and icon

- `docs/images/poster.png`: 1920x1080 cover rendered in Blender from
  the exported GLBs, hero aiming down the avenue at the monster,
  labelled as a software render staging.
- `icon.png` and `docs/images/icon.png`: 512x512 hero portrait render.
- `icon.svg`: matching vector portrait for the project icon.

## Rebuild and verify

```
blender -b --factory-startup -noaudio --python blender/build_starboy_assets.py
blender -b --factory-startup -noaudio --python blender/verify_assets.py
python3 blender/render_contact.py
python3 blender/render_poster.py
```

`verify_assets.py` reimports every GLB and fails if any clip is frozen,
if the orientation contract breaks, if leaf materials lose alpha MASK,
or if embedded textures go missing. The contact sheet and poster render
from the exported GLBs, so they double as import checks. Both are
software render staging, not captures from a Windows PC or phone.
