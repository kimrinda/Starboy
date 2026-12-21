# Changelog

All notable changes to Starboy are documented in this file.

The format follows Keep a Changelog, and the project uses semantic
versioning. Release notes on GitHub are taken from the section that
matches the release tag.

## [Unreleased]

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
- GitHub Actions release builds for Android, Windows, and Linux.

### Notes

- The Android APK is debug signed for playtesting. It is not a Play Store
  release build.
- Prototype limits: flat color materials, chunky rigid skinning, hitscan
  shots pass through buildings, and balance still needs device
  playtesting.

[Unreleased]: https://github.com/kimrinda/Starboy/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/kimrinda/Starboy/releases/tag/v0.1.0
