class_name NpcAI
extends Node

var audio_manager: Node
var destruction_registry: Node
var game_state: Node

func setup(dependencies: Dictionary) -> void:
	audio_manager = dependencies["audio"]
	destruction_registry = dependencies["registry"]
	game_state = dependencies["state"]


func _npc_pick_target(npc: Dictionary, anywhere: bool = false) -> void:
	var root: Node3D = npc["root"]
	var side := float(npc["side"])
	var z = game_state.rng.randf_range(-155.0, 155.0)
	if not anywhere:
		# Mostly keep strolling the same direction with varied trip length.
		var direction := 1.0 if game_state.rng.randf() < 0.72 else -1.0
		z = clampf(root.position.z + direction * game_state.rng.randf_range(25.0, 110.0),
			-158.0, 158.0)
	npc["target"] = Vector3(side * float(npc["lane"]), 0.1, z)

func _npc_start_panic(npc: Dictionary, from: Vector3) -> void:
	if String(npc["state"]) in ["fallen", "escaped", "rescued", "panic"]:
		return
	npc["state"] = "panic_pending"
	npc["panic_timer"] = float(npc["reaction_delay"]) * game_state.rng.randf_range(0.6, 1.4)
	var root: Node3D = npc["root"]
	var away := root.position - from
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3(game_state.rng.randf_range(-1, 1), 0, game_state.rng.randf_range(-1, 1))
	# Scatter mostly along the avenue toward the nearest end, each person
	# angled differently. Some dive for an alley gap instead.
	var z_sign := signf(away.z)
	if z_sign == 0.0:
		z_sign = 1.0 if int(npc["seed"]) % 2 == 0 else -1.0
	var base := Vector3(away.x * 0.3, 0.0, z_sign).normalized()
	var angle = game_state.rng.randf_range(-0.7, 0.7)
	var direction := base.rotated(Vector3.UP, angle)
	if game_state.rng.randf() < 0.25:
		direction = Vector3(signf(root.position.x) if root.position.x != 0.0 else 1.0,
			0.0, game_state.rng.randf_range(-0.5, 0.5)).normalized()
	npc["panic_direction"] = direction
	if game_state.rng.randf() < 0.35:
		audio_manager.play_sound("scream", -16.0, game_state.rng.randf_range(0.9, 1.25))

func _npc_decide_next(npc: Dictionary) -> void:
	var roll = game_state.rng.randf()
	if roll < 0.2:
		npc["state"] = "phone"
		npc["timer"] = game_state.rng.randf_range(3.0, 8.0)
	elif roll < 0.32:
		# Cross the avenue at the nearest crosswalk.
		var root: Node3D = npc["root"]
		var nearest := 0.0
		var best := 1e9
		for cross_z in destruction_registry.crosswalks:
			var dist := absf(root.position.z - float(cross_z))
			if dist < best:
				best = dist
				nearest = float(cross_z)
		npc["state"] = "cross"
		npc["timer"] = 30.0
		npc["target"] = Vector3(-float(npc["side"]) * float(npc["lane"]), 0.1,
			nearest + game_state.rng.randf_range(-1.0, 1.0))
		# Walk to the crosswalk first when it is far along the sidewalk.
		if best > 6.0:
			npc["state"] = "walk"
			npc["timer"] = 30.0
			npc["target"] = Vector3(float(npc["side"]) * float(npc["lane"]), 0.1,
				nearest)
			npc["cross_after"] = true
	elif roll < 0.42:
		npc["state"] = "idle"
		npc["timer"] = game_state.rng.randf_range(2.0, 6.0)
	else:
		npc["state"] = "walk"
		npc["timer"] = game_state.rng.randf_range(14.0, 40.0)
		if bool(npc.get("cross_after", false)):
			npc["cross_after"] = false
			npc["state"] = "cross"
			npc["target"] = Vector3(-float(npc["side"]) * float(npc["lane"]), 0.1,
				(npc["root"] as Node3D).position.z)
		else:
			_npc_pick_target(npc)
