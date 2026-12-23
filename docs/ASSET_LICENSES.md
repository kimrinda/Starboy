# Asset Licenses

Starboy 0.11.0 uses original Starboy models plus a selected set of
clean CC0 assets that were reprocessed into one stylized serious
visual language. Every external asset below is CC0 1.0 Universal.
CC0 does not require credit. This ledger is kept anyway so the
provenance of every shipped external file can be checked from the
public repository.

Only the selected source members listed here are stored under
`blender/source/clean/`. The builder transforms them into the
shipping GLB, texture and sky files. Raw conditional assets do not
ship. In particular, no Quaternius raw model, texture, animation or
derivative standalone asset is included in this repository. Adult
proportion references from conditional packs were used only as
measurements and visual reference during authoring.

Access date for every source below: 2026-12-23.

Original Starboy art in 0.11.0: assets/textures/signage_atlas.png and
its generator tools/build_signage_atlas.py are original to this
project. The Poly Haven sky file remains in the repo and in this
ledger, but the visible Edenfall sky is the original procedural dusk
sky, so the daylight panorama no longer fights act lighting.

## Monster

| Shipping asset | Source | Author | License | Source URL | Changes |
| --- | --- | --- | --- | --- | --- |
| `assets/models/giant_monster.glb` | Cethiel Dragon 3D, `dragon-2_80.blend` and `dragon.png` | Drummyfish and Cethiel | CC0 1.0 | https://opengameart.org/content/cethiels-dragon-3d | Helper objects removed. Texture repainted toward slate, olive and charcoal. Original fissure crystal weak point added. Idle, Walk, Attack and Death kept and ground corrected. Original Roar, Hurt, Stagger, Kneel and TailSweep clips authored on the same rig. Exported as GLB with pose position POSE. |

## City filler and street props

Authored Starboy buildings remain the hero avenue frontage. Clean
city packs are used only as reprocessed distant filler, side road
backdrop and street furniture, never as the raw toy face of the
avenue.

| Shipping pieces | Source members | Author | License | Source URL | Changes |
| --- | --- | --- | --- | --- | --- |
| `Filler_LowA` to `Filler_LowG`, `Filler_WideA`, `Filler_WideB`, `Filler_SkyscraperA` to `Filler_SkyscraperE` in `assets/models/city_kit.glb` | City Kit Commercial 2.1 low detail buildings A to G, wide A and B, skyscrapers A to E | Kenney (Kenney Vleugels) | CC0 1.0 | https://kenney.nl/assets/city-kit-commercial | Atlas desaturated, darkened, reduced to 256 by 256 and embedded. Adult building scale, roughness 0.82, metallic 0.05, shared material. Skyline and backdrop only, shadows off. |
| `Filler_KayKitA` to `Filler_KayKitH` in `assets/models/city_kit.glb` | City Builder Bits FREE `building_A_withoutBase` to `building_H_withoutBase` | Kay Lousberg | CC0 1.0 | https://kaylousberg.itch.io/city-builder-bits | Atlas desaturated, darkened, reduced to 256 by 256 and embedded. Scaled to adult side road buildings, ground offset corrected, shared material. Backdrop only, shadows off. |
| `ConstructionBarrier`, `ConstructionCone`, `ConstructionLight`, `ConstructionFence`, `StopSign`, `CurvedStreetLamp`, `ElectricityPole` in `assets/models/city_kit.glb` | City Kit Roads 2.2 construction barrier, cone, light and fence, stop sign, curved light and electricity pole | Kenney (Kenney Vleugels) | CC0 1.0 | https://kenney.nl/assets/city-kit-roads | Atlas muted and embedded at 256 by 256. Tile unit scaled to adult street furniture meters. Stop sign ground offset corrected. Playable props enter the obstacle and destruction registry. Road tiles from the pack do not ship. |

## Vehicles

| Shipping pieces | Source members | Author | License | Source URL | Changes |
| --- | --- | --- | --- | --- | --- |
| `Car`, `Car_B_Taxi`, `Car_C_Van`, `Car_Police`, `Car_Ambulance`, `Car_Delivery`, `Car_Firetruck`, `Car_Garbage`, `Car_Truck`, `Car_Hatchback`, `Car_Sports` in `assets/models/city_kit.glb` | Car Kit 3.1 sedan, taxi, van, police, ambulance, delivery, firetruck, garbage truck, truck, hatchback sports and sedan sports | Kenney (Kenney Vleugels) | CC0 1.0 | https://kenney.nl/assets/car-kit | Atlas muted and embedded at 256 by 256. Bodies lengthened and widened to adult proportions. Wheels kept circular, renamed exactly `Wheel_FL`, `Wheel_FR`, `Wheel_RL` and `Wheel_RR`, hub height corrected. Exactly four wheel nodes per vehicle. Runtime collider comes from the measured piece bounds. |

No clean CC0 bus was selected. `EvacuationBus` remains an original
Starboy model. The Kenney SUV member does not ship because its source
contains a fifth spare wheel node, which would break the exactly
four wheel contract.

## Weapons

| Shipping asset | Source member | Author | License | Source URL | Changes |
| --- | --- | --- | --- | --- | --- |
| `assets/models/weapons/bow.glb` | Adventurers FREE 2.0 `bow_withString.gltf` | Kay Lousberg | CC0 1.0 | https://kaylousberg.itch.io/kaykit-adventurers | Ranger atlas muted and embedded at 256 by 256. Scaled to a 1.43 m adult bow. Grip and arrow rest markers added. |
| `assets/models/weapons/sword.glb` | Adventurers FREE 2.0 `sword_2handed.gltf` | Kay Lousberg | CC0 1.0 | https://kaylousberg.itch.io/kaykit-adventurers | Knight atlas muted and embedded at 256 by 256. Scaled to a 1.30 m two handed sword. Grip and tip markers added. |
| `assets/models/weapons/laser.glb` | Blaster Kit 2.1 `blaster-a.glb` | Kenney (Kenney Vleugels) | CC0 1.0 | https://kenney.nl/assets/blaster-kit | Atlas muted and embedded at 256 by 256. Lengthened to a 0.92 m adult blaster. Grip and muzzle markers added. |
| `assets/models/weapons/railgun.glb` | Blaster Kit 2.1 `blaster-e.glb` | Kenney (Kenney Vleugels) | CC0 1.0 | https://kenney.nl/assets/blaster-kit | Atlas muted and embedded at 256 by 256. Lengthened to a 1.15 m railgun silhouette. Grip and muzzle markers added. |
| `assets/models/weapons/cryo_cannon.glb` | Blaster Kit 2.1 `blaster-r.glb` | Kenney (Kenney Vleugels) | CC0 1.0 | https://kenney.nl/assets/blaster-kit | Atlas muted and embedded at 256 by 256. Scaled to a 0.95 m cryo cannon silhouette. Grip and muzzle markers added. |

Bazooka, rocket launcher, sniper, shotgun, minigun and grenade
launcher remain original Starboy models, rebuilt or retained in the
same stylized serious proportions. No conditional weapon model ships.

## PBR surfaces and sky

| Shipping asset | Source | Author | License | Source URL | Changes |
| --- | --- | --- | --- | --- | --- |
| `assets/textures/Asphalt033_Color_512.jpg`, `Asphalt033_NormalGL_512.jpg`, `Asphalt033_Roughness_512.jpg` | Asphalt 033 1K JPG, Color, NormalGL and Roughness maps | Lennart Demes, ambientCG | CC0 1.0 | https://ambientcg.com/a/Asphalt033 | Downscaled to 512, muted, used for avenue asphalt and patches. NormalDX, displacement and AO maps do not ship. |
| `assets/textures/Concrete034_Color_512.jpg`, `Concrete034_NormalGL_512.jpg`, `Concrete034_Roughness_512.jpg` | Concrete 034 1K JPG, Color, NormalGL and Roughness maps | Lennart Demes, ambientCG | CC0 1.0 | https://ambientcg.com/a/Concrete034 | Downscaled to 512, muted, used for sidewalks. NormalDX, displacement and AO maps do not ship. |
| `assets/textures/Ground111_Color_512.jpg`, `Ground111_NormalGL_512.jpg`, `Ground111_Roughness_512.jpg` | Ground 111 1K JPG, Color, NormalGL and Roughness maps | Lennart Demes, ambientCG | CC0 1.0 | https://ambientcg.com/a/Ground111 | Downscaled to 512, desaturated toward grey brown, used for persistent rubble. NormalDX, displacement and AO maps do not ship. |
| `assets/textures/kloofendal_puresky_1k.hdr` | Kloofendal 48d Partly Cloudy Pure Sky, 1K HDR | Greg Zaal and Jarod Guest, Poly Haven | CC0 1.0 | https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky | Used as the 1K panorama sky. Header pixel aspect normalized for Godot import. Procedural sky remains the fallback. |

## Original Starboy assets

The hero, NPC crowd, hero avenue buildings, plaza and park dressing,
trees, evacuation bus, remaining weapons, effects, poster and icon
are original Starboy work. NPCs stay authored modern people rather
than a chibi crowd. Their proportions, outfits, skin tones, hair,
scale, speed and routes vary in runtime and in the authored variants.

## Excluded conditional material

Quaternius packs were audited during curation. Pack pages and several
bundled license files state CC0, while the current Quaternius license
page states QAL v1.0 and prohibits standalone redistribution of the
assets. A public repository containing raw files is standalone
redistribution, so every Quaternius model was classified conditional
and excluded from shipping. This includes the T-Rex, Downtown City
MegaKit, Animated Men, Ultimate Guns, Rocket Launcher, Cars, Modular
Streets and Public Transport material. None of those files, and no
derivative that remains a standalone raw asset, is stored in this
repository.

Paid extra tiers, franchise lookalikes, CC BY, CC BY-NC, CC BY-SA,
GPL and license conflict assets also do not ship.
