# Starboy

A kid hero with spiky hair and big glasses defends a modern city avenue
from a giant monster that smashes buildings, road, trees and cars as it
walks. Break the fissure crystal in its chest, stagger it until it
kneels, then blast the exposed crystal. If weighted city destruction
reaches 60 percent, the city is lost.

Version 0.12.0 hardens performance for phones without thinning the
avenue that 0.11.0 built: wet asphalt, muted storefront signs, lit shop windows, street lamps,
fleeing citizens, adult traffic and the Cethiel kaiju in silhouette.
It is a 3D city defense game built with Godot 4.8 and GDScript. It runs
offline on Android and Windows, with original models, reprocessed clean
CC0 assets, and sound that mixes original synthesis with 106 CC0
recordings. No account and no ads. The main menu checks GitHub once for
a newer release; everything else works offline.

![Starboy Edenfall poster](docs/images/poster.png)

![Starboy Edenfall avenue staging screenshot](docs/images/starboy-0.11.0-edenfall.png)

Scripted staging camera with software rendering at Medium quality. It
shows the shipped Edenfall avenue, signs, traffic, citizens and kaiju, but
it is not a capture from a phone or a gaming PC and proves no frame
rate on any device.

## Download

Grab the latest build from the
[Releases page](https://github.com/kimrinda/Starboy/releases):

- `Starboy-vX.Y.Z-windows.exe` for Windows. One standalone file with the
  game data embedded. Just run it, no unzip and no extra data file.
- `Starboy-vX.Y.Z-android.apk` for Android phones and tablets.

The Android build is signed with the project release key when the
release workflow has its signing secrets, and falls back to a debug
signed prototype APK otherwise; the release notes say which. It is not
a Play Store build, so Android may ask you to allow installs from your
browser or file manager. If you installed an older debug signed build,
the first release signed APK may require uninstalling the old build
once. Future updates keep the same key.

On Windows, download only from the official Releases page above and
check the file against the `SHA256SUMS` asset in the same release. An
unsigned build can trigger SmartScreen ("Windows protected your PC")
because the file has no established publisher reputation yet. That
warning is about reputation, not a virus verdict. After verifying the
checksum, choose **More info**, then **Run anyway**.

Release notes for every version come from [CHANGELOG.md](CHANGELOG.md).

## Updates

When a newer release exists, the main menu shows a banner with three
choices: Update, Changelog, or Later. Update downloads the build for your
platform, verifies its SHA-256 checksum when GitHub provides one, and
saves it to your Downloads folder when the platform allows it and
verifies it against the release checksum. On Windows, Install and
Restart backs up the current exe as `Starboy.exe.bak`, swaps in the new
one, relaunches, and rolls back with a visible message if the swap
fails. On Android, the game tries to open the installer and otherwise
shows the exact APK path for a manual install from your files app,
because a plain Godot export cannot hand Android a content URI without
a custom template. If you are offline, the check fails silently and
the game plays as usual.

## How to play

The monster walks the avenue and attacks the city itself: towers crack,
tilt and collapse into rubble and fire, road segments split, trees
topple, cars crumple, burn and get thrown, and bystanders can be hurt.
The HUD tracks total destruction percent plus a breakdown for buildings,
roads, trees, cars and people. Your own splash damage counts too, so
bazooka shots into a storefront are a bad idea.

- Leg, jaw, eye and fissure crystal hits deal bonus damage and build
  stagger.
- Enough stagger makes the monster kneel and exposes the crystal.
  Later staggers cost more and the window shrinks.
- Eye, jaw, arm, leg and core damage persists and changes the fight.
- Destruction at 60 percent is defeat. Monster health at zero is
  victory.
- People stroll, check their phones, chat, cross at crosswalks, then
  scatter in different directions when the monster gets close. People
  who reach an avenue end escape; people who slip into alleys are
  rescued.

You start with bazooka, laser blaster and iron sword. Eight more heavy
weapons unlock through reward choices: rocket launcher, shotgun, star
bow, sniper rifle, minigun, grenade launcher, railgun and cryo cannon.
Every gun has finite reserve ammo and its own reload rhythm. The laser
overheats, the bow, sniper, sword and railgun charge, the shotgun
reloads shell by shell, rockets home mildly toward weak points, the
minigun needs spin up, grenades bounce once before they burst, and
cryo stacks chill that slows the monster and makes its parts brittle.

A full run is a 25 to 35 minute, seven act arc: First Contact, Market
Row, Get Them Out, It Is Learning, Breath, Then Teeth, Hold The Avenue
in Harbor End, and the Cracked Crystal climax. Light moves from late
afternoon after rain toward readable dusk teal across the acts.
Objectives, districts and city events keep changing. After objectives
you pick 1 of 3 rewards: a weapon unlock, upgrade, ammo, repair,
survival or build modifier. Calm windows are for reloading, rescuing
and choosing. The HUD shows act, objective, district integrity, people
safe, score and grade pace. Tutorial prompts teach one thing at a time.

The game saves checkpoints automatically with monster health and
position, destruction, weapon and ammo, player position, people
counts, phase, objective, build and score. Continue on the main menu
shows the checkpoint phase, time and score. Saves are written
atomically with a backup and checksum, so a corrupt save restores
instead of eating the run. The results screen grades the run S to D
with a score breakdown and your build.

## Controls

PC:

- WASD or arrow keys: move. The hero faces the move direction, and
  strafes or backpedals while aiming
- Mouse: third person camera. Click the game window to capture the
  mouse
- Space: jump
- Shift: dash
- Right mouse button: aim at the crosshair
- Left mouse button: fire. Every shot faces the crosshair first
- Keys 1 to 4: quick weapons. Hold Tab for the radial weapon wheel,
  point with the mouse, release to equip the rest
- R: reload
- Esc: pause menu with resume, new game, settings and quit
- T: toggle touch controls
- Gamepad: left stick moves, right stick looks, triggers aim and fire,
  A jumps, X dashes

Android, landscape:

- Left virtual joystick: move
- Drag the right side of the screen: camera
- Buttons: FIRE, JUMP, DASH, AIM
- Hold WEAPON: radial weapon wheel. Drag to a weapon, release to equip
- Pause button top right, or the Android back button

Settings cover master, music, SFX and ambience volume, an Ambient
Only / Music Off toggle, camera sensitivity, quality, a performance
overlay, and fullscreen on PC.
They persist between launches. Android starts on Low quality on first
run; raise it if your phone stays smooth.

## Build from source

You need Godot 4.8 stable and its export templates. Open the project and
press Play, or use a terminal:

```sh
godot --path .
for suite in gameplay combat destruction architecture retention audio smoke; do
  godot --headless --path . --script "tests/test_${suite}.gd"
done
```

Export with the presets in `export_presets.cfg`:

```sh
godot --headless --path . --export-release "Windows Desktop" builds/starboy-windows/Starboy.exe
godot --headless --path . --export-debug "Android" builds/starboy-android/Starboy.apk
```

The Windows preset embeds the PCK, so the export is a single standalone
`Starboy.exe`. Android export also needs JDK 17, the Android SDK, and a
debug keystore configured in the Godot editor settings. The Android
preset targets arm64, immersive landscape, package name
`com.starboy.citydefense`, with internet permission only for the update
check and install permission only for update installs.

Tagged releases are built by GitHub Actions. Pushing a tag like `v0.11.0`
builds the Android APK and the single Windows exe, then publishes them
on the Releases page with notes from the matching CHANGELOG section.
Linux is not part of releases.

## Project layout

- `project.godot` - version, Compatibility renderer, landscape window,
  shadow budget
- `scenes/main/` - Main entry point. The composition root wires the
  World, GUI, and Systems modules together and holds no gameplay state
- `scenes/world/city/` - the city scene
- `core/` - game state, flow manager, event bus, and pure state rules
- `gameplay/` - player, monster, NPCs, weapons, destruction, and
  effects, each split by responsibility with pure data and math
  modules that tests load without scene nodes
- `world/` - city building, roads, environment, traffic, and the
  seeded Edenfall storefront fabric in `world/city/edenfall_block.gd`
- `tools/build_signage_atlas.py` - original build time generator for the
  2048 by 1024 signage atlas in `assets/textures/`
- `ui/` - HUD, menus, radial weapon wheel, and touch controls
- `systems/` - save, settings, audio, and the update notifier
- `factories/` - shared mesh building and actor model building
- `assets/models/` - rigged models: original hero and NPCs, CC0
  Cethiel kaiju, clean CC0 fleet and filler, monster, NPC
  variants, weapons, and city kit. See [docs/ASSETS.md](docs/ASSETS.md)
- `blender/` - Blender sources and the `starboy_assets` Python package,
  split by cohesion into core, materials, geometry, rigging, animation,
  export, validation, asset domains, pipeline and CLI
- `tests/` - headless suites for gameplay, combat, destruction,
  architecture, retention, audio and smoke
- `docs/ARCHITECTURE.md` - module ownership, dependency graph, and
  the coupling that remains

If a model file or animation clip is missing, the game falls back to
shaped procedural meshes and simpler clips, so the project always runs.

## Performance notes

- Compatibility renderer on desktop and mobile. Android starts on Low
  and desktop on Medium on first run; the player can raise quality.
  Android and desktop use different honest profiles. Render width is
  the contract (Android Low, Medium, High target 1440, 1600, 1920
  wide) with a three level governor that steps down under sustained
  slow frames and rises again only with frame and CPU headroom. High
  keeps MSAA 2x, glow, wet tier 2 and 115 m shadows on Android. The
  engineering target is 60 FPS on High on a Poco X6 Pro; that is a
  gate for device playtest, not a measured claim
- Wet road reflection is fake streak tiers, not a second scene render:
  lamp smears on every tier, storefront color streaks on Medium, a
  wider faint avenue layer on High. Low keeps wet specular and puddles
- Static geometry merges inside destruction ownership boundaries, by
  holder and by avenue chunk, with canonical materials, building far
  LOD and shadow proxies. Buildings, trees and Edenfall storefronts
  keep colliders and destruction registry entries so they can be
  damaged and destroyed. Spawn inventory proxy on High is 450 main
  and 102 shadow surfaces, down from 1207 and 1429
- Hard caps: 12 cars, 22 NPCs, 40 projectiles, pooled effect visuals,
  10 particle bursts, 14 2D audio voices and 24 positional voices with
  reserved priority slots for roars and explosions
- One directional shadow. Point lights never cast shadows. The quality
  setting trades shadows, anti-aliasing, render scale, visibility range,
  mesh LOD bias, NPC LOD distance, reflection probes and wet streak
  tiers for speed. Raising quality restores authored visibility ranges.
  HUD text is throttled and cached, and audio prewarms in deferred
  chunks under Android Audio Safe Mode voice caps
- Exports exclude docs, Blender sources, tests and build folders. See
  [docs/PERFORMANCE.md](docs/PERFORMANCE.md)
- Analytic ray versus sphere weak point tests instead of physics queries
  for shooting

## Status

Version 0.12.0 is the performance hardening release on top of the
Edenfall avenue. One palette and finish
language now leads the city: muted architecture with zero emissive,
controlled glow only on signs, lit windows, lamps, the weak point
crystal and weapons. A seeded storefront fabric gives every hero slot a
readable shop sign, lit or dark shop glass, awning and blade sign from
one original signage atlas, each with a collider and destruction entry.
Dusk after rain lighting, fake wet reflection tiers, aspect compensated
camera FOV, adaptive render scale and original synth rain spray and
monster breath layers under the CC0 recordings complete the block. The
Cethiel sole calibration was fixed at the probe, so the smoke sole
check passes with margin instead of depending on animation phase.

The kaiju is the CC0 Cethiel Dragon, recolored toward slate, olive and
charcoal, with Idle, Walk, Attack and Death preserved and original
Roar, Hurt, Stagger, Kneel and TailSweep clips on the same rig. Contact
destruction uses jaw, claw and tail segments with stance, whiff and
blacklist rules. The fleet is reprocessed clean CC0 at adult
proportions with exactly four wheel nodes per vehicle. The hero, NPC
crowd, hero avenue buildings, bus and six heavy weapons are original.
Every external asset and recording is credited in
[docs/ASSET_LICENSES.md](docs/ASSET_LICENSES.md) and
[docs/AUDIO_LICENSES.md](docs/AUDIO_LICENSES.md). Only clean CC0 enters
the public repo.

Known limits: the monster and vehicles are stylized rather than
photoreal, some building window panels still read warm, and rooftop
routes are fire escape decks rather than full roof traversal. Real
frame rate, heat, touch feel, motion feel, destruction feel, weapon
feel and music fatigue still need playtesting on a Poco X6 Pro, an
Infinix ZERO X NEO and Windows 11. No device frame rate is claimed
from staging captures.

Starboy is not affiliated with any existing animated series or film.
