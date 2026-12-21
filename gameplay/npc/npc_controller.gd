class_name NpcController
extends Node3D

const ActorKit := preload("res://factories/actor_factory.gd")

const MAX_NPCS := 22
var hud_controller: Node
var monster_controller: Node
var npc_ai: Node
var npc_navigation: Node
var destruction_registry: Node
var game_state: Node

func setup(dependencies: Dictionary) -> void:
	hud_controller = dependencies["hud"]
	monster_controller = dependencies["monster"]
	npc_ai = dependencies["npc_ai"]
	npc_navigation = dependencies["npc_navigation"]
	destruction_registry = dependencies["registry"]
	game_state = dependencies["state"]

var npcs: Array = []
var npc_casualties := 0
var npc_rescued := 0
var npc_escaped := 0

func _build_npcs() -> void:
	for i in MAX_NPCS:
		var side := -1.0 if i % 2 == 0 else 1.0
		var npc := NpcFactory.build_npc(self, game_state.rng, i % 3)
		var root: Node3D = npc["root"]
		var person_scale = game_state.rng.randf_range(0.88, 1.08)
		root.scale = Vector3.ONE * person_scale
		root.position = Vector3(side * game_state.rng.randf_range(10.6, 13.8), 0.1,
			game_state.rng.randf_range(-150.0, 150.0))
		var entry := {
			"root": root, "arms": npc.get("arms", []), "legs": npc.get("legs", []),
			"glb": npc.get("glb", false), "anim": npc.get("anim"),
			"phone": npc.get("phone"), "side": side,
			"lane": game_state.rng.randf_range(10.7, 13.7),
			"speed": game_state.rng.randf_range(1.05, 1.95),
			"phase": game_state.rng.randf_range(0.0, TAU),
			"scale": person_scale,
			"state": "walk", "timer": game_state.rng.randf_range(1.0, 9.0),
			"target": Vector3.ZERO, "velocity": Vector3.ZERO,
			"reaction_delay": game_state.rng.randf_range(0.15, 1.4),
			"panic_timer": 0.0, "panic_direction": Vector3.ZERO,
			"partner": -1, "seed": game_state.rng.randi(),
			"stuck_window": 0.0, "stuck_anchor": root.position,
			"escape_timer": 0.0, "escape_direction": Vector3.ZERO,
			"counted": false, "home_position": root.position,
			"home_side": side,
		}
		npc_ai._npc_pick_target(entry, true)
		npcs.append(entry)
		destruction_registry.destructibles.append({
			"id": "npc_%d" % i, "kind": "npc", "node": root,
			"weight": DestructionCalculator.destruction_weight("npc"), "hp": 60.0,
			"position": root.position, "radius": 0.8, "npc": entry,
		})
	# A few chat pairs start facing each other on the sidewalk.
	for pair in 3:
		var a: Dictionary = npcs[pair * 2]
		var b: Dictionary = npcs[pair * 2 + 1]
		var z = -70.0 + float(pair) * 65.0 + game_state.rng.randf_range(-8.0, 8.0)
		var side := 1.0 if pair % 2 == 0 else -1.0
		(a["root"] as Node3D).position = Vector3(side * 12.1, 0.1, z)
		(b["root"] as Node3D).position = Vector3(side * 12.1, 0.1, z + 1.15)
		a["state"] = "chat"
		b["state"] = "chat"
		a["partner"] = pair * 2 + 1
		b["partner"] = pair * 2
		a["timer"] = game_state.rng.randf_range(6.0, 14.0)
		b["timer"] = a["timer"]
		a["home_position"] = (a["root"] as Node3D).position
		b["home_position"] = (b["root"] as Node3D).position

func _npc_casualty(npc: Dictionary) -> void:
	npc["state"] = "fallen"
	if not bool(npc["counted"]):
		npc["counted"] = true
		npc_casualties += 1
		hud_controller.show_message("A bystander is down. Keep the monster away from people!", 2.4)
	var root: Node3D = npc["root"]
	root.rotation.x = -PI * 0.5
	root.position.y = 0.25
	ActorFactory.play_clip(npc, "Fall", 1.0)

func _npc_finish(npc: Dictionary, escaped: bool) -> void:
	npc["state"] = "escaped" if escaped else "rescued"
	if not bool(npc["counted"]):
		npc["counted"] = true
		if escaped:
			npc_escaped += 1
		else:
			npc_rescued += 1
	(npc["root"] as Node3D).visible = false

func _update_npcs(delta: float) -> void:
	for npc in npcs:
		_update_npc(npc, delta)

func _update_npc(npc: Dictionary, delta: float) -> void:
	var root: Node3D = npc["root"]
	var npc_state := String(npc["state"])
	if npc_state in ["fallen", "escaped", "rescued"]:
		return
	var to_monster := root.position.distance_to(monster_controller.monster_root.position)
	if monster_controller.monster_state != "dead" and to_monster < 52.0 \
			and npc_state not in ["panic", "panic_pending"]:
		npc_ai._npc_start_panic(npc, monster_controller.monster_root.position)
		npc_state = String(npc["state"])
	var desired := Vector3.ZERO
	var speed := 0.0
	var clip := "Idle"
	npc["timer"] = float(npc["timer"]) - delta
	match npc_state:
		"panic_pending":
			npc["panic_timer"] = float(npc["panic_timer"]) - delta
			# Frozen stare for a beat, facing the monster, then run.
			var face = monster_controller.monster_root.position - root.position
			face.y = 0.0
			if face.length() > 0.1:
				root.rotation.y = lerp_angle(root.rotation.y,
					MovementRules.facing_yaw(face), 1.0 - exp(-8.0 * delta))
			if float(npc["panic_timer"]) <= 0.0:
				npc["state"] = "panic"
				npc["timer"] = game_state.rng.randf_range(4.0, 9.0)
		"panic":
			desired = npc["panic_direction"]
			speed = float(npc["speed"]) * game_state.rng.randf_range(2.2, 2.6)
			clip = "Panic"
			# Reached an avenue end or slipped into an alley: safe.
			if absf(root.position.z) > 156.0:
				_npc_finish(npc, true)
				return
			if absf(root.position.x) > 15.1:
				_npc_finish(npc, false)
				return
			if float(npc["timer"]) <= 0.0:
				if to_monster > 70.0 or monster_controller.monster_state == "dead":
					npc["state"] = "walk"
					npc["side"] = signf(root.position.x) if root.position.x != 0.0 else 1.0
					npc_ai._npc_pick_target(npc)
				else:
					npc["timer"] = game_state.rng.randf_range(2.0, 5.0)
					var away = root.position - monster_controller.monster_root.position
					away.y = 0.0
					npc["panic_direction"] = away.normalized().rotated(
						Vector3.UP, game_state.rng.randf_range(-0.7, 0.7))
		"phone", "idle":
			clip = "Idle"
			if float(npc["timer"]) <= 0.0:
				npc["state"] = "walk"
				npc_ai._npc_pick_target(npc)
		"chat":
			clip = "Idle"
			var partner_index := int(npc["partner"])
			if partner_index >= 0 and partner_index < npcs.size():
				var partner: Dictionary = npcs[partner_index]
				if String(partner["state"]) == "chat":
					var face := (partner["root"] as Node3D).position - root.position
					face.y = 0.0
					if face.length() > 0.1:
						root.rotation.y = lerp_angle(root.rotation.y,
							MovementRules.facing_yaw(face), 1.0 - exp(-6.0 * delta))
				else:
					npc["state"] = "walk"
					npc_ai._npc_pick_target(npc)
			if float(npc["timer"]) <= 0.0:
				npc["state"] = "walk"
				npc["partner"] = -1
				npc_ai._npc_pick_target(npc)
		"cross":
			var target: Vector3 = npc["target"]
			var to_target := target - root.position
			to_target.y = 0.0
			if to_target.length() < 0.8:
				npc["state"] = "walk"
				npc["side"] = -float(npc["side"])
				npc_ai._npc_pick_target(npc)
			else:
				desired = to_target.normalized()
				speed = float(npc["speed"]) * 1.25
				clip = "Walk"
		_: # walk
			var target: Vector3 = npc["target"]
			var to_target := target - root.position
			to_target.y = 0.0
			if to_target.length() < 1.2 or float(npc["timer"]) <= 0.0:
				npc_ai._npc_decide_next(npc)
			else:
				desired = to_target.normalized()
				speed = float(npc["speed"])
				clip = "Walk"
	if speed > 0.0 and desired.length() > 0.01:
		npc_navigation._npc_steer(npc, desired, speed, delta)
	else:
		npc["velocity"] = Vector3.ZERO
		root.position.y = 0.1
	_animate_npc(npc, clip, speed, delta)

func _animate_npc(npc: Dictionary, clip: String, speed: float, delta: float) -> void:
	if bool(npc.get("glb", false)):
		ActorFactory.play_clip(npc, clip, clampf(speed / 1.6, 0.7, 1.6))
		return
	var phase := float(npc["phase"])
	var arms: Array = npc["arms"]
	var legs: Array = npc["legs"]
	var npc_state := String(npc["state"])
	var moving := speed > 0.05
	for i in legs.size():
		var leg: Node3D = legs[i]
		leg.rotation.x = sin(phase + float(i) * PI) * 0.6 if moving else \
			lerpf(leg.rotation.x, 0.0, 1.0 - exp(-8.0 * delta))
	for i in arms.size():
		var arm: Node3D = arms[i]
		if npc_state == "panic" or npc_state == "panic_pending":
			arm.rotation.z = (1.0 if i == 0 else -1.0) * 2.5 \
				+ sin(phase * 1.7 + float(i) * PI) * 0.5
			arm.rotation.x = 0.0
		elif npc_state == "phone":
			# Head down over the phone, one arm raised holding it.
			if i == 1:
				arm.rotation.x = lerpf(arm.rotation.x, -1.05,
					1.0 - exp(-6.0 * delta))
				arm.rotation.z = -0.25
			else:
				arm.rotation.x = sin(game_state.elapsed * 1.3 + phase) * 0.08
				arm.rotation.z = 0.12
		elif npc_state == "chat":
			arm.rotation.x = sin(game_state.elapsed * 2.2 + phase + float(i) * 1.7) * 0.45 - 0.25
			arm.rotation.z = (0.35 if i == 0 else -0.35) \
				+ sin(game_state.elapsed * 1.8 + phase) * 0.15
		elif moving:
			arm.rotation.z = 0.12 if i == 0 else -0.12
			arm.rotation.x = sin(phase + float(i) * PI) * 0.55
		else:
			arm.rotation.x = sin(game_state.elapsed * 1.1 + phase + float(i)) * 0.06
			arm.rotation.z = 0.12 if i == 0 else -0.12


# --- Effects ---------------------------------------------------------------------------
