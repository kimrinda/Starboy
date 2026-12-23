extends Node3D
## Composition root. Main owns the scene tree shape and wires sibling
## modules together through one dependency dictionary. Gameplay rules,
## state, and presentation live in the modules below, not here. The
## ancestor mediates sibling communication, per Godot scene organization
## guidance, so modules never reach sideways through the tree.

var dependencies: Dictionary = {}


func _ready() -> void:
	dependencies = {
		"state": $Systems/GameState,
		"events": $Systems/EventBus,
		"manager": $Systems/GameManager,
		"save": $Systems/SaveManager,
		"settings": $Systems/SettingsManager,
		"audio": $Systems/AudioManager,
		"updates": $Systems/UpdateManager,
		"city": $World/City,
		"environment": $World/EnvironmentGenerator,
		"player": $World/PlayerController,
		"movement": $World/PlayerMovement,
		"player_combat": $World/PlayerCombat,
		"player_state": $World/PlayerState,
		"monster": $World/MonsterController,
		"monster_ai": $World/MonsterAI,
		"monster_combat": $World/MonsterCombat,
		"monster_destruction": $World/MonsterDestruction,
		"npc": $World/NpcController,
		"npc_ai": $World/NpcAI,
		"npc_navigation": $World/NpcNavigation,
		"weapons": $World/WeaponManager,
		"projectiles": $World/ProjectileSystem,
		"destruction": $World/DestructionManager,
		"registry": $World/DestructionRegistry,
		"traffic": $World/TrafficManager,
		"effects": $World/EffectManager,
		"hud": $GUI/HudController,
		"menus": $GUI/MenuController,
		"radial": $GUI/RadialWheel,
		"touch": $GUI/TouchController,
	}
	for module in dependencies.values():
		if module.has_method("setup"):
			module.setup(dependencies)
	_build_world()
	if await _run_capture_if_requested():
		return
	dependencies["manager"]._show_menu()
	dependencies["updates"]._check_for_updates()


func _exit_tree() -> void:
	MeshFactory.release_city_kit_template()


func _build_world() -> void:
	# Build order matches the 0.3.0 entry point exactly: settings and
	# audio first, then environment and city, actors, pools, and UI.
	dependencies["settings"]._load_settings()
	dependencies["audio"].configure(dependencies["settings"].settings)
	dependencies["audio"]._setup_audio_buses()
	dependencies["environment"]._build_environment()
	var city_data: Dictionary = dependencies["city"].build_city()
	var registry: Node = dependencies["registry"]
	registry.destructibles = city_data.get("destructibles", [])
	registry.obstacles = city_data.get("obstacles", [])
	registry.building_boxes = city_data.get("building_boxes", [])
	registry.crosswalks = city_data.get("crosswalks", registry.crosswalks)
	for field in ["zones", "objectives", "protect_targets", "shelters",
			"rescue_exits", "doors", "pickups", "event_props",
			"traffic_lights", "rooftop_routes", "alleys", "buildings"]:
		registry.set(field, city_data.get(field, []))
	dependencies["player"]._build_player()
	dependencies["monster"]._build_monster()
	dependencies["traffic"]._build_traffic()
	dependencies["npc"]._build_npcs()
	dependencies["destruction"]._prepare_destructibles()
	dependencies["audio"].build_pool()
	dependencies["effects"]._build_pools()
	dependencies["hud"]._build_hud()
	dependencies["menus"]._build_menus()
	dependencies["weapons"]._reset_ammo()
	dependencies["weapons"].equip_weapon(0, true)
	dependencies["settings"]._apply_settings()
	dependencies["destruction"]._refresh_destruction()


## Staging capture used for parity screenshots. Software rendering only,
## never device proof. Returns true when a capture ran and quit is queued.
func _run_capture_if_requested() -> bool:
	var capture_path := ""
	var capture_view := "front"
	var capture_quality := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture_path = arg.trim_prefix("--capture=")
		elif arg.begins_with("--capture-view="):
			capture_view = arg.trim_prefix("--capture-view=")
		elif arg.begins_with("--capture-quality="):
			capture_quality = clampi(int(arg.trim_prefix(
				"--capture-quality=")), 0, 2)
	if capture_path == "":
		return false
	if capture_quality >= 0:
		dependencies["settings"].settings["quality"] = capture_quality
		dependencies["settings"]._apply_settings()
	var state: Node = dependencies["state"]
	var player_state: Node = dependencies["player_state"]
	var monster: Node = dependencies["monster"]
	state.state = "playing"
	dependencies["menus"].menu_panel.visible = false
	dependencies["hud"].hud_root.visible = capture_view in ["hud", "radial", "aim"]
	monster.monster_root.position = Vector3(0.0, 0.0, -34.0)
	monster.monster_root.rotation.y = 0.0
	player_state.player.position = Vector3(2.5, 0.2, 10.0)
	match capture_view:
		"back":
			player_state.cam_yaw = PI
		"left":
			player_state.cam_yaw = PI * 0.5
		"right":
			player_state.cam_yaw = -PI * 0.5
		"weapon":
			player_state.cam_yaw = 0.35
			player_state.player.position = Vector3(0.0, 0.2, -14.0)
		"monster":
			player_state.cam_yaw = 0.0
			player_state.player.position = Vector3(6.0, 0.2, -2.0)
		"roar":
			player_state.cam_yaw = 0.0
			player_state.player.position = Vector3(7.0, 0.2, -4.0)
		"hud", "radial", "aim":
			player_state.cam_yaw = 0.12
			player_state.player.position = Vector3(2.5, 0.2, 18.0)
		"fountain":
			player_state.cam_yaw = 0.22
			player_state.player.position = Vector3(4.8, 0.2, 57.5)
			monster.monster_root.position = Vector3(0.0, 0.0, -72.0)
		"vehicle":
			player_state.cam_yaw = -0.55
			player_state.player.position = Vector3(-4.5, 0.2, 58.0)
			monster.monster_root.position = Vector3(0.0, 0.0, -72.0)
		"locomotion":
			player_state.cam_yaw = 0.18
			player_state.player.position = Vector3(3.0, 0.2, 24.0)
			monster.monster_root.position = Vector3(-2.0, 0.0, -8.0)
		"contact":
			player_state.cam_yaw = -0.55
			player_state.player.position = Vector3(-2.0, 0.2, 16.0)
			monster.monster_root.position = Vector3(6.9, 0.0, -6.0)
		"road":
			player_state.cam_yaw = 0.30
			player_state.player.position = Vector3(-3.5, 0.2, 22.0)
			monster.monster_root.position = Vector3(0.0, 0.0, -80.0)
		"sky":
			player_state.cam_yaw = -0.45
			player_state.player.position = Vector3(0.0, 0.2, 30.0)
			monster.monster_root.position = Vector3(0.0, 0.0, -90.0)
		"fire":
			player_state.cam_yaw = -0.85
			player_state.player.position = Vector3(4.0, 0.2, 8.0)
			monster.monster_root.position = Vector3(0.0, 0.0, -80.0)
		"vfx":
			player_state.cam_yaw = 0.10
			player_state.player.position = Vector3(-3.0, 0.2, 20.0)
			monster.monster_root.position = Vector3(0.0, 0.0, -40.0)
		"edenfall":
			player_state.cam_yaw = 0.04
			player_state.player.position = Vector3(1.7, 0.2, 22.0)
			monster.monster_root.position = Vector3(-1.2, 0.0, -36.0)
		"destruction":
			player_state.cam_yaw = -0.55
			player_state.player.position = Vector3(-4.0, 0.2, 18.0)
			monster.monster_root.position = Vector3(6.9, 0.0, -6.0)
		_:
			player_state.cam_yaw = 0.08
	player_state.cam_pitch = 0.42 if capture_view == "sky" else (-0.38 if capture_view == "road" else (0.22 if capture_view == "monster" else (0.10 if capture_view == "edenfall" else -0.05)))
	player_state.player.rotation.y = MovementRules.facing_yaw(
		MovementRules.camera_forward(player_state.cam_yaw))
	if capture_view == "edenfall":
		# Freeze ambient simulation during the camera settle so a
		# traffic car cannot drive through the fixed staging camera.
		# Camera update still runs in paused state.
		state.state = "paused"
		player_state.camera_rig.global_position = Vector3(2.5, 1.15, 28.4)
	await get_tree().create_timer(1.2).timeout
	if capture_view not in ["fountain", "vehicle", "locomotion", "contact", "road", "sky", "fire", "vfx", "destruction", "edenfall"]:
		monster.monster_root.position = Vector3(0.0, 0.0, -34.0)
	monster.monster_root.rotation = Vector3.ZERO
	monster.monster_target = {}
	if capture_view in ["hud", "radial", "aim"]:
		dependencies["hud"].hud_root.visible = true
		dependencies["hud"]._update_hud(0.016)
		if capture_view == "radial":
			dependencies["radial"]._open_radial(false)
		if capture_view == "aim":
			player_state.aiming = true
			dependencies["touch"].touch_aim = true
			dependencies["weapons"].equip_weapon(3, true)
			dependencies["hud"]._update_hud(0.016)
		await get_tree().create_timer(0.25).timeout
	elif capture_view == "edenfall":
		# Fixed Edenfall staging: dusk avenue, wet streaks, signage,
		# fleeing citizens, adult traffic and Cethiel silhouette.
		# Software rendering only, never device proof.
		dependencies["environment"].set_act_time_of_day(2, true)
		ActorFactory.play_clip(monster.monster, "Walk", 0.8)
		(monster.monster["anim_tree"] as AnimationTree).advance(0.42)
		var npc_spots := [
			[Vector3(-7.8, 0.1, 8.0), PI * 0.92],
			[Vector3(8.6, 0.1, 2.0), PI * 1.08],
			[Vector3(-10.8, 0.1, -8.0), PI],
			[Vector3(11.2, 0.1, 13.0), PI * 0.88],
		]
		for i in mini(npc_spots.size(), dependencies["npc"].npcs.size()):
			var npc_parts: Dictionary = dependencies["npc"].npcs[i]
			var npc_root: Node3D = npc_parts["root"]
			npc_root.position = npc_spots[i][0]
			npc_root.rotation.y = float(npc_spots[i][1])
			npc_root.visible = true
			ActorFactory.play_clip(npc_parts, "Panic", 1.0)
			(npc_parts["anim_tree"] as AnimationTree).advance(0.28 + float(i) * 0.07)
		for car_spec in [
				[Color(0.36, 0.42, 0.50), 0, Vector3(-5.7, 0.05, -14.0), 0.04],
				[Color(0.55, 0.48, 0.34), 1, Vector3(6.9, 0.05, -3.0), PI - 0.05],
				[Color(0.48, 0.52, 0.55), 3, Vector3(-2.6, 0.05, -25.0), -0.08]]:
			var capture_car: Dictionary = VehicleController.build_car(
				self, car_spec[0], int(car_spec[1]))
			var car_root: Node3D = capture_car["root"]
			car_root.position = car_spec[2]
			car_root.rotation.y = float(car_spec[3])
		state.state = "paused"
		await get_tree().create_timer(0.35).timeout
	elif capture_view == "vehicle":
		var capture_car: Dictionary = VehicleController.build_car(self,
			Color(0.95, 0.65, 0.08), 1)
		var car_root: Node3D = capture_car["root"]
		car_root.position = Vector3(2.8, 0.05, 52.0)
		car_root.rotation.y = 0.55
		for wheel in capture_car["front_wheels"]:
			(wheel as Node3D).rotation.y = -0.38
		for wheel in capture_car["wheels"]:
			(wheel as Node3D).rotation.x = 0.7
		state.state = "paused"
		await get_tree().create_timer(0.25).timeout
	elif capture_view == "locomotion":
		state.state = "paused"
		ActorFactory.play_clip(player_state.player_parts, "Run", 1.0)
		ActorFactory.play_clip(monster.monster, "Walk", 1.0)
		var npc_parts: Dictionary = dependencies["npc"].npcs[0]
		var npc_root: Node3D = npc_parts["root"]
		npc_root.position = Vector3(6.2, 0.1, 18.0)
		npc_root.rotation.y = PI
		npc_root.visible = true
		ActorFactory.play_clip(npc_parts, "Panic", 1.0)
		for parts in [player_state.player_parts, monster.monster, npc_parts]:
			(parts["anim_tree"] as AnimationTree).advance(0.34)
		await get_tree().create_timer(0.25).timeout
	elif capture_view == "contact":
		# Staging proof of contact gated destruction: stance, facing,
		# attack pose at impact time, then the real execute path.
		monster.monster_root.position = Vector3(6.9, 0.0, -6.0)
		monster.monster_root.rotation.y = PI * 0.5
		ActorFactory.play_clip(monster.monster, "Attack", 1.0)
		var contact_runtime: Node = monster.monster.get("rig_runtime", null)
		if contact_runtime != null:
			contact_runtime._update_blend(0.35)
		(monster.monster["anim_tree"] as AnimationTree).advance(1.25)
		var building_entry: Dictionary = {}
		for entry in dependencies["registry"].destructibles:
			if String(entry.get("kind", "")) == "building" \
					and float(entry.get("position", Vector3.ZERO).x) > 0.0 \
					and absf(float(entry.get("position", Vector3.ZERO).z) + 6.0) < 14.0:
				building_entry = entry
				break
		if not building_entry.is_empty():
			var building_pos: Vector3 = dependencies["destruction"] \
				._entry_position(building_entry)
			monster.monster_root.position = Vector3(6.9, 0.0, building_pos.z)
			player_state.player.position = Vector3(-3.0, 0.2, building_pos.z - 30.0)
			player_state.cam_yaw = PI - 0.12
			dependencies["monster_destruction"]._execute_smash(
				{"entry": building_entry})
		state.state = "paused"
		await get_tree().create_timer(0.3).timeout
	elif capture_view == "fountain":
		state.state = "paused"
		await get_tree().create_timer(0.35).timeout
	if capture_view == "weapon":
		dependencies["weapons"].equip_weapon(0, true)
		dependencies["player_combat"]._fire_weapon(WeaponData.weapon(0))
		await get_tree().create_timer(0.35).timeout
	elif capture_view == "monster":
		dependencies["monster_combat"]._damage_monster(90.0, "head",
			monster.monster_root.position + Vector3(1.2, 15.0, 6.5))
		state.state = "paused"
		await get_tree().create_timer(0.2).timeout
	elif capture_view == "roar":
		dependencies["monster_combat"]._monster_roar(1.0, "capture")
		await get_tree().create_timer(0.45).timeout
		monster.monster_root.rotation = Vector3.ZERO
		state.state = "paused"
	elif capture_view == "vfx":
		var effects: Node = dependencies["effects"]
		var blast := Vector3(0.0, 2.2, -2.0)
		effects.burst_kind("fire", blast, Vector3.UP, 1.5)
		effects.burst_kind("dust", blast, Vector3.UP, 1.4)
		effects.burst_kind("sparks", blast, Vector3.UP, 1.3)
		effects.burst_kind("debris", blast, Vector3.UP, 1.2)
		effects._spawn_effect("fireball", blast, Color(1.0, 0.55, 0.15), 3.2, 0.9)
		effects._spawn_effect("shockwave", Vector3(0.0, 0.15, -2.0),
			Color(0.9, 0.8, 0.65, 0.7), 9.0, 0.8)
		effects._spawn_effect("smoke", blast + Vector3(0.0, 2.4, 0.0),
			Color(0.32, 0.31, 0.31, 0.75), 3.6, 1.6)
		effects._spawn_effect("scorch", Vector3(0.0, 0.08, -2.0),
			Color(0.04, 0.035, 0.03, 0.8), 4.2, 6.0)
		await get_tree().create_timer(0.28).timeout
		state.state = "paused"
	elif capture_view == "destruction":
		var ruined: Dictionary = {}
		for entry in dependencies["registry"].destructibles:
			if String(entry.get("kind", "")) == "building" \
					and float(entry.get("position", Vector3.ZERO).x) > 0.0 \
					and absf(float(entry.get("position", Vector3.ZERO).z) + 6.0) < 14.0:
				ruined = entry
				break
		if not ruined.is_empty():
			var destruction: Node = dependencies["destruction"]
			ruined["damage"] = 1.0
			ruined["visual_damage"] = 1.0
			destruction._apply_entry_visual(ruined)
			destruction._spawn_collapse_plume(ruined, 1.0)
			var ruined_pos: Vector3 = destruction._entry_position(ruined)
			player_state.player.position = Vector3(-8.0, 0.2, ruined_pos.z + 20.0)
			player_state.cam_yaw = -0.47
			player_state.cam_pitch = 0.10
			monster.monster_root.position = Vector3(0.0, 0.0, ruined_pos.z - 75.0)
		await get_tree().create_timer(0.35).timeout
		state.state = "paused"
	elif capture_view == "sequence":
		# Scripted staging sequence, not device gameplay proof.
		var building_entry: Dictionary = {}
		for entry in dependencies["registry"].destructibles:
			if String(entry.get("kind", "")) == "building" and float(entry.get("position", Vector3.ZERO).x) > 0.0 and absf(float(entry.get("position", Vector3.ZERO).z) + 6.0) < 14.0:
				building_entry = entry
				break
		var building_z := -6.0
		if not building_entry.is_empty():
			building_z = dependencies["destruction"]._entry_position(building_entry).z
		state.state = "paused"
		for frame in 56:
			var t := float(frame) * 0.2
			if frame < 16:
				player_state.player.position = Vector3(6.0, 0.2, -2.0)
				player_state.cam_yaw = 0.12
				player_state.cam_pitch = 0.10
				monster.monster_root.position = Vector3(0.0, 0.0, lerpf(-52.0, -30.0, float(frame) / 15.0))
				monster.monster_root.rotation.y = 0.0
				monster.ground_speed = 4.4
				ActorFactory.play_clip(monster.monster, "Walk", 0.85)
			elif frame < 28:
				player_state.player.position = Vector3(-3.0, 0.2, building_z - 30.0)
				player_state.cam_yaw = PI - 0.12
				player_state.cam_pitch = 0.08
				monster.monster_root.position = Vector3(6.9, 0.0, building_z)
				monster.monster_root.rotation.y = PI * 0.5
				monster.ground_speed = 0.0
				if frame == 16:
					ActorFactory.play_clip(monster.monster, "Attack", 1.0)
				if frame == 22 and not building_entry.is_empty():
					dependencies["monster_destruction"]._execute_smash({"entry": building_entry, "clip": "Attack_Swipe_R"})
			elif frame < 42:
				player_state.player.position = Vector3(6.0, 0.2, -2.0)
				player_state.cam_yaw = 0.12
				player_state.cam_pitch = 0.10
				monster.monster_root.position = Vector3(0.0, 0.0, -34.0)
				monster.monster_root.rotation.y = 0.0
				monster.ground_speed = 0.0
				if frame == 28:
					ActorFactory.play_clip(monster.monster, "Idle", 1.0)
					dependencies["weapons"].equip_weapon(0, true)
				if frame == 31:
					var hit: Vector3 = monster.monster_root.position + Vector3(0.0, 7.2, 7.4)
					dependencies["effects"].burst_kind("fire", hit, Vector3.UP, 1.6)
					dependencies["effects"].burst_kind("sparks", hit)
					dependencies["monster_combat"]._damage_monster(180.0, "core", hit, "bazooka", "core")
					monster.monster_hurt_timer = 0.55
			else:
				player_state.player.position = Vector3(7.0, 0.2, -4.0)
				player_state.cam_yaw = 0.18
				player_state.cam_pitch = 0.08
				monster.monster_root.position = Vector3(0.0, 0.0, -34.0)
				monster.monster_root.rotation.y = 0.35
				if frame == 42:
					monster.monster_state = "dead"
					ActorFactory.play_clip(monster.monster, "Death", 1.0)
			monster.monster_target = {}
			(monster.monster["anim_tree"] as AnimationTree).advance(0.2)
			await get_tree().create_timer(0.05).timeout
			await RenderingServer.frame_post_draw
			var seq_image := get_viewport().get_texture().get_image()
			seq_image.save_png(capture_path + ("_%03d.png" % frame))
		get_tree().quit()
		return true
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(capture_path)
	get_tree().quit()
	return true
