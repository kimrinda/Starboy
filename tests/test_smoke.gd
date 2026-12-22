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
		check(String(monster_parts.get("lower_clip", "")) == clip_name,
			"monster lower clip selected: " + clip_name)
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
	check(deps["environment"].cloud_layer != null,
		"procedural cloud layer exists")
	var hp_before: float = deps["monster"].monster_hp
	deps["monster_combat"]._damage_monster(120.0, "knee",
		deps["monster"].monster_root.position + Vector3(0, 6, 2), "bazooka", "leg_left")
	check(deps["monster"].monster_hp < hp_before, "monster takes damage")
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
		return Vector3.ZERO
	return skeleton.get_bone_global_pose(idx).origin

func get_tree_paused() -> bool:
	return paused
