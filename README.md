# Starboy

A kid hero with spiky hair and big glasses defends a modern city avenue
from a giant monster that smashes buildings, road, trees and cars as it
walks. Shoot its glowing knees until it kneels, then blast the exposed
core. If weighted city destruction reaches 60 percent, the city is lost.

Starboy is a 3D city defense game built with Godot 4.8 and GDScript. It
runs offline on Android and Windows, with original Blender models and
synthesized sound effects and music. No account and no ads. The main menu
checks GitHub once for a newer release; everything else works offline.

![Starboy poster](docs/images/poster.png)

![Starboy 0.3.0 staging screenshot](docs/images/prototype-staging.png)

Staging screenshot from a scripted camera with software rendering. It is
not a capture from a phone or a gaming PC.

## Download

Grab the latest build from the
[Releases page](https://github.com/kimrinda/Starboy/releases):

- `Starboy-vX.Y.Z-windows.exe` for Windows. One standalone file with the
  game data embedded. Just run it, no unzip and no extra data file.
- `Starboy-vX.Y.Z-android.apk` for Android phones and tablets.

The Android build is a debug signed prototype APK for playtesting. It is
not a Play Store release build, so Android may ask you to allow installs
from your browser or file manager.

Release notes for every version come from [CHANGELOG.md](CHANGELOG.md).

## Updates

When a newer release exists, the main menu shows a banner with three
choices: Update, Changelog, or Later. Update downloads the build for your
platform, verifies its SHA-256 checksum when GitHub provides one, and
saves it to your Downloads folder. On Windows, Install and Restart swaps
the new single exe in for the old one and relaunches; you can also close
the game and replace the file yourself. On Android, the downloaded APK
opens for the normal system install confirmation. If you are offline,
the check fails silently and the game plays as usual.

## How to play

The monster walks the avenue and attacks the city itself: towers crack,
tilt and collapse into rubble and fire, road segments split, trees
topple, cars crumple, burn and get thrown, and bystanders can be hurt.
The HUD tracks total destruction percent plus a breakdown for buildings,
roads, trees, cars and people. Your own splash damage counts too, so
bazooka shots into a storefront are a bad idea.

- Knee and shin hits deal bonus damage and build stagger.
- Enough leg damage makes the monster kneel for 6 seconds.
- While it kneels, the chest core is exposed and takes triple damage.
- Destruction at 60 percent is defeat. Monster health at zero is
  victory.
- People stroll, check their phones, chat, cross at crosswalks, then
  scatter in different directions when the monster gets close. People
  who reach an avenue end escape; people who slip into alleys are
  rescued.

Seven weapons are ready from the start: bazooka, laser blaster, rocket
launcher, sniper rifle, shotgun, star bow, and iron sword. Each has a
magazine and a reload, shown next to the weapon name.

The game saves your run automatically: monster health and position,
destruction, weapon and ammo, player position, people counts and timer.
Continue on the main menu picks up where you left off.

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

Settings cover master, music and SFX volume, camera sensitivity,
quality, and fullscreen on PC. They persist between launches.

## Build from source

You need Godot 4.8 stable and its export templates. Open the project and
press Play, or use a terminal:

```sh
godot --path .
for suite in gameplay combat destruction architecture; do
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

Tagged releases are built by GitHub Actions. Pushing a tag like `v0.3.1`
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
- `world/` - city building, roads, environment, and traffic
- `ui/` - HUD, menus, radial weapon wheel, and touch controls
- `systems/` - save, settings, audio, and the update notifier
- `factories/` - shared mesh building and actor model building
- `assets/models/` - original rigged Blender models: hero, monster, NPC
  variants, weapons, and city kit. See [docs/ASSETS.md](docs/ASSETS.md)
- `blender/` - Blender source files and the asset build script
- `tests/` - headless suites for gameplay, combat, destruction, and
  architecture
- `docs/ARCHITECTURE.md` - module ownership, dependency graph, and
  the coupling that remains

If a model file or animation clip is missing, the game falls back to
shaped procedural meshes and simpler clips, so the project always runs.

## Performance notes

- Compatibility renderer on desktop and mobile, so it stays light on
  phones
- MultiMesh batches for windows, lane dashes, crosswalks, lamps, and
  traffic cones. Buildings, road segments and trees are individual
  holders so they can be damaged and destroyed
- Hard caps: 12 cars, 22 NPCs, 40 projectiles, 56 effects, 10 particle
  bursts, 14 audio players
- One directional shadow. Point lights never cast shadows. The quality
  setting trades shadows, anti-aliasing and render scale for speed
- Analytic ray versus sphere weak point tests instead of physics queries
  for shooting

## Prototype status

Version 0.3.1 is a behavior preserving architecture refactor of
0.3.0: the single gameplay file became cohesive modules for player,
monster, NPCs, weapons, destruction, city, traffic, UI, and systems,
wired by one composition root. Saves, settings, and updates from
0.3.0 keep working. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

Version 0.3.0 answers the first Windows playtest: the hero no longer
runs backward, the avenue is black asphalt, buildings are reflective
glass towers with storefronts, trees have branches and layered leaves,
weapon fire and explosions are much heavier, and the monster is a
scarier spiked kaiju with zone wounds, blood spray and a roar that
shakes the street. Lighting follows one sun direction with readable
shade instead of flat glare.

Known limits: balance, phone frame rate, touch feel and final sound
still need real device playtesting. The monster is stylized rather
than photoreal, and wound marks follow the monster root instead of
deforming with the skin.

All characters, models, and sounds are original. Starboy is not
affiliated with any existing animated series or film.
