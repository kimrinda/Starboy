# Performance notes

The engineering target for 0.12.0 is 60 FPS on High on a Poco X6 Pro
(Dimensity 8300, 12 GB RAM), at least a stable 30 FPS median on Low on
an Infinix ZERO X NEO, and 60 FPS at 1080p on Windows Medium and High.
These are targets and acceptance gates, not measured device claims.
Headless and software rendering numbers only compare relative cost on
the same machine. The device playtest is the verdict.

## Quality tiers

Android starts on Low on first run, desktop on Medium. The choice
persists after that, and a stored Medium or High choice keeps its tier
name after an update. Android and desktop use different honest
profiles, so a phone never inherits desktop MSAA, glow, four split
shadows or a render floor that defeats the width cap.

Android profiles:

| Field | Low | Medium | High |
| --- | ---: | ---: | ---: |
| Render width target / temp / emergency | 1440 / 1280 / 1080 | 1600 / 1440 / 1280 | 1920 / 1600 / 1440 |
| MSAA | off | off | 2x |
| Glow | off | off | on |
| Shadow distance / atlas / splits | 55 m / 1024 / 2 | 80 m / 2048 / 2 | 115 m / 2048 / 2 |
| Reflection probes | 0 | 0 | 3 |
| Occlusion culling | off | off | off |
| Detail visibility cap | 220 m | 250 m | 280 m |
| Wet reflection tier | 0 | 1 | 2 |
| NPC LOD distance | 80 m | 110 m | 150 m |

High stays visibly richer than Medium and Low: 1920 wide render target
on a 2712 wide Poco screen, MSAA 2x, glow, wet tier 2, three
reflection probes updated once, 115 m shadows and the longest detail
range. It is not Low with a new name. Desktop Medium and High keep
richer settings again, including MSAA up to 4x, five probes and
occlusion culling on High.

Render width is the contract. There is no scale floor. The governor is
a three level state machine: target, temporary and emergency width.
Sustained frame EMA above 20 ms steps down, above 28 ms jumps to
emergency, and rising again needs frame EMA at or below 17.2 ms plus
CPU EMA at or below 11 ms sustained through a backoff window, because
a vsync locked 60 FPS frame is always 16.7 ms and cannot prove
headroom by itself. Menu, pause and settings freeze the level. On
Android the frame rate is capped at 60 so a high refresh panel does
not burn thermal budget past the simulation rate.

## Spawn inventory gate

Method: `tests/performance_inventory.gd`, fixed Edenfall camera at
spawn, Android High profile, shadow distance 115 m. It counts visible
mesh surfaces whose world AABB enters the camera frustum, plus shadow
caster surfaces whose AABB center is inside the shadow distance.
MultiMesh counts one surface per batch and triangles per instance.
Labels, particles, sky, HUD and post add real cost on top, so this is
a relative proxy, not a device draw call measurement.

| Proxy at spawn, High | 0.11.0 | 0.12.0 | Gate |
| --- | ---: | ---: | ---: |
| Main frustum surfaces | 1207 | 450 | at most about 450 |
| Shadow surfaces within 115 m | 1429 | 102 | at most about 250 |
| Main plus shadow surfaces | 2636 | 552 | at most about 700 |
| Main triangles | 219915 | 219219 | at most about 220000 |
| Shadow triangles | 251164 | 83639 | at most about 90000 |
| Scene nodes | 4698 | 2840 | material drop |
| Mesh nodes | 2449 | 731 | material drop |
| Unique meshes | 2336 | 601 | material drop |
| Unique materials | 405 | 114 | material drop |
| Shadow caster nodes | 1037 visible flag | 108 | material drop |

The 0.11.0 shadow row is normalized to the same 115 m distance. With
its shipped 170 m High shadow distance it submitted 1779 shadow
surfaces and 317888 shadow triangles in the same proxy. Colliders
(501) and physics bodies (485) are unchanged. NPC and traffic counts,
seven acts, eleven weapons and destruction holders are unchanged.

## How the surfaces fell

- `factories/static_optimizer.gd` merges static geometry inside the
  ownership boundary gameplay can move: per building, storefront,
  tree, prop and vehicle holder, and by avenue chunk for the rest.
  Destruction state children (Cracks, Rubble, RuinedShell,
  InteriorBreach, Canopy), colliders, labels, lights, particles and
  animated nodes are preserved. Solid materials canonicalize into
  vertex color shader variants with baked color, two roughness
  responses and binary metal. Textured architecture keeps albedo and
  emission identity; detail maps fold away outside triplanar road
  PBR. Finish shader storefronts stay opaque and out of the alpha
  pipeline. Far buildings past 80 m swap to a coarse average color
  LOD with the same silhouette. Small props, signs, mullions, brackets
  and far NPCs do not cast shadows; building mass casts through one
  shadows only proxy per building, canopy, car body, hero and monster
  keep grounding shadows.
- Actors collapse by material: hero 28 surfaces to 6 including the
  weapon, NPC 7 to 1, monster 78 to 12 including weak point markers.
  Vehicles merge body surfaces per material and keep four spinning,
  steering wheel nodes, visible to 90 m. Wheels past that are a few
  pixels and the body plus contact shadow carry grounding.
- Label3D ranges follow importance instead of a blanket 200 m.
  Objective signs stay readable at gameplay distance. Wet reflection
  batches carry tight AABBs. Effect visuals stop submitting past
  160 m, so ambient gate effects do not cost transparent surfaces
  from spawn.
- Visibility margins are authored and capped at 6 m. A blanket 24 m
  margin previously defeated every detail range and wheel LOD.

## CPU

- Monster body segments build once per physics tick and cache against
  the root transform: 17 segment dictionaries per tick instead of up
  to about 493. Hero actor capsule collision runs once per tick,
  after the monster moves. Leg contact, throwable car search and
  bite read the cache, with distance prefilters before contact tests.
- NPC steering uses a static obstacle grid and a per tick dynamic
  car and NPC grid, cell 8 m, instead of scanning all obstacles, cars
  and NPCs per civilian per tick. Final door, bus and shelter
  approaches still skip static props so doorways cannot wall off.
- Traffic signal state caches per cross street per tick, alarm phase
  is stored on the car instead of searched, and obstacle checks
  prefilter by distance before the ahead gap test.
- Destruction FX iterates an active set instead of all destructibles
  every tick. Entries enter on damage or restore and leave when
  visual damage settles and no steam, dust or fire condition holds.
- NPC AnimationTree advances manually on LOD cadence with accumulated
  delta, so motion speed is preserved: near every frame, mid every
  two frames, far every four. Foot plant rays stagger by phase, skip
  far NPCs, and reuse query objects. Near NPCs cast shadows, mid and
  far NPCs do not. `npc_lod_distance` from the profile drives the
  bands.
- Physics interpolation is on, so hero, NPCs, traffic and the monster
  no longer step in a two tick, three tick pattern when the frame
  rate drops below the 60 Hz simulation. The camera rig and camera
  opt out because the camera is authored every render frame.
  Teleports and resets call `reset_physics_interpolation`.
- Camera collision reuses its sphere, shape query and ray query.

## Textures

Signage atlas stays lossless with mipmaps limited to level 4, so sign
text stays sharp and mip texels cannot bleed across the padded atlas
cells. Muted atlases stay lossless with mip limit 3. Triplanar PBR
maps, city kit maps, vehicle paint, foliage and the dragon texture
are VRAM compressed (ETC2 or ASTC on Android, BC on Windows) with
mipmaps. Normal maps carry the normal import flag. Foliage preserves
alpha test coverage at the authored threshold. The unreferenced HDR
sky keeps its old import; it is package size, not frame cost.

## Measuring

Settings has a Performance Overlay toggle. It shows quality, platform,
render size and scale, governor level and width, viewport size, FPS,
frame p50, EMA, p95, p99 and worst frame over ten seconds, process
and physics milliseconds, draw calls, objects, primitives, VRAM,
texture memory, node count, MSAA, glow and shadow settings. A device
screenshot of that overlay at spawn and after combat is the evidence
that matters. Budget targets on device are median process at most
about 6 ms and physics at most about 4 ms.

## Residual device risks

- Poco High 60 FPS, heat and governor behavior are unproven until
  device playtest. Sustained avenue and light combat should return
  to the 1920 target; emergency 1440 is a spike floor, not the mode.
- Dragon texture compression, foliage alpha coverage at distance,
  sign readability at emergency width, building far LOD color,
  coarse prop texture loss and shadow proxy shape need device eyes.
- Infinix Low stability and Windows frame rate depend on hardware
  that headless runs cannot see. Windows GPU is unknown.
- Far NPC animation cadence and foot plant easing can still read as
  skating at low frame rates. Root interpolation smooths translation,
  skeleton pose still steps on cadence.

## Export size

Export presets exclude `docs/*`, `blender/*`, `tests/*`, `builds/*` and
markdown files, so the poster, staging screenshots and Blender sources
stay out of the game package. Windows is one standalone exe, Android
is one arm64 APK with persistent signing, plus `SHA256SUMS`. No Linux
build, no zip, no ABI variants.
