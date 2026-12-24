class_name NpcNavigation
extends Node


var monster_controller: Node
var npc_controller: Node
var player_state: Node
var destruction_registry: Node
var game_state: Node
var traffic_manager: Node
var steering_distance_checks := 0
var _static_grid: Dictionary = {}
var _static_grid_size := -1
var _dynamic_grid: Dictionary = {}
var _dynamic_grid_frame := -1
const GRID_CELL := 8.0


func _cell_key(pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(pos.x / GRID_CELL)),
		int(floor(pos.z / GRID_CELL)))


func _grid_add(grid: Dictionary, entry: Dictionary) -> void:
	var key := _cell_key(entry["position"])
	if not grid.has(key):
		grid[key] = []
	grid[key].append(entry)


func _ensure_grids() -> void:
	if _static_grid_size != destruction_registry.obstacles.size():
		_static_grid = {}
		for obstacle in destruction_registry.obstacles:
			_grid_add(_static_grid, obstacle)
		_static_grid_size = destruction_registry.obstacles.size()
	var frame := Engine.get_physics_frames()
	if frame == _dynamic_grid_frame:
		return
	_dynamic_grid_frame = frame
	_dynamic_grid = {}
	for car in traffic_manager.cars:
		_grid_add(_dynamic_grid, {"position": (car["root"] as Node3D).position,
			"radius": 1.7, "kind": "car"})
	for other in npc_controller.npcs:
		if String(other["state"]) in ["fallen", "escaped", "rescued"]:
			continue
		_grid_add(_dynamic_grid, {"position": (other["root"] as Node3D).position,
			"radius": 0.42, "kind": "npc", "npc": other})


func _query_grid(grid: Dictionary, center: Vector3, radius_sq: float,
		nearby: Array, skip_npc: Dictionary = {}) -> void:
	var cell := _cell_key(center)
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var entries: Array = grid.get(Vector2i(cell.x + dx, cell.y + dz), [])
			for entry in entries:
				if not skip_npc.is_empty() and entry.get("npc", {}) == skip_npc:
					continue
				steering_distance_checks += 1
				if center.distance_squared_to(entry["position"]) < radius_sq:
					nearby.append(entry)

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
	# Spatial grids replace the old all obstacles, all cars and all
	# NPCs scan per civilian per tick. Cell 8 m, query 3 by 3 cells,
	# exact distance test only for candidates in those cells.
	_ensure_grids()
	var final_leg := String(npc["state"]) in ["panic", "enter", "exit"] \
		and (npc.get("route", []) as Array).size() <= 2
	if not final_leg:
		_query_grid(_static_grid, root.position, 30.0, nearby)
	_query_grid(_dynamic_grid, root.position, 42.0, nearby, npc)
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
