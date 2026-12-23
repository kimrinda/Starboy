# Starboy architecture

Version 0.11.0 keeps the Edenfall avenue layer: EnvironmentData owns the palette bible and dusk stops, RealismFactory owns finish, signage and wet streak materials, EdenfallBlock owns seeded storefront fabric and fake reflection tiers, and SettingsRules owns width cap, adaptive scale and aspect FOV. Version 0.10.0 kept the runtime module boundaries and replaces the
asset pipeline shape. The Python builder is now the
blender/starboy_assets package, split by cohesion: core config and
context, materials, geometry, rigging, animation, export, validation,
asset domains, thin pipeline and CLI. Clean CC0 reprocessing is pure
Python in domains/external_clean.py. The Cethiel kaiju domain builds
from clean source in blender/source/clean and authors the missing
clips on the existing rig. Runtime contracts stay explicit: monster
forward +Z with child yaw 0, hero, NPC and weapon child yaw PI,
exactly four wheel nodes per vehicle, grip and muzzle markers, and
destruction registry entries for visible playable props. Version
0.9.0 keeps the same module boundaries and adds a shared
realism factory in factories/realism_factory.gd: PBR ground materials,
sky and foliage shaders, flipbook and stain textures, weak point
fissure material and particle materials, all cached and generated or
loaded from original city kit maps. EnvironmentGenerator owns sky,
fog, act time of day, reflection probes and market fire billboards.
DestructionManager visual curves are pure and tested, with ruined
shells built by BuildingFactory. Camera framing and trauma shake are
pure MovementRules math. Audio DSP lives only in the predefined bus
layout; AudioManager routes world sounds by distance and occlusion
and never mutates the bus graph at runtime. Version 0.6.0 keeps the
same module boundaries and adds contact as a
first class rule. Pure contact geometry lives in
gameplay/monster/monster_contact_rules.gd: capsule push, segment to
box contact, entry bounds, stance points and facing gates, all tested
headless. MonsterController exposes real bone segments, MonsterAI
walks to a stance and locks one attack at a time, and
MonsterDestruction executes damage only when a segment reaches the
target surface at the impact frame. Locomotion rules read actual post
collision velocity, AnimationTree lower and upper bodies crossfade
through A/B slots built in factories/actor_factory.gd, and sole probe
foot planting stays in factories/actor_rig_runtime.gd. Eleven weapons
are data in gameplay/weapons/weapon_data.gd, appended after the old
seven so old saves keep their indexes. Version 0.4.0 keeps the 0.3.1 modular structure and adds the long
run on top of it. The act director lives in core/game_state.gd as a
pure state machine fed snapshots by MonsterAI, reward data lives in
core/game_state_rules.gd, HUD timeline and grade helpers live in
systems/progression/run_director.gd, and city zones, pickups and
rescue exits are data in world/city/environment_data.gd. GameManager
only integrates pickups, music state and results. No module became a
new god object and no line count target was used.

Version 0.3.1 was a behavior preserving refactor of 0.3.0.
The goal was cohesion and ownership, not a line count. File sizes below
are observations from the 0.3.1 tree, not targets. A longer file with
one coherent responsibility is fine. A short file with mixed
responsibilities is not.

## Why the old shape hurt

In 0.3.0, `scripts/main.gd` held 3623 lines, 135 member variables, and
123 functions. It owned run state, settings, environment, player,
camera, weapons, monster, destruction, traffic, NPCs, projectiles,
effects, the audio pool, HUD, touch controls, menus, save, and the
update notifier. Every improvisation touched the same file and the
same shared variables, so a change in one system could break another
without any boundary to catch it.

The supporting files had the same problem at smaller scale.
`game_rules.gd` mixed weapon data, monster rules, destruction math,
movement, NPC steering, radial math, pause states, settings, save
format, orientation contracts, city palette, weapon feel, wounds,
roar, lighting, quality profiles, hitscan blocking, and version
comparison. `actors.gd` mixed player, weapon, monster, car, and NPC
building. `city_builder.gd` mixed ground, buildings, skyline, trees,
street props, and plaza.

## Principles used

These follow the Godot documentation on classes, scenes versus
scripts, scene organization, and project organization:

- Scenes and scripts are classes. Single responsibility and
  encapsulation apply to both.
- A scene should have no dependencies where possible. When it needs
  something external, the ancestor injects it.
- Siblings do not reach sideways through the tree. The Main ancestor
  collects module nodes and passes one dependency dictionary to each
  module `setup` method. Dependencies are explicit and named.
- The game has one Main entry point with World, GUI, and Systems
  children.
- No autoloads. Nothing here needs to be global and isolated, so every
  system is a regular node in the scene tree.
- Pure data and math modules extend RefCounted, hold no scene nodes,
  and are tested headless without instantiating the game.
- Folders and files use snake_case. Node names use PascalCase.
- The event bus carries only five cross cutting facts: run started,
  run ended, destruction changed, monster damaged, and weapon
  equipped. Direct injected references handle everything else, so the
  bus does not become event soup.

## Scene tree

```text
Main (Node3D, scenes/main/main.gd)
  World (Node3D)
    City (scenes/world/city/city.tscn, CityBuilder)
    EnvironmentGenerator, PlayerController, PlayerMovement,
    PlayerCombat, PlayerState, MonsterController, MonsterAI,
    MonsterCombat, MonsterDestruction, NpcController, NpcAI,
    NpcNavigation, WeaponManager, ProjectileSystem,
    DestructionManager, DestructionRegistry, TrafficManager,
    EffectManager
  GUI (Node)
    HudController (CanvasLayer), MenuController (CanvasLayer),
    RadialWheel (Control), TouchController (Control)
  Systems (Node)
    GameState, EventBus, GameManager, SaveManager,
    SettingsManager, AudioManager, UpdateManager
```

`scenes/main/main.gd` is the composition root only. It builds the
dependency dictionary, calls `setup` on each module, runs the same
world build order as 0.3.0, handles the staging capture arguments,
then shows the menu and starts the update check. It holds no gameplay
state of its own.

## Ownership

- `core/game_state.gd` owns run state, elapsed time, autosave timer,
  menu orbit, game over flags, quality caps, and the shared RNG.
- `core/game_manager.gd` is the ancestor mediator for flow: menu,
  start run, loading steps, reset, pause, settings open and close,
  back handling, input dispatch, per frame orchestration, and end
  game. It coordinates siblings; it does not own their state.
- `gameplay/player/` splits state, building and hurt, movement and
  camera, and combat. Movement rules are pure and tested.
- `gameplay/monster/` splits state and posing, AI target choice and
  walking, combat zones and wounds, and city smashing.
- `gameplay/npc/` splits the NPC list and animation, decisions and
  panic, steering, and model building.
- `gameplay/weapons/` splits weapon data, held weapon visuals, ammo
  and equip state, and projectiles.
- `gameplay/destruction/` splits the registry of destructible
  entries, damage application and visuals, and pure weighting math.
- `gameplay/effects/` owns pooled effects, damage numbers, shake,
  and hit stop.
- `world/city/` splits city orchestration, buildings, roads and
  plaza, environment and street dressing, and palette data.
- `world/traffic/` owns car state and movement, with car visuals in
  the vehicle controller.
- `ui/` splits HUD, menus, the radial wheel with its math, and touch
  controls.
- `systems/` splits save, settings, audio, and updates. Each has a
  pure rules or format module beside the node that does IO.
- `factories/` holds shared mesh building and actor model building.

## Dependency graph

Injected sibling dependencies per module. Pure RefCounted modules
receive nothing and are reached through their class names.

- `core/game_manager.gd` receives: audio, destruction, effects, environment, hud, menus, monster, monster_ai, monster_combat, movement, npc, npc_ai, player_state, projectiles, radial, registry, save, settings, state, touch, traffic, weapons
- `gameplay/destruction/destruction_manager.gd` receives: audio, effects, hud, manager, npc, npc_ai, player_combat, registry, state
- `gameplay/effects/effect_manager.gd` receives: audio, player_state, state
- `gameplay/monster/monster_ai.gd` receives: audio, destruction, hud, monster, monster_combat, monster_destruction, player, player_state, registry, state
- `gameplay/monster/monster_combat.gd` receives: audio, effects, hud, manager, monster, npc, npc_ai, player_combat, player_state, registry, state, traffic
- `gameplay/monster/monster_controller.gd` receives: state
- `gameplay/monster/monster_destruction.gd` receives: audio, destruction, effects, monster, player, player_state, registry
- `gameplay/npc/npc_ai.gd` receives: audio, registry, state
- `gameplay/npc/npc_controller.gd` receives: hud, monster, npc_ai, npc_navigation, registry, state
- `gameplay/npc/npc_navigation.gd` receives: monster, npc, player_state, registry, state, traffic
- `gameplay/player/player_combat.gd` receives: audio, effects, monster_combat, player_state, projectiles, state, weapons
- `gameplay/player/player_controller.gd` receives: audio, effects, hud, player_state, state
- `gameplay/player/player_movement.gd` receives: audio, effects, player_state, state, touch, weapons
- `gameplay/weapons/projectile.gd` receives: audio, destruction, effects, monster, monster_combat, player_combat, player_state, registry, state
- `gameplay/weapons/weapon_manager.gd` receives: audio, hud, player_combat, player_state, radial, touch
- `systems/audio/audio_manager.gd` receives: state
- `systems/save/save_manager.gd` receives: destruction, manager, monster, npc, npc_ai, player_state, registry, state, traffic, weapons
- `systems/settings/settings_manager.gd` receives: environment, state
- `systems/updates/update_manager.gd` receives: hud, menus, save, state
- `ui/hud/hud_controller.gd` receives: destruction, monster, npc, player_state, registry, state, touch, weapons, radial
- `ui/menus/menu_controller.gd` receives: audio, hud, manager, save, settings, state, updates
- `ui/radial_wheel/radial_wheel.gd` receives: weapons
- `ui/touch_controls/touch_controller.gd` receives: manager, player_state, radial, settings, state
- `world/city/environment_generator.gd` receives: monster, player_state, registry
- `world/traffic/traffic_manager.gd` receives: audio, effects, monster, npc, player_state, registry, state

## Remaining coupling, honestly

- GameManager still mediates many siblings because flow, input, and
  frame orchestration genuinely cross domains. It is a coordinator,
  not a state owner, but it is the widest node in the graph.
- SaveManager reads state from many modules to serialize a run. That
  is inherent to a single save file, and the format itself is pure
  and tested in `systems/save/save_format.gd`.
- MonsterCombat and DestructionManager still call into each other
  through injected references, because monster smashing, splash
  damage, and city damage are one physical event with two owners.
- Actors, cars, NPCs, destructibles, projectiles, and effects are
  still Dictionaries. Typed classes or Resources would improve
  refactor safety, but converting them in the same batch as the
  module split would have risked behavior changes. That is the next
  structural step, not a hidden one.
- Injected references are typed as Node, so property access is
  dynamic. The smoke test and architecture suite guard the wiring,
  but the compiler cannot check every cross module call yet.

## Compatibility

- Save files from 0.3.0 and 0.3.1 load in 0.4.0 through schema
  migration. The retention suite checks act and checkpoint round
  trips, checksum corruption and legacy migration.
- Settings keep the same file and keys.
- The update notifier keeps the same GitHub Releases check, download,
  checksum, and install flow, and stays silent offline.
- Script UIDs for moved files were carried with them where the file
  kept its identity: mesh factory, synth audio, and the radial wheel.

## Tests

Six headless suites share `tests/test_harness.gd` or boot the real
scene for smoke. Each pure suite states
its expected check count, so a dropped test function fails loudly.

- `tests/test_gameplay.gd`: NPC steering, aim and facing, pause,
  radial and shortcuts, save round trip, settings.
- `tests/test_combat.gd`: weapon data, damage zones, stagger,
  splash, weapon feel profiles, wounds and roar.
- `tests/test_destruction.gd`: destruction weighting, city palette
  and trees, hitscan blocking.
- `tests/test_architecture.gd`: version compare, orientation
  contract, lighting and quality, scene tree shape, module presence,
  old god object removal, and 0.3.0 save compatibility.

The 325 checks from 0.3.0 are preserved across the suites, and the
architecture suite adds its own checks on top.

## File sizes at 0.3.1

Observation only, not a target or a cap.

| File | Lines |
| --- | ---: |
| `core/event_bus.gd` | 10 |
| `core/game_manager.gd` | 367 |
| `core/game_state.gd` | 17 |
| `core/game_state_rules.gd` | 34 |
| `factories/actor_factory.gd` | 282 |
| `factories/mesh_factory.gd` | 298 |
| `gameplay/destruction/destruction_calculator.gd` | 125 |
| `gameplay/destruction/destruction_manager.gd` | 172 |
| `gameplay/destruction/destruction_registry.gd` | 8 |
| `gameplay/effects/effect_manager.gd` | 341 |
| `gameplay/monster/monster_ai.gd` | 149 |
| `gameplay/monster/monster_combat.gd` | 255 |
| `gameplay/monster/monster_combat_rules.gd` | 100 |
| `gameplay/monster/monster_controller.gd` | 106 |
| `gameplay/monster/monster_destruction.gd` | 82 |
| `gameplay/npc/npc_ai.gd` | 88 |
| `gameplay/npc/npc_controller.gd` | 243 |
| `gameplay/npc/npc_factory.gd` | 95 |
| `gameplay/npc/npc_navigation.gd` | 71 |
| `gameplay/npc/npc_navigation_rules.gd` | 52 |
| `gameplay/player/movement_rules.gd` | 108 |
| `gameplay/player/player_combat.gd` | 177 |
| `gameplay/player/player_controller.gd` | 60 |
| `gameplay/player/player_movement.gd` | 173 |
| `gameplay/player/player_state.gd` | 20 |
| `gameplay/weapons/projectile.gd` | 207 |
| `gameplay/weapons/weapon_base.gd` | 92 |
| `gameplay/weapons/weapon_data.gd` | 112 |
| `gameplay/weapons/weapon_manager.gd` | 80 |
| `scenes/main/main.gd` | 145 |
| `systems/audio/audio_manager.gd` | 46 |
| `systems/audio/synth_audio.gd` | 228 |
| `systems/save/save_format.gd` | 59 |
| `systems/save/save_manager.gd` | 141 |
| `systems/settings/settings_manager.gd` | 62 |
| `systems/settings/settings_rules.gd` | 47 |
| `systems/updates/update_manager.gd` | 209 |
| `systems/updates/update_version.gd` | 29 |
| `tests/test_architecture.gd` | 126 |
| `tests/test_combat.gd` | 117 |
| `tests/test_destruction.gd` | 94 |
| `tests/test_gameplay.gd` | 171 |
| `tests/test_harness.gd` | 31 |
| `ui/hud/hud_controller.gd` | 215 |
| `ui/menus/menu_controller.gd` | 248 |
| `ui/radial_wheel/radial_math.gd` | 20 |
| `ui/radial_wheel/radial_wheel.gd` | 101 |
| `ui/touch_controls/touch_controller.gd` | 153 |
| `world/city/building_factory.gd` | 201 |
| `world/city/city_builder.gd` | 76 |
| `world/city/environment_data.gd` | 79 |
| `world/city/environment_generator.gd` | 230 |
| `world/city/road_generator.gd` | 161 |
| `world/traffic/traffic_manager.gd` | 131 |
| `world/traffic/vehicle_controller.gd` | 32 |
