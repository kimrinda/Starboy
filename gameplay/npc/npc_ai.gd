class_name NpcAI
extends Node
## District destinations and decisions. People walk to named building
## doors, market stalls, bus stops, plaza benches, cross street
## sidewalks and alley mouths, step inside through the door, and come
## back out. Panic routes run to a visible rescue exit: shelter door,
## evacuation bus, alley or city gate, chosen away from the monster.

var audio_manager: Node
var destruction_registry: Node
var game_state: Node

func setup(dependencies: Dictionary) -> void:
	audio_manager = dependencies["audio"]
	destruction_registry = dependencies["registry"]
	game_state = dependencies["state"]


static func destinations() -> Array:
	var result: Array = []
	for key in EnvironmentData.NAMED_BUILDINGS:
		var parts := String(key).split(":")
		var side := float(parts[0])
		var z := float(parts[1])
		var info: Dictionary = EnvironmentData.NAMED_BUILDINGS[key]
		result.append({
			"name": String(info["name"]),
			"kind": "shelter" if bool(info["shelter"]) else "door",
			"approach": Vector3(side * 12.4, 0.1, z),
			"door": Vector3(side * 14.9, 0.1, z),
			"inside": Vector3(side * 17.2, 0.1, z),
			"zone_id": String(EnvironmentData.zone_at_z(z)["id"]),
		})
	var spots: Array = [
		["Market stalls", "market", Vector3(11.2, 0.1, -20.0)],
		["Market stalls", "market", Vector3(-11.2, 0.1, 2.0)],
		["Station bus stop", "busstop", Vector3(12.2, 0.1, -82.0)],
		["Hospital bus stop", "busstop", Vector3(12.2, 0.1, 98.0)],
		["Plaza benches", "plaza", Vector3(6.5, 0.1, 44.0)],
		["Plaza fountain", "plaza", Vector3(-5.5, 0.1, 52.0)],
		["South Garden", "plaza", Vector3(-11.5, 0.1, 156.0)],
		["Station Row east", "cross", Vector3(27.0, 0.1, -82.2)],
		["Market Street west", "cross", Vector3(-27.0, 0.1, -37.8)],
		["Civic Avenue east", "cross", Vector3(27.0, 0.1, 37.8)],
		["Care Street west", "cross", Vector3(-27.0, 0.1, 82.2)],
		["East Alley mouth", "alley", Vector3(20.0, 0.1, -62.5)],
		["West Alley mouth", "alley", Vector3(-20.0, 0.1, 57.5)],
	]
	for spot in spots:
		var pos: Vector3 = spot[2]
		result.append({
			"name": String(spot[0]), "kind": String(spot[1]),
			"approach": pos, "door": pos, "inside": pos,
			"zone_id": String(EnvironmentData.zone_at_z(pos.z)["id"]),
		})
	return result


func _npc_pick_target(npc: Dictionary, anywhere: bool = false) -> void:
	var root: Node3D = npc["root"]
	var options := destinations()
	var chosen: Dictionary = options[game_state.rng.randi() % options.size()]
	if not anywhere:
		# Prefer destinations in or near the current district so trips
		# read as local errands, with occasional cross city walks.
		for attempt in 5:
			var candidate: Dictionary = options[
				game_state.rng.randi() % options.size()]
			var dist := root.position.distance_to(candidate["approach"])
			if dist > 18.0 and dist < 95.0:
				chosen = candidate
				break
	_set_destination(npc, chosen)


func _set_destination(npc: Dictionary, destination: Dictionary) -> void:
	var root: Node3D = npc["root"]
	npc["destination"] = destination
	npc["target"] = destination["approach"]
	npc["route"] = NpcNavigationRules.route_between(root.position,
		destination["approach"])
	npc["state"] = "walk"
	npc["timer"] = 120.0


func _npc_start_panic(npc: Dictionary, from: Vector3) -> void:
	if String(npc["state"]) in ["fallen", "escaped", "rescued", "panic",
			"panic_pending", "inside"]:
		return
	npc["state"] = "panic_pending"
	npc["panic_timer"] = float(npc["reaction_delay"]) \
		* game_state.rng.randf_range(0.6, 1.4)
	var root: Node3D = npc["root"]
	# Visible rescue destination, biased away from the monster.
	npc["rescue"] = EnvironmentData.nearest_rescue_exit(root.position, from)
	var away := root.position - from
	away.y = 0.0
	npc["panic_direction"] = away.normalized() if away.length() > 0.1 \
		else Vector3.FORWARD
	if game_state.rng.randf() < 0.35:
		audio_manager.play_at("scream", root.position + Vector3(0, 1.4, 0), -16.0,
			game_state.rng.randf_range(0.9, 1.25), 0)


func _npc_begin_rescue_route(npc: Dictionary) -> void:
	var root: Node3D = npc["root"]
	var rescue: Dictionary = npc.get("rescue", {})
	if rescue.is_empty():
		rescue = EnvironmentData.nearest_rescue_exit(root.position)
		npc["rescue"] = rescue
	var route := NpcNavigationRules.route_between(root.position,
		rescue["approach"])
	route.append(rescue["door"])
	route.append(rescue["inside"])
	npc["route"] = route
	npc["target"] = rescue["inside"]
	npc["state"] = "panic"
	npc["timer"] = 90.0
	npc["queued"] = false


func _npc_decide_next(npc: Dictionary) -> void:
	var destination: Dictionary = npc.get("destination", {})
	var kind := String(destination.get("kind", ""))
	var roll: float = game_state.rng.randf()
	# Arrived at a real door: often step inside for a while.
	if kind in ["door", "shelter"] and roll < 0.55:
		npc["state"] = "enter"
		npc["route"] = [destination["door"], destination["inside"]]
		npc["timer"] = 30.0
		return
	if roll < 0.62:
		npc["state"] = "phone"
		npc["timer"] = game_state.rng.randf_range(3.0, 8.0)
	elif roll < 0.72:
		npc["state"] = "chat"
		npc["timer"] = game_state.rng.randf_range(4.0, 9.0)
	elif roll < 0.79:
		npc["state"] = "wave"
		npc["timer"] = game_state.rng.randf_range(2.0, 4.0)
	elif roll < 0.87:
		npc["state"] = "idle"
		npc["timer"] = game_state.rng.randf_range(2.0, 6.0)
	else:
		_npc_pick_target(npc)
