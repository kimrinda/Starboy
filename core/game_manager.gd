class_name GameManager
extends Node

const City := preload("res://world/city/city_builder.gd")

var audio_manager: Node
var destruction_manager: Node
var effect_manager: Node
var environment_generator: Node
var hud_controller: Node
var menu_controller: Node
var monster_controller: Node
var monster_ai: Node
var monster_combat: Node
var monster_destruction: Node
var player_movement: Node
var npc_controller: Node
var npc_ai: Node
var player_state: Node
var projectile_system: Node
var radial_wheel_node: Node
var destruction_registry: Node
var save_manager: Node
var settings_manager: Node
var game_state: Node
var touch_controller: Node
var traffic_manager: Node
var weapon_manager: Node

var event_bus: Node

func setup(dependencies: Dictionary) -> void:
	event_bus = dependencies.get("events")
	audio_manager = dependencies["audio"]
	destruction_manager = dependencies["destruction"]
	effect_manager = dependencies["effects"]
	environment_generator = dependencies["environment"]
	hud_controller = dependencies["hud"]
	menu_controller = dependencies["menus"]
	monster_controller = dependencies["monster"]
	monster_ai = dependencies["monster_ai"]
	monster_combat = dependencies["monster_combat"]
	monster_destruction = dependencies.get("monster_destruction")
	player_movement = dependencies["movement"]
	npc_controller = dependencies["npc"]
	npc_ai = dependencies["npc_ai"]
	player_state = dependencies["player_state"]
	projectile_system = dependencies["projectiles"]
	radial_wheel_node = dependencies["radial"]
	destruction_registry = dependencies["registry"]
	save_manager = dependencies["save"]
	settings_manager = dependencies["settings"]
	game_state = dependencies["state"]
	touch_controller = dependencies["touch"]
	traffic_manager = dependencies["traffic"]
	weapon_manager = dependencies["weapons"]


func _show_menu() -> void:
	game_state.state = "menu"
	game_state.game_over = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_controller.menu_panel.visible = true
	menu_controller.pause_panel.visible = false
	menu_controller.settings_panel.visible = false
	menu_controller.help_panel.visible = false
	menu_controller.loading_panel.visible = false
	menu_controller.over_panel.visible = false
	hud_controller.hud_root.visible = false
	touch_controller.touch_root.visible = false
	if menu_controller.has_method("refresh_continue_button"):
		menu_controller.refresh_continue_button()
	else:
		menu_controller.continue_button.disabled = not save_manager._has_save()
		menu_controller.continue_button.text = "Continue" if save_manager._has_save() else "Continue (no save)"
	if audio_manager.has_method("set_music_state"):
		audio_manager.set_music_state("menu")

func _start_run(continue_run: bool) -> void:
	if game_state.state == "loading":
		return
	var save_data = save_manager._load_run_data() if continue_run else {}
	if continue_run and save_data.is_empty():
		hud_controller.show_message("No saved run found.", 2.0)
		return
	game_state.state = GameStateRules.pause_transition(game_state.state, "start")
	menu_controller.menu_panel.visible = false
	menu_controller.pause_panel.visible = false
	menu_controller.over_panel.visible = false
	menu_controller.loading_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var steps: Array = [
		["Repairing the avenue", func() -> void: _reset_city()],
		["Waking the city", func() -> void: _reset_actors()],
		["Restoring your run" if continue_run else "Spawning weapons",
			func() -> void:
				if continue_run:
					save_manager._apply_save(save_data)
				else:
					_reset_run_state()],
		["Final checks", func() -> void: destruction_manager._refresh_destruction()],
	]
	for i in steps.size():
		menu_controller.loading_label.text = String(steps[i][0]) + "..."
		menu_controller.loading_bar.value = float(i) / float(steps.size()) * 100.0
		await get_tree().process_frame
		await get_tree().process_frame
		(steps[i][1] as Callable).call()
	menu_controller.loading_bar.value = 100.0
	menu_controller.loading_label.text = "Ready"
	await get_tree().create_timer(0.25).timeout
	menu_controller.loading_panel.visible = false
	hud_controller.hud_root.visible = true
	game_state.state = GameStateRules.pause_transition(game_state.state, "loaded")
	touch_controller.set_touch_mode(touch_controller.touch_mode)
	if not touch_controller.touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud_controller.show_message("A giant monster is smashing down the avenue.\nBreak its fissure crystal, keep destruction under %d%%!" %
		int(DestructionCalculator.DESTRUCTION_LIMIT_PERCENT), 5.0)
	audio_manager.play_sound("alarm", -6.0)
	if audio_manager.has_method("set_music_state"):
		audio_manager.set_music_state("combat")
	if audio_manager.has_method("set_ambience_intensity"):
		audio_manager.set_ambience_intensity(0.35)
	monster_combat._monster_roar(0.8, "start")
	event_bus.run_started.emit(continue_run)
	save_manager._save_run()

func _reset_city() -> void:
	for entry in destruction_registry.destructibles:
		entry["damage"] = 0.0
		destruction_manager._apply_entry_visual(entry)
	if projectile_system.has_method("release_all_projectiles"):
		projectile_system.release_all_projectiles()
	else:
		for proj in projectile_system.projectiles:
			(proj["node"] as Node).queue_free()
		projectile_system.projectiles.clear()
	if effect_manager.has_method("release_all_effects"):
		effect_manager.release_all_effects()
	else:
		for effect in effect_manager.effects:
			(effect["node"] as Node).queue_free()
		effect_manager.effects.clear()

func _reset_actors() -> void:
	for car in traffic_manager.cars:
		var root: Node3D = car["root"]
		root.position = car["home_position"]
		root.rotation = Vector3(0.0, float(car["home_rotation"]), 0.0)
		root.scale = Vector3.ONE
		car["wrecked"] = false
		car["velocity"] = Vector3.ZERO
		car["current_speed"] = 0.0
		root.reset_physics_interpolation()
	for npc in npc_controller.npcs:
		var root: Node3D = npc["root"]
		root.position = npc["home_position"]
		root.rotation = Vector3.ZERO
		root.scale = Vector3.ONE * float(npc["scale"])
		root.visible = true
		npc["state"] = "walk"
		npc["counted"] = false
		npc["velocity"] = Vector3.ZERO
		npc["panic_timer"] = 0.0
		npc["timer"] = game_state.rng.randf_range(2.0, 10.0)
		npc["side"] = npc["home_side"]
		root.reset_physics_interpolation()
		npc_ai._npc_pick_target(npc, true)
	player_state.player.position = City.PLAYER_SPAWN
	player_state.player.rotation = Vector3.ZERO
	player_state.player.reset_physics_interpolation()
	monster_controller.monster_root.position = City.MONSTER_SPAWN
	monster_controller.monster_root.rotation = Vector3.ZERO
	monster_controller.monster_root.reset_physics_interpolation()
	monster_controller.invalidate_body_segments()

func _reset_run_state() -> void:
	game_state.elapsed = 0.0
	game_state.reset_run_progress()
	player_state.reset_run_state()
	monster_controller.reset_combat_state()
	player_state.player_hp = 100.0
	monster_controller.monster_hp = MonsterCombatRules.MONSTER_MAX_HP
	monster_controller.monster_state = "walk"
	monster_controller.leg_damage = 0.0
	monster_controller.staggers_done = 0
	monster_controller.kneel_timer = 0.0
	monster_controller.monster_target = {}
	monster_controller.monster_direction = 1.0
	monster_controller.wound_counts.clear()
	monster_controller.limp_timer = 0.0
	for decal in monster_controller.wound_decals:
		(decal as Node).queue_free()
	monster_controller.wound_decals.clear()
	npc_controller.npc_casualties = 0
	npc_controller.npc_rescued = 0
	npc_controller.npc_escaped = 0
	game_state.game_over = false
	game_state.won = false
	player_state.cam_yaw = 0.0
	player_state.cam_pitch = -0.16
	weapon_manager._reset_ammo()
	weapon_manager.equip_weapon(0, true)
	monster_controller._update_core_visual()
	for pickup in destruction_registry.pickups:
		var node: Node3D = pickup.get("node")
		if node != null:
			node.visible = true
			pickup["taken"] = false
			pickup["respawn_timer"] = 0.0

func _set_paused(paused: bool) -> void:
	if paused and game_state.state == "playing":
		game_state.state = GameStateRules.pause_transition(game_state.state, "pause")
		menu_controller.pause_panel.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		touch_controller.touch_fire = false
		radial_wheel_node._close_radial(false)
		save_manager._save_run()
	elif not paused and game_state.state == "paused":
		game_state.state = GameStateRules.pause_transition(game_state.state, "resume")
		menu_controller.pause_panel.visible = false
		if not touch_controller.touch_mode:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _open_settings(from: String) -> void:
	game_state.settings_return = from
	game_state.state = "settings"
	menu_controller.menu_panel.visible = false
	menu_controller.pause_panel.visible = false
	menu_controller.settings_panel.visible = true
	menu_controller._refresh_setting_controls()

func _close_settings() -> void:
	menu_controller.settings_panel.visible = false
	settings_manager._save_settings()
	if game_state.settings_return == "paused":
		game_state.state = "paused"
		menu_controller.pause_panel.visible = true
	else:
		_show_menu()

func _notification(what: int) -> void:
	if game_state == null:
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_manager._save_run()

func _handle_back() -> void:
	match game_state.state:
		"playing":
			_set_paused(true)
		"paused":
			_set_paused(false)
		"settings":
			_close_settings()
		"help":
			menu_controller.help_panel.visible = false
			_show_menu()


# --- Input -------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if game_state == null:
		return
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if radial_wheel_node.radial_open and not radial_wheel_node.radial_touch:
			radial_wheel_node.radial_offset += motion.relative
			radial_wheel_node._update_radial_highlight()
		elif game_state.state == "playing" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var sensitivity = player_movement.MOUSE_SENSITIVITY * float(settings_manager.settings["sensitivity"])
			player_state.cam_yaw -= motion.relative.x * sensitivity
			player_state.cam_pitch = clampf(player_state.cam_pitch - motion.relative.y * sensitivity,
				-0.95, 1.05)
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT \
				and game_state.state == "playing" \
				and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not touch_controller.touch_mode:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.keycode == KEY_TAB and game_state.state == "playing" and not touch_controller.touch_mode:
			if key.pressed and not key.echo:
				radial_wheel_node._open_radial(false)
			elif not key.pressed and radial_wheel_node.radial_open:
				radial_wheel_node._close_radial(true)
			get_viewport().set_input_as_handled()
			return
		if not key.pressed or key.echo:
			return
		match key.keycode:
			KEY_ESCAPE:
				_handle_back()
			KEY_1, KEY_2, KEY_3, KEY_4:
				if game_state.state == "playing":
					var index := WeaponData.shortcut_weapon_index(
						int(key.keycode) - int(KEY_1) + 1)
					if index >= 0:
						weapon_manager.equip_weapon(index)
			KEY_R:
				if game_state.state == "playing":
					weapon_manager._start_reload()
			KEY_T:
				if game_state.state == "playing":
					touch_controller.set_touch_mode(not touch_controller.touch_mode)
	elif event is InputEventScreenTouch:
		touch_controller._handle_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		touch_controller._handle_drag(event as InputEventScreenDrag)

func _physics_process(delta: float) -> void:
	if game_state == null:
		return
	if game_state.state == "over":
		monster_ai._update_monster(delta)
		effect_manager._update_effects(delta)
		destruction_manager._update_destruction_fx(delta)
		return
	if game_state.state != "playing":
		return
	game_state.elapsed += delta
	game_state.autosave_timer += delta
	if game_state.autosave_timer > 6.0:
		game_state.autosave_timer = 0.0
		save_manager._save_run()
	player_movement._update_player(delta)
	_update_pickups(delta)
	monster_ai._update_monster(delta)
	# Resolve leg contact after the monster moves too, so a walking
	# leg cannot overlap the hero for a rendered frame.
	player_movement._apply_actor_collision()
	if monster_destruction != null:
		monster_destruction._resolve_leg_contacts(delta)
	traffic_manager._update_cars(delta)
	npc_controller._update_npcs(delta)
	projectile_system._update_projectiles(delta)
	effect_manager._update_effects(delta)
	destruction_manager._update_destruction_fx(delta)
	weapon_manager._update_combat(delta)

func _process(delta: float) -> void:
	if game_state == null:
		return
	if game_state.state in ["menu", "settings", "help"]:
		game_state.menu_orbit += delta * 0.07
		var center := City.PLAZA_POSITION + Vector3(0.0, 2.0, 0.0)
		var menu_cam := center + Vector3(sin(game_state.menu_orbit) * 26.0, 9.0,
			cos(game_state.menu_orbit) * 26.0)
		player_state.camera.global_position = menu_cam
		player_state.camera.look_at(center + Vector3(0.0, 1.0, -18.0), Vector3.UP)
		player_state.camera.fov = 58.0
		environment_generator._animate_idle_world(delta)
	elif game_state.state in ["playing", "paused", "over", "loading"]:
		if game_state.state == "playing":
			var look := Vector2(
				Input.get_joy_axis(0, JOY_AXIS_RIGHT_X),
				Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
			if look.length() > 0.18 and not radial_wheel_node.radial_open:
				var sensitivity := float(settings_manager.settings["sensitivity"])
				player_state.cam_yaw -= look.x * delta * 2.4 * sensitivity
				player_state.cam_pitch = clampf(player_state.cam_pitch - look.y * delta * 1.8 * sensitivity,
					-0.95, 1.05)
		player_movement._update_camera(delta)
	environment_generator._update_world_dressing(delta)
	hud_controller._update_hud(delta)
	if hud_controller.message_timer > 0.0:
		hud_controller.message_timer -= delta
		if hud_controller.message_timer <= 0.0:
			hud_controller.message_label.visible = false


## Wind sway on tree canopies and contact shadows tracking their owners.

func _end_game(player_won: bool) -> void:
	if game_state.game_over:
		return
	game_state.game_over = true
	game_state.won = player_won
	game_state.state = GameStateRules.pause_transition("playing", "finish")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	touch_controller.touch_fire = false
	radial_wheel_node._close_radial(false)
	save_manager._clear_save()
	var minutes := int(game_state.elapsed) / 60
	var seconds := int(game_state.elapsed) % 60
	menu_controller.over_title.text = "CITY SAVED!" if game_state.won else "THE CITY IS RUINED"
	menu_controller.over_title.add_theme_color_override("font_color",
		Color(0.55, 1.0, 0.6) if game_state.won else Color(1.0, 0.45, 0.35))
	menu_controller.over_stats.text = "Destruction: %.1f%% of %d%% limit\nPeople: %d casualties, %d rescued, %d escaped\nTime: %d:%02d" % [
		destruction_manager.destruction_percent, int(DestructionCalculator.DESTRUCTION_LIMIT_PERCENT),
		npc_controller.npc_casualties, npc_controller.npc_rescued, npc_controller.npc_escaped, minutes, seconds]
	var grade := GameStateRules.run_grade(
		destruction_manager.destruction_percent, npc_controller.npc_casualties,
		npc_controller.npc_rescued, game_state.elapsed, game_state.deaths,
		game_state.checkpoint_restores)
	if menu_controller.has_method("show_run_results"):
		menu_controller.show_run_results({
			"won": game_state.won,
			"destruction_percent": destruction_manager.destruction_percent,
			"npc_rescued": npc_controller.npc_rescued,
			"npc_escaped": npc_controller.npc_escaped,
			"npc_casualties": npc_controller.npc_casualties,
			"staggers_done": monster_controller.staggers_done,
			"timer": game_state.elapsed,
			"monster_hp_fraction": clampf(monster_controller.monster_hp
				/ MonsterCombatRules.MONSTER_MAX_HP, 0.0, 1.0),
			"build": hud_controller.current_build() if hud_controller.has_method("current_build") else {},
			"score": game_state.score, "grade": grade,
			"chosen_rewards": game_state.chosen_rewards.duplicate(),
		})
	else:
		menu_controller.over_panel.visible = true
	if event_bus != null:
		event_bus.run_ended.emit(game_state.won)
	if game_state.won:
		audio_manager.play_sound("core_hit", -2.0, 0.8)
	else:
		monster_combat._monster_roar(0.9, "defeat")


## City pickups are tactical route rewards: ammo in alleys, health near
## shelters, score stars on decks. They respawn slowly so a long run
## always has a reason to move, never a farm loop.
func _update_pickups(delta: float) -> void:
	if player_state.player == null:
		return
	var player_pos: Vector3 = player_state.player.global_position
	for pickup in destruction_registry.pickups:
		var node: Node3D = pickup.get("node")
		if node == null:
			continue
		if bool(pickup.get("taken", false)):
			pickup["respawn_timer"] = float(pickup.get("respawn_timer", 0.0)) - delta
			if float(pickup["respawn_timer"]) <= 0.0:
				pickup["taken"] = false
				node.visible = true
			continue
		node.rotate_y(delta * 1.8)
		if player_pos.distance_to(node.global_position) > 2.6:
			continue
		pickup["taken"] = true
		pickup["respawn_timer"] = 75.0
		node.visible = false
		var kind := String(pickup.get("kind", "ammo"))
		match kind:
			"health":
				player_state.player_hp = minf(player_state.player_hp + 35.0,
					float(player_state.max_hp) if "max_hp" in player_state else 100.0)
				hud_controller.show_message("Field kit: health restored.", 2.0)
			"reward":
				game_state.add_score(250)
				hud_controller.show_message("Star cache: +250 score.", 2.0)
			_:
				weapon_manager.grant_ammo(0.65, true)
		if audio_manager.has_method("play_at"):
			audio_manager.play_at("unlock", node.global_position, -10.0, 1.0, 1)
		else:
			audio_manager.play_sound("unlock", -10.0)
