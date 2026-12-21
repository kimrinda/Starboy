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
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture_path = arg.trim_prefix("--capture=")
		elif arg.begins_with("--capture-view="):
			capture_view = arg.trim_prefix("--capture-view=")
	if capture_path == "":
		return false
	var state: Node = dependencies["state"]
	var player_state: Node = dependencies["player_state"]
	var monster: Node = dependencies["monster"]
	state.state = "playing"
	dependencies["menus"].menu_panel.visible = false
	dependencies["hud"].hud_root.visible = false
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
		_:
			player_state.cam_yaw = 0.08
	player_state.cam_pitch = -0.05
	player_state.player.rotation.y = MovementRules.facing_yaw(
		MovementRules.camera_forward(player_state.cam_yaw))
	await get_tree().create_timer(1.2).timeout
	monster.monster_root.position = Vector3(0.0, 0.0, -34.0)
	monster.monster_root.rotation = Vector3.ZERO
	monster.monster_target = {}
	if capture_view == "weapon":
		dependencies["weapons"].equip_weapon(0, true)
		dependencies["player_combat"]._fire_weapon(WeaponData.weapon(0))
		await get_tree().create_timer(0.35).timeout
	elif capture_view == "monster":
		dependencies["monster_combat"]._damage_monster(90.0, "head",
			monster.monster_root.position + Vector3(1.2, 25.6, 2.2))
		state.state = "paused"
		await get_tree().create_timer(0.2).timeout
	elif capture_view == "roar":
		dependencies["monster_combat"]._monster_roar(1.0, "capture")
		await get_tree().create_timer(0.45).timeout
		monster.monster_root.rotation = Vector3.ZERO
		state.state = "paused"
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(capture_path)
	get_tree().quit()
	return true
