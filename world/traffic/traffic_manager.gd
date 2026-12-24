class_name TrafficManager
extends Node3D
## Traffic on a real street network: avenue, four cross streets, east
## side road and west service lane. Cars turn at intersections, obey
## the shared signal cycle, stop for people, the hero and the monster,
## and parked cars line the curbs. Kit car, taxi and van pieces are
## extracted per node by VehicleController.

const ActorKit := preload("res://factories/actor_factory.gd")

const MAX_CARS := 12
const PARKED_CARS := 10
var audio_manager: Node
var effect_manager: Node
var monster_controller: Node
var npc_controller: Node
var player_state: Node
var destruction_registry: Node
var game_state: Node

func setup(dependencies: Dictionary) -> void:
	audio_manager = dependencies["audio"]
	effect_manager = dependencies["effects"]
	monster_controller = dependencies["monster"]
	npc_controller = dependencies["npc"]
	player_state = dependencies["player_state"]
	destruction_registry = dependencies["registry"]
	game_state = dependencies["state"]

var cars: Array = []
var _lamp_nodes: Array = []
var _lamp_timer := 0.0
var _signal_cache: Dictionary = {}
var _signal_cache_frame := -1
var obstacle_distance_checks := 0


func _build_traffic() -> void:
	var colors: Array = [
		Color(0.9, 0.25, 0.2), Color(0.2, 0.45, 0.9), Color(0.95, 0.8, 0.25),
		Color(0.9, 0.9, 0.92), Color(0.25, 0.75, 0.45), Color(0.55, 0.35, 0.85),
		Color(0.95, 0.55, 0.2), Color(0.3, 0.32, 0.36),
	]
	for i in MAX_CARS:
		var direction := 1.0 if i % 2 == 0 else -1.0
		var lane_x := _avenue_lane(direction)
		var car := VehicleController.build_car(self,
			colors[i % colors.size()], i)
		var root: Node3D = car["root"]
		root.position = Vector3(lane_x, 0.05,
			-150.0 + float(i) * 26.0 + game_state.rng.randf_range(-5.0, 5.0))
		root.rotation.y = 0.0 if direction > 0.0 else PI
		var entry := _make_entry(car, direction, false)
		entry["home_position"] = root.position
		entry["home_rotation"] = root.rotation.y
		cars.append(entry)
		_register_car(entry, i)
	_build_parked_cars(colors)


func _make_entry(car: Dictionary, direction: float, parked: bool) -> Dictionary:
	return {
		"root": car["root"], "wheels": car["wheels"],
		"front_wheels": car.get("front_wheels", []),
		"body": car.get("body"), "alarm": car.get("alarm"), "collider": car.get("collider"),
		"alarm_timer": 0.0, "direction": direction,
		"speed": game_state.rng.randf_range(8.0, 12.5),
		"current_speed": 0.0,
		"honk_cooldown": game_state.rng.randf_range(1.0, 5.0),
		"wrecked": false, "velocity": Vector3.ZERO, "spin": 0.0,
		"parked": parked, "route": [], "axis": "avenue",
		"heading": Vector3(0.0, 0.0, direction),
		"variant": car.get("variant", ""),
		"wheel_count": int(car.get("wheel_count", 4)),
		"wheel_source": String(car.get("wheel_source", "")),
		"wheel_base_bases": car.get("wheel_base_bases", []),
		"wheel_spin": 0.0,
		"size": car.get("size", Vector3(1.95, 1.35, 4.65)),
		"home_position": Vector3.ZERO, "home_rotation": 0.0,
	}


func _register_car(entry: Dictionary, index: int) -> void:
	var root: Node3D = entry["root"]
	destruction_registry.destructibles.append({
		"id": "car_%d" % index, "kind": "car", "node": root,
		"weight": DestructionCalculator.destruction_weight("car"),
		"hp": 220.0, "position": root.position, "radius": 2.6,
		"car": entry, "parked": bool(entry["parked"]), "collider": entry.get("collider"),
		"zone_id": String(EnvironmentData.zone_at_z(root.position.z)["id"]),
	})


func _build_parked_cars(colors: Array) -> void:
	var spots: Array = []
	for z in [-142.0, -104.0, -64.0, -44.0, 14.0, 58.0, 102.0, 142.0]:
		var side := 1.0 if int(z) % 2 == 0 else -1.0
		spots.append({
			"position": Vector3(side * 7.55, 0.05, z),
			"yaw": PI if side > 0.0 else 0.0,
			"direction": -side,
		})
	spots.append({"position": Vector3(-24.0, 0.05, -83.8),
		"yaw": PI * 0.5, "direction": 1.0})
	spots.append({"position": Vector3(30.0, 0.05, 96.2),
		"yaw": -PI * 0.5, "direction": -1.0})
	for i in mini(PARKED_CARS, spots.size()):
		var spot: Dictionary = spots[i]
		var car := VehicleController.build_car(self,
			colors[(i + 3) % colors.size()], i + 1)
		var root: Node3D = car["root"]
		root.position = spot["position"]
		root.rotation.y = float(spot["yaw"])
		var entry := _make_entry(car, float(spot["direction"]), true)
		entry["heading"] = Vector3(sin(root.rotation.y), 0.0,
			cos(root.rotation.y))
		entry["home_position"] = root.position
		entry["home_rotation"] = root.rotation.y
		cars.append(entry)
		_register_car(entry, MAX_CARS + i)


static func _avenue_lane(direction: float) -> float:
	return -4.4 if direction > 0.0 else 4.4


static func _cross_lane(cross_z: float, direction_x: float) -> float:
	return cross_z + 4.4 if direction_x > 0.0 else cross_z - 4.4


static func _side_lane(side: float, direction: float) -> float:
	if side > 0.0:
		return 35.2 if direction > 0.0 else 40.8
	return -38.0 if direction > 0.0 else -35.0


func _update_cars(delta: float) -> void:
	_update_traffic_lamps(delta)
	for i in cars.size():
		cars[i]["alarm_phase"] = float(i)
		_update_car(cars[i], delta)


func _update_traffic_lamps(delta: float) -> void:
	_lamp_timer -= delta
	if _lamp_timer > 0.0:
		return
	_lamp_timer = 0.25
	if _lamp_nodes.is_empty() and is_inside_tree():
		_lamp_nodes = get_tree().get_nodes_in_group("traffic_light_lamp")
	for lamp in _lamp_nodes:
		if not is_instance_valid(lamp):
			continue
		var state := EnvironmentData.traffic_light_state(
			float(lamp.get_meta("cross_z")), game_state.elapsed)
		var axis := String(lamp.get_meta("axis"))
		lamp.visible = String(state[axis]) == String(lamp.get_meta("color"))


func _update_car(car: Dictionary, delta: float) -> void:
	var root: Node3D = car["root"]
	if (car["velocity"] as Vector3) != Vector3.ZERO:
		_update_thrown_car(car, delta)
		return
	car["alarm_timer"] = maxf(float(car.get("alarm_timer", 0.0)) - delta, 0.0)
	var alarm_node: Node3D = car.get("alarm")
	if alarm_node != null:
		alarm_node.visible = float(car["alarm_timer"]) > 0.0 \
			and sin(game_state.elapsed * 14.0 + float(car.get("alarm_phase", 0.0))) > 0.0
	if bool(car["wrecked"]) or bool(car.get("parked", false)):
		return
	var route: Array = car["route"]
	# Reset and save load teleport cars; drop stale routes then.
	if not route.is_empty() and root.position.distance_to(route[0]) > 95.0:
		route.clear()
	if route.is_empty():
		_plan_route(car)
		route = car["route"]
		if route.is_empty():
			return
	var heading: Vector3 = car["heading"]
	var target: Vector3 = route[0]
	var to_target := target - root.position
	to_target.y = 0.0
	if to_target.length() < 3.6:
		route.pop_front()
		if route.is_empty():
			_plan_route(car)
			route = car["route"]
		if route.is_empty():
			return
		target = route[0]
		to_target = target - root.position
		to_target.y = 0.0
	var desired := to_target.normalized() if to_target.length() > 0.01 \
		else heading
	var turn_angle := heading.signed_angle_to(desired, Vector3.UP)
	var target_speed := float(car["speed"])
	if absf(turn_angle) > 0.32:
		target_speed = minf(target_speed, 4.6)
	elif absf(turn_angle) > 0.14:
		target_speed = minf(target_speed, 7.0)
	target_speed = minf(target_speed, _signal_speed(car, heading))
	target_speed = minf(target_speed, _obstacle_speed(car, heading))
	var current := lerpf(float(car["current_speed"]), target_speed,
		1.0 - exp(-2.4 * delta))
	if target_speed <= 0.01 and current < 0.25:
		current = 0.0
	car["current_speed"] = current
	# Pure pursuit steering gives readable arcs through intersections.
	var turn_rate := clampf(1.9 - current * 0.07, 0.75, 1.9)
	var yaw_step := clampf(turn_angle, -turn_rate * delta, turn_rate * delta)
	heading = heading.rotated(Vector3.UP, yaw_step).normalized()
	car["heading"] = heading
	car["direction"] = signf(heading.z) if absf(heading.z) > 0.2 \
		else float(car["direction"])
	root.position += heading * current * delta
	root.position.y = 0.05
	root.rotation.y = atan2(heading.x, heading.z)
	root.rotation.z = lerpf(root.rotation.z,
		clampf(-yaw_step * current * 0.012, -0.06, 0.06),
		1.0 - exp(-6.0 * delta))
	VehicleController.update_wheels(car, current * delta / 0.38,
		clampf(turn_angle * 0.55, -0.5, 0.5))
	# Avenue ends loop through the gates instead of teleporting.
	if root.position.z > 166.0 and absf(root.position.x) < 12.0:
		root.position.z = -166.0
		car["route"] = []
		root.reset_physics_interpolation()
	elif root.position.z < -166.0 and absf(root.position.x) < 12.0:
		root.position.z = 166.0
		car["route"] = []
		root.reset_physics_interpolation()


func _update_thrown_car(car: Dictionary, delta: float) -> void:
	var root: Node3D = car["root"]
	var velocity: Vector3 = car["velocity"]
	# Airborne wrecks do not block the hero. The collider comes back
	# the moment the car rests, at every damage state.
	VehicleController.set_collider_enabled(car, false)
	velocity.y -= 22.0 * delta
	root.position += velocity * delta
	root.rotation.y += float(car["spin"]) * delta
	root.rotation.z += float(car["spin"]) * 0.6 * delta
	# Rest height from the tilted bounding box, not a hard coded 0.05,
	# so a car landing rolled or pitched rests on its lowest corner
	# instead of sinking that corner through the asphalt.
	var size: Vector3 = car.get("size", Vector3(1.95, 1.35, 4.65))
	var rest_y := VehicleController.tilted_rest_y(root.rotation, size,
		size.y * 0.5 + 0.08)
	if root.position.y <= rest_y:
		root.position.y = rest_y
		if absf(velocity.y) > 3.0:
			velocity.y = -velocity.y * 0.32
			effect_manager.burst_kind("sparks", root.position + Vector3(0, 0.6, 0))
			audio_manager.play_at("crumble", root.position, -10.0, 1.3, 2, velocity)
		else:
			velocity = Vector3.ZERO
			root.rotation.z = clampf(root.rotation.z, -0.5, 0.5)
			root.position.y = VehicleController.tilted_rest_y(
				root.rotation, size, size.y * 0.5 + 0.08)
			car["route"] = []
			VehicleController.set_collider_enabled(car, true)
	car["velocity"] = velocity


func _signal_speed(car: Dictionary, heading: Vector3) -> float:
	var root: Node3D = car["root"]
	var axis := String(car.get("axis", "avenue"))
	var frame := Engine.get_physics_frames()
	if frame != _signal_cache_frame:
		_signal_cache_frame = frame
		_signal_cache = {}
		for cross in EnvironmentData.CROSS_STREETS:
			_signal_cache[float(cross["z"])] = \
				EnvironmentData.traffic_light_state(float(cross["z"]),
					game_state.elapsed)
	for cross in EnvironmentData.CROSS_STREETS:
		var cross_z := float(cross["z"])
		var state: Dictionary = _signal_cache[cross_z]
		if axis == "avenue" and absf(heading.z) > 0.55:
			var direction := signf(heading.z)
			var stop_z := cross_z - direction * 11.5
			var distance := (stop_z - root.position.z) * direction
			if distance > 0.0 and distance < 16.0 \
					and absf(root.position.x) < 9.5:
				var light := String(state["avenue"])
				if light == "red":
					return 0.0 if distance < 5.0 else 3.2
				if light == "amber" and distance > 4.5:
					return 0.0
		elif axis == "cross" and absf(heading.x) > 0.55 \
				and absf(root.position.z - cross_z) < 8.5:
			var direction_x := signf(heading.x)
			var stop_x := -direction_x * 11.5
			var distance := (stop_x - root.position.x) * direction_x
			if distance > 0.0 and distance < 16.0:
				var light := String(state["cross"])
				if light == "red":
					return 0.0 if distance < 5.0 else 3.2
				if light == "amber" and distance > 4.5:
					return 0.0
	return INF


func _obstacle_speed(car: Dictionary, heading: Vector3) -> float:
	var root: Node3D = car["root"]
	var limit := INF
	# Monster ahead.
	if monster_controller.monster_state != "dead":
		var to_monster: Vector3 = monster_controller.monster_root.position \
			- root.position
		to_monster.y = 0.0
		var ahead := to_monster.dot(heading)
		var lateral := absf(to_monster.dot(
			Vector3(-heading.z, 0.0, heading.x)))
		if ahead > 0.0 and ahead < 34.0 and lateral < 8.5:
			limit = 0.0
			car["honk_cooldown"] = float(car["honk_cooldown"]) - 0.016
			if float(car["honk_cooldown"]) <= 0.0:
				car["honk_cooldown"] = game_state.rng.randf_range(1.6, 4.5)
				audio_manager.play_at("honk", root.position + Vector3(0, 1, 0), -14.0,
					game_state.rng.randf_range(0.9, 1.15), 0,
					heading * float(car.get("current_speed", 0.0)))
	# Other cars, parked cars included.
	for other in cars:
		if other == car:
			continue
		var other_pos: Vector3 = (other["root"] as Node3D).position
		obstacle_distance_checks += 1
		if root.position.distance_squared_to(other_pos) > 100.0:
			continue
		var gap := _ahead_gap(root.position, other_pos, heading)
		if gap > 0.0 and gap < 8.5:
			limit = minf(limit, float(other["current_speed"]))
	# Hero and civilians crossing.
	if player_state.player != null:
		var gap := _ahead_gap(root.position,
			player_state.player.global_position, heading)
		if gap > 0.0 and gap < 7.0:
			limit = 0.0
	for npc in npc_controller.npcs:
		if String(npc["state"]) in ["fallen", "escaped", "rescued"]:
			continue
		var npc_pos: Vector3 = (npc["root"] as Node3D).position
		obstacle_distance_checks += 1
		if root.position.distance_squared_to(npc_pos) > 64.0:
			continue
		var gap := _ahead_gap(root.position, npc_pos, heading, 1.9)
		if gap > 0.0 and gap < 6.5:
			limit = 0.0
			break
	return limit


static func _ahead_gap(from: Vector3, to: Vector3, heading: Vector3,
		lateral_limit: float = 1.7) -> float:
	var delta := to - from
	delta.y = 0.0
	var lateral := absf(delta.dot(Vector3(-heading.z, 0.0, heading.x)))
	if lateral > lateral_limit:
		return -1.0
	return delta.dot(heading)


func _plan_route(car: Dictionary) -> void:
	var root: Node3D = car["root"]
	var heading: Vector3 = car["heading"]
	if heading.length() < 0.1:
		heading = Vector3(sin(root.rotation.y), 0.0, cos(root.rotation.y))
		car["heading"] = heading
	var pos := root.position
	var on_cross := false
	var nearest_cross_z := 0.0
	var nearest_cross_dist := INF
	for cross in EnvironmentData.CROSS_STREETS:
		var dist := absf(pos.z - float(cross["z"]))
		if dist < nearest_cross_dist:
			nearest_cross_dist = dist
			nearest_cross_z = float(cross["z"])
	if nearest_cross_dist < 8.5 and absf(pos.x) > 11.0:
		on_cross = true
	if on_cross and absf(heading.x) > 0.4:
		_plan_cross_route(car, nearest_cross_z)
	elif absf(pos.x) > 27.0 and absf(heading.z) > 0.4:
		_plan_side_route(car)
	else:
		_plan_avenue_route(car)


func _next_cross_ahead(z: float, direction: float) -> float:
	var best := 0.0
	var best_dist := INF
	for cross in EnvironmentData.CROSS_STREETS:
		var cross_z := float(cross["z"])
		var dist := (cross_z - z) * direction
		if dist > 16.0 and dist < best_dist:
			best_dist = dist
			best = cross_z
	return best


func _plan_avenue_route(car: Dictionary) -> void:
	var root: Node3D = car["root"]
	var heading: Vector3 = car["heading"]
	var direction := signf(heading.z)
	if direction == 0.0:
		direction = float(car["direction"])
	var lane_x := _avenue_lane(direction)
	var cross_z := _next_cross_ahead(root.position.z, direction)
	car["axis"] = "avenue"
	if cross_z == 0.0:
		# Run to the gate, the update loop wraps to the far end.
		car["route"] = [Vector3(lane_x, 0.05, direction * 168.0)]
		return
	var roll: float = game_state.rng.randf()
	# Market Street east is blocked by the wreck event.
	var blocked_east := absf(cross_z + 30.0) < 0.1
	if roll < 0.42:
		# Straight through, plan again beyond the intersection.
		car["route"] = [
			Vector3(lane_x, 0.05, cross_z - direction * 12.0),
			Vector3(lane_x, 0.05, cross_z + direction * 22.0),
		]
		return
	var side := 1.0 if game_state.rng.randf() < 0.55 else -1.0
	if blocked_east and side > 0.0:
		side = -1.0
	var direction_x := side
	car["axis"] = "cross"
	car["route"] = [
		Vector3(lane_x, 0.05, cross_z - direction * 13.0),
		Vector3(lane_x + side * 3.5, 0.05,
			_cross_lane(cross_z, direction_x)),
		Vector3(side * 30.0, 0.05, _cross_lane(cross_z, direction_x)),
	]


func _plan_cross_route(car: Dictionary, cross_z: float) -> void:
	var root: Node3D = car["root"]
	var heading: Vector3 = car["heading"]
	var direction_x := signf(heading.x)
	var lane_z := _cross_lane(cross_z, direction_x)
	car["axis"] = "cross"
	var side := signf(root.position.x)
	if side == 0.0:
		side = direction_x
	if side != direction_x:
		# Heading back into the avenue: turn onto an avenue lane.
		var direction := 1.0 if game_state.rng.randf() < 0.5 else -1.0
		var lane_x := _avenue_lane(direction)
		car["route"] = [
			Vector3(-direction_x * 16.0, 0.05, lane_z),
			Vector3(lane_x, 0.05, cross_z + direction * 10.0),
			Vector3(lane_x, 0.05, cross_z + direction * 26.0),
		]
		car["axis"] = "avenue"
		return
	# Near the side road, turn onto it and loop to another cross street.
	if absf(root.position.x) > 24.0 and game_state.rng.randf() < 0.72:
		var direction := 1.0 if game_state.rng.randf() < 0.5 else -1.0
		var side_x := _side_lane(side, direction)
		var target_cross := _next_cross_ahead(cross_z, direction)
		if target_cross == 0.0:
			direction = -direction
			side_x = _side_lane(side, direction)
			target_cross = _next_cross_ahead(cross_z, direction)
		car["axis"] = "side"
		car["route"] = [
			Vector3(side_x, 0.05, lane_z),
			Vector3(side_x, 0.05, target_cross
				- direction * 4.4),
		]
		return
	# Otherwise continue to the cross street end and loop back.
	var end_x := direction_x * 62.0
	car["route"] = [
		Vector3(end_x, 0.05, lane_z),
		Vector3(end_x + direction_x * 4.0, 0.05, cross_z),
		Vector3(end_x, 0.05, _cross_lane(cross_z, -direction_x)),
		Vector3(side * 30.0, 0.05, _cross_lane(cross_z, -direction_x)),
	]


func _plan_side_route(car: Dictionary) -> void:
	var root: Node3D = car["root"]
	var heading: Vector3 = car["heading"]
	var direction := signf(heading.z)
	if direction == 0.0:
		direction = 1.0
	var side := signf(root.position.x)
	var lane_x := _side_lane(side, direction)
	var cross_z := _next_cross_ahead(root.position.z, direction)
	car["axis"] = "side"
	if cross_z == 0.0:
		car["route"] = [Vector3(lane_x, 0.05, direction * 164.0)]
		return
	# Turn back toward the avenue on this cross street.
	var direction_x := -side
	car["route"] = [
		Vector3(lane_x, 0.05, cross_z - direction * 10.0),
		Vector3(lane_x + direction_x * 4.0, 0.05,
			_cross_lane(cross_z, direction_x)),
		Vector3(direction_x * -30.0, 0.05,
			_cross_lane(cross_z, direction_x)),
	]
	# The last waypoint sits on the avenue side of the intersection;
	# the planner then treats the car as cross traffic heading in.
	car["axis"] = "cross"
