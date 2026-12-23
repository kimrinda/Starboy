# Starboy Assets 0.10.0

Stylized serious asset set for the Godot game. One visual language
leads: authored hero avenue buildings, original hero and NPC crowd,
original bus and six heavy weapons, plus clean CC0 assets that were
reprocessed before shipping. Recolor, muted atlases, adult scale,
material and proportion changes are part of the build, not optional
polish. Raw pack mixing does not ship.

Only clean CC0 enters the public repo. Conditional Quaternius
material was used as proportion and scale reference only. No raw
Quaternius model, texture, animation or standalone derivative asset
is included. Full provenance lives in `docs/ASSET_LICENSES.md` for
models, textures and sky, and `docs/AUDIO_LICENSES.md` for audio.

Units are meters. Armatures export with pose_position POSE, which is
required for the glTF exporter to keep action motion instead of the
frozen bind pose. Exact sizes, bones, per node triangles, texture
inventory and clip frame ranges live in `docs/asset_metrics.json`.

## Monster

The kaiju is the CC0 Cethiel Dragon by Drummyfish and Cethiel,
recolored toward slate, olive and charcoal and scaled to avenue
size. It ships at 1380 triangles, 32 bones, one skin, with clips
Idle, Walk, Attack, Death, Roar, Hurt, Stagger, Kneel and TailSweep.
Idle, Walk, Attack and Death are preserved with measured ground lift
only. Roar, Hurt, Stagger, Kneel and TailSweep are original clips
authored on the existing rig. Sole minimum stays at or above
-0.02 m in native scale in every clip. The weak point is a recessed
vertical zigzag fissure crystal with basalt lips, rigidly skinned to
`neck1`, not a plus sticker. Walk is in place, so runtime ground
speed matching decides foot skating on device.

## City, fleet and props

Hero avenue frontage stays authored: glass curtain towers, stone and
brick walkups, cafe and shop storefronts, doors, windows, signs,
awnings, roof props, trees, plaza, fountain, park, lamps and traffic
furniture. Kenney and KayKit buildings ship only as muted distant
filler, side road backdrop and skyline, never as the avenue face.

The clean fleet is reprocessed Kenney Car Kit at adult proportions:
sedan, taxi, van, police, ambulance, delivery, firetruck, garbage
truck, truck, hatchback and sports car. Every vehicle presents
exactly four wheel child nodes, `Wheel_FL`, `Wheel_FR`, `Wheel_RL`
and `Wheel_RR`, with hub origins. Runtime spins and steers those
exact nodes and adds no overlay wheels. The Kenney SUV does not ship
because its spare wheel breaks the exactly four contract. No clean
CC0 bus was selected, so `EvacuationBus` stays original with four
wheels, fenders, window band, doors and destination sign.

Road props are reprocessed Kenney pieces at adult street furniture
scale: construction barrier, cone, light and fence, stop sign,
curved street lamp and electricity pole. Visible playable props
enter the obstacle and destruction registry. Far skyline and backdrop
filler are scenery and carry no destruction entry.

Ground materials use ambientCG PBR downscaled to 512 px: Asphalt 033
for road, Concrete 034 for sidewalk, Ground 111 for rubble. Color,
normal and roughness ship. Displacement, AO and duplicate normal
formats do not. The sky is Poly Haven Kloofendal pure sky at 1K with
procedural fallback, natural fog and act lighting.

## People and weapons

The hero stays the custom stylized kid with glasses and standing
hair. NPCs stay original modern people, not a chibi crowd pack, with
muted outfits, varied skin, hair, scale, speed and route, plus
panic, phone, chat, wave and point clips. Adult height range is
1.66 m to 1.84 m at runtime.

All eleven weapons keep readable silhouettes in the radial. Bow and
sword are reprocessed KayKit CC0. Laser, railgun and cryo are
reprocessed Kenney Blaster Kit CC0 with muted atlases, grip and
muzzle markers, and per weapon target sizes. Bazooka, rocket
launcher, sniper, shotgun, minigun and grenade launcher stay
original Starboy models. Muzzle, trail, impact, residual, recoil and
shell casing behavior lives in runtime weapon code.

## Builder

The Python asset builder is the `blender/starboy_assets` package.
See `blender/README.md` for architecture, CLI, source layout, license
rules and how to add a new asset. Full build regenerates GLBs,
blend sources, clean textures and `docs/asset_metrics.json`. Subset
build regenerates named groups only and writes no metrics. Verify
checks GLB structure, orientation, vehicle wheels, monster clips,
bones, sole clearance, jaw reach and tail sweep. A pure Python
glTF only verify covers structure without Blender pose sampling.

## Orientation contract

Measured from the exported GLB files. Blender -Y forward becomes +Z in
Godot after glTF conversion. Gameplay code owns the correction, so do
not flip these models in the builder or the facing bug returns.

| Asset | GLB forward in Godot | Gameplay child yaw |
| --- | --- | --- |
| `starboy.glb` | +Z, glasses at +Z, backpack at -Z | PI |
| `npc_a.glb` to `npc_e.glb` | +Z | PI |
| `weapons/*.glb` | muzzle or tip +Z, grip origin | PI |
| `giant_monster.glb` | +Z, fissure weak point at +Z | 0 |
| City buildings, cars, props | front +Z | 0, then place |
| City `NPC_A`, `NPC_B` | +Z | PI |
| `RoadSegment` | length along Godot Z, width along X | 0 |

The monster steering code yaws with `atan2(x, z)`, which matches its
+Z forward and child yaw 0. A city building on the east side of an
avenue that runs along Z needs yaw -PI/2 so its +Z front faces the
street. A building on the west side needs yaw +PI/2. A car heading
along a direction vector needs yaw `atan2(dir.x, dir.z)`.

## History

Earlier asset passes are recorded in `CHANGELOG.md`. The 0.8.0
original theropod monster, authored sedan, taxi and van, and authored
bow, sword, laser, railgun and cryo builders were replaced in 0.10.0
and removed from the shipping builder so maintenance follows one
path per asset.
