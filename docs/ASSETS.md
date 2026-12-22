# Starboy Assets 0.8.0

Original Blender assets for the Godot game. Everything is modelled from
primitives in `blender/build_starboy_assets.py` and every texture is
generated procedurally in the same script and embedded in the GLB files.
No external models, textures, or copied character designs are used. The
monster is an original kaiju with a T rex body plan, general inspiration
only. Units are meters. Armatures export with pose_position POSE, which
is required for the glTF exporter to keep action motion instead of the
frozen bind pose.

Total budget: 123,690 triangles across every GLB below, verified by reimport.
Embedded textures total about 2.5 MiB of that. The largest texture is
1024 px, opaque textures embed as JPEG, and alpha leaf cards embed as
PNG, so the set stays light on a mid range Android phone while the
Windows build has plenty of headroom. Exact sizes, bones, per node
triangles, texture inventory, and clip frame ranges live in
`docs/asset_metrics.json`. Blender sources are saved next to the build
script as `.blend` files.

## 0.8.0 asset pass

Vehicles carry exactly four separate wheel child nodes each, named
`Wheel_FL`, `Wheel_FR`, `Wheel_RL` and `Wheel_RR`, with origins on the
axle hubs. In Godot local space front is +Z, left is +X and up is +Y,
so `Wheel_FL` sits at positive X and positive Z. The axle runs along
local X: spin a wheel around its local X axis and steer around the
vehicle Y axis. The old full black wheel arch torus is gone, replaced
by a recessed dark wheel well and a thin body color fender band that
covers only the top half of the tire with 0.025 m radial thickness,
exported as `Fender_FL`, `Fender_FR`, `Fender_RL` and `Fender_RR`
child nodes. Runtime code must not add overlay wheels on top of these
nodes. Paint materials `CarPaint`, `TaxiPaint`, `VanPaint` and
`BusPaint` use procedural panel seam paint with a tinted albedo per
vehicle and shared normal and roughness maps, metallic 0.45, and clearcoat 0.7 with
clearcoat roughness 0.12 exported as `KHR_materials_clearcoat`.
`EvacuationBus` is a dedicated 8.8 m boxy bus piece with four wheels,
a window band, double entry doors and a destination sign, replacing
the scaled van for the evacuation event. Extraction by duplicating a
named piece keeps the wheel and fender children under the piece.

The monster is rebuilt as an original theropod kaiju hybrid: a long
angular lofted skull with brow ridges over recessed amber eyes,
flared nostrils, interlocking fangs and a hinged jaw, a continuous
tapered loft torso leaning forward from the hips, segmented scute
belly plates, jagged leaf shaped dorsal plates with ember edges from
the skull to the tail tip, massive thighs with digitigrade shins and
four clawed toes per foot, four clawed hands on real `Hand.L` and
`Hand.R` bones, and a four bone tail `Tail`, `TailMid`, `TailMid2`,
`TailTip` with a bone curve length of 10.01 m against a native height
of 10.82 m. Smooth skinning reaches 74.1 percent multi influence
vertices in the build and 71.0 percent in the exported GLB, average
about 2.2 influences, max four. New clips are `Idle` at 3.5 s,
`Attack_Swipe_L`, `Attack_Swipe_R`, `Attack_Stomp`, `Attack_Bite`,
`Attack_TailSweep` and `Roar`, with `Attack` kept as an alias of the
right swipe. At the swipe impact key the claw geometry sits 1.71 m
ahead of the snout in native scale with 1.85 m of jaw clearance,
measured from evaluated vertices by `verify_assets.py`, which also
samples foot vertices through `Idle`, `Walk` and `Death` and fails
below z -0.06 m. Measured minima are Idle +0.065 m, Walk -0.007 m and
Death -0.050 m in native scale.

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
| `assets/models/giant_monster.glb` | Rigged kaiju, 26 bones, 16 clips, skin PBR, smooth skinning | 30,720 | 2,530 KiB |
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
| `assets/models/city_kit.glb` | 30 modular city pieces plus vehicle wheel and fender child nodes, PBR textures | 51,728 | 4,154 KiB |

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

The giant monster is an original theropod kaiju hybrid, not a robot
and not a copied design. A continuous tapered loft torso leans
forward about 25 degrees from the hips and a heavy four bone tail
counterbalances it. The long angular skull has squared off loft
sections, a brow ridge over recessed amber eyes in dark sockets,
flared nostrils with raised rims, interlocking upper and lower fangs
with longer front fangs, a tongue, cheek and brow thorns, and a
hinged jaw that opens past 50 degrees in the Roar, Bite and Enrage
clips. Jagged leaf shaped dorsal plates with ember rear edges run
from the skull over the neck and mid back, tallest at the mid back,
then taper down the tail to a bladed tip. Segmented scute plates wrap
the sternum and abdomen. Arms end in real `Hand.L` and `Hand.R`
bones with four grabbing claws each. Legs have massive thighs,
digitigrade shins and metatarsals, and wide semi plantigrade feet
with four splayed toe claws plus a dewclaw, soles resting at z 0.01 m
in native scale.

Skin is a procedural PBR set embedded in the GLB: a 1024 px cracked
scale albedo with matching normal and roughness maps in the 0.72 to
0.90 roughness band, a darker variant for the back and limbs, and a
segmented pale belly set. Flattened muscle ridges sit inside the loft
silhouette instead of stacked sphere lobes, with pale scars on the
face, chest, thighs, and arms.

Weak points read in amber: a recessed chest core in a ring of bone
shards seated in the sternum scutes, plus rimmed knee and shin points
on both legs. Native height is 10.82 m including dorsal plates, and
the snout tip reaches 4.21 m ahead of the origin with the tail blade
11.28 m behind it. Scaling the model to 27 m tall gives a factor of
about 2.50 and puts the weak point centers near these Godot positions
in monster local space, front at +Z:

- Chest core: `(0, 18.7, 5.2)`
- Knee weak points: `(+-3.5, 7.2, 2.5)`
- Shin weak points: `(+-3.7, 4.3, 1.1)`
- Eyes: height about 24.2 m

Gameplay weak point markers should sit on those centers so the glowing
mesh and the hit sphere agree. Swipe contact math should use the
`Hand.L` and `Hand.R` bones: at the frame 17 impact key of
`Attack_Swipe_L` and `Attack_Swipe_R` the claw tips reach 1.71 m
ahead of the snout tip in native scale, about 4.3 m at game scale,
while the jaw tip stays 1.85 m behind the claws.

Bones are `Hips`, `Spine`, `Chest`, `Neck`, `Head`, `Jaw`,
`UpperArm.L/R`, `Forearm.L/R`, `Hand.L/R`, `Thigh.L/R`, `Shin.L/R`,
`Foot.L/R`, `Toe.L/R`, `Ear.L/R`, `Tail`, `TailMid`, `TailMid2` and
`TailTip`, 26 in total. Clips at 24 fps:

- Loop: `Idle` (3.5 s, breathing, head scanning, tail S curve),
  `Walk` (2.21 s, heavy gait with hip drop, counter rotating chest,
  jaw breathing and four bone tail lag).
- One shot: `Attack_Swipe_L` and `Attack_Swipe_R` (1.58 s, windup,
  frame 17 impact with the hand ahead of the snout, follow through),
  `Attack` (alias of `Attack_Swipe_R`), `Attack_Stomp` (1.38 s),
  `Attack_Bite` (1.29 s, neck lunge and jaw snap),
  `Attack_TailSweep` (1.79 s, body pivot and tail whip), `Roar`
  (2.21 s, head back, jaw wide, ear frills flared), `Stagger`
  (1.5 s), `Kneel` (2.0 s, head bowed, core exposed), `Hurt` (1.0 s),
  `Throw` (1.75 s), `Climb` (2.0 s), `Enrage` (1.63 s), `Death`
  (2.79 s, recoil, knee buckle, grounded roll onto one side).

Skinning blends two to four influences across the major joints:
74.1 percent of build vertices and 71.0 percent of exported vertices
carry multiple influences, average about 2.2, max four. Foot vertices
stay at or above z -0.06 m through Idle, Walk and Death in native
scale, verified by sampling every frame on reimport.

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

`city_kit.glb` holds 30 separate named pieces, with wheel and fender child nodes under the four vehicles. How code should use it:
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
sedan, spoiler), `Car_B_Taxi` (checker stripe, roof sign),
`Car_C_Van` (teal stripe, roof rack), `EvacuationBus` (dedicated
8.8 m bus, window band, double entry doors, destination sign). Each
vehicle carries exactly four wheel child nodes `Wheel_FL`,
`Wheel_FR`, `Wheel_RL`, `Wheel_RR` with origins on the axle hubs,
front +Z and left +X in Godot local space, spin around local X and
steer around vehicle Y, plus four thin top half `Fender_FL`,
`Fender_FR`, `Fender_RL`, `Fender_RR` nodes over recessed wheel
wells. Wheel positions in Godot local space are Car (+-0.88, 0.36,
+-1.42), Taxi (+-0.90, 0.36, +-1.52), Van (+-0.94, 0.40, +-1.68) and
Bus (+-1.08, 0.48, +-2.85), with the sign of X giving left or right
and the sign of Z giving front or rear. Paint is clearcoat panel seam
texture, described in the 0.8.0 pass above. Street props: `StreetLamp`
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
| Vehicle panel paint, tinted albedo per vehicle, shared normal and roughness | 512 | albedo, normal, roughness |
| Leaf clump | 256 | albedo |

Texture memory stays bounded for Android: 44 embedded images across
the set, the largest 1024 px, about 2.5 MiB embedded in total. Godot import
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
if embedded textures go missing, if a vehicle does not have exactly
four named wheel nodes and thin top half fenders, if paint clearcoat
or panel textures are missing, if the monster lacks its clips, Hand
bones, four bone tail or 65 percent smooth skinning, if feet sink
below z -0.06 m in Idle, Walk or Death, if a swipe hand does not
reach ahead of the snout with jaw clearance, or if
`docs/asset_metrics.json` is not at version 0.8.0. The contact sheet and poster render
from the exported GLBs, so they double as import checks. Both are
software render staging, not captures from a Windows PC or phone.
