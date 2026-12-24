class_name MonsterDestruction
extends Node
## Contact gated monster destruction. The AI schedules attacks on
## animation impact frames, this node executes them only when a real
## body segment touches the target surface. No segment contact means
## a whiff: dust at the claw, zero entry damage, no remote collapse.

const MF := preload("res://factories/mesh_factory.gd")

var audio_manager: Node
var destruction_manager: Node
var effect_manager: Node
var monster_controller: Node
var player_controller: Node
var player_state: Node
var destruction_registry: Node
var traffic_manager: Node
var game_state: Node
var hud_controller: Node
var event_bus: Node
var npc_controller: Node
var npc_ai: Node
var player_combat: Node

func setup(dependencies: Dictionary) -> void:
	audio_manager = dependencies["audio"]
	destruction_manager = dependencies["destruction"]
	effect_manager = dependencies["effects"]
	monster_controller = dependencies["monster"]
	player_controller = dependencies["player"]
	player_state = dependencies["player_state"]
	destruction_registry = dependencies["registry"]
	traffic_manager = dependencies.get("traffic")
	game_state = dependencies["state"]
	hud_controller = dependencies["hud"]
	event_bus = dependencies.get("events")
	npc_controller = dependencies.get("npc")
	npc_ai = dependencies.get("npc_ai")
	player_combat = dependencies.get("player_combat")

var thrown: Array = []
var _car_leg_cooldowns: Dictionary = {}

func schedule_impact(kind: String, delay: float, payload: Dictionary = {}) -> void:
	var impact := payload.duplicate()
	impact["kind"] = kind
	impact["timer"] = delay
	monster_controller.pending_impacts.append(impact)
	monster_controller.attack_locked = true
	if event_bus != null:
		event_bus.monster_attack.emit(kind)

func _update_pending_impacts(delta: float) -> void:
	_update_thrown(delta)
	for i in range(monster_controller.pending_impacts.size() - 1, -1, -1):
		var impact: Dictionary = monster_controller.pending_impacts[i]
		impact["timer"] = float(impact["timer"]) - delta
		if float(impact["timer"]) > 0.0:
			continue
		monster_controller.pending_impacts.remove_at(i)
		match String(impact["kind"]):
			"smash":
				_execute_smash(impact)
			"bite":
				_execute_bite(impact)
			"throw_release":
				_execute_throw(impact)
			"wall_slam", "climb_slam":
				_execute_wall_slam(impact)
	if monster_controller.pending_impacts.is_empty():
		monster_controller.attack_locked = false

func _phase_destruction_scale() -> float:
	var scale := MonsterCombatRules.phase_destruction_multiplier(
		monster_controller.phase)
	if game_state != null:
		scale *= clampf(game_state.act_pressure(), 0.85, 1.3)
		scale *= float(GameStateRules.difficulty_multipliers(
			game_state.difficulty)["destruction"])
	return scale


## Best contact between named body segments and an entry surface.
func contact_for_entry(entry: Dictionary, segment_names: Array,
		segments: Array = []) -> Dictionary:
	var live_position: Vector3 = destruction_manager._entry_position(entry)
	var bounds := MonsterContactRules.entry_bounds(entry, live_position)
	var best := {"distance": INF, "point": live_position,
		"segment_point": monster_controller.monster_root.position,
		"segment": ""}
	var use_segments: Array = segments if not segments.is_empty() \
		else monster_controller.body_segments()
	for segment in use_segments:
		if String(segment["name"]) not in segment_names:
			continue
		var contact := MonsterContactRules.segment_aabb_contact(
			segment["a"], segment["b"], bounds["center"], bounds["half"],
			float(segment["radius"]))
		if float(contact["distance"]) < float(best["distance"]):
			best = contact
			best["segment"] = String(segment["name"])
	return best


func _whiff(point: Vector3) -> void:
	effect_manager.burst_kind("dust", point)
	audio_manager.play_at("sword", point, -14.0, 0.65, 1)


func _contact_fx(point: Vector3, kind: String, power: float) -> void:
	audio_manager.play_at("stomp", point, -1.0, 0.75, 2)
	audio_manager.play_at("crumble", point, -5.0, 1.0, 3)
	effect_manager.burst_kind("dust", point + Vector3(0, 1.2, 0))
	effect_manager.burst_kind("sparks", point)
	effect_manager.burst_kind("debris", point)
	if kind == "building":
		# Localized facade fracture at the claw point: glass shards,
		# concrete chunks and a scorch scar where contact happened.
		if player_combat != null:
			player_combat._glass_shatter_fx(point)
		for i in 7:
			effect_manager._spawn_effect("debris", point + Vector3(
				game_state.rng.randf_range(-1.4, 1.4),
				game_state.rng.randf_range(-1.0, 2.2),
				game_state.rng.randf_range(-1.4, 1.4)),
				Color(0.42, 0.42, 0.44), game_state.rng.randf_range(0.45, 1.0), 1.25)
		for i in 4:
			effect_manager._spawn_effect("shard", point + Vector3(
				game_state.rng.randf_range(-1.8, 1.8),
				game_state.rng.randf_range(0.0, 2.6),
				game_state.rng.randf_range(-1.8, 1.8)),
				Color(0.65, 0.85, 0.98, 0.85),
				game_state.rng.randf_range(0.3, 0.7), 0.95)
		effect_manager._spawn_effect("scorch", point,
			Color(0.05, 0.05, 0.05, 0.72), 2.6, 8.0)
		if game_state.rng.randf() < 0.55:
			effect_manager.burst_kind("fire", point + Vector3(0, 0.8, 0))
	effect_manager._spawn_effect("shockwave",
		Vector3(point.x, 0.25, point.z), Color(0.8, 0.72, 0.6), 7.5, 0.5)
	effect_manager._flash(point + Vector3(0, 1.5, 0), Color(1.0, 0.7, 0.4), 2.0)
	var player_dist: float = player_state.player.global_position.distance_to(point)
	effect_manager.add_shake(clampf(0.8 - player_dist * 0.01, 0.15, 0.75))
	if player_dist < 7.0 and player_state.player.is_on_floor():
		player_controller._hurt_player(14.0 * power, point)
	_knock_obstacles_near(point, 4.2)


func _splash_from_contact(point: Vector3, main_entry: Dictionary,
		radius: float, power: float) -> void:
	for other in destruction_registry.destructibles:
		if other == main_entry or float(other["damage"]) >= 1.0:
			continue
		var live_position: Vector3 = destruction_manager._entry_position(other)
		var bounds := MonsterContactRules.entry_bounds(other, live_position)
		var surface_distance := MonsterContactRules.point_aabb_distance(
			point, bounds["center"], bounds["half"])
		if surface_distance > radius:
			continue
		# Buildings only take splash when the contact point is truly
		# against their facade, never through the main target.
		if String(other["kind"]) == "building" and surface_distance > 2.0:
			continue
		var fraction := lerpf(0.13, 0.02, surface_distance / radius) * power
		if String(other["kind"]) == "building":
			fraction *= 0.35
		destruction_manager._damage_entry(other, fraction, point, true)


func _knock_obstacles_near(point: Vector3, radius: float) -> void:
	for obstacle in destruction_registry.obstacles:
		if bool(obstacle.get("fallen", false)):
			continue
		var pos: Vector3 = obstacle["position"]
		if Vector2(pos.x - point.x, pos.z - point.z).length() > radius:
			continue
		if String(obstacle.get("kind", "")) not in ["lamp", "sign",
				"traffic_light", "bench", "planter", "hydrant", "bin",
				"cone", "barrier_z", "barrier_x", "fence_z"]:
			continue
		obstacle["fallen"] = true
		# Topple the actual prop mesh along the impact vector. The
		# destruction manager owns the pooled topple animation, the
		# bent base stub, electrical sparks and the hydrant geyser,
		# so no fake cylinder copy replaces the real prop.
		var fall_dir := pos - point
		fall_dir.y = 0.0
		if fall_dir.length() < 0.1:
			fall_dir = Vector3(game_state.rng.randf_range(-1.0, 1.0),
				0.0, game_state.rng.randf_range(-1.0, 1.0))
		fall_dir = fall_dir.normalized()
		if destruction_manager != null \
				and destruction_manager.has_method("topple_obstacle"):
			destruction_manager.topple_obstacle(obstacle, fall_dir, point)
		else:
			effect_manager.burst_kind("sparks", pos + Vector3(0, 0.8, 0))
		audio_manager.play_at("debris", pos + Vector3(0, 1, 0), -10.0, 1.15, 1)


func _monster_smash(clip: String = "Attack_Swipe_R") -> void:
	if monster_controller.monster_target.is_empty():
		return
	schedule_impact("smash", MonsterCombatRules.impact_delay(clip),
		{"entry": monster_controller.monster_target, "clip": clip})

func _execute_smash(impact: Dictionary) -> void:
	var entry: Dictionary = impact.get("entry", {})
	if entry.is_empty() or float(entry.get("damage", 1.0)) >= 1.0:
		return
	var live_position: Vector3 = destruction_manager._entry_position(entry)
	var facing_dot := MonsterContactRules.facing_dot(
		monster_controller.monster_root.rotation.y,
		monster_controller.monster_root.position, live_position)
	var clip := String(impact.get("clip", "Attack"))
	# Only the attacking limb can deal damage. A swipe contacts with
	# the real hand segment, a stomp with the foot, a tail sweep
	# with the tail. The chest and head are never smash weapons, so
	# the mouth cannot be the thing that breaks the facade.
	var contact := contact_for_entry(entry,
		MonsterCombatRules.attack_segments(clip))
	# Root faces the target for every attack. The tail sweep clip
	# pivots the body, so at the impact frame the tail segments are
	# the ones reaching the target surface.
	var facing_ok := facing_dot > 0.20
	if not facing_ok or not MonsterContactRules.contact_accepted(
			float(contact["distance"]),
			MonsterCombatRules.attack_contact_expansion(clip)):
		_whiff(contact["segment_point"])
		monster_controller.register_whiff(
			String(entry.get("id", "")), game_state.elapsed)
		return
	monster_controller.register_hit()
	var point: Vector3 = contact["point"]
	var consequences: Dictionary = monster_controller.consequences()
	var power := float(consequences["smash_multiplier"]) \
		* _phase_destruction_scale()
	_contact_fx(point, String(entry["kind"]), power)
	var kind := String(entry["kind"])
	var main_fraction := (0.19 if kind == "building" else 0.38) * power
	destruction_manager._damage_entry(entry, main_fraction, point, true)
	_splash_from_contact(point, entry, 6.5, power)
	if float(entry.get("damage", 0.0)) > 0.92:
		monster_controller.monster_target = {}

func schedule_bite() -> void:
	schedule_impact("bite", MonsterCombatRules.impact_delay("bite"))

func _execute_bite(_impact: Dictionary) -> void:
	var jaw: Dictionary = monster_controller.segment_named("jaw")
	var player_pos: Vector3 = player_state.player.global_position + Vector3(0, 1.0, 0)
	var jaw_distance := MonsterContactRules.segment_point_distance(
		jaw["a"], jaw["b"], player_pos) - float(jaw["radius"])
	var to_player: Vector3 = player_pos - monster_controller.monster_root.position
	to_player.y = 0.0
	var facing_dot := MonsterContactRules.facing_dot(
		monster_controller.monster_root.rotation.y,
		monster_controller.monster_root.position, player_pos)
	if jaw_distance <= 1.6 and facing_dot > 0.35:
		var damage := float(monster_controller.consequences()["bite_damage"])
		player_controller._hurt_player(damage, jaw["b"])
		audio_manager.play_at("flesh_hit", jaw["b"], -4.0, 0.7, 1)
	else:
		_whiff(jaw["b"])


## A car can only be thrown after the hand truly reaches it.
func throwable_car_entry() -> Dictionary:
	var best: Dictionary = {}
	var best_distance := INF
	for entry in destruction_registry.destructibles:
		if String(entry["kind"]) != "car" or float(entry["damage"]) >= 1.0:
			continue
		if destruction_manager._entry_position(entry).distance_squared_to(
				monster_controller.monster_root.position) > 400.0:
			continue
		var contact := contact_for_entry(entry,
			["forearm_left", "forearm_right"])
		var distance := float(contact["distance"])
		if distance < best_distance and distance <= 1.4:
			best_distance = distance
			best = entry
	return best


func has_throwable_car() -> bool:
	return not throwable_car_entry().is_empty()


func schedule_throw() -> void:
	var car_entry := throwable_car_entry()
	if car_entry.is_empty():
		return
	schedule_impact("throw_release",
		MonsterCombatRules.impact_delay("throw_release"),
		{"entry": car_entry})

func _execute_throw(impact: Dictionary) -> void:
	var car_entry: Dictionary = impact.get("entry", {})
	if car_entry.is_empty() or float(car_entry.get("damage", 1.0)) >= 1.0:
		return
	var contact := contact_for_entry(car_entry,
		["forearm_left", "forearm_right"])
	if not MonsterContactRules.contact_accepted(float(contact["distance"]), 1.6):
		_whiff(contact["segment_point"])
		return
	var car: Dictionary = car_entry["car"]
	var root: Node3D = car["root"]
	var origin: Vector3 = contact["segment_point"]
	root.position = origin
	var spread := float(monster_controller.consequences()["throw_spread"])
	var target: Vector3 = player_state.player.global_position + Vector3(
		game_state.rng.randf_range(-spread, spread), 0.0,
		game_state.rng.randf_range(-spread, spread))
	var flight_time := clampf(origin.distance_to(target) / 30.0, 0.9, 2.2)
	var velocity: Vector3 = (target - origin) / flight_time
	velocity.y = (target.y - origin.y) / flight_time + 11.0 * flight_time
	audio_manager.play_at("roar", origin, -7.0, 1.2, 3, velocity)
	car["wrecked"] = true
	car["current_speed"] = 0.0
	car["velocity"] = velocity
	car["spin"] = game_state.rng.randf_range(-2.6, 2.6)
	destruction_manager._damage_entry(car_entry, 0.45, origin, true)
	thrown.append({"node": root, "entry": car_entry, "car": car,
		"timer": flight_time + 2.0, "landed": false})
	if hud_controller != null:
		hud_controller.show_message("It threw a car. Move!", 1.8)

func _update_thrown(delta: float) -> void:
	for i in range(thrown.size() - 1, -1, -1):
		var item: Dictionary = thrown[i]
		var node: Node3D = item["node"]
		if not is_instance_valid(node):
			thrown.remove_at(i)
			continue
		item["timer"] = float(item["timer"]) - delta
		var velocity_y := 0.0
		if not (item.get("car", {}) as Dictionary).is_empty():
			velocity_y = float((item["car"]["velocity"] as Vector3).y)
		var landed := node.position.y <= 0.85 and velocity_y <= 1.0
		if not landed:
			for entry in destruction_registry.destructibles:
				if String(entry["kind"]) != "building" or entry == item.get("entry", {}):
					continue
				var live_position: Vector3 = destruction_manager._entry_position(entry)
				var bounds := MonsterContactRules.entry_bounds(entry, live_position)
				if MonsterContactRules.point_aabb_distance(node.position,
						bounds["center"], bounds["half"]) <= 0.6:
					landed = true
					break
		if landed and not bool(item["landed"]):
			item["landed"] = true
			_thrown_impact(node.global_position, item)
		if float(item["timer"]) <= 0.0:
			thrown.remove_at(i)

func _thrown_impact(point: Vector3, item: Dictionary) -> void:
	audio_manager.play_at("explosion", point, -6.0, 0.8, 3, (item.get("car", {}) as Dictionary).get("velocity", Vector3.ZERO))
	audio_manager.play_at("crumble", point, -6.0, 1.0, 3)
	effect_manager.burst_kind("dust", point + Vector3(0, 1.0, 0))
	effect_manager.burst_kind("sparks", point)
	effect_manager.burst_kind("debris", point)
	effect_manager._spawn_effect("shockwave",
		Vector3(point.x, 0.25, point.z), Color(0.8, 0.72, 0.6), 7.0, 0.5)
	var player_dist: float = player_state.player.global_position.distance_to(point)
	effect_manager.add_shake(clampf(0.7 - player_dist * 0.01, 0.1, 0.65))
	if player_dist < 6.0 and player_state.player.is_on_floor():
		player_controller._hurt_player(19.0, point)
	_splash_from_contact(point, item.get("entry", {}), 7.0,
		_phase_destruction_scale())
	if destruction_manager != null \
			and destruction_manager.has_method("stamp_foot_crater"):
		destruction_manager.stamp_foot_crater(point,
			game_state.rng.randf_range(0.0, TAU))
	_knock_obstacles_near(point, 4.5)

func schedule_climb_slam(entry: Dictionary) -> void:
	monster_controller.climb_timer = MonsterCombatRules.impact_delay("climb_slam")
	schedule_impact("climb_slam", MonsterCombatRules.impact_delay("climb_slam"),
		{"entry": entry})

func _execute_wall_slam(impact: Dictionary) -> void:
	monster_controller.climb_timer = 0.0
	var entry: Dictionary = impact.get("entry", {})
	if entry.is_empty() or float(entry.get("damage", 1.0)) >= 1.0:
		return
	var contact := contact_for_entry(entry,
		["chest", "forearm_left", "forearm_right", "head",
			"upper_arm_left", "upper_arm_right"])
	if not MonsterContactRules.contact_accepted(float(contact["distance"]), 0.85):
		_whiff(contact["segment_point"])
		monster_controller.register_whiff(
			String(entry.get("id", "")), game_state.elapsed)
		return
	monster_controller.register_hit()
	var point: Vector3 = contact["point"]
	var power := float(monster_controller.consequences()["smash_multiplier"]) \
		* _phase_destruction_scale()
	_contact_fx(point, "building", power)
	destruction_manager._damage_entry(entry, 0.32 * power, point, true)
	_splash_from_contact(point, entry, 7.0, power)
	if float(entry.get("damage", 0.0)) > 0.92:
		monster_controller.monster_target = {}


## Foot contact events from the real foot segments. A step lands when
## the sole crosses into the ground band while moving, not when a
## phase sine flips sign in the air.
func _update_foot_contacts(delta: float) -> void:
	if monster_controller.monster_state in ["dead", "kneel"]:
		return
	for side in ["left", "right"]:
		var segment: Dictionary = monster_controller.segment_named("foot_" + side)
		if segment.is_empty():
			continue
		var sole_y := minf(float((segment["a"] as Vector3).y),
			float((segment["b"] as Vector3).y)) - float(segment["radius"])
		var previous := float(monster_controller.foot_contact_state.get(side, 99.0))
		monster_controller.foot_contact_state[side] = sole_y
		if previous > 0.62 and sole_y <= 0.62 \
				and monster_controller.ground_speed > 0.45:
			monster_controller.step_counter += 1
			_monster_step(side, segment)


func _monster_step(side: String = "right", segment: Dictionary = {}) -> void:
	if segment.is_empty():
		segment = monster_controller.segment_named("foot_" + side)
	if segment.is_empty():
		return
	var foot: Vector3 = ((segment["a"] as Vector3) + (segment["b"] as Vector3)) * 0.5
	foot.y = 0.25
	effect_manager.burst_kind("dust", foot)
	effect_manager._spawn_effect("shockwave", foot,
		Color(0.75, 0.7, 0.62), 4.2, 0.5)
	effect_manager._spawn_effect("scorch", Vector3(foot.x, 0.06, foot.z),
		Color(0.04, 0.04, 0.04, 0.55), 2.4, 7.0)
	# Persistent foot shaped crack and crater ring in the asphalt,
	# pooled and capped in the destruction manager.
	if destruction_manager != null \
			and destruction_manager.has_method("stamp_foot_crater"):
		destruction_manager.stamp_foot_crater(foot,
			monster_controller.monster_root.rotation.y)
	var player_pos: Vector3 = player_state.player.global_position
	var player_distance := MonsterContactRules.segment_point_distance(
		segment["a"], segment["b"], player_pos + Vector3(0, 0.8, 0)) \
		- float(segment["radius"])
	audio_manager.play_at("stomp", foot,
		clampf(-16.0 + 26.0 / maxf(player_pos.distance_to(
			monster_controller.monster_root.global_position), 4.0), -16.0, -3.0),
		1.0, 2)
	effect_manager.add_shake(clampf(0.5 - player_pos.distance_to(foot) * 0.008, 0.0, 0.45))
	if player_distance <= 0.42 and player_state.player.is_on_floor():
		player_controller._hurt_player(13.0, foot)
	var power := _phase_destruction_scale()
	for entry in destruction_registry.destructibles:
		if float(entry["damage"]) >= 1.0:
			continue
		var live_position: Vector3 = destruction_manager._entry_position(entry)
		var bounds := MonsterContactRules.entry_bounds(entry, live_position)
		var contact := MonsterContactRules.segment_aabb_contact(
			segment["a"], segment["b"], bounds["center"], bounds["half"],
			float(segment["radius"]))
		if not MonsterContactRules.contact_accepted(float(contact["distance"]), 0.22):
			continue
		var fraction := 0.0
		match String(entry["kind"]):
			"road":
				fraction = 0.035
			"tree", "car":
				fraction = 0.50
			"prop":
				fraction = 0.55
			"npc":
				fraction = 0.85
			"building":
				fraction = 0.045
		if fraction > 0.0:
			destruction_manager._damage_entry(entry, fraction * power,
				contact["point"], true)
	_knock_obstacles_near(foot, 2.6)


## Leg capsules push civilians and shove cars they truly overlap.
## Steering remains the soft layer; this is the hard contact layer.
func _resolve_leg_contacts(delta: float) -> void:
	if monster_controller.monster_state == "dead":
		return
	for key in _car_leg_cooldowns.keys():
		_car_leg_cooldowns[key] = maxf(float(_car_leg_cooldowns[key]) - delta, 0.0)
	var legs: Array = monster_controller.leg_segments()
	if npc_controller != null:
		for npc in npc_controller.npcs:
			if String(npc.get("state", "")) in ["fallen", "escaped", "rescued", "inside"]:
				continue
			var root: Node3D = npc.get("root", null)
			if root == null or not root.visible:
				continue
			if root.position.distance_squared_to(
					monster_controller.monster_root.position) > 625.0:
				continue
			for segment in legs:
				var push := MonsterContactRules.capsule_push_xz(
					root.position, 0.38, segment["a"], segment["b"],
					float(segment["radius"]))
				if push.length() > 0.001:
					root.position += push
					if npc_ai != null:
						npc_ai._npc_start_panic(npc,
							monster_controller.monster_root.position)
	for entry in destruction_registry.destructibles:
		if String(entry["kind"]) != "car" or float(entry["damage"]) >= 1.0:
			continue
		var car_id := String(entry["id"])
		if float(_car_leg_cooldowns.get(car_id, 0.0)) > 0.0:
			continue
		if destruction_manager._entry_position(entry).distance_squared_to(
				monster_controller.monster_root.position) > 625.0:
			continue
		var contact := contact_for_entry(entry,
			["thigh_left", "shin_left", "foot_left",
				"thigh_right", "shin_right", "foot_right"])
		if MonsterContactRules.contact_accepted(float(contact["distance"]), 0.05) \
				and monster_controller.ground_speed > 0.4:
			_car_leg_cooldowns[car_id] = 1.2
			var point: Vector3 = contact["point"]
			destruction_manager._damage_entry(entry, 0.28, point, true)
			var car: Dictionary = entry["car"]
			var away: Vector3 = (car["root"] as Node3D).global_position - point
			away.y = 0.0
			if away.length() > 0.1:
				car["velocity"] = away.normalized() * 5.5 + Vector3(0, 2.5, 0)
				car["wrecked"] = true
			effect_manager.burst_kind("sparks", point)


## Player death gives the monster ground, not free remote damage. It
## locks the nearest building and hurries there for a contact smash.
func monster_advance_tick() -> void:
	if monster_controller.monster_state in ["dead", "kneel"]:
		return
	monster_controller.aggro_player = false
	var best: Dictionary = {}
	var best_dist := 1e9
	for entry in destruction_registry.destructibles:
		if String(entry["kind"]) != "building" \
				or float(entry["damage"]) >= 0.92:
			continue
		var pos: Vector3 = destruction_manager._entry_position(entry)
		var dist: float = pos.distance_to(monster_controller.monster_root.position)
		if dist < best_dist:
			best_dist = dist
			best = entry
	monster_controller.advance_target = best
	monster_controller.monster_target = best
	monster_controller.target_age = 0.0
	monster_controller.smash_timer = minf(monster_controller.smash_timer, 0.35)
	audio_manager.play_at("roar", monster_controller.monster_root.global_position + Vector3(0, 23, 0), -5.0, 0.85, 3)
