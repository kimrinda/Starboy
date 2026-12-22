class_name NpcNavigation
extends Node


var monster_controller: Node
var npc_controller: Node
var player_state: Node
var destruction_registry: Node
var game_state: Node
var traffic_manager: Node

func setup(dependencies: Dictionary) -> void:
	monster_controller = dependencies["monster"]
	npc_controller = dependencies["npc"]
	player_state = dependencies["player_state"]
	destruction_registry = dependencies["registry"]
	game_state = dependencies["state"]
	traffic_manager = dependencies["traffic"]


func _npc_steer(npc: Dictionary, desired: Vector3, speed: float, delta: float) -> void:
	var root: Node3D = npc["root"]
	# Gather nearby obstacles: lamps and trees, cars, people, the hero and
	# the monster feet. Only close ones matter, so this stays cheap.
	var nearby: Array = []
	# Final door, bus and shelter approach: static props such as the
	# bus itself must not wall off the doorway people are entering.
	var final_leg := String(npc["state"]) in ["panic", "enter", "exit"] \
		and (npc.get("route", []) as Array).size() <= 2
	for obstacle in destruction_registry.obstacles:
		if final_leg:
			break
		var center: Vector3 = obstacle["position"]
		if root.position.distance_squared_to(center) < 30.0:
			nearby.append(obstacle)
	for car in traffic_manager.cars:
		var car_pos: Vector3 = (car["root"] as Node3D).position
		if root.position.distance_squared_to(car_pos) < 42.0:
			nearby.append({"position": car_pos, "radius": 1.7})
	for other in npc_controller.npcs:
		if other == npc or String(other["state"]) in ["fallen", "escaped", "rescued"]:
			continue
		var other_pos: Vector3 = (other["root"] as Node3D).position
		if root.position.distance_squared_to(other_pos) < 9.0:
			nearby.append({"position": other_pos, "radius": 0.42})
	if root.position.distance_squared_to(player_state.player.position) < 9.0:
		nearby.append({"position": player_state.player.position, "radius": 0.45})
	if monster_controller.monster_state != "dead":
		var feet = monster_controller.monster_root.position
		if root.position.distance_squared_to(feet) < 160.0:
			nearby.append({"position": feet, "radius": 4.2})
	var steer := desired + NpcNavigationRules.avoidance_vector(root.position, desired, nearby)
	# Unstuck recovery: barely moved while trying means sidestep hard.
	npc["stuck_window"] = float(npc["stuck_window"]) + delta
	if float(npc["escape_timer"]) > 0.0:
		npc["escape_timer"] = float(npc["escape_timer"]) - delta
		steer = npc["escape_direction"]
	elif float(npc["stuck_window"]) >= 0.9:
		var displacement := root.position.distance_to(npc["stuck_anchor"])
		if NpcNavigationRules.is_stuck(true, displacement, float(npc["stuck_window"])):
			npc["escape_direction"] = NpcNavigationRules.unstuck_direction(desired,
				int(npc["seed"]) + int(game_state.elapsed))
			npc["escape_timer"] = 0.8
			steer = npc["escape_direction"]
		npc["stuck_window"] = 0.0
		npc["stuck_anchor"] = root.position
	if steer.length() < 0.01:
		steer = desired
	var target_velocity := steer.normalized() * speed
	var accel := 10.0 if String(npc["state"]) == "panic" else 6.5
	var velocity := MovementRules.accelerate_horizontal(
		npc.get("velocity", Vector3.ZERO), target_velocity, accel, delta)
	npc["velocity"] = velocity
	root.position += velocity * delta
	# District bounds: cross streets, alleys and side roads are real
	# walking space now, not a facade clamp at the avenue wall.
	root.position.x = clampf(root.position.x, -46.0, 46.0)
	root.position.z = clampf(root.position.z, -166.0, 166.0)
	if velocity.length() > 0.12:
		root.rotation.y = lerp_angle(root.rotation.y,
			MovementRules.facing_yaw(velocity), 1.0 - exp(-9.0 * delta))
	npc["phase"] = float(npc["phase"]) + delta * (2.0 + velocity.length() * 2.6)
	# No root bob: the clip owns pelvis motion and foot planting owns
	# ground contact. Root bob was sinking and floating the shoes.
	root.position.y = 0.1
