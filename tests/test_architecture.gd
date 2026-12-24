extends "res://tests/test_harness.gd"
## Architecture suite. Run with:
##   godot --headless --path . --script tests/test_architecture.gd


func _init() -> void:
	_test_version_compare()
	_test_orientation_contract()
	_test_lighting_quality()
	_test_architecture()
	_test_realism_pass()
	_test_spec_assets()
	_test_edenfall_block()
	finish("ARCHITECTURE", 219)


func _test_version_compare() -> void:
	check(GameStateRules.VERSION == "0.12.0", "current version is 0.12.0")
	check(UpdateVersion.compare_versions("0.2.0", "0.2.0") == 0, "equal versions")
	check(UpdateVersion.compare_versions("v0.3.0", "0.2.0") == 1, "newer minor wins")
	check(UpdateVersion.compare_versions("0.2.0", "0.10.0") == -1,
		"numeric compare, not string compare")
	check(UpdateVersion.compare_versions("1.0.0", "0.9.9") == 1, "major wins")
	check(UpdateVersion.is_newer_version("v0.12.1", GameStateRules.VERSION),
		"patch release is an update")
	check(not UpdateVersion.is_newer_version("v0.12.0", GameStateRules.VERSION),
		"same release is not an update")
	check(not UpdateVersion.is_newer_version("v0.1.0", GameStateRules.VERSION),
		"older release is not an update")
	check(UpdateVersion.parse_version("v1.2") == [1, 2, 0], "short version pads")

func _test_orientation_contract() -> void:
	# Root cause of the 0.2.0 backward hero: GLB characters face +Z while
	# facing_yaw assumes a -Z root. The PI child yaw must make the visual
	# face agree with velocity for every move input and camera yaw.
	check_near(MovementRules.MODEL_CHILD_YAW, PI, "GLB child yaw correction is PI")
	check_near(MovementRules.WEAPON_CHILD_YAW, PI, "weapon child yaw correction is PI")
	check_near(MovementRules.MONSTER_MODEL_CHILD_YAW, 0.0, "monster child yaw is zero")
	var inputs := [Vector2(0, -1), Vector2(-1, 0), Vector2(0, 1),
		Vector2(1, 0), Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1),
		Vector2(1, 1)]
	var names := ["W", "A", "S", "D", "W+A", "W+D", "S+A", "S+D"]
	for cam_yaw in [0.0, 0.7, PI, -2.1, 3.0]:
		for i in inputs.size():
			var wish := MovementRules.wish_direction(inputs[i], cam_yaw)
			var visual := MovementRules.visual_forward(MovementRules.facing_yaw(wish))
			check(visual.dot(wish.normalized()) > 0.999,
				"visual face matches velocity for %s at cam yaw %.2f"
					% [names[i], cam_yaw])
		# Aiming: body faces the crosshair while strafing or backpedaling.
		var aim_visual := MovementRules.visual_forward(
			MovementRules.facing_yaw(MovementRules.camera_forward(cam_yaw)))
		check(aim_visual.dot(MovementRules.camera_forward(cam_yaw)) > 0.999,
			"aim face matches camera forward at yaw %.2f" % cam_yaw)
		check(MovementRules.locomotion_clip(true, Vector2(-1, 0), 4.0, false,
			false, false) == "StrafeLeft", "strafe left clip while aiming")
		check(MovementRules.locomotion_clip(true, Vector2(0, 1), 4.0, false,
			false, false) == "Backpedal", "backpedal clip while aiming")
	# Dash, jump and shoot clips win over locomotion.
	check(MovementRules.locomotion_clip(false, Vector2(0, -1), 9.0, false, true,
		false) == "Dash", "dash clip")
	check(MovementRules.locomotion_clip(false, Vector2(0, -1), 7.0, true, false,
		false) == "Jump", "jump clip")
	check(MovementRules.locomotion_clip(true, Vector2.ZERO, 0.0, false, false,
		true) == "Idle", "shooting still settles legs to Idle")
	check(MovementRules.upper_overlay_clip(true, true, false, false) == "Shoot",
		"shoot clip is an upper body overlay")
	# Monster visual forward follows its +Z root with no child flip.
	for yaw in [0.0, 1.2, PI, -0.8]:
		var visual := MovementRules.visual_forward(yaw, MovementRules.MONSTER_MODEL_CHILD_YAW)
		check(visual.dot(MovementRules.monster_forward(yaw)) > 0.999,
			"monster face matches root forward at yaw %.2f" % yaw)
	# Without the correction the face would oppose velocity. This is the
	# regression guard for the exact 0.2.0 bug.
	var broken := MovementRules.visual_forward(MovementRules.facing_yaw(Vector3(0, 0, -1)), 0.0)
	check(broken.dot(Vector3(0, 0, -1)) < -0.999,
		"uncorrected GLB face opposes W velocity, the old bug")

func _test_lighting_quality() -> void:
	var light: Dictionary = EnvironmentData.LIGHTING_PROFILE
	check(float(light["saturation"]) >= 0.95
		and float(light["saturation"]) <= 1.08,
		"saturation stays natural, not oversaturated")
	check(float(light["exposure"]) >= 0.9 and float(light["exposure"]) <= 1.1,
		"exposure stays natural, not washed")
	check(float(light["ambient_energy"]) > 0.25,
		"shade side stays readable")
	check(float(light["fog_density"]) < 0.0012, "fog stays light")
	var low := SettingsRules.quality_profile(0, "Android")
	var mid := SettingsRules.quality_profile(1, "Android")
	var high := SettingsRules.quality_profile(2, "Android")
	check(float(low["render_width_target"]) == 1440.0
		and float(mid["render_width_target"]) == 1600.0
		and float(high["render_width_target"]) == 1920.0,
		"Android render width targets are honest phone widths")
	check(float(high["render_width_temp"]) == 1600.0
		and float(high["render_width_emergency"]) == 1440.0,
		"Android High governor steps are 1600 then 1440")
	check(int(mid["msaa"]) == 0 and not bool(mid["glow"])
		and int(high["msaa"]) == 2 and bool(high["glow"]),
		"Android Medium has no MSAA or glow, High keeps both")
	check(int(low["shadow_mode"]) == 1 and int(mid["shadow_mode"]) == 1
		and int(high["shadow_mode"]) == 1,
		"Android shadows use two splits on every tier")
	check(float(low["particle_scale"]) < float(high["particle_scale"]),
		"particles scale with quality for Android")
	check(int(low["effect_cap"]) < int(high["effect_cap"]),
		"effect cap scales with quality")
	check(float(low["shadow_distance"]) == 55.0
		and float(high["shadow_distance"]) == 115.0,
		"Android shadow distance rises 55 to 115 by tier")
	# Render math: width cap wins on Poco, Infinix and Windows,
	# governor has room to fall, narrow viewports never upscale.
	for viewport in [2712.0, 2460.0, 1920.0]:
		for quality in 3:
			var profile := SettingsRules.quality_profile(quality, "Android")
			for level in 3:
				var scale := SettingsRules.render_scale(profile, viewport, level)
				var width := SettingsRules.governor_width(profile, level)
				check(scale <= 1.0 and absf(scale * viewport
					- minf(width, viewport)) < 1.0,
					"render width math q%d level%d viewport %d" % [quality, level, int(viewport)])
	check(SettingsRules.render_scale(high, 1280.0, 0) == 1.0,
		"narrow viewport renders native, never upscaled")
	# Governor: sustained slow frames reach emergency, vsync frames
	# with CPU headroom rise back, menu freezes the level.
	var gov := SettingsRules.governor_state_new()
	for i in 240:
		gov = SettingsRules.governor_step(gov, 41.7, 20.0, 1.0 / 60.0, true)
	check(int(gov["level"]) == 2, "governor reaches emergency under sustained 24 FPS")
	for i in 900:
		gov = SettingsRules.governor_step(gov, 16.7, 8.0, 1.0 / 60.0, true)
	check(int(gov["level"]) < 2, "governor rises back with CPU headroom")
	var frozen := SettingsRules.governor_state_new()
	frozen["level"] = 1
	for i in 300:
		frozen = SettingsRules.governor_step(frozen, 8.0, 4.0, 1.0 / 60.0, false)
	check(int(frozen["level"]) == 1, "governor level freezes in menu and pause")

func _test_architecture() -> void:
	var scene = load("res://scenes/main/main.tscn")
	check(scene != null, "main scene loads")
	var main = scene.instantiate()
	check(main.name == "Main", "scene root is Main")
	for child in ["World", "GUI", "Systems"]:
		check(main.has_node(child), "Main has %s" % child)
	for child in ["City", "PlayerController", "MonsterController", "NpcController",
			"WeaponManager", "DestructionManager", "TrafficManager", "EffectManager"]:
		check(main.has_node("World/" + child), "World has %s" % child)
	for child in ["HudController", "MenuController", "RadialWheel", "TouchController"]:
		check(main.has_node("GUI/" + child), "GUI has %s" % child)
	for child in ["GameState", "EventBus", "GameManager", "SaveManager",
			"SettingsManager", "AudioManager", "UpdateManager"]:
		check(main.has_node("Systems/" + child), "Systems has %s" % child)
	main.free()
	check(not FileAccess.file_exists("res://scripts/main.gd"), "old god object main is gone")
	check(not FileAccess.file_exists("res://scripts/game_rules.gd"), "old mixed rules file is gone")
	for path in ["res://core/game_manager.gd", "res://gameplay/player/player_movement.gd",
			"res://gameplay/monster/monster_ai.gd", "res://gameplay/npc/npc_factory.gd",
			"res://gameplay/weapons/weapon_data.gd", "res://gameplay/destruction/destruction_calculator.gd",
			"res://world/city/city_builder.gd", "res://world/traffic/traffic_manager.gd",
			"res://ui/hud/hud_controller.gd", "res://systems/save/save_manager.gd",
			"res://systems/updates/update_manager.gd", "res://factories/actor_factory.gd"]:
		check(FileAccess.file_exists(path), "module exists: %s" % path)
	check(GameStateRules.VERSION == "0.12.0", "version is 0.12.0")
	var old_save = SaveFormat.deserialize_run(
		JSON.stringify({"version": "0.3.0", "weapon_index": 2, "monster_hp": 3000.0}))
	check(String(old_save.get("version", "")) == "0.3.0", "0.3.0 save version is preserved")
	check(int(old_save.get("weapon_index", -1)) == 2, "0.3.0 save weapon index loads")


func _test_realism_pass() -> void:
	var rf = load("res://factories/realism_factory.gd")
	var asphalt: StandardMaterial3D = rf.asphalt_material()
	check(asphalt.albedo_texture != null, "asphalt uses albedo map")
	check(asphalt.normal_enabled and asphalt.normal_texture != null,
		"asphalt uses normal map")
	check(asphalt.roughness_texture != null, "asphalt uses roughness map")
	check(asphalt.uv1_triplanar and asphalt.uv1_world_triplanar,
		"asphalt uses world triplanar UV")
	var sidewalk: StandardMaterial3D = rf.sidewalk_material()
	check(sidewalk.albedo_texture != null and sidewalk.normal_texture != null,
		"sidewalk uses PBR maps")
	var sky: ShaderMaterial = rf.sky_material()
	check(sky.shader != null and sky.shader.code.contains("LIGHT0_DIRECTION"),
		"sky shader draws sun from light direction")
	check(sky.shader.code.contains("cloud"), "sky shader has drifting clouds")
	check(EnvironmentData.LIGHTING_PROFILE["fog_aerial_perspective"] > 0.2,
		"fog uses aerial perspective")
	check(EnvironmentData.act_time_of_day(6)["sun_pitch"]
		> EnvironmentData.act_time_of_day(0)["sun_pitch"],
		"act time of day lowers the sun")
	var env_source := FileAccess.get_file_as_string(
		"res://world/city/environment_generator.gd")
	check(env_source.contains("TONE_MAPPER_AGX"), "environment uses AgX tonemap")
	check(env_source.contains("FOG_MODE_DEPTH"), "environment uses depth fog")
	check(env_source.contains("ReflectionProbe"), "avenue reflection probes exist")
	check(env_source.contains("old canopy sine is gone"), "rigid canopy rocking is gone")
	check(env_source.contains("MarketFlameBillboards"),
		"market fire uses billboard flames")
	var mesh_source := FileAccess.get_file_as_string(
		"res://factories/mesh_factory.gd")
	check(mesh_source.contains("foliage_material"),
		"leaf materials use foliage wind shader")
	var actor_source := FileAccess.get_file_as_string(
		"res://factories/actor_factory.gd")
	check(actor_source.contains("FissureCrystal"),
		"weak points are fissure crystals")
	check(not actor_source.contains("MF.torus(node"),
		"weak point torus is gone")
	var low: Dictionary = SettingsRules.quality_profile(0, "Android")
	var high: Dictionary = SettingsRules.quality_profile(2, "Android")
	var desktop_high: Dictionary = SettingsRules.quality_profile(2, "Windows")
	check(int(low["reflection_probes"]) == 0
		and not bool(low["occlusion_culling"]),
		"Android Low skips probes and occlusion")
	check(int(high["reflection_probes"]) == 3
		and not bool(high["occlusion_culling"]),
		"Android High uses three probes and no occlusion culling")
	check(int(desktop_high["reflection_probes"]) == 5
		and bool(desktop_high["occlusion_culling"])
		and int(desktop_high["msaa"]) == 4,
		"Desktop High keeps five probes, occlusion and MSAA 4x")
	check(float(low["shadow_normal_bias"]) > float(high["shadow_normal_bias"]),
		"shadow normal bias scales by quality")
	var project := FileAccess.get_file_as_string("res://project.godot")
	check(project.contains("4.8"), "project features match Godot 4.8")
	check(project.contains("occlusion_culling/use_occlusion_culling=false"),
		"occlusion culling defaults off for safe first frame")
	check(project.contains("physics_interpolation=true"),
		"physics interpolation smooths low frame rate motion")
	var metrics = JSON.parse_string(FileAccess.get_file_as_string(
		"res://docs/asset_metrics.json"))
	check(String(metrics["version"]) == "0.12.0", "asset metrics synced")
	check(metrics["assets"].has("weapon_railgun"),
		"asset metrics include new weapons")


func _test_spec_assets() -> void:
	var metrics = JSON.parse_string(FileAccess.get_file_as_string("res://docs/asset_metrics.json"))
	var monster: Dictionary = metrics["assets"]["giant_monster"]
	for bone in ["neck1", "jaw_lower", "tail3", "leg_front_foot.L"]:
		check(bone in monster["bones"], "monster bone " + bone)
	for clip in ["Idle", "Walk", "Attack", "Death", "Roar", "Hurt", "Stagger", "Kneel", "TailSweep"]:
		check(monster["clips"].has(clip), "monster clip " + clip)
	check(int(monster["triangles"]) == 1380, "Cethiel monster triangle budget")
	check(String(monster.get("source", "")).contains("Cethiel"), "monster source is clean Cethiel")
	check("EvacuationBus" in metrics["assets"]["city_kit"]["objects"], "dedicated evacuation bus piece")


func _test_edenfall_block() -> void:
	var architecture: Dictionary = EnvironmentData.FINISH_PALETTE["architecture"]
	var sign: Dictionary = EnvironmentData.FINISH_PALETTE["sign"]
	check(float(architecture["emission"]) == 0.0,
		"architecture finish emission is zero")
	check(float(sign["emission"]) > 0.0 and float(sign["emission"]) < 0.8,
		"sign finish emission is controlled")
	var atlas := load("res://assets/textures/signage_atlas.png") as Texture2D
	check(atlas != null and atlas.get_width() == 2048
		and atlas.get_height() == 1024, "signage atlas is 2048 by 1024")
	var rf = load("res://factories/realism_factory.gd")
	var sign_material: StandardMaterial3D = rf.signage_material(5, 0.62)
	check(sign_material.uv1_scale.x < 0.25
		and sign_material.uv1_scale.y < 0.25,
		"signage UVs inset inside atlas cells")
	check(sign_material.uv1_offset.x > 0.25
		and sign_material.uv1_offset.y > 0.25,
		"signage UV offset selects the padded cell")
	check(EnvironmentData.act_time_of_day(0)["sun_pitch"] > -45.0,
		"Edenfall opens in late afternoon, not morning")
	check(float(EnvironmentData.act_time_of_day(6)["ambient"]) >= 0.30,
		"dusk ambient keeps rescue and weapons readable")
	var low := SettingsRules.quality_profile(0, "Android")
	var mid := SettingsRules.quality_profile(1, "Android")
	var high := SettingsRules.quality_profile(2, "Android")
	check(int(low["wet_reflection_tier"]) == 0
		and int(mid["wet_reflection_tier"]) == 1
		and int(high["wet_reflection_tier"]) == 2,
		"wet reflection tiers rise by quality")
	check(absf(SettingsRules.render_scale(low, 2712.0, 0) * 2712.0 - 1440.0) < 1.0,
		"Poco Low renders 1440 wide, floor cannot defeat the cap")
	check(absf(SettingsRules.render_scale(high, 2712.0, 0) * 2712.0 - 1920.0) < 1.0,
		"Poco High renders 1920 wide at target")
	check(absf(SettingsRules.render_scale(high, 2712.0, 2) * 2712.0 - 1440.0) < 1.0,
		"Poco High emergency floor is 1440 wide")
	# Texture import policy: signage stays lossless with limited
	# mips, PBR and model maps are VRAM compressed with mips.
	var signage_import := FileAccess.get_file_as_string(
		"res://assets/textures/signage_atlas.png.import")
	check(signage_import.contains("compress/mode=0")
		and signage_import.contains("mipmaps/generate=true")
		and signage_import.contains("mipmaps/limit=4"),
		"signage atlas lossless with mip limit 4")
	var asphalt_import := FileAccess.get_file_as_string(
		"res://assets/textures/Asphalt033_Color_512.jpg.import")
	check(asphalt_import.contains("compress/mode=2")
		and asphalt_import.contains("mipmaps/generate=true"),
		"triplanar PBR maps VRAM compressed with mips")
	var normal_import := FileAccess.get_file_as_string(
		"res://assets/textures/Asphalt033_NormalGL_512.jpg.import")
	check(normal_import.contains("compress/normal_map=1"),
		"normal maps carry the normal import flag")
	check(SettingsRules.fov_for_aspect(21.0 / 9.0, 68.0) < 68.0,
		"ultrawide FOV narrows edge stretch")
	check(SettingsRules.fov_for_aspect(4.0 / 3.0, 68.0) > 68.0,
		"narrow aspect FOV widens within guardrail")
	var env_source := FileAccess.get_file_as_string(
		"res://world/city/environment_generator.gd")
	check(env_source.contains("procedural dusk sky as the visible"),
		"procedural dusk sky is primary")
	check(env_source.contains("wet_reflection_tier_"),
		"environment toggles wet reflection tiers")
