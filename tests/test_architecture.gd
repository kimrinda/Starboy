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
	finish("ARCHITECTURE", 180)


func _test_version_compare() -> void:
	check(GameStateRules.VERSION == "0.11.0", "current version is 0.11.0")
	check(UpdateVersion.compare_versions("0.2.0", "0.2.0") == 0, "equal versions")
	check(UpdateVersion.compare_versions("v0.3.0", "0.2.0") == 1, "newer minor wins")
	check(UpdateVersion.compare_versions("0.2.0", "0.10.0") == -1,
		"numeric compare, not string compare")
	check(UpdateVersion.compare_versions("1.0.0", "0.9.9") == 1, "major wins")
	check(UpdateVersion.is_newer_version("v0.11.1", GameStateRules.VERSION),
		"patch release is an update")
	check(not UpdateVersion.is_newer_version("v0.11.0", GameStateRules.VERSION),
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
	var low := SettingsRules.quality_profile(0)
	var mid := SettingsRules.quality_profile(1)
	var high := SettingsRules.quality_profile(2)
	check(float(low["scaling"]) < float(mid["scaling"])
		and float(mid["scaling"]) <= float(high["scaling"]),
		"render scaling rises with quality")
	check(float(low["particle_scale"]) < float(high["particle_scale"]),
		"particles scale with quality for Android")
	check(int(low["effect_cap"]) < int(high["effect_cap"]),
		"effect cap scales with quality")
	check(float(low["shadow_distance"]) > 60.0,
		"low quality keeps shadows at shorter range")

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
	check(GameStateRules.VERSION == "0.11.0", "version is 0.11.0")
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
	var low: Dictionary = SettingsRules.quality_profile(0)
	var high: Dictionary = SettingsRules.quality_profile(2)
	check(int(low["reflection_probes"]) == 0
		and not bool(low["occlusion_culling"]),
		"Android Low skips probes and occlusion")
	check(int(high["reflection_probes"]) == 5
		and bool(high["occlusion_culling"]),
		"High enables probes and occlusion")
	check(float(low["shadow_normal_bias"]) > float(high["shadow_normal_bias"]),
		"shadow normal bias scales by quality")
	var project := FileAccess.get_file_as_string("res://project.godot")
	check(project.contains("4.8"), "project features match Godot 4.8")
	check(project.contains("occlusion_culling/use_occlusion_culling=true"),
		"occlusion culling system enabled")
	var metrics = JSON.parse_string(FileAccess.get_file_as_string(
		"res://docs/asset_metrics.json"))
	check(String(metrics["version"]) == "0.11.0", "asset metrics synced")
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
	var low := SettingsRules.quality_profile(0)
	var mid := SettingsRules.quality_profile(1)
	var high := SettingsRules.quality_profile(2)
	check(int(low["wet_reflection_tier"]) == 0
		and int(mid["wet_reflection_tier"]) == 1
		and int(high["wet_reflection_tier"]) == 2,
		"wet reflection tiers rise by quality")
	var capped := SettingsRules.render_scale(low, 2400.0)
	check(capped >= float(low["scale_floor"])
		and capped < float(low["scaling"]),
		"width cap lowers scale without breaking the floor")
	check(SettingsRules.adaptive_scale(mid, 1920.0, 0.92, 24.0, 0.5, 0.0) < 0.92,
		"adaptive scale drops fast under slow frames")
	check(SettingsRules.adaptive_scale(mid, 1920.0, 0.80, 12.0, 0.0, 4.0) > 0.80,
		"adaptive scale rises only after sustained fast frames")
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
