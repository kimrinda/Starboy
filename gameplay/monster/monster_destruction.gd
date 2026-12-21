class_name MonsterDestruction
extends Node
## Monster attacks land here, on their animation impact frames. The AI
## schedules, this node executes: smash, bite, thrown cars and debris,
## building climb slam, footfall contact and the death advance tick.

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

func setup(dependencies: Dictionary) -> void:
	audio_manager = dependencies["audio"]
	destruction_manager = dependencies["destruction"]
	effect_manager = dependencies["effects"]
	monster_controller = dependencies["monster"]
	player_controller = dependencies["player"]
	player_state = dependencies["player_state"]
	destruction_registry = dependencies["registry"]
	traffic_manager = dependencies.get("traffic")
	game_state = dependencies.get("state")
	hud_controller = dependencies.get("hud")
	event_bus = dependencies.get("events")

var thrown: Array = []

func schedule_impact(kind: String, delay: float, payload: Dictionary = {}) -> void:
	var impact := payload.duplicate()
	impact["kind"] = kind
	impact["timer"] = delay
	monster_controller.pending_impacts.append(impact)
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

func _phase_destruction_scale() -> float:
	var scale := MonsterCombatRules.phase_destruction_multiplier(
		monster_controller.phase)
	if game_state != null:
		scale *= clampf(game_state.act_pressure(), 0.85, 1.3)
		scale *= float(GameStateRules.difficulty_multipliers(
			game_state.difficulty)["destruction"])
	return scale

## Legacy entry point: now schedules the smash on its impact frame.
func _monster_smash() -> void:
	if monster_controller.monster_target.is_empty():
		return
	schedule_impact("smash", MonsterCombatRules.impact_delay("smash"),
		{"entry": monster_controller.monster_target})

func _execute_smash(impact: Dictionary) -> void:
	var entry: Dictionary = impact.get("entry", {})
	if entry.is_empty() or float(entry.get("damage", 1.0)) >= 1.0:
		entry = monster_controller.monster_target
	if entry.is_empty():
		return
	var target_pos = destruction_manager._entry_position(entry)
	var smash_point := Vector3(target_pos.x, 1.0, target_pos.z)
	var consequences: Dictionary = monster_controller.consequences()
	var power := float(consequences["smash_multiplier"]) \
		* _phase_destruction_scale()
	audio_manager.play_sound("stomp", -1.0, 0.75)
	audio_manager.play_sound("crumble", -5.0)
	effect_manager.burst_kind("dust", smash_point + Vector3(0, 2.5, 0))
	effect_manager.burst_kind("sparks", smash_point + Vector3(0, 1.5, 0))
	effect_manager._spawn_effect("shockwave", smash_point, Color(0.8, 0.72, 0.6), 9.0, 0.55)
	effect_manager._flash(smash_point + Vector3(0, 3, 0), Color(1.0, 0.7, 0.4), 2.2)
	var player_dist = player_state.player.global_position.distance_to(smash_point)
	effect_manager.add_shake(clampf(0.85 - player_dist * 0.01, 0.15, 0.8))
	if player_dist < 10.0 and player_state.player.is_on_floor():
		player_controller._hurt_player(15.0 * power, smash_point)
	var kind := String(entry["kind"])
	var main_fraction := (0.17 if kind == "building" else 0.34) * power
	destruction_manager._damage_entry(entry, main_fraction,
		monster_controller.monster_root.position, true)
	for other in destruction_registry.destructibles:
		if other == entry or float(other["damage"]) >= 1.0:
			continue
		var pos = destruction_manager._entry_position(other)
		var dist: float = Vector2(pos.x - smash_point.x, pos.z - smash_point.z).length()
		if dist < 12.0:
			var fraction := lerpf(0.16, 0.025, dist / 12.0) * power
			if String(other["kind"]) == "building":
				fraction *= 0.45
			destruction_manager._damage_entry(other, fraction, smash_point, true)
	if float(entry.get("damage", 0.0)) > 0.92:
		monster_controller.monster_target = {}

func schedule_bite() -> void:
	schedule_impact("bite", MonsterCombatRules.impact_delay("bite"))

func _execute_bite(_impact: Dictionary) -> void:
	var to_player = player_state.player.global_position \
		- monster_controller.monster_root.position
	to_player.y = 0.0
	var facing := MovementRules.monster_forward(
		monster_controller.monster_root.rotation.y)
	if to_player.length() < 11.0 and to_player.length() > 0.1 \
			and facing.dot(to_player.normalized()) > 0.45:
		var damage := float(monster_controller.consequences()["bite_damage"])
		player_controller._hurt_player(damage,
			monster_controller.monster_root.position)
		audio_manager.play_sound("flesh_hit", -4.0, 0.7)

## Throw a real traffic car when one is in reach, debris otherwise. The
## car keeps its destruction entry, so the throw costs the city twice:
## the wreck and wherever it lands.
func schedule_throw() -> void:
	schedule_impact("throw_release",
		MonsterCombatRules.impact_delay("throw_release"))

func _execute_throw(_impact: Dictionary) -> void:
	var origin: Vector3 = monster_controller.monster_root.global_position \
		+ Vector3(0, 14.0, 0)
	var spread := float(monster_controller.consequences()["throw_spread"])
	var target: Vector3 = player_state.player.global_position + Vector3(
		game_state.rng.randf_range(-spread, spread), 0.0,
		game_state.rng.randf_range(-spread, spread))
	var flight_time := clampf(origin.distance_to(target) / 30.0, 0.9, 2.2)
	var velocity: Vector3 = (target - origin) / flight_time
	velocity.y = (target.y - origin.y) / flight_time + 11.0 * flight_time
	audio_manager.play_sound("roar", -7.0, 1.2)
	var car_entry: Dictionary = {}
	var car: Dictionary = {}
	if traffic_manager != null:
		var best_dist := 30.0
		for entry in destruction_registry.destructibles:
			if String(entry["kind"]) != "car" \
					or float(entry["damage"]) >= 1.0:
				continue
			var pos = destruction_manager._entry_position(entry)
			var dist: float = pos.distance_to(monster_controller.monster_root.position)
			if dist < best_dist:
				best_dist = dist
				car_entry = entry
				car = entry["car"]
	if not car.is_empty():
		var root: Node3D = car["root"]
		root.position = origin
		car["wrecked"] = true
		car["current_speed"] = 0.0
		car["velocity"] = velocity
		car["spin"] = game_state.rng.randf_range(-2.6, 2.6)
		destruction_manager._damage_entry(car_entry, 0.45, origin, true)
		thrown.append({"node": root, "entry": car_entry, "car": car,
			"timer": flight_time + 1.5, "landed": false})
		if hud_controller != null:
			hud_controller.show_message("It threw a car. Move!", 1.8)
	else:
		var node := Node3D.new()
		node.position = origin
		add_child(node)
		MF.box(node, Vector3(2.6, 1.6, 3.4), Vector3.ZERO, Color(0.42, 0.4, 0.38))
		MF.box(node, Vector3(1.8, 1.0, 1.8), Vector3(0.4, 0.9, 0.3),
			Color(0.35, 0.33, 0.31))
		thrown.append({"node": node, "entry": {}, "car": {},
			"velocity": velocity, "timer": flight_time + 1.5,
			"landed": false, "debris": true})

func _update_thrown(delta: float) -> void:
	for i in range(thrown.size() - 1, -1, -1):
		var item: Dictionary = thrown[i]
		var node: Node3D = item["node"]
		if not is_instance_valid(node):
			thrown.remove_at(i)
			continue
		if bool(item.get("debris", false)):
			var velocity: Vector3 = item["velocity"]
			velocity.y -= 22.0 * delta
			item["velocity"] = velocity
			node.position += velocity * delta
			node.rotation.x += delta * 2.2
			node.rotation.z += delta * 1.4
		item["timer"] = float(item["timer"]) - delta
		var landed := node.position.y <= 0.8 and float(item["timer"]) < 1.5
		if landed and not bool(item["landed"]):
			item["landed"] = true
			_thrown_impact(node.global_position, item)
		if float(item["timer"]) <= 0.0:
			if bool(item.get("debris", false)):
				node.queue_free()
			thrown.remove_at(i)

func _thrown_impact(point: Vector3, item: Dictionary) -> void:
	point.y = 0.6
	audio_manager.play_sound("explosion", -6.0, 0.8)
	audio_manager.play_sound("crumble", -6.0)
	effect_manager.burst_kind("dust", point + Vector3(0, 1.0, 0))
	effect_manager.burst_kind("sparks", point)
	effect_manager._spawn_effect("shockwave", point, Color(0.8, 0.72, 0.6), 8.0, 0.5)
	var player_dist: float = player_state.player.global_position.distance_to(point)
	effect_manager.add_shake(clampf(0.7 - player_dist * 0.01, 0.1, 0.65))
	if player_dist < 6.5 and player_state.player.is_on_floor():
		player_controller._hurt_player(19.0, point)
	var power := _phase_destruction_scale()
	for entry in destruction_registry.destructibles:
		if entry == item.get("entry", {}) or float(entry["damage"]) >= 1.0:
			continue
		var pos = destruction_manager._entry_position(entry)
		var dist: float = Vector2(pos.x - point.x, pos.z - point.z).length()
		if dist < 10.0:
			var fraction := lerpf(0.22, 0.03, dist / 10.0) * power
			if String(entry["kind"]) == "building":
				fraction *= 0.5
			destruction_manager._damage_entry(entry, fraction, point, true)

## Building climb into a wall slam. The AI raises the body through
## climb_timer, the impact lands here at the scheduled frame.
func schedule_climb_slam(entry: Dictionary) -> void:
	monster_controller.climb_timer = MonsterCombatRules.impact_delay("climb_slam")
	schedule_impact("climb_slam", MonsterCombatRules.impact_delay("climb_slam"),
		{"entry": entry})

func _execute_wall_slam(impact: Dictionary) -> void:
	monster_controller.climb_timer = 0.0
	var entry: Dictionary = impact.get("entry", {})
	if entry.is_empty():
		entry = monster_controller.monster_target
	if entry.is_empty():
		return
	var pos = destruction_manager._entry_position(entry)
	var point := Vector3(pos.x, 2.0, pos.z)
	var power := float(monster_controller.consequences()["smash_multiplier"]) \
		* _phase_destruction_scale()
	audio_manager.play_sound("crumble", -2.0, 0.85)
	audio_manager.play_sound("stomp", -2.0, 0.65)
	effect_manager.burst_kind("dust", point + Vector3(0, 5.0, 0))
	effect_manager.burst_kind("sparks", point + Vector3(0, 3.0, 0))
	effect_manager._spawn_effect("shockwave", point, Color(0.82, 0.74, 0.62), 13.0, 0.65)
	var player_dist: float = player_state.player.global_position.distance_to(point)
	effect_manager.add_shake(clampf(0.95 - player_dist * 0.01, 0.2, 0.9))
	if player_dist < 13.0 and player_state.player.is_on_floor():
		player_controller._hurt_player(17.0 * power, point)
	destruction_manager._damage_entry(entry, 0.3 * power,
		monster_controller.monster_root.position, true)
	for other in destruction_registry.destructibles:
		if other == entry or float(other["damage"]) >= 1.0:
			continue
		var other_pos = destruction_manager._entry_position(other)
		var dist: float = Vector2(other_pos.x - point.x, other_pos.z - point.z).length()
		if dist < 15.0:
			var fraction := lerpf(0.18, 0.03, dist / 15.0) * power
			if String(other["kind"]) == "building":
				fraction *= 0.5
			destruction_manager._damage_entry(other, fraction, point, true)
	if float(entry.get("damage", 0.0)) > 0.92:
		monster_controller.monster_target = {}

## Footfall contact at the real foot marker. Called on walk cycle sign
## changes, which the AI now derives from ground speed and stride length.
func _monster_step() -> void:
	var foot_name := "foot_right" if monster_controller.last_step_sign > 0.0 \
		else "foot_left"
	var foot: Vector3 = monster_controller.marker_position(foot_name)
	# Bone foot origins sit above the sole. Contact is at street level
	# under the foot, wherever the swing has carried it.
	foot.y = 0.4
	effect_manager.burst_kind("dust", foot)
	effect_manager._spawn_effect("shockwave", foot, Color(0.75, 0.7, 0.62), 4.5, 0.5)
	var player_pos: Vector3 = player_state.player.global_position
	var dist: float = player_pos.distance_to(foot)
	audio_manager.play_sound("stomp",
		clampf(-16.0 + 26.0 / maxf(player_pos.distance_to(
			monster_controller.monster_root.global_position), 4.0), -16.0, -3.0))
	effect_manager.add_shake(clampf(0.5 - dist * 0.008, 0.0, 0.45))
	if dist < 5.5 and player_state.player.is_on_floor():
		player_controller._hurt_player(11.0,
			monster_controller.monster_root.global_position)
	var power := _phase_destruction_scale()
	for entry in destruction_registry.destructibles:
		if float(entry["damage"]) >= 1.0:
			continue
		var pos = destruction_manager._entry_position(entry)
		var flat_dist := Vector2(pos.x - foot.x, pos.z - foot.z).length()
		match String(entry["kind"]):
			"road":
				if flat_dist < 10.0:
					destruction_manager._damage_entry(entry, 0.025 * power, foot, true)
			"tree", "car":
				if flat_dist < 4.5:
					destruction_manager._damage_entry(entry, 0.42 * power, foot, true)
			"npc":
				if flat_dist < 4.0:
					destruction_manager._damage_entry(entry, 0.8, foot, true)

## Nobody is shooting, so the monster takes ground and a free smash.
## Called on player death and checkpoint restore pressure.
func monster_advance_tick() -> void:
	if monster_controller.monster_state in ["dead", "kneel"]:
		return
	var facing := MovementRules.monster_forward(
		monster_controller.monster_root.rotation.y)
	monster_controller.monster_root.position += facing * 11.0
	monster_controller.monster_root.position.x = clampf(
		monster_controller.monster_root.position.x, -10.5, 10.5)
	monster_controller.monster_root.position.z = clampf(
		monster_controller.monster_root.position.z, -158.0, 158.0)
	monster_controller.aggro_player = false
	monster_controller.monster_target = {}
	var best: Dictionary = {}
	var best_dist := 1e9
	for entry in destruction_registry.destructibles:
		if String(entry["kind"]) != "building" \
				or float(entry["damage"]) >= 0.92:
			continue
		var pos = destruction_manager._entry_position(entry)
		var dist: float = pos.distance_to(monster_controller.monster_root.position)
		if dist < best_dist:
			best_dist = dist
			best = entry
	if not best.is_empty():
		destruction_manager._damage_entry(best,
			0.14 * _phase_destruction_scale(),
			monster_controller.monster_root.position, true)
		effect_manager.burst_kind("dust",
			destruction_manager._entry_position(best) + Vector3(0, 4, 0))
		audio_manager.play_sound("crumble", -4.0)
