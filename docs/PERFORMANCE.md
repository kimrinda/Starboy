# Performance notes

The target is felt smoothness on a mid range Android phone and 60 FPS
on a normal gaming PC. Numbers from headless or software rendering only
compare relative cost on the same machine; they are not device proof.

## Quality tiers

Android starts on Low on first run, desktop on Medium. The choice
persists after that. One profile drives render scale, MSAA, shadow
distance and atlas, particle scale, effect cap, glow, visibility range
and mesh LOD bias together. `SettingsManager.apply_visibility_hooks`
applies visibility range and LOD bias to the built world when the tier
changes, and can be called with a new root after a world rebuild.

## Where the frame goes

- HUD text refreshes at about 8 Hz with string caching. The
  destruction breakdown is one registry pass instead of four category
  scans. Bars still move every frame through cached setters.
- Effect visuals are pooled per kind with shared unit meshes and one
  fading material per pooled node. Bursts, beams, directional flashes,
  damage numbers and particle bursts all recycle. Weapons can use
  `acquire_projectile_visual` and `release_projectile_visual` from the
  effect manager instead of allocating projectile meshes.
- Synthesized audio prewarms in deferred chunks of two sounds per idle
  slice, music stems and ambience included, so first use does not
  synthesize on a gameplay frame. A sound needed early still generates
  on demand.
- Positional audio uses 24 voices with six reserved for priority 2 and
  up. Roars and explosions are never stolen by footsteps or honks.

## Measuring

Settings has a Performance Overlay toggle showing FPS, process and
physics milliseconds, draw calls, objects, primitives and memory from
`systems/performance/performance_metrics.gd`. The same helper exposes
`snapshot()`, `report_text()` and a frame tracker with average and
worst frame time for checks and reports.

## Export size

Export presets exclude `docs/*`, `blender/*`, `tests/*`, `builds/*` and
markdown files, so the poster, staging screenshots and Blender sources
stay out of the game package.

Export listing check for 0.4.0: 224 files stored, no docs, tests,
Blender or poster files. Source GLB files are not packed; the package
stores imported scenes and their extracted texture resources, which is
the runtime form Godot loads. That is not a second copy of the source
GLB. Local exports measured about 115 MB Windows standalone and 42 MB
Android debug APK before release signing.

Measured headless smoke: 2,353 nodes in the live scene. Software
rendering draw calls read zero in headless mode, so no FPS or draw
call claim is made from that number. City build inventory is about
1,423 city nodes, 1,008 mesh nodes and 1,820 surfaces before visibility
ranges and quality scaling. Device frame time still decides.

## Realism pass guardrails

Android Low keeps render scale 0.78, particle scale 0.45, effect cap
34, no glow, no reflection probes and no occlusion culling. Medium
enables three avenue reflection probes and occlusion culling, High
enables five probes. Shadow distance, splits, bias, normal bias,
blur, atlas and filter quality scale per tier. Billboard VFX reuse
pooled quads and shared flipbook textures, so the realism pass adds
no per frame allocation path. Software staging captures compare
before and after framing only; they are not device frame rate proof.
