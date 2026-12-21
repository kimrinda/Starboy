# Changelog

All notable changes to Starboy are documented in this file.

The format follows Keep a Changelog, and the project uses semantic
versioning. Release notes on GitHub are taken from the section that
matches the release tag.

## [Unreleased]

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

[Unreleased]: https://github.com/kimrinda/Starboy/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/kimrinda/Starboy/releases/tag/v0.2.0
[0.1.0]: https://github.com/kimrinda/Starboy/releases/tag/v0.1.0
