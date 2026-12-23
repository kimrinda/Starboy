# Starboy asset builder

Python package that builds every shipping GLB, blend source, clean
texture and asset metric for Starboy. It runs inside Blender for
authored and rigged assets, and as pure Python for clean CC0 GLB
reprocessing, metrics and glTF only verification.

## Commands

Full build, all groups, writes docs/asset_metrics.json:

```sh
blender -b --factory-startup -noaudio --python blender/build_starboy_assets.py -- build
```

Subset build, named groups only, writes no metrics:

```sh
blender -b --factory-startup -noaudio --python blender/build_starboy_assets.py -- subset weapons city
blender -b --factory-startup -noaudio --python blender/build_starboy_assets.py -- subset monster --skip-blend
```

Legacy bare group list still works:

```sh
blender -b --factory-startup -noaudio --python blender/build_starboy_assets.py -- starboy monster npcs
```

Verify with Blender pose sampling:

```sh
blender -b --factory-startup -noaudio --python blender/verify_assets.py
```

Pure Python glTF only verify, no Blender:

```sh
PYTHONPATH=blender python3 -m starboy_assets verify --root . --gltf-only
```

Pure unit tests, no Blender:

```sh
python3 -m unittest discover -s blender/tests -v
```

## Architecture

Dependency direction is one way. A pure unit test enforces it.

```text
core (config, context, rng, scene)
  <- materials, geometry
  <- rigging, animation, export, validation
  <- domains (hero, monster_cethiel, npc, weapons, vehicles,
              props, city, external_clean)
  <- pipeline
  <- cli, shims
```

- `core/config.py` owns version, groups, paths, seed and skip blend.
  One version constant feeds builder, verifier and metrics.
- `core/context.py` owns per run metrics, texture inventory and RNG.
  No module level mutable build state.
- `materials.py` and `geometry.py` are shared authored asset helpers.
  Domains must reuse them instead of duplicating helpers.
- `rigging.py`, `animation.py` and `export.py` own armature, clip and
  GLB export contracts, including pose_position POSE.
- `validation.py` owns GLB contract checks. The glTF parsing half is
  pure Python. Blender checks sample evaluated poses for monster
  sole clearance, jaw reach and tail sweep.
- `domains/` owns one asset family each. City composes vehicles and
  props. The Cethiel domain reuses pure GLB helpers from
  external_clean for metrics. No other sibling domain imports.
- `domains/external_clean.py` is pure Python. It transforms selected
  clean CC0 source files, embeds muted atlases, merges fleet, filler
  and road props into city_kit.glb with image, sampler, texture and
  material deduplication, installs clean weapons, and copies PBR and
  sky textures.
- `domains/monster_cethiel.py` builds the kaiju from the clean source
  blend in `blender/source/clean/cethiel-dragon/`. It scales and
  recolors the dragon, bakes preserved clips per frame before ground
  correction, authors Roar, Hurt, Stagger, Kneel and TailSweep, and
  adds the fissure weak point.
- `pipeline.py` is thin orchestration: group registry, selective vs
  full build, clean install hooks and metrics finalization.
- `cli.py` and the two shims in `blender/` are entry points only.

Before the split, the builder was 5176 lines and the verifier 574
lines in two files. After the split, code is redistributed by
responsibility. Line count is an observation, not a target. The win
is cohesion: one place per asset family, explicit context instead of
globals, deterministic seed plumbing, and tests that run without
Blender.

## Source layout and license rule

Selected clean CC0 source files live in `blender/source/clean/`.
Only files that ship after reprocessing belong there, beside muted
atlases where the builder needs them. Every shipped clean asset needs
a row in `docs/ASSET_LICENSES.md`, and every shipped recording needs
a row in `docs/AUDIO_LICENSES.md`.

Conditional assets do not enter the source tree. Quaternius material
is proportion reference only for this public repo. Do not commit raw
conditional files or derivatives that remain standalone raw assets.

## How to add a new asset

1. Decide original or clean CC0. If clean, store only the selected
   source files under `blender/source/clean/` and add the license
   ledger row first.
2. Put authored geometry in the owning domain. Reuse materials,
   geometry, rigging, animation and export helpers.
3. Put clean reprocessing in `domains/external_clean.py` tables when
   it is a fleet, filler, road prop or blaster style transform. Keep
   root names, wheel names, grip and muzzle markers in the runtime
   contract.
4. Register the group in `pipeline.py` only when a new build group is
   truly needed. Prefer folding into an existing group.
5. Add validation for the contract that can break: node names,
   orientation, wheel count, clip movement, sole clearance, bounds.
6. Add pure tests for tables and dependency direction. Run subset
   build, Blender verify, Godot import and the relevant Godot suite.
7. Run full build once so metrics, GLBs and blend sources move
   together in the same commit.
