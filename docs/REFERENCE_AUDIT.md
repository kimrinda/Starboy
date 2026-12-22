# Reference Audit for Starboy

Audit date: 2026-12-21. Scope: eight public skill repositories proposed as
references for the 0.2.0 batch (city destruction percentage, NPC steering,
main character facing and aim, asset rebuild, pause and menu and radial UI,
and release). Each repository was shallow cloned to a scratch folder and
read only: README, skill documents, license, and file structure. No
executable, plugin, installer, hook, or script from any of them was run, and
no text or code was copied into Starboy. Claims inside those repositories
about their own tests or live verification were not reproduced here, so they
are treated as claims, not as evidence.

Starboy context that drives every verdict below: Godot 4.8, GDScript,
Compatibility renderer, offline Android landscape plus Windows, one avenue,
12 cars, 22 NPCs, seven weapons, original flat color Blender GLB assets with
rigid skinning, MultiMesh batches for repeated props, analytic weak point
tests instead of physics queries, and hard caps on projectiles, effects, and
audio players. Anything that needs a cloud account, a live editor bridge, a
second engine, or a film render pipeline starts with two strikes.

## Short verdict

Genuinely useful, in order:

1. `majidmanzarpour/blender-game-skills` for asset gates and delivery checks.
2. `gamedev-skills/awesome-gamedev-agent-skills`, Godot and discipline
   subset only, for UI layout tests, headless testing, input, save data,
   camera, and performance method.
3. `el4cteo/blender-skills`, a small subset, for asset QA, rig stress poses,
   and export round trip checks.
4. `remi-kailli/blender-procedural-animation-skill` for animation method:
   golden poses, contact probes, and overlap timing. Not for export.
5. `NeroJ7/Scenario-Agent-Skills`, expert Godot and Blender subtrees only,
   as a second opinion checklist. The Scenario cloud skills are not used.
6. `shihabshahrier/Godot-Skill` as a typed GDScript and architecture
   checklist for new files. Mostly known material, cheap to consult.
7. `proyecto26/blender-ai-plugin`, a few checklists only. Too broad and too
   dependent on a live MCP bridge to adopt as a workflow.
8. `grndctrl/godot-skills` for one naming and placement principle. Not a
   reason to reorganize the project.

The two repositories the project owner expected to help both do, with a
correction. `blender-game-skills` helps because of its gates, measurements,
and round trip delivery, not because Starboy needs image to 3D conversion.
`blender-procedural-animation-skill` helps because of pose quality and
contact measurement, not because Starboy needs a film pipeline, lip sync, or
Cycles renders. Neither replaces Starboy's own build script, contact sheet,
or headless rule tests. Both are best used as checklists that make those
existing tools stricter.

## Repository by repository

### gamedev-skills/awesome-gamedev-agent-skills

- License: Apache License 2.0, with a NOTICE file. Reuse of text or code
  would need license and notice handling. This audit adapts ideas only.
- Shape: 82 skills across many engines. The Godot group has 16 skills.
  Discipline skills cover game UI, camera, input, save systems, game feel,
  game AI, and performance. There is also a router and a Game Loop workflow.
- Useful for Starboy: `godot-ui-control` (anchors plus offsets, containers,
  focus on open, headless layout test at several sizes), `game-ui-ux`
  (screen stack, safe area inset, focus trapped in modals, event driven
  HUD), `godot-gdscript-headless-testing` (SceneTree test runner with a real
  exit code), `input-systems` (actions over raw keys, radial deadzone,
  edge versus held), `save-systems` (plain data, atomic write with backup,
  versioned load, corruption test), `camera-systems` (frame rate independent
  smoothing, orbit pivot), `godot-animation` (blend space by direction),
  `performance-optimization` (frame budget split, pooling, draw call and
  allocation discipline), and `godot-export` (command line exports, paths
  that survive export).
- Gimmick or dead weight here: the router, Game Loop, genre skills, other
  engines, multiplayer, tilemap, shaders, and the sponsored MCP banner in
  the README. Installing all 82 skills to use about ten is context bloat.
- Risk: low as reading material. The install path is an `npx skills`
  command that writes skill files into agent folders. That is not needed
  for this batch and was not run.

### shihabshahrier/Godot-Skill

- License: MIT.
- Shape: one Godot skill plus four reference files on syntax, style,
  architecture patterns, and common systems. Targets Godot 4.3 and later.
- Useful for Starboy: strict static typing, the official style guide order,
  call down and signal up, autoload versus static class decision, and
  data driven Resources. Starboy already follows part of this: pure rules
  live in a static class with no scene nodes, which is the right call and
  should stay.
- Limits: generic. The player controller example is 2D, TileMap material is
  irrelevant, and a full strict typing retrofit of the large main script
  would be churn with regression risk in the same batch as gameplay changes.
  Apply typing and ordering rules to new and touched functions only.
- Risk: the repository ships an `install.sh`. Shell installers that copy
  files into many agent config folders are exactly the kind of thing to
  read and not run. Manual reading gives the same value.

### grndctrl/godot-skills

- License: MIT text, but the copyright line still contains a placeholder
  name. That sloppiness is a reason to adapt the idea and copy nothing.
- Shape: one skill, project organization, plus references and an audit
  script. The smallest repository in this audit by far.
- Useful for Starboy: group by in game function, keep top level folders
  few, snake_case on disk because exported packs are case sensitive even
  when the desktop file system is not, and a purity rule for reusable code
  (dependencies point one way). The purity rule matches the existing split
  between pure rules and scene code.
- Not used: the proposed folder layout itself. Starboy is a small script
  generated world with a thin main scene. Moving files into entities,
  stages, and ui folders during 0.2.0 would break paths and preloads for no
  player visible gain. Use the naming rule for new files, skip the
  reorganization, and do not run the bundled audit script.

### proyecto26/blender-ai-plugin

- License: MIT, with a second copyright line for the original skill pack it
  builds on.
- Shape: 98 skills, most of them art styles, genres, and moods, plus an
  orchestrator agent. The intended execution path is the official Blender
  Lab MCP server driving a live Blender session.
- Useful slices: `godot-export`, `qa-review`, `collision-proxy`,
  `asset-optimization`, `environment-artist` modular kit thinking,
  `rigging`, and `animation` checklists. The QA severity and verdict format
  is a reasonable model for asset review notes.
- Gimmick or dead weight here: roughly seventy style and genre skills, the
  orchestrator, and any workflow that assumes a folder of reference images
  and a design team simulation. Starboy assets are original primitives with
  flat colors. Style packs do not fix silhouette, rig, or export problems.
- Risk: highest of the Blender set. The README itself warns that MCP code
  execution runs with the user's permissions and can touch files and
  network. A live bridge also makes builds depend on editor state, which
  fights Starboy's reproducible headless asset build. Do not install the
  plugin or connect the MCP server for this batch. Read the few checklists,
  write original code in the existing build script.

### majidmanzarpour/blender-game-skills

- License: MIT.
- Shape: one skill, image to 3D, with a 330 line skill document, five
  reference files, and eight substantive scripts covering calibration,
  review renders, silhouette measurement, validation, baking, export with
  manifests, and clean reimport. Small repository, dense content.
- Why it genuinely helps: every phase ends at a gate passed with rendered
  evidence from a fixed camera, compared at gameplay pixel size, with
  numbers next to the images. Validation fails loudly on negative scale,
  unweighted or over influenced vertices, open collision proxies, missing
  UVs when required, and triangle budget overruns. Export is only trusted
  after reimport into a blank scene reports the same triangles, bones,
  clips, and bounds. The rigging reference separates authoring rig from
  delivery rig, caps influences per vertex, demands an extreme pose sheet,
  and requires sockets to be tested with the real attachment through real
  animation. All of that maps directly onto Starboy's weak points: rigid
  skinning, chunky joints, weapon grip offsets, and static NPC models.
- What to scale down: Starboy has no reference image to match, no high poly
  bake, no PBR texture contract, and no LOD chain. Silhouette overlap
  thresholds against a reference matte, Cycles checker renders, and texture
  baking are ceremony here. Keep the gate shape, drop the image matching
  math, and measure against Starboy's own brief: proportions, gameplay
  size readability in grayscale, and the current triangle counts in
  `docs/asset_metrics.json` as the baseline budget.
- Risk: the scripts are real Blender Python that writes blend files and
  exports. Running them unreviewed on Starboy sources could overwrite work.
  They were not run. The adapted workflow below reimplements the checks
  inside Starboy's own build and contact sheet scripts, under version
  control, with Starboy budgets.

### el4cteo/blender-skills

- License: MIT.
- Shape: 28 Blender skills for Blender 5.2 and 5.3, short skill documents
  backed by per skill scripts and a test folder. Claims 45 headless tools.
- Useful for Starboy: `blender-asset-qa` (evaluated mesh measurements,
  non manifold and wire edge reporting, defect list by object with measured
  size), `blender-character-rigging` (bind checks and stress poses),
  `blender-export-pipelines` (reimport the delivery and compare dimensions,
  UVs, materials, skin, and animated vertex positions), `blender-animation`
  (bake, loop, and export discipline), `blender-game-optimization` (measure
  a baseline before reducing cost), and `blender-environment-kits` (modular
  kit checks). This overlaps the previous repository and confirms the same
  lesson from a second source: measure the exported file, not the viewport.
- Limits: Rigify and a generated game skeleton are overkill for 14 and 16
  bone stylized rigs with rigid skinning, and swapping the skeleton would
  invalidate every clip. Clothing, hair grooming, facial shape keys,
  gaussian splats, compositing, and video editing are out of scope.
- Risk: plugin marketplace install and a live session mode exist. Headless
  reading is enough. Any future script use belongs on a copy of a blend
  file, never on the only source, and only after reading the script.

### remi-kailli/blender-procedural-animation-skill

- License: MIT.
- Shape: ten skills forming a film production method, proven on two short
  rendered pieces, with example production code and quality contract tools.
  Built for an agent that writes Blender Python, renders stills and contact
  sheets, measures contacts numerically, and iterates.
- Why it genuinely helps: golden poses first, readable in silhouette within
  a second, no twinning, balance over the supporting foot, pose pushed past
  neutral. Pose to pose targets with eased in betweens and damped spring
  overlap, with per joint delays, is exactly the difference between a
  wooden walk cycle and one with weight. Contact probes that report hand,
  foot, and prop distances per frame catch floor penetration and grip drift
  that stills miss. The limitations section is honest: simple stylized
  shapes work, realistic humans and cloth do not, example code is tuned to
  one production, and a human still judges taste. That honesty raises trust
  in the method.
- Limits for Starboy: this is a film pipeline. There is no GLB delivery
  contract, no game clip naming or looping rule, no triangle or influence
  budget, and no engine import check. Cycles frame costs, lip sync, screen
  faces, directing, mise en scene, and finishing grades do not transfer.
  The multi role agent ceremony is heavier than one batch needs.
- Adapted use: pose sheets and contact numbers for the hero, monster, and
  NPC clips; overlap delays for hair, arms, monster tail and jaw; foot
  contact checks at heel, ball, and toe on run and walk cycles. Export and
  budget gates come from the two repositories above, not from this one.

### NeroJ7/Scenario-Agent-Skills

- License: MIT for the repository. That license does not cover assets
  generated through the Scenario service, which would carry separate terms
  and provenance questions. Starboy assets stay original and local.
- Shape: the largest repository here, over 1300 files. Seventy one skills
  drive the Scenario cloud through an MCP server with an account, OAuth, or
  API key and paid credits. Separate expert subtrees cover Blender, Maya,
  ZBrush, Unreal, Unity, and Godot with specialist skills, references, and
  script toolkits.
- Useful slices: the Godot expert group is surprisingly concrete. The UI
  skill has measured stretch math, containers versus anchors, explicit
  focus with a menu stack that restores focus to the opener, safe area
  handling, and a headless layout matrix plus contact sheet gate. The
  performance and export skill covers frame logging, CPU versus GPU bound
  diagnosis, phone heat, and shipping checks. The gameplay skill states a
  NavigationAgent3D contract and covers crowd and state machine patterns.
  The animation skill covers AnimationTree state machines, blend spaces,
  root motion, and IK. The Blender rigging and animation skills are a
  competent second checklist.
- Caveats: the expert work was verified on macOS with Godot 4.7 and
  Blender 5.2, while Starboy ships Godot 4.8 on Windows and Android with
  Blender 5.3.1 locally. Version specific API notes must be checked against
  the installed tools before use. One concrete disagreement: the UI skill
  recommends a square base size with sensor orientation for portrait plus
  landscape phones. Starboy is landscape only by design, so that advice is
  rejected here while the layout matrix method is kept. The script
  toolkits are large; copying them in would import an unreviewed framework
  to solve problems Starboy can test in a few dozen lines.
- Not used: every Scenario cloud skill, image and video model skills,
  custom model training, team administration, and spend management. No
  account, no API key, no generated assets, no network dependency in an
  offline game.
- Risk: installers, git hooks, and MCP connections are present in the
  repository. None were run or connected. Reading the expert skill
  documents is the whole adoption.

## Adapted workflow for the 0.2.0 batch

Everything below is written for Starboy's existing structure: pure math in
`scripts/game_rules.gd`, scene work in the builder and actor scripts, UI in
the main script until it earns its own file, assets from
`blender/build_starboy_assets.py`, evidence from `blender/render_contact.py`
and `docs/asset_metrics.json`, and headless checks in
`tests/test_gameplay.gd`. Ideas are adapted, code is original.

### City destruction percentage

- Keep a registry of destructible entries built with the city: kind
  (building, road, tree, lamp, car, NPC casualty), weight, maximum health,
  current health, and the node or MultiMesh instance that shows damage.
  Percentage is weighted destroyed health over weighted total health,
  computed in pure rules code and unit tested, including the empty registry
  and full destruction cases.
- Replace the single city core health bar with the percentage plus a short
  category breakdown. HUD updates on change events, not per frame polling.
- Damage states are visual swaps and pooled debris within the existing
  effect caps. No rigid body per chunk, no physics query per fragment.
  MultiMesh instances get hidden or recolored through instance data; the
  batch structure that keeps draw calls low stays intact.
- Monster contact, weapon splash, and collateral damage all feed the same
  registry entry point, so a building cannot be immune to one source and
  fragile to another. Test each source against each kind in rules tests.
- Defeat threshold and warning bands are data in rules code with tests at
  the boundaries, so balance changes do not require scene edits.

### NPC steering

- Twenty two NPCs do not need a behavior tree or a navigation mesh first.
  Use a small state machine per NPC (stroll, startled, flee, recover) with
  steering as pure functions: desired direction, separation from neighbors,
  avoidance around lamp, tree, and building footprints as circles, and a
  stuck detector that picks a detour heading after a time window with too
  little displacement.
- Kill the synchronized look at the source: seeded per NPC speed, phase,
  reaction delay, flee target jitter, and turn rate. Same seed, same crowd,
  so tests and screenshots stay reproducible.
- Flee direction is away from the monster with a sidewalk lane preference,
  not a single shared vector. NPCs that reach a safe pocket slow down
  instead of vibrating against a lamp post.
- Pure steering functions get headless tests: separation pushes apart,
  avoidance bends around an obstacle, stuck detection fires and clears,
  flee heading points away from threat. Scene code only integrates
  positions and plays clips.
- Only revisit NavigationAgent3D if analytic avoidance fails in playtest.
  A baked navigation mesh for one avenue is a new failure surface, and the
  reference material itself treats the agent contract as fiddly.

### Main character facing and aim

- Separate three directions that are currently easy to tangle: camera yaw,
  movement wish direction, and character facing. While aiming or firing,
  facing follows camera yaw and attacks use the camera aim direction.
  While moving without aiming, facing turns toward movement at a capped
  turn rate. Idle keeps the last facing.
- Movement stays camera relative with a radial deadzone on analog input.
  Diagonal speed is capped by vector length, tested in rules code.
- Animation follows the same split: locomotion clip from speed and input,
  aim pose layered or blended by aim state, shoot clip as a short overlay
  that does not restart locomotion. If clip switching pops, a small blend
  space by direction is the next step, not a full AnimationTree rebuild.
- Weapon muzzle position comes from the hand socket transform, and the shot
  direction is computed from camera through crosshair, so the visual barrel
  and the hit test agree. Test the math headless: facing yaw from
  direction, aim direction from yaw and pitch, attack cone inclusion.
- Golden pose check from the animation reference: aim, dash, and shoot
  poses readable in silhouette on the contact sheet, feet planted, no
  twinning between arms, weapon grip contact measured in posed frames.

### Asset rebuild

- Write the brief before touching geometry: subject height, proportion
  ratios, triangle budget per asset from the current metrics baseline,
  bone list, clip list with loop flags, socket list, and gameplay pixel
  size at typical camera distance. Flat color materials, no texture bake,
  no LOD chain unless a measured frame problem demands it.
- Gate one, silhouette: clay renders front, side, and three quarter, plus
  a grayscale strip at gameplay size. Hero hair and glasses, monster weak
  points, weapon shapes, building, tree, lamp, and car must read without
  color. Fix proportions here, before detail.
- Gate two, articulation: extreme pose sheet for hero and monster, socket
  test with each of the seven weapons through aim and shoot poses, foot
  contact numbers on run and walk, tail and jaw overlap on the monster.
  Influences capped at four per vertex, no unweighted vertices, no
  negative scale, no stray duplicate names in the delivery.
- Gate three, delivery: export GLB with pose position set so clips keep
  motion, then reimport into a blank Blender scene and compare triangles,
  bones, clip names and lengths, bounds, and ground contact against the
  manifest. Then import in Godot headless and confirm the animation player
  finds every clip. The viewport is not evidence; the reimported file is.
- NPCs get rigs or at minimum posed variants in this pass, since static
  models cannot panic convincingly. Cars and city pieces get damage state
  variants or break points registered with the destruction system.
- Update `docs/ASSETS.md` and `docs/asset_metrics.json` in the same change
  as the models. A metrics file that disagrees with the GLB files is worse
  than none.

### Pause, menu, and radial UI

- One screen stack owns title, pause, settings, and confirm dialogs.
  Opening a screen grabs focus on its default control, covered screens lose
  focus and mouse input, closing restores focus to the opener. Continue
  appears only when a saved run exists, New Game always works.
- Pause uses tree pause with the UI layer set to always process. Gameplay
  nodes inherit the pause. Mouse capture is part of the state machine:
  capture on play, release on pause and menus, recapture on resume, with
  Esc meaning back or pause depending on stack depth, never both at once.
- Layout is containers plus anchors and offsets, built once, themed in
  code. Critical controls sit inside the safe area. Touch targets stay
  large in landscape; the HUD stays clean with no panels over gameplay.
- Headless layout matrix before any visual claim: build each screen at
  phone landscape, 1280 by 720, 1920 by 1080, and an ultrawide expand size,
  then assert every control is on screen, nothing overlaps the HUD bars,
  and a focus owner exists. Follow with one windowed contact sheet per
  screen, because numbers do not prove it looks right.
- Radial wheel math is pure and tested: sector from offset angle, deadzone
  returns no selection, sector zero up and clockwise, release confirms,
  cancel restores the previous weapon. Hold Tab opens, shortcuts select
  directly, and the wheel drawing code contains no weapon data.
- Settings and saved run data are plain dictionaries with version fields,
  written atomically with a backup, loaded with migration and corruption
  fallback. Round trip and corrupt file cases are headless tests.

### Release

- Headless gate first: rules tests with a real exit code, project import
  check, and a short scripted run. A green test run that cannot fail the
  build is decoration.
- Frame budget check with the destruction registry and steering active:
  split CPU and GPU time, count draw calls, watch allocations in the NPC
  and effects loops. Caps already in the project stay caps.
- Export Windows and Android only, per project decision. Linux stays
  skipped. Release notes come from the matching CHANGELOG section, asset
  names carry the version, and the Android build stays clearly labeled as
  a debug signed playtest APK.
- Verify the artifacts, not the export log: list the zip contents, confirm
  the executable and pack pairing, confirm APK package name and landscape
  orientation, and record file sizes next to the changelog entry.
- Deferred items stay deferred and named: single file Windows executable
  with embedded pack, and the in game update notifier. Version comparison
  math can land in rules code with tests now so the notifier is a small
  change later, but no network call ships in 0.2.0.

## Plugin and execution risk summary

- Skill documents are text. Reading them is safe and is all this audit did.
- Installers (`npx skills`, shell install scripts, plugin marketplaces)
  write into agent configuration folders and can register hooks or tools.
  None are needed to use the ideas, so none were run.
- Live bridges are the real risk. Blender MCP code execution and Scenario
  MCP both run with user permissions or account credentials, can touch
  files and network, and make results depend on session state. Starboy's
  headless, script driven, version controlled pipeline is safer and
  reproducible. Keep it that way.
- Bundled scripts in these repositories are unreviewed third party code.
  If one ever looks worth running, read it fully first, run it on copies,
  and prefer reimplementing the check inside Starboy where budgets and
  naming rules live.
- Licenses permit adapting ideas freely. Copying text or code would
  require MIT notice retention or Apache license and NOTICE handling, and
  the placeholder copyright in one repository makes its provenance murky.
  This batch copies nothing, so no notice burden lands in the repo.
- Generated asset services add terms, cost, and provenance risk on top of
  the technical risk. They also conflict with the original asset rule.
  Not used.

## What was not used, on purpose

- Router and Game Loop orchestration, genre and other engine skills.
- Folder reorganization of the Starboy project.
- Style, mood, and genre skill packs; orchestrator agents.
- Image to 3D conversion, reference matte matching, PBR baking, LOD chains.
- Rigify, facial rigs, cloth and hair simulation, gaussian splats.
- Film directing, lip sync, Cycles finishing, multi role production roles.
- Scenario cloud generation, custom model training, team administration.
- Live MCP bridges into Blender or the editor, and every installer.
- Behavior trees and navigation mesh for 22 NPCs, until playtest proves
  analytic steering insufficient.
- Square base size with sensor orientation, because Starboy is landscape
  only. The layout matrix method from the same source is kept.

## Bottom line for 0.2.0

Take gates and measurements from the Blender repositories, UI and testing
method from the Godot repositories, and pose discipline from the animation
repository. Leave the installers, bridges, cloud services, and ceremony
behind. Every adopted idea lands as original Starboy code with a headless
test or a rendered contact sheet behind it, and the playtest on Windows and
the phone remains the final judge.
## 0.5.0 motion, vehicle and shading audit

The Poco playtest of 0.4.1 proved the game ran, then exposed the real
debt: hero, monster and NPCs slid with stiff feet, hair, backpack, tail
and jaw rotated without a clear hinge, the radial sat at the top left,
cars read as boxes, the monster read as stacked green lobes, asphalt
moire was strong, the sky was pale, signs floated, and the hero could
walk through street assets. Screenshots from that device drove this
batch as much as the written bug list.

No executable code, plugin, installer, model, texture, sound or text was
copied from any reference repository. Techniques were reimplemented in
original Starboy code and Blender script.

Used:

- `remi-kailli/blender-procedural-animation-skill`: golden pose thinking,
  quaternion joint handling from the animated pose, explicit joint
  limits, damped spring overlap with different lag per secondary bone,
  rotation rate limits against one frame flips, contact probes for feet
  and body clearance, and shape, scale and contact before texture. The
  repository code and documentation are MIT, but its graphic and brand
  assets are all rights reserved, so no example asset or media was used.
- `EL4CTEO/blender-skills` (MIT): sample exported motion instead of only
  checking rest pose, verify GLB reimport in the engine, and keep the
  export skeleton separate from authoring helpers. Starboy smoke tests
  now advance real AnimationTrees and assert foot bones move.
- `arjun988/blender-skills` animation and vehicle artist material (MIT):
  walk and run pose beats as a checklist, vehicle proportion blockout
  first, locked length, width, height, wheelbase, stance and cabin
  silhouette before panel detail, and separate body, glass, wheels,
  lights and interior systems.
- `matinsizen/ai-3d-animator-skill` (MIT): animation as a deterministic
  function of time, eased keys instead of linear motion, anticipation,
  overlap and settle, and a car side profile with wheel arches and
  visible wheel spin. Its art style and film pipeline were skipped.
- `octopodas/carKit` (MIT): editable dimensions in meters, one rebuild
  command, named pivots for wheel spin and steering, and an output
  contract checked against actual mesh bounds. Its supplied saloon model
  and Meshopt export were not used; Godot support for that compression
  was not assumed.

Skipped:

- `2409324124/blender-asset-workflow-skill` code, scripts and skill text.
  The repository is GPL-3.0-only and its showcase material has separate
  terms. Only generic quality ideas were noted: white preview for scale,
  hinge travel checks, reimport comparison and independent review. The
  implementation here is original.
- Blender MCP bridges, plugin installers, image to 3D services, example
  characters, brand assets, showcase renders and every bundled script.
  Starboy keeps a headless, version controlled Blender and Godot
  pipeline that can be audited and rebuilt.

Root causes found in Starboy itself:

- Every AnimationTree resolved `anim_player` from the model node instead
  of from the tree node. The path looked for an AnimationPlayer under
  the tree, failed silently, and froze locomotion while clip names still
  changed in code. Direct AnimationPlayer playback moved feet, which
  isolated the fault to the tree path.
- Secondary motion multiplied the current bone pose by a spring offset
  every frame. Bones without an animation track never had that offset
  overwritten, so hair, backpack, tail, jaw and toes accumulated
  rotation. The fix recovers the animated base pose, clamps state to
  joint limits, clamps spring velocity, and rate limits each frame.
- Street obstacles existed for NPC steering but mostly had no physics
  bodies, so the player capsule passed through them. Collision now
  follows the obstacle registry plus explicit fountain, tree, vehicle,
  building and prop colliders, with destruction disabling colliders.
- Vehicle and monster form problems were geometry and material problems,
  not only texture problems: stacked box cabins, duplicate overlay
  tires, pale metallic glass, overlapping roughened spheres, dense
  voronoi grooves and strong normal maps. Profiles, pillars, interior
  silhouettes, weighted normals, larger hide cells and calmer materials
  address the silhouette first.

