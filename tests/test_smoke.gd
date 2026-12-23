extends SceneTree
## Runtime smoke: boot the real scene, start a run, force the first
## reward, save and reload state, then quit. Headless software rendering
## only, never device proof.

var failures := 0
var checks := 0


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", label)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene: PackedScene = load("res://scenes/main/main.tscn")
	check(scene != null, "main scene loads")
	var main: Node = scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var deps: Dictionary = main.dependencies
	check(not deps.is_empty(), "dependencies wired")
	var registry: Node = deps["registry"]
	check(registry.destructibles.size() >= 50, "city destructibles registered")
	check(registry.pickups.size() >= 12, "city pickups registered")
	check(registry.zones.size() >= 6, "city zones forwarded")
	check(deps["npc"].npcs.size() == 22, "22 NPCs alive")
	check(deps["traffic"].cars.size() >= 20, "traffic includes parked cars")
	var manager: Node = deps["manager"]
	manager._start_run(false)
	# Loading steps plus a 0.25 second ready timer: poll for the real
	# transition instead of assuming a fixed number of headless frames.
	for i in 600:
		if String(deps["state"].state) == "playing" \
				and deps["hud"].hud_root.visible:
			break
		await process_frame
	check(String(deps["state"].state) == "playing", "new game reaches playing")
	check(deps["hud"].hud_root.visible, "HUD visible in run")
	check(not deps["weapons"].is_unlocked(2), "rocket starts locked")
	check(deps["weapons"].is_unlocked(1), "laser starts unlocked")
	# Force first objective completion through the director snapshot path.
	# Wait for the first director tick (checkpoint capture) first, then
	# poll for the reward instead of assuming a fixed frame budget.
	for i in 240:
		if not deps["state"].checkpoint.is_empty():
			break
		await process_frame
	deps["monster"].staggers_done = 1
	for i in 240:
		if not deps["state"].pending_reward_choices.is_empty() \
				and deps["hud"].reward_panel.visible:
			break
		await process_frame
	check(not deps["state"].pending_reward_choices.is_empty(),
		"first stagger offers reward choices")
	check(deps["hud"].reward_panel.visible, "reward panel shows choices")
	var choice := String(deps["state"].pending_reward_choices[0]) \
		if not deps["state"].pending_reward_choices.is_empty() else "none"
	if choice != "none":
		deps["hud"]._choose_reward(0)
	await process_frame
	check(deps["state"].pending_reward_choices.is_empty(),
		"reward choice consumed: " + choice)
	check(not get_tree_paused(), "reward choice unpauses")
	# Pause, resume, radial, weapon fire.
	manager._set_paused(true)
	check(String(deps["state"].state) == "paused", "pause works")
	manager._set_paused(false)
	check(String(deps["state"].state) == "playing", "resume works")
	deps["radial"]._open_radial(false)
	check(deps["radial"].radial_open, "radial opens")
	deps["radial"]._close_radial(false)
	# 0.5.0 regression: AnimationTree must resolve its player, clips must
	# move feet, secondary springs must stay inside joint limits.
	var player_parts: Dictionary = deps["player_state"].player_parts
	var monster_parts: Dictionary = deps["monster"].monster
	var npc_parts: Dictionary = deps["npc"].npcs[0]
	for actor_parts in [player_parts, monster_parts, npc_parts]:
		var tree: AnimationTree = actor_parts.get("anim_tree", null)
		check(tree != null and tree.active, "actor AnimationTree active")
		check(tree != null and tree.get_node_or_null(tree.anim_player) == actor_parts.get("anim", null),
			"AnimationTree anim_player path resolves")
	ActorFactory.play_clip(player_parts, "Run", 1.0)
	ActorFactory.play_clip(monster_parts, "Walk", 1.0)
	ActorFactory.play_clip(npc_parts, "Panic", 1.0)
	for actor_parts in [player_parts, monster_parts, npc_parts]:
		var blend_runtime: Node = actor_parts.get("rig_runtime", null)
		if blend_runtime != null:
			blend_runtime._update_blend(0.35)
	check(float(player_parts.get("lower_blend_target", -1.0)) == float(player_parts.get("lower_blend", -2.0)),
		"hero lower clip crossfade completes")
	var player_foot_before := _foot_origin(player_parts)
	var monster_foot_before := _foot_origin(monster_parts)
	var npc_foot_before := _foot_origin(npc_parts)
	for actor_parts in [player_parts, monster_parts, npc_parts]:
		(actor_parts["anim_tree"] as AnimationTree).advance(0.42)
	check(_foot_origin(player_parts).distance_to(player_foot_before) > 0.03,
		"hero Run clip moves foot bone")
	check(_foot_origin(monster_parts).distance_to(monster_foot_before) > 0.03,
		"monster Walk clip moves foot bone")
	check(_foot_origin(npc_parts).distance_to(npc_foot_before) > 0.03,
		"NPC Panic clip moves foot bone")
	for clip_name in ["Attack", "Throw", "Climb", "Enrage"]:
		check(ActorFactory.play_clip(monster_parts, clip_name, 1.0),
			"monster clip plays: " + clip_name)
		check(String(monster_parts.get("lower_clip", "")) != "",
			"monster lower clip selected for: " + clip_name)
	for actor_parts in [player_parts, monster_parts, npc_parts]:
		var runtime: Node = actor_parts.get("rig_runtime", null)
		check(runtime != null, "actor secondary runtime exists")
		if runtime != null:
			for entry in runtime.secondary:
				var state: Vector2 = entry["state"]
				check(absf(state.x) <= 0.27 and absf(state.y) <= 0.25,
					"secondary spring bounded: " + String(entry["name"]))
				var offset: Quaternion = entry["last_offset"]
				check(offset.get_angle() <= 0.42,
					"secondary offset cannot spin: " + String(entry["name"]))
	# Prepared patch regression: NPC upper body clips must reach the
	# rig runtime. The controller entry and the factory parts are one
	# dictionary, so play_upper writes are what _update_blend reads.
	var shared_entries := 0
	for npc_entry in deps["npc"].npcs:
		npc_entry["shared_probe"] = 7
		var entry_runtime: Node = npc_entry.get("rig_runtime", null)
		if entry_runtime != null \
				and int(entry_runtime.parts.get("shared_probe", 0)) == 7:
			shared_entries += 1
		npc_entry.erase("shared_probe")
	check(shared_entries == deps["npc"].npcs.size(),
		"every NPC entry shares its dictionary with the rig runtime")
	for upper_clip in ["Phone", "Chat", "Wave", "Point"]:
		check(ActorFactory.play_upper(npc_parts, upper_clip, 1.0),
			"NPC upper clip plays: " + upper_clip)
		check(String(npc_parts.get("upper_clip", "")) == upper_clip,
			"NPC upper clip selected: " + upper_clip)
		check(float(npc_parts.get("blend_target", 0.0)) == 1.0,
			"NPC upper blend target rises: " + upper_clip)
	var npc_runtime: Node = npc_parts.get("rig_runtime", null)
	check(npc_runtime != null
		and String(npc_runtime.parts.get("upper_clip", "")) == "Point",
		"rig runtime sees the upper clip the controller selected")
	if npc_runtime != null:
		npc_runtime._update_blend(0.25)
		var npc_tree: AnimationTree = npc_parts.get("anim_tree", null)
		check(npc_tree != null
			and float(npc_tree.get("parameters/Mix/blend_amount")) > 0.5,
			"NPC upper body blend amount actually rises")
	# Prepared patch regression: touches starting on HUD buttons must
	# not claim the camera or joystick drag.
	var touch: Node = deps["touch"]
	touch.set_touch_mode(true)
	await process_frame
	var fire_button: Button = null
	var weapon_button: Button = null
	for button in touch.touch_buttons:
		if (button as Button).text == "FIRE":
			fire_button = button
		if (button as Button).text == "WEAPON":
			weapon_button = button
	check(fire_button != null and weapon_button != null,
		"touch FIRE and WEAPON buttons exist")
	if fire_button != null:
		var fire_press := InputEventScreenTouch.new()
		fire_press.index = 7
		fire_press.pressed = true
		fire_press.position = fire_button.get_global_rect().get_center()
		touch._handle_touch(fire_press)
		check(touch.camera_touch_id == -1 and touch.joystick_touch_id == -1,
			"press on FIRE does not claim camera or joystick")
	if weapon_button != null:
		var weapon_press := InputEventScreenTouch.new()
		weapon_press.index = 9
		weapon_press.pressed = true
		weapon_press.position = weapon_button.get_global_rect().get_center()
		touch._handle_touch(weapon_press)
		check(touch.camera_touch_id == -1 and touch.joystick_touch_id == -1,
			"press on WEAPON does not claim camera or joystick")
	var empty_press := InputEventScreenTouch.new()
	empty_press.index = 8
	empty_press.pressed = true
	empty_press.position = Vector2(root.get_visible_rect().size.x * 0.7,
		root.get_visible_rect().size.y * 0.3)
	touch._handle_touch(empty_press)
	check(touch.camera_touch_id == 8,
		"press on empty right side still claims the camera")
	var yaw_before: float = deps["player_state"].cam_yaw
	var camera_drag := InputEventScreenDrag.new()
	camera_drag.index = 8
	camera_drag.position = empty_press.position + Vector2(40, 0)
	camera_drag.relative = Vector2(40, 0)
	touch._handle_drag(camera_drag)
	check(absf(deps["player_state"].cam_yaw - yaw_before) > 0.01,
		"camera drag still rotates the view")
	var empty_release := InputEventScreenTouch.new()
	empty_release.index = 8
	empty_release.pressed = false
	empty_release.position = camera_drag.position
	touch._handle_touch(empty_release)
	check(touch.camera_touch_id == -1, "camera touch releases cleanly")
	touch.set_touch_mode(false)
	# HUD safe area and centered radial in the live viewport.
	var viewport_size := root.get_visible_rect().size
	var radial_rect: Rect2 = deps["hud"].radial_wheel.get_global_rect()
	check(radial_rect.get_center().distance_to(viewport_size * 0.5) < 3.0,
		"weapon radial centered on screen")
	var weapon_rect: Rect2 = deps["hud"].weapon_label.get_global_rect()
	check(weapon_rect.position.x >= 0.0 and weapon_rect.end.x <= viewport_size.x - 8.0,
		"weapon HUD stays inside safe area")
	check(deps["hud"].crosshair.visible, "crosshair visible during play")
	deps["player_state"].aiming = true
	deps["weapons"].equip_weapon(3, true)
	deps["hud"]._update_hud(0.016)
	check(deps["hud"].crosshair.scope, "sniper scope while aiming")
	deps["player_state"].aiming = false
	deps["weapons"].equip_weapon(0, true)
	deps["hud"]._update_hud(0.016)
	var crosshair_ray: Dictionary = deps["player_combat"]._crosshair_ray(120.0)
	var camera: Camera3D = deps["player_state"].camera
	var ray_dir: Vector3 = crosshair_ray["dir"]
	check(ray_dir.dot(-camera.global_transform.basis.z.normalized()) > 0.999,
		"crosshair ray follows camera center")
	var ray_origin: Vector3 = crosshair_ray["origin"]
	var ray_target: Vector3 = crosshair_ray["target"]
	check((ray_target - ray_origin).normalized().dot(ray_dir) > 0.995,
		"crosshair target lies on center ray")
	# Prepared patch regression: camera collision stops the rig before
	# a facade instead of entering it. A test wall stands in for a
	# building front on physics layer 1.
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(6.0, 6.0, 1.0)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	wall.position = Vector3(0.0, 3.0, 20.0)
	root.add_child(wall)
	await physics_frame
	await physics_frame
	var hero: CharacterBody3D = deps["player_state"].player
	var hero_home := hero.position
	hero.position = Vector3(0.0, 0.1, 16.0)
	deps["player_state"].cam_yaw = 0.0
	deps["player_state"].cam_pitch = 0.0
	deps["player_state"].aiming = false
	deps["player_state"].camera_rig.global_position = Vector3(0.48, 1.68, 21.7)
	deps["movement"]._update_camera(0.016)
	var camera_pos: Vector3 = deps["player_state"].camera.global_position
	check(camera_pos.z < 19.5,
		"camera stops before the facade instead of entering it")
	check(camera_pos.z > 16.0,
		"camera stays behind the hero when clamped")
	hero.position = hero_home
	wall.queue_free()
	await process_frame
	# Collision coverage for fountain, trees, cars and street props.
	var fountain_entry: Dictionary = {}
	var tree_entry: Dictionary = {}
	for entry in registry.destructibles:
		if String(entry.get("id", "")) == "civic_fountain":
			fountain_entry = entry
		if String(entry.get("kind", "")) == "tree" and tree_entry.is_empty():
			tree_entry = entry
	check(not fountain_entry.is_empty(), "fountain registered destructible")
	check(fountain_entry.get("collider", null) != null,
		"fountain has player collider")
	check(tree_entry.get("collider", null) != null, "tree has player collider")
	check(registry.obstacles.size() >= 170, "street prop obstacles registered")
	var space := root.get_world_3d().direct_space_state
	var fountain_query := PhysicsRayQueryParameters3D.create(
		Vector3(0.0, 0.55, 42.0), Vector3(0.0, 0.55, 48.0), 1)
	check(not space.intersect_ray(fountain_query).is_empty(),
		"physics ray hits fountain collider")
	var car_entry: Dictionary = deps["traffic"].cars[0]
	check(car_entry.get("collider", null) != null, "traffic car has collider")
	check((car_entry["wheels"] as Array).size() == 4,
		"vehicle has four spinning wheel pivots")
	check((car_entry["front_wheels"] as Array).size() == 2,
		"vehicle has two steering pivots")
	check(int(car_entry.get("wheel_count", 0)) == 4,
		"traffic vehicle wheel count is exactly four")
	check(VehicleController.overlay_wheel_part_count(car_entry["root"]) == 0,
		"kit vehicle has no overlay wheels")
	check(deps["environment"].cloud_layer != null,
		"procedural cloud layer exists")
	var hp_before: float = deps["monster"].monster_hp
	deps["monster_combat"]._damage_monster(120.0, "knee",
		deps["monster"].monster_root.position + Vector3(0, 6, 2), "bazooka", "leg_left")
	check(deps["monster"].monster_hp < hp_before, "monster takes damage")
	# 0.6.0 contact and heavy weapon regression in the real scene.
	await process_frame
	await process_frame
	check(float(player_parts.get("foot_gap", -9.0)) > -0.10,
		"hero sole does not sink below ground tolerance")
	check(float(monster_parts.get("foot_gap", -9.0)) > -0.45,
		"monster sole does not sink below ground tolerance")
	check(ActorFactory.play_clip(monster_parts, "Idle", 1.0),
		"monster has a real Idle clip")
	var monster_home: Vector3 = deps["monster"].monster_root.position
	var monster_yaw: float = deps["monster"].monster_root.rotation.y
	deps["monster"].monster_root.position = Vector3(0.0, 0.0, 0.0)
	deps["monster"].monster_root.rotation.y = 0.0
	await process_frame
	var shin: Dictionary = deps["monster"].segment_named("shin_left")
	var shin_mid: Vector3 = (shin["a"] + shin["b"]) * 0.5
	hero.position = Vector3(shin_mid.x, 0.1, shin_mid.z)
	deps["movement"]._apply_actor_collision()
	check(Vector2(hero.position.x - shin_mid.x,
		hero.position.z - shin_mid.z).length() > 1.0,
		"hero is pushed out of the monster shin, not through it")
	hero.position = Vector3(0.0, 0.1, shin_mid.z)
	deps["movement"]._apply_actor_collision()
	check(absf(hero.position.x) < 0.05,
		"hero can stand between the monster legs")
	var building_entry: Dictionary = {}
	for entry in registry.destructibles:
		if String(entry.get("kind", "")) == "building" \
				and float(entry.get("damage", 0.0)) < 0.1:
			building_entry = entry
			break
	check(not building_entry.is_empty(), "building available for contact test")
	if not building_entry.is_empty():
		var building_pos: Vector3 = deps["destruction"]._entry_position(building_entry)
		var damage_before := float(building_entry.get("damage", 0.0))
		deps["monster"].monster_root.position = Vector3(0.0, 0.0, building_pos.z + 45.0)
		deps["monster"].monster_root.rotation.y = PI * 0.5 * signf(building_pos.x)
		deps["monster_destruction"]._execute_smash({"entry": building_entry})
		check(float(building_entry.get("damage", 0.0)) == damage_before,
			"remote smash whiffs with zero building damage")
		deps["monster"].monster_root.position = Vector3(
			MonsterContactRules.stance_point(building_entry, building_pos, Vector3.ZERO).x, 0.0, building_pos.z)
		ActorFactory.play_clip(monster_parts, "Attack", 1.0)
		var attack_runtime: Node = monster_parts.get("rig_runtime", null)
		if attack_runtime != null:
			attack_runtime._update_blend(1.0)
		# First advance consumes the TimeSeek restart request, the
		# second lands on the authored swipe strike frame.
		(monster_parts["anim_tree"] as AnimationTree).advance(0.01)
		(monster_parts["anim_tree"] as AnimationTree).advance(1.25)
		var contact: Dictionary = deps["monster_destruction"].contact_for_entry(
			building_entry, ["jaw", "head", "hand_left", "forearm_left", "hand_right", "forearm_right"])
		check(MonsterContactRules.contact_accepted(
			float(contact["distance"]), 0.55),
			"attack pose reaches the facade at stance distance")
		deps["monster_destruction"]._execute_smash({"entry": building_entry, "clip": "Attack"})
		check(float(building_entry.get("damage", 0.0)) > damage_before,
			"contact smash damages the building it touched")
		var advance_damage := 0.0
		for entry in registry.destructibles:
			advance_damage += float(entry.get("damage", 0.0))
		deps["monster_destruction"].monster_advance_tick()
		var advance_after := 0.0
		for entry in registry.destructibles:
			advance_after += float(entry.get("damage", 0.0))
		check(advance_after == advance_damage,
			"advance tick deals no remote damage")
	deps["monster"].monster_root.position = monster_home
	deps["monster"].monster_root.rotation.y = monster_yaw
	hero.position = hero_home
	for weapon_id in ["minigun", "grenade", "railgun", "cryo"]:
		deps["weapons"].unlock_weapon(weapon_id, false)
		check(deps["weapons"].is_unlocked(
			WeaponData.weapon_index_for_id(weapon_id)),
			"heavy weapon unlocks: " + weapon_id)
		var weapon_index := WeaponData.weapon_index_for_id(weapon_id)
		check(deps["weapons"].equip_weapon(weapon_index, true),
			"heavy weapon equips: " + weapon_id)
		var holder: Node3D = player_parts.get("weapon_holder", null)
		check(holder != null and holder.get_child_count() > 0,
			"heavy weapon model loads: " + weapon_id)
		var ammo_before := int(deps["weapons"].ammo[weapon_index])
		deps["weapons"].fire_cooldown = 0.0
		deps["weapons"].reload_timer = 0.0
		check(deps["weapons"]._try_fire(1.0),
			"heavy weapon fires: " + weapon_id)
		check(int(deps["weapons"].ammo[weapon_index]) == ammo_before - 1,
			"heavy weapon spends ammo: " + weapon_id)
	deps["radial"]._open_radial(false)
	check(deps["radial"].radial_open, "eleven weapon radial opens")
	deps["radial"]._close_radial(false)
	var old_save := {"weapon_index": 0, "ammo": [4, 40, 6, 5, 5, 1, 0],
		"reserve_ammo": [10, 160, 18, 15, 25, 30, 0],
		"unlocked": [true, true, false, false, false, false, true],
		"upgrade_tiers": [0, 0, 0, 0, 0, 0, 0]}
	deps["weapons"].restore_state(old_save)
	check(not deps["weapons"].is_unlocked(7)
		and not deps["weapons"].is_unlocked(10),
		"old seven weapon save keeps new weapons locked")
	check(deps["weapons"].ammo.size() == 11,
		"old save restore keeps eleven weapon slots")
	# Save and reload through the real envelope.
	var saved: bool = deps["save"]._save_run()
	check(saved, "save writes: " + String(deps["save"].last_save_error))
	var loaded: Dictionary = deps["save"]._load_run_data()
	check(not loaded.is_empty(), "save reloads")
	check(loaded.has("game_state"), "save carries act state")
	check(String(loaded.get("checkpoint", {}).get("label", "")) != "",
		"save carries checkpoint label")
	# Performance snapshot from the live scene.
	var perf := load("res://systems/performance/performance_metrics.gd")
	var snap: Dictionary = perf.snapshot()
	check(int(snap.get("node_count", 0)) > 500, "performance snapshot counts nodes")
	print("STARBOY SMOKE ", "PASSED" if failures == 0 else "FAILED",
		" (", checks, " checks, nodes=", snap.get("node_count", 0),
		" draw_calls=", snap.get("draw_calls", -1), ")")
	quit(1 if failures > 0 else 0)


func _foot_origin(parts: Dictionary) -> Vector3:
	var skeleton: Skeleton3D = parts.get("skeleton", null)
	if skeleton == null:
		return Vector3.ZERO
	var idx := skeleton.find_bone("Foot.L")
	if idx < 0:
		idx = skeleton.find_bone("leg_front_foot.L")
	if idx < 0:
		return Vector3.ZERO
	return skeleton.get_bone_global_pose(idx).origin

func get_tree_paused() -> bool:
	return paused
