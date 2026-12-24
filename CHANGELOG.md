# Changelog

All notable changes to Starboy are documented in this file.

The format follows Keep a Changelog, and the project uses semantic
versioning. Release notes on GitHub are taken from the section that
matches the release tag.

## [Unreleased]

## [0.12.0] - 2026-12-24

### Changed

- Performance hardening batch. The engineering target is 60 FPS on
  High on a Poco X6 Pro, with High still visibly richer than Medium
  and Low: 1920 wide render target, MSAA 2x, glow, wet reflection
  tier 2, three reflection probes, 115 m two split shadows. This is
  a target and acceptance gate, not a measured device claim. Device
  playtest is still the verdict.
- Honest Android quality profiles. Render width replaces render
  scale plus floor, so a floor can no longer defeat the width cap on
  wide landscape phones. Android Low, Medium and High target 1440,
  1600 and 1920 wide. A three level governor steps to temporary and
  emergency widths under sustained slow frames and rises again only
  with frame and CPU headroom. Menu and pause freeze the level.
  Android caps at 60 FPS. Desktop profiles stay richer.
- Static city merging inside destruction ownership boundaries, by
  holder and by avenue chunk, with canonical vertex color materials,
  opaque finish shader storefronts, building far LOD past 80 m,
  building shadow proxies and a shadow caster whitelist. Spawn
  inventory proxy on High falls from 1207 main and 1429 shadow
  surfaces to 450 main and 102 shadow surfaces, shadow triangles
  from 251164 to 83639 at the same 115 m shadow distance. Colliders,
  registry entries, NPC and traffic counts are unchanged.
- Actor surface reduction: hero 28 to 6 surfaces including weapon,
  NPC 7 to 1, monster 78 to 12 including weak point markers.
  Vehicles merge body surfaces and keep four spinning, steering
  wheels to 90 m. Label ranges follow importance, wet reflection
  AABBs are tight, effect visuals stop past 160 m, and visibility
  margins no longer defeat authored detail ranges.
- CPU: monster body segments cache once per physics tick (17
  dictionaries instead of up to about 493), hero actor collision
  once per tick after the monster moves, NPC steering spatial grids,
  traffic signal cache and obstacle prefilters, destruction FX
  active set, NPC animation LOD cadence with accumulated delta,
  staggered foot plant rays, near only NPC shadows, and physics
  interpolation with camera opt out and teleport resets. Movement
  speed does not slow down when frame rate drops.
- Textures: signage atlas lossless with mip limit 4 so sign text
  stays sharp, muted atlases lossless with mip limit 3, PBR, city,
  vehicle, foliage and dragon maps VRAM compressed with mipmaps,
  normal import flags set, foliage alpha coverage preserved.
- Performance overlay now reports quality, platform, render size and
  scale, governor level and width, frame p50, EMA, p95, p99, worst
  frame, process and physics milliseconds, draw calls, objects,
  primitives, memory, MSAA, glow and shadow settings for device
  screenshot evidence.

### Notes

- Android versionCode 13, same persistent signing key, installs over
  0.11.0. Windows remains one standalone exe. No Linux build, no zip,
  no ABI variants.
- No Poco 60 FPS or alpha clean claim is made from headless,
  inventory or staging evidence. Heat, sign readability at emergency
  width, dragon texture compression, foliage coverage, far LOD color
  and shadow grounding still need Poco X6 Pro, Infinix ZERO X NEO and
  Windows 11 playtesting.

## [0.11.0] - 2026-12-23

### Added

- Edenfall avenue block. One seeded storefront fabric gives all 24 hero
  slots a readable shop sign, lit or dark shop glass, muted awning,
  mullions and optional blade signs from one original 2048 by 1024
  signage atlas generated at build time by tools/build_signage_atlas.py.
  Atlas cells are padded and UV inset so neighboring signs cannot bleed.
  Every storefront has a collider and a destruction registry entry.
- Palette bible and finish material language. EnvironmentData owns
  muted base color, roughness, metallic, emission, dirt, wetness and
  surface class rows for architecture, storefront, awning, sign, lit
  window, wet road, vehicle and foliage. Architecture emission is zero;
  controlled glow stays on signs, lit windows, lamps, the weak point
  crystal and weapons. City kit materials are unified at extraction
  with texture aware caching, so distinct atlas materials cannot
  collapse into one.
- Dusk after rain act mood. Light moves from late afternoon toward
  readable dusk teal across the seven acts with a procedural sky as the
  visible sky, matched fog, disciplined bloom threshold and lamps that
  read as city light instead of permanent neon night.
- Fake wet reflection tiers. Lamp smears on every quality level,
  storefront color streaks on Medium, and a wider faint avenue layer
  on High, all as transparent MultiMesh quads with a broken noise band
  texture. There is no planar reflection and no second scene render,
  so Android Low never pays for a mirrored pass.
- Adaptive render scale with width caps per quality tier and a frame
  stability governor that drops scale fast under sustained slow frames
  and raises it slowly, never below the quality floor. Aspect
  compensated camera FOV keeps ultrawide edge stretch and narrow
  aspect framing inside a guardrail, with dash, trauma and aim kicks
  capped against the base FOV.
- Original synth rain spray and monster breath ambience layers under
  the CC0 recordings, plus wet crackle and droplet layers in synth
  footsteps. Android Audio Safe Mode, valid loop bounds and voice caps
  are unchanged.

### Fixed

- Cethiel sole calibration. The foot bone heads sit below the lowest
  sole mesh, so the old positive ankle and toe drops probed under the
  foot and the plant offset saturated, leaving foot_gap between about
  -0.17 and -0.55 against a -0.45 tolerance depending on animation
  phase. Ankle and toe heights are now negative rises from bone head
  to sole, the plant offset limit is separate from probe scale, and
  the smoke sole check passes repeatedly with margin. Tolerance was
  not loosened and plant_scale was not raised.
- Visibility ranges restore when quality rises instead of keeping the
  Low cap forever. Objective and help text now name the fissure
  crystal instead of glowing knees.
- README refreshed for 0.11.0 with an actual Edenfall staging
  screenshot and a new poster composed from that capture. The old
  0.3.0 prototype screenshot is removed. The caption states plainly
  that the image is scripted staging with software rendering, not a
  device capture.

### Notes

- Android versionCode 12, same persistent signing key, installs over
  0.10.0. Windows remains one standalone exe. No Linux build, no zip,
  no ABI variants.
- Staging captures are software rendering, not device proof. FPS,
  heat, touch, foot skating, contact feel, destruction feel, weapon
  feel and music fatigue still need Poco X6 Pro, Infinix ZERO X NEO
  and Windows 11 playtesting.

## [0.10.0] - 2026-12-23

### Added

- Full stylized serious asset batch in one visual language. The kaiju
  is now the CC0 Cethiel Dragon, recolored toward slate, olive and
  charcoal, scaled to the avenue, with a recessed fissure crystal
  weak point instead of a plus sticker. Idle, Walk, Attack and Death
  are preserved with measured ground lift. Roar, Hurt, Stagger, Kneel
  and TailSweep are original clips authored on the same 32 bone rig.
  Contact destruction uses jaw, front leg claw and tail segments with
  stance, whiff and blacklist rules. Secondary motion stays bounded
  on tail, wings and neck.
- Clean CC0 city fleet and filler, reprocessed before shipping:
  sedan, taxi, van, police, ambulance, delivery, firetruck, garbage
  truck, truck, hatchback and sports car at adult proportions, each
  with exactly four wheel nodes for spin and steer. The evacuation
  bus stays an original Starboy model because no clean CC0 bus was
  selected. Kenney and KayKit buildings ship only as muted distant
  filler, side road backdrop and skyline. The hero avenue frontage
  stays authored glass, stone, brick and storefront buildings.
  Construction barriers, cones, lights, fences, stop signs, curved
  street lamps and electricity poles join the obstacle and
  destruction registry.
- Clean CC0 bow, sword, laser, railgun and cryo silhouettes,
  reprocessed with muted atlases, adult scale, grip and muzzle or tip
  markers. Bazooka, rocket launcher, sniper, shotgun, minigun and
  grenade launcher stay original. Per weapon target sizes keep the
  bow and sword from shrinking to toy scale in the holder.
- ambientCG asphalt, concrete and rubble PBR at 512 px for road,
  sidewalk and destruction rubble. Poly Haven pure sky at 1K with
  procedural sky fallback. Natural fog and act lighting stay.
- Selective Kenney CC0 audio layers for UI, concrete footsteps,
  glass, metal, wood and plate impacts, sword draw, act clear,
  victory and defeat stingers. Shipping CC0 audio is now 106 files.
  Synth body, music stems, Android Audio Safe Mode and ear fatigue
  guards stay.
- Asset license ledger in docs/ASSET_LICENSES.md and matching in
  game Credits. Only clean CC0 enters the public repo. Conditional
  Quaternius material was used as proportion reference only and no
  raw or standalone derivative Quaternius asset ships.

### Changed

- Python asset builder split by cohesion and responsibility. The old
  5176 line builder and 574 line verifier become the starboy_assets
  package: core config, context, rng and scene; materials, geometry,
  rigging, animation, export and validation; domains for hero,
  Cethiel monster, NPCs, weapons, vehicles, props, city and clean
  external assets; thin pipeline and CLI orchestration. Dependency
  direction is one way and covered by pure unit tests. CLI supports
  full build, subset build and verify, including a pure Python
  glTF only verify. Output asset contract, node names, wheel names,
  clip names and orientation stay explicit in validation.
- NPC crowd stays original modern people with muted palette and adult
  height range, varied outfit, skin, hair, scale, speed, route,
  panic, phone, chat, wave and point behavior. No chibi crowd pack
  ships. The hero stays the custom stylized kid.

### Notes

- Android versionCode 11, same persistent signing key, installs over
  0.9.0. Windows remains one standalone exe. No Linux build, no zip,
  no ABI variants.
- Staging captures are software rendering, not device proof. FPS,
  heat, touch, foot skating, contact feel, destruction feel, weapon
  feel and music fatigue still need Poco X6 Pro, Infinix ZERO X NEO
  and Windows 11 playtesting.

## [0.9.0] - 2026-12-23

### Added

- CC0 recorded audio layer. 85 trimmed OGG files, about 5.8 MiB,
  selected from a 132 candidate curation. Glass, concrete and rubble,
  sword swings, car honk and UI click now play recordings instead of
  synthesis. Cannon and bang recordings layer into bazooka, rocket,
  shotgun, sniper, minigun, grenade and explosions. Monster roar,
  voice, grunt and stomp layer over the synth sub with pitch drop and
  the existing urban reverb. Building collapse, car metal, armor,
  flesh, fire, crowd, siren, reload beats and shell clink gain
  recorded layers. Sci-fi candidates were assigned by measured
  character: descending high sweeps to laser, a long low sweep to
  railgun, bright crystalline noise to cryo, short blips to UI.
- CC0 music and ambience loops. Menu, calm and kneel use their own
  loops. Combat, enrage and climax share one orchestral loop, so
  intensity changes move level and lowpass instead of restarting a
  different track mid fight. Victory and defeat keep the original
  synth stems, because no coherent CC0 stinger pair was found.
  Empty city, crowd and distant siren recordings join the ambience
  bed. Loops are crossfaded excerpts with safe loop bounds.
- Audio license ledger in docs/AUDIO_LICENSES.md with author, title,
  source URL, license, access date and edit notes for every shipped
  recording, plus matching in game Credits. Only verified CC0 files
  ship. No Sonniss, Pixabay, Mixkit, CC BY, CC BY-NC, CC BY-SA or
  GPL audio is included, and the gunshot pack with conflicting
  license text was excluded.

### Fixed

- Nothing in gameplay. Android Audio Safe Mode voice limits, pool
  priority, positional audio, Doppler, occlusion routing, DSP buses
  and the master limiter are unchanged. CC0 layer voices never steal
  a pool voice; when the pool is full the synth body still plays and
  the sample layer is dropped. Preload stays deferred.

### Notes

- Android versionCode 10, same persistent signing key, installs over
  0.8.0. Windows remains one standalone exe. No Linux build, no zip,
  no ABI variants.
- Ear fatigue over a full run, speaker balance and Android audio
  stability still need Poco, Infinix and Windows playtesting.

## [0.8.0] - 2026-12-22

### Added

- Original theropod kaiju monster rebuild: long angular skull, brow
  ridges, recessed amber eyes, flared nostrils, interlocking fangs,
  hinged jaw, continuous forward leaning torso, segmented scute
  belly, jagged dorsal plates from skull to tail, massive thighs,
  digitigrade feet with four claws, real Hand.L and Hand.R bones with
  four clawed hands, and a four bone tail. Smooth skinning now blends
  multiple influences on about 71 percent of exported vertices.
  Organic weak point fissures sit in the sternum and shin ridges.
- Real monster Idle breathing clip plus Walk, Attack_Swipe_L,
  Attack_Swipe_R, Attack_Stomp, Attack_Bite, Attack_TailSweep, Roar,
  Stagger, Kneel, Hurt, Throw, Climb, Enrage and Death. Clip switches
  restart at frame zero through TimeSeek nodes, so one shot attack
  timing no longer depends on how long a hidden blend slot had been
  advancing. Building stance is computed from measured hand reach
  and jaw extent: the swipe hand contacts the facade while the jaw
  stays well outside it. Two consecutive whiffs blacklist the target
  for 12 seconds, the monster roars or repositions laterally, and an
  attack bag prevents the same clip repeating back to back. Roam is
  the fallback when no target is reachable.
- Dedicated evacuation bus silhouette with four wheels, window band,
  double entry doors and destination sign. Every vehicle now exports
  exactly four wheel child nodes, Wheel_FL, Wheel_FR, Wheel_RL and
  Wheel_RR, with origins on the axle hubs. Runtime spins and steers
  those exact nodes and adds no overlay spoke or hub wheels. The full
  black wheel arch torus is replaced by a recessed wheel well and a
  thin body color fender band. Paint uses clearcoat, metallic and
  roughness variation, and procedural panel seam textures.
- Music overhaul against ear fatigue: default music volume drops to
  0.30, the Music bus lowpass sits near 2600 to 3000 Hz in menu and
  calm and opens to about 4500 Hz in combat, and stems run 16 to 24
  seconds. Menu and calm are warm drone with sparse slow piano
  chords and breathing room. Combat, kneel, enrage and climax use low
  ostinato, taiko style low drums and dissonant sub brass, with no
  harsh noise hats and no distortion screech. An Ambient Only / Music
  Off setting mutes music without losing the saved volume.
- Every one of the eleven weapons has muzzle, travel, impact and
  residual visual layers plus holder recoil, camera kick or buzz,
  hitstop on weak point hits and a pulsing hit marker. Bazooka and
  rocket leave smoke ribbons with exhaust flare and spiral, laser and
  railgun fire core and glow beams with helical charge sparks, sniper
  and shotgun eject shells with tracers, the bow draws a shrinking
  charge ring, and the sword swings a double arc trail.
- Weapon audio is four stage synthesis for all eleven weapons:
  mechanical transient, crack, low end body or zap, and city canyon
  tail, with four variants and pitch variation per shot. Shell clink,
  reload beats, sniper bolt cycle, overheat hiss, bow draw, railgun
  charge, flesh impact and armor clang are separate tactile sounds.
  An optional sample slot exists for clearly licensed recordings
  only; no external sample files ship in this release.
- Destruction stages read in sequence. Buildings fracture with
  cracked glass, falling shards and concrete dust, breach into a
  charred interior with rebar, interior fire and black smoke, then
  collapse behind a dust wall into sculpted slab rubble. Vehicles
  steam and flicker, then smoke and burn on the hood, then warn with
  sparks before exploding into a charred wreck with ember fire and
  scorch. Props topple their actual mesh with electrical sparks and
  bent base stubs, trees snap with leaf shower and soil chunks,
  stomps and explosions crack the asphalt, and a broken hydrant
  throws a water geyser that cools nearby fire and dust.

### Fixed

- Taxi no longer has eight wheels and the bus no longer has twelve
  wheel shapes. Baked wheels, overlay wheels and full torus arches
  no longer stack at each corner.
- Wrecked vehicles no longer sink into the asphalt. Car sink is
  zero, the wreck lifts by its roll and pitch corner offset so the
  lowest corner rests on the road, the collider stays solid at every
  damage state except while actively thrown, physics sync is on, and
  thrown cars land by tilted bounding box height.
- Hero feet no longer clip raised surfaces. Sidewalks, curbs, plaza
  lawns and paths, and alley floors have matching colliders with
  ramp and bevel strips, floor snap and max angle cover the step up,
  and the foot plant ray starts above the foot and lifts fast when a
  sole is below the surface.
- The monster no longer freezes or loops one attack. Idle exists in
  the exported model, play_clip fallback never leaves an attack clip
  looping, whiffed targets are blacklisted and repicked, and the
  hand, not the mouth, is the building contact segment.

### Notes

- Android versionCode is 9 and the persistent release signing key is
  unchanged, so this installs over 0.7.0. Windows remains one
  standalone exe with embedded data. Linux is still not a release
  target.
- Verified by Blender asset verification and headless gameplay,
  combat, destruction, architecture, retention, audio and smoke
  suites, including wheel count, wreck bounding box, raised surface,
  Idle, whiff blacklist, hand facade contact and jaw clearance
  checks, plus software staging captures and a music and weapon audio
  preview. This is not device proof: Poco, Infinix and Windows
  playtests still decide monster silhouette and motion, vehicle read,
  music fatigue over ten minutes, weapon feel, frame rate and heat.
  Music stems generate on first launch and cache locally, so the
  first menu visit can take a few seconds longer.

## [0.7.0] - 2026-12-22

### Added

- Realism pass from the 0.5.0 technical audit, verified against 0.6.0
  first so contact destruction, camera facade collision, sole probes,
  new weapons, NPC upper blend, touch claims and aimed spread were not
  redone. Roads, sidewalks, plaza, curbs and gutters now use the city
  kit PBR albedo, normal and roughness maps with world triplanar UVs,
  worn paint, tire wear, patches and low roughness puddles instead of
  flat plastic colors. Road markings, manholes, drains and patches sit
  at separated heights so coplanar z fighting and shadow moire drop.
- Procedural sky shader with gradient, sun disc, halo and drifting
  clouds replaces the floating sphere clouds. Depth fog with aerial
  perspective separates foreground, midground and skyline, AgX
  tonemapping keeps color natural, and the sun, fog and sky warm
  gradually across the seven acts without reaching night.
- Foliage wind shader reads the baked COLOR red weights with gust and
  leaf flutter. Rigid canopy rocking is gone. Contact shadows are soft
  radial gradients.
- Billboard flipbook VFX for smoke, fire, dust, blood and sparks.
  Market fire is flame, smoke and ember billboards with flicker light.
  Scorch and blood pools are soft conforming quads that grow and fade.
  Shockwaves and roar rings are shaped ring textures. The missing
  debris particle pool and railgun sparks pool now exist.
- Reflection probes along the avenue on Medium and High, glass and car
  paint material audit, and box occluders on buildings with occlusion
  culling on Medium and High. Android Low skips both.
- Weak points are recessed emissive fissure crystals with Fresnel
  pulse, crack lines and broken dark rims. The fried egg sphere and
  torus markers are gone from runtime and from the monster model.
- Destruction reads as collapse, not squash. Buildings lean, reveal a
  ruined shell of pancaked slabs, columns, rebar and rubble, and settle
  a short distance into their own rubble skirt behind base dust
  plumes. Props topple, cars tilt on crushed suspension, roads crack
  in place. Debris settles at zone or raycast ground height, bounces
  with friction, rests and fades.
- Camera frames the monster head with dynamic pullback, FOV and pivot
  lift near the giant, bounded while aiming. Shake is smooth
  rotational trauma noise with roll. Camera collision is a sphere
  sweep with ray fallback and asymmetric smoothing.
- Audio DSP in the predefined bus layout: master glue compressor and
  limiter, urban reverb send for world sounds, distance and occlusion
  lowpass routing, pause and low health muffle, and Doppler pitch for
  thrown cars and traffic. Roar, stomp, crumble, flesh, glass, scream,
  honk and car alarm route through positional audio. Footsteps are
  timed by stride length and landing thuds by fall speed. All sound
  stays original synthesis; no external foley files are distributed.

### Changed

- Shadow splits, bias, normal bias, blur, atlas and filter quality
  scale per quality tier. Monster skinning blends wider and softer at
  shoulder, elbow, hip and knee, and the Death collapse settles with
  bent knees so feet clear the ground. Project metadata, asset
  metrics and version fields are synced to 0.7.0 and Godot 4.8.
- Shin weak points carry hit zones, arm zones ride the real forearm
  segments, body and armor zones follow spine and chest markers so
  kneeling leaves no invisible hit volume, forearm contact segments
  stay on their own side without Hand bones, skinning never blends
  across the body midline, monster gait stride matches ground speed,
  and the Death clip owns the collapse without root burial.
- Renderer stays GL Compatibility on Windows and Android. A split
  Forward+ Windows build was audited and skipped for this release:
  one project export, shader compatibility and Android fallback could
  not be proven safely in the same batch, and every realism item here
  works inside Compatibility. Android Low keeps its render scale,
  particle scale and effect caps.

## [0.6.0] - 2026-12-22

### Added

- Four new heavy weapons, each with an original Blender model, sound,
  ammo economy, upgrade path, monster adaptation and body part role.
  Minigun needs spin up, then shreds arms and legs. Grenade Launcher
  lobs bouncing shells for area denial. Railgun charges a piercing
  violet line that hunts eye, jaw and core. Cryo Cannon stacks chill
  that slows the monster and makes its parts brittle for other weapons.
  The radial now holds eleven weapons with short labels, locked state
  and ammo readouts, and skipped weapons return in later reward picks.
- Monster leg and tail capsules. The hero slides around thighs, shins
  and feet, can pass between the legs, and only takes trample damage
  when a foot truly plants on him.
- A real monster Idle breathing clip, head tracking toward the hero or
  target, and hurt flinches on the body part that was hit.

### Fixed

- Feet no longer walk in place after stopping. Locomotion reads actual
  velocity after collision with idle hysteresis, lower and upper body
  clips crossfade through separate A/B slots, and aiming or shooting
  while still keeps legs in Idle with the action on the upper body.
- Feet no longer sink or float. Gait clips are rebuilt pose to pose
  with heel strike, foot flat, heel rise and toe off, and sole probes
  at heel, midfoot and toe plant the model on road, sidewalk, plaza,
  ramp and roof deck. The probe ignores car roofs and awnings above
  the actor, and the monster toe probe uses its measured height.
- Monster destruction is physical contact now. It walks to a stance,
  faces the target, winds up, and damage lands only when a forearm,
  shoulder, chest, head or tail segment reaches the surface at the
  impact frame. Short swings whiff with dust and zero damage. The old
  remote smash, splash from the root, thrown car teleport and free
  advance damage are gone. Buildings fracture at the contact point
  with glass, chunks, dust and fire, then lean, sink and collapse
  progressively. Cars crush under feet and hands, trees break when
  swept, roads crack at foot plants, lamps and signs fall when struck,
  and thrown cars must be grabbed by the hand first.
- Touch camera no longer steals drags that start on FIRE, AIM, JUMP,
  DASH or WEAPON buttons. Aimed precision weapons have zero spread.
  NPC phone, chat, wave and point clips blend over walking legs. The
  camera stops before building facades instead of entering them.

### Changed

- Hero, NPC and monster gait, strafe and monster lumber use golden
  pose tables with pelvis and chest counter rotation, arm swing lag,
  head stabilization and bounded secondary motion on spine, chest,
  head and claws. Skinning blend widened at main joints.
- Monster target choice scores travel distance to a reachable stance,
  keeps its target until it is destroyed or times out, and repositions
  instead of getting stuck. Attack lock prevents mid windup retargets.

### Notes

- Android versionCode is 7 and the persistent release signing key is
  unchanged, so this installs over 0.5.0. Old saves keep working: new
  weapons start locked and chill state defaults to zero.
- Verified by headless gameplay, combat, destruction, architecture,
  retention, audio and smoke suites, including contact whiff and hit,
  leg blocking, sole tolerance, heavy weapon fire and ammo, radial,
  old save restore, touch button claim, camera facade clamp and NPC
  upper blend checks, plus software rendering staging captures. This is
  not device proof: Poco, Infinix and Windows playtests still decide
  motion feel, contact feel, weapon balance, touch, frame rate and
  heat.

## [0.5.0] - 2026-12-22

### Fixed

- Found the root cause of the statue slide from Poco playtesting: every
  AnimationTree resolved its AnimationPlayer path from the model instead
  of from the tree, so locomotion clips never reached the skeleton.
  Hero, monster and NPC feet now move with Walk, Run and Panic clips,
  clip speed follows ground speed, and monster Attack, Throw, Climb and
  Enrage clips are selected by the pose code.
- Secondary motion no longer accumulates rotation frame after frame.
  Hair, backpack, scarf, ears, bag, cap brim, jaw, tail segments and
  toes use bounded damped springs, joint limits from the animated pose,
  velocity clamps and per frame rate limits, so the tail stays behind
  the body and the jaw hinges instead of orbiting the neck.
- Weapon radial is reparented to the HUD root with explicit centered
  offsets in landscape. HUD text is compacted, objective text has room
  to read, and weapon plus ammo stay inside the right safe area instead
  of clipping off the phone screen.
- Aim is now honest: a drawn crosshair is always visible in play, the
  sniper gets a scope while aiming, shots raycast from the camera
  center, projectiles converge from the muzzle to the crosshair target,
  hit markers confirm monster hits, and aim assist stays small.
- The hero no longer ghosts through the city. Buildings, cars, bus,
  wreck, trees, lamps, traffic lights, signs, stalls, benches,
  planters, dumpsters, barriers, crates, hydrants, bins, cones, fence,
  fountain and garden props have slide collision. Destroyed buildings,
  trees, cars and fountain lose their collider, and monster plus NPC
  soft collision keeps bodies solid without trapping the player.

### Changed

- Vehicles are rebuilt from locked side profiles instead of stacked
  boxes: sedan, taxi and van proportions, sloped hood, windshield, roof
  and rear glass, pillars, dark tinted glass, interior seats and
  steering silhouette, panel lines, handles, mirrors, grille, bumpers,
  lights, wheel arches and visible spinning spokes with separate front
  steering pivots. Duplicate overlay tires over kit tires are gone.
- Monster and city shading are calmer: larger hide scale cells, weaker
  grooves and normal maps, darker desaturated hide, less roughened
  sphere lobes, weighted normals on beveled parts, smoother tree
  canopies, less repetitive daytime glass, and attached sign boards.
- Road, sidewalk and plaza textures use lower frequency, lower contrast
  noise with anisotropic filtering, cutting the strong asphalt moire
  seen at grazing angles on Poco screenshots.
- Sky is deeper blue with a procedural cloud layer, sun disc and glow
  aligned with the directional light and shadows.
- Civic plaza is now a fountain park: tiered fountain with rim, water,
  falling arcs and spray particles, stone paths, lawns, flower beds,
  benches with legs and backs, flag poles, collision and a destructible
  fountain registry entry. The hero is larger and the camera is closer
  so the kid reads on a phone screen.

### Notes

- Android versionCode is 6 and the persistent release signing key is
  unchanged, so this installs over 0.4.1.
- Verified by headless gameplay, combat, destruction, architecture,
  retention, audio and smoke suites, including new AnimationTree path,
  foot movement, secondary bound, radial center, HUD safe area,
  crosshair ray, collision, vehicle pivot and cloud checks, plus
  software rendering staging captures. This is not device proof: Poco,
  Infinix and Windows playtests still decide motion feel, touch,
  collision feel, frame rate and heat.

## [0.4.1] - 2026-12-22

### Fixed

- Android native audio crash hotfix after a Poco X6 Pro on Android 16
  crashed inside Godot through the OpenSL ES AudioTrack callback.
  Looping music and ambience used `loop_end = frames`, which can make
  the Godot WAV mixer read one PCM frame past the buffer when the loop
  wraps. Loop points now end on the last valid frame.
- Procedural audio is now generated as 44100 Hz stereo PCM, matching
  the project mix rate instead of 22050 Hz mono. Music, SFX and
  Ambience buses come from a predefined bus layout instead of runtime
  bus creation.
- Players stop before a stream is replaced, active streams keep
  explicit references, pitch is clamped, and menu music starts after a
  short settle delay.
- Android defaults to Audio Safe Mode: 8 flat voices, 12 positional
  voices, 4 reserved priority voices, and a smaller prewarm set. The
  setting can be changed in Settings and applies after restart.

### Notes

- Android versionCode is 5 and the persistent release signing key is
  unchanged, so this installs over 0.4.0.
- This hotfix is verified by audio contract tests, headless smoke,
  local exports, CI and release checks. It still needs a real Poco X6
  Pro Android 16 playtest before the crash can be called proven fixed
  on that device.

## [0.4.0] - 2026-12-22

### Added

- A full 25 to 35 minute run in seven acts: First Contact, Market
  Row defense, citizen rescue, monster adaptation, a calm breather
  that turns into a hunt, Harbor End defense, and the Cracked Core
  climax. Objectives change, districts matter by name, city events
  interrupt the plan, and calm windows let you reload, rescue and
  choose a build before pressure returns.
- Reward choices after objectives. Unlock rocket, shotgun, bow or
  sniper, or take upgrades, ammo, repair crews, medkit, heat sink,
  core lens, swift boots or citizen guard. The build is the replay
  hook: finish, grade S to D, then run it again another way.
- Monster phases and adaptation. It enrages at low health, learns
  from one-weapon play and resists it for a while, throws real cars,
  climbs buildings into wall slams, bites, hunts the player when
  provoked, and deals damage on animation impact frames. Persistent
  eye, jaw, arm, leg and core damage changes how it fights.
- Six city districts with named protect buildings, shelters, rescue
  doors, cross streets, alleys, side roads, fire escape decks,
  pickups, an evacuation bus, blocked road, market fire, power
  outage and calm garden. City kit buildings are extracted per piece
  on the main avenue, with windows and colliders bound to the holder
  so destruction moves the whole facade.
- Smooth skinning with two to four bone influences, secondary bones,
  AnimationTree upper and lower body blending, hand attached weapons,
  new hero reload, equip, landing, turn and death clips, monster
  throw, climb and enrage clips, and five NPC variants with phone,
  chat, wave and point clips.
- Music stems for menu, calm, combat, kneel, enrage, climax, victory
  and defeat, layered traffic, wind, crowd, siren and alarm ambience,
  positional world sound, footsteps, building creaks, and priority
  voices so roars and explosions are not stolen.
- Checkpoint Continue with act, time and score on the menu, results
  grade with score breakdown and chosen rewards, performance overlay,
  and retention plus runtime smoke test suites.

### Changed

- Combat balance: laser heat caps sustained damage, every gun has
  finite reserve ammo and its own reload rhythm, bow and sniper and
  sword charge, shotgun reloads shell by shell, rockets home mildly,
  stagger and core windows scale, death costs time, score, ammo and
  an upgrade tier, and destruction pressure is tuned for a long run.
- NPCs route to named doors, shelters, alleys and the evacuation bus
  and only count rescued after reaching safety. Traffic turns at
  intersections, parks, and obeys a shared traffic light cycle.
- Saves are atomic with backup, SHA-256 checksum, schema migration
  and strict validation. Act, build, checkpoint, body parts, weapons
  and destruction state restore together.
- Android starts Low on first run, desktop Medium. Effects and
  projectile roots are pooled, HUD text is cached and throttled,
  audio prewarms in deferred chunks, exports exclude docs, Blender,
  tests and builds, and city pieces use visibility ranges.
- Android versionCode is 4. Release builds use the persistent signing
  key from GitHub secrets when present and verify with apksigner;
  otherwise they fall back to debug signing and say so. Releases
  include SHA256SUMS. Windows Authenticode signing is ready through
  certificate secrets; unsigned builds stay honestly unsigned.

### Notes

- If you installed an older debug signed Android build, the first
  release signed APK may require uninstalling the old build once.
  Future updates keep the same signing key.
- The Windows exe is one standalone file. If SmartScreen warns about
  an unrecognized app, verify the SHA-256 from the official release,
  then use More info and Run anyway. See docs/SIGNING.md.
- Balance and 30 minute pacing are structured and tested headless,
  but real clear time, phone frame rate and touch feel still need
  device playtesting.

## [0.3.1] - 2026-12-22

### Changed

- Architecture refactor with no gameplay or visual changes. The single
  gameplay entry file became cohesive modules: player, monster, NPCs,
  weapons, destruction, effects, city, traffic, HUD, menus, radial
  wheel, touch controls, save, settings, audio, and updates, wired by
  one composition root under a Main, World, GUI, and Systems scene
  tree. See `docs/ARCHITECTURE.md` for ownership and the dependency
  graph.
- Pure data and math now lives beside its domain: weapon data,
  monster combat rules, destruction calculator, movement rules, NPC
  navigation rules, radial math, settings rules, save format, and
  version compare.
- Tests split into gameplay, combat, destruction, and architecture
  suites. All 325 checks from 0.3.0 are preserved, with architecture
  checks added on top.

### Notes

- Behavior is preserved from 0.3.0. Save files, settings, Continue,
  and the update notifier keep working across the refactor.
- The Android APK is debug signed for playtesting. It is not a Play
  Store release build. Windows remains one standalone exe with the
  PCK embedded.

## [0.3.0] - 2026-12-22

### Fixed

- The hero, pedestrians and held weapons no longer face backward. The
  Blender models face +Z after glTF export, so the game now applies the
  matching child yaw correction. W, A, S, D, diagonals, strafe,
  backpedal, dash, jump, aim and shooting all agree with the body.
- The avenue is black asphalt with aggregate texture, patches, tar
  seams, white and yellow markings, crosswalks, curbs, drains and
  manholes. The plaza and sidewalks use gray concrete and stone.
- Lighting now comes from one clear sun direction with readable shade,
  controlled sky ambient, natural exposure and softer fog, instead of
  flat glare from every angle.

### Changed

- The giant monster was remodeled as a scarier original kaiju with
  rough scaled skin, back spikes, a tail, claws, a heavy jaw, sharp
  teeth and a fierce brow. It roars with layered sound, visible sound
  rings, dust, camera shake, pedestrian panic and car alarms.
- Hits now wound the exact monster zone they strike. Head and eye hits
  spray blood and leave wounds, jaw hits trigger a bite reaction, leg
  wounds make it limp, arm wounds make it guard, and the core cracks.
- Buildings are modern glass and steel towers with curtain walls,
  mullions, varied lit and dark windows, storefronts, doors, canopies,
  signage, roof equipment and shattering facade glass. The old random
  warm facade palette is gone.
- City trees use several species with tapered trunks, roots, branching
  limbs and layered leaf clusters that sway in the wind. They still
  topple as part of city destruction.
- Every weapon has heavier effects and layered sound. Bazooka and
  rocket launcher shots have backblast, motor flame, smoke trails,
  fireball impacts, shockwaves, debris, sparks, dust, scorch marks,
  sub boom, crackle and falling debris. Laser, sniper, shotgun, bow
  and sword effects were rebuilt to match their roles.
- Hitscan shots are blocked by buildings, and projectiles stop at real
  facade bounds.

### Notes

- The Android APK is debug signed for playtesting. It is not a Play
  Store release build.
- Windows remains one standalone exe. The larger size budget is spent
  on model, texture, effect and audio detail, while Android keeps
  quality scaling for shadows, particles and render scale.

## [0.2.0] - 2026-12-21

### Added

- Main menu on launch with Continue, New Game, Settings, How to Play and
  Credits, and Quit on PC, plus a loading screen with progress.
- Run saving and Continue: monster health and position, destruction,
  weapon and ammo, player position, people counts and timer restore
  from the autosave.
- Pause menu on Esc, the Android pause button, or the Android back
  button: Resume, New Game, Settings, Quit to Menu, and Quit Game on
  PC.
- Settings that persist: master, music and SFX volume, camera
  sensitivity, quality, and fullscreen on PC. A synthesized music loop
  plays under the menus and gameplay.
- Radial weapon wheel: hold Tab and point with the mouse on PC, hold
  the WEAPON button and drag on Android, release to equip. Keys 1 to 4
  are the only direct shortcuts. The HUD shows the current weapon, ammo
  and cooldown, and weapons reload with R.
- Update notifier: the main menu checks GitHub Releases once, shows a
  banner for a newer version with Update, Changelog and Later, verifies
  the SHA-256 checksum when available, and installs through a safe
  replace helper on Windows or the system install prompt on Android.
  Offline checks fail silently.

### Changed

- The city core objective is gone. The monster now walks the avenue
  attacking buildings, road segments, trees and cars, with cracks,
  tilting, collapse, rubble, fire and smoke. Weighted destruction is
  shown as a percent with a category breakdown, and 60 percent is
  defeat. Weapon splash also damages the city a little.
- Pedestrians behave like people: varied look, scale, speed, lane and
  route, stopping to check a phone, chatting in pairs, crossing at
  crosswalks, steering around lamps, trees, cars and each other, and
  recovering when stuck. Panic scatters everyone in different
  directions after individual reaction delays. Casualties, rescued and
  escaped people are counted.
- The hero faces the move direction, strafes and backpedals while
  aiming, faces the crosshair to attack, and every weapon follows aim
  including behind the starting camera.
- Windows releases are now one standalone `Starboy.exe` with the game
  data embedded, instead of a zip with two files. Releases ship Windows
  and Android only.
- Animation playback falls back gracefully when a model or clip is
  missing, including NPC variants and the new hero and monster clips.

### Notes

- The Android APK is debug signed for playtesting. It is not a Play
  Store release build.
- The update check needs internet; gameplay itself is fully offline.

## [0.1.0] - 2026-12-21

### Added

- First playable prototype built with Godot 4.8 and GDScript, running
  offline on Android and PC with the Compatibility renderer.
- Modern city avenue with building blocks, sidewalks, street lamps,
  trees, shop signs, a skyline, and the City Core plaza to defend.
- Traffic with 12 cars that brake and honk, plus 22 sidewalk NPCs who
  panic and run when the monster gets close.
- Original rigged Blender hero: spiky hair with teal tips, big round
  glasses, star hoodie, with Idle, Run, Jump, Dash, Aim, and Shoot
  animation clips.
- Original rigged giant monster that walks from the far end of the avenue
  to the City Core, with glowing weak points on its knees and shins.
- Leg damage builds stagger. A full stagger bar makes the monster kneel
  for 6 seconds with its chest core exposed for triple damage.
- City integrity system: the monster smashes the core if it reaches the
  plaza. Integrity at zero is defeat, monster health at zero is victory.
- Seven playable weapons with original Blender models: bazooka, laser
  blaster, rocket launcher, sniper rifle, shotgun, star bow, and iron
  sword.
- Hit stop, camera shake, damage numbers, pooled particle bursts, and
  synthesized sound effects for shots, explosions, roars, stomps, horns,
  and alarms.
- PC controls with keyboard, mouse, and gamepad, plus Android landscape
  touch controls with a virtual joystick and action buttons.
- GitHub Actions release builds for Android and Windows.

### Notes

- The Android APK is debug signed for playtesting. It is not a Play Store
  release build.
- Prototype limits: flat color materials, chunky rigid skinning, hitscan
  shots pass through buildings, and balance still needs device
  playtesting.

[Unreleased]: https://github.com/kimrinda/Starboy/compare/v0.11.0...HEAD
[0.11.0]: https://github.com/kimrinda/Starboy/releases/tag/v0.11.0
[0.10.0]: https://github.com/kimrinda/Starboy/releases/tag/v0.10.0
[0.9.0]: https://github.com/kimrinda/Starboy/releases/tag/v0.9.0
[0.8.0]: https://github.com/kimrinda/Starboy/releases/tag/v0.8.0
[0.7.0]: https://github.com/kimrinda/Starboy/releases/tag/v0.7.0
[0.6.0]: https://github.com/kimrinda/Starboy/releases/tag/v0.6.0
[0.5.0]: https://github.com/kimrinda/Starboy/releases/tag/v0.5.0
[0.4.1]: https://github.com/kimrinda/Starboy/releases/tag/v0.4.1
[0.4.0]: https://github.com/kimrinda/Starboy/releases/tag/v0.4.0
[0.3.1]: https://github.com/kimrinda/Starboy/releases/tag/v0.3.1
[0.3.0]: https://github.com/kimrinda/Starboy/releases/tag/v0.3.0
[0.2.0]: https://github.com/kimrinda/Starboy/releases/tag/v0.2.0
[0.1.0]: https://github.com/kimrinda/Starboy/releases/tag/v0.1.0
