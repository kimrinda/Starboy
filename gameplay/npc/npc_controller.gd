class_name NpcController
extends Node3D
## Pedestrians with district lives: walk routes to named doors, stalls,
## bus stops, plaza and cross streets, step inside and come back out,
## chat, check phones and wave. Panic runs a visible rescue route to a
## shelter door, the evacuation bus, an alley or a city gate, and only
## counts as rescued or escaped once inside that destination.

const ActorKit := preload("res://factories/actor_factory.gd")

const MAX_NPCS := 22
var hud_controller: Node
var monster_controller: Node
var npc_ai: Node
var npc_navigation: Node
var destruction_registry: Node
var game_state: Node
var player_state: Node
var settings_manager: Node
var _lod_timer := 0.0

func setup(dependencies: Dictionary) -> void:
	hud_controller = dependencies["hud"]
	monster_controller = dependencies["monster"]
	npc_ai = dependencies["npc_ai"]
	npc_navigation = dependencies["npc_navigation"]
	destruction_registry = dependencies["registry"]
	game_state = dependencies["state"]
	player_state = dependencies.get("player_state")
	settings_manager = dependencies.get("settings")

var npcs: Array = []
var npc_casualties := 0
var npc_rescued := 0
var npc_escaped := 0

func _build_npcs() -> void:
	# Spawn spread across districts so every zone starts alive.
	var spawn_z: Array = [-146.0, -128.0, -112.0, -84.0, -68.0, -50.0,
		-24.0, -8.0, 6.0, 16.0, 38.0, 50.0, 62.0, 76.0, 96.0, 108.0,
		118.0, 128.0, 140.0, 152.0, -96.0, 86.0]
	for i in MAX_NPCS:
		var side := -1.0 if i % 2 == 0 else 1.0
		var npc := NpcFactory.build_npc(self, game_state.rng, i % 5)
		var root: Node3D = npc["root"]
		var person_scale = game_state.rng.randf_range(0.88, 1.08)
		root.scale = Vector3.ONE * person_scale
		root.position = Vector3(side * game_state.rng.randf_range(10.6, 13.4),
			0.1, float(spawn_z[i % spawn_z.size()])
			+ game_state.rng.randf_range(-3.0, 3.0))
		# The controller entry IS the factory parts dictionary, not a
		# copy of it. ActorRigRuntime holds a reference to the parts
		# dictionary and reads upper_clip, blend_target and
		# upper_until_msec from it every frame, while play_clip and
		# play_upper write those keys on the dictionary they are given.
		# Copying the values into a second dictionary split the state:
		# Phone, Chat, Wave and Point set the Upper animation node but
		# the runtime kept reading blend_target 0 from the factory
		# dictionary, so the upper body blend never rose.
		var entry: Dictionary = npc
		entry.merge({
			"blend_target": float(npc.get("blend_target", 0.0)),
			"upper_until_msec": int(npc.get("upper_until_msec", 0)),
			"weapon_hand_weight": float(npc.get("weapon_hand_weight", 0.62)),
			"grounded": bool(npc.get("grounded", true)),
			"foot_plant_far_skip": true, "lod_band": 1,
			"lod_mesh": _find_lod_mesh(root),
			"phone": npc.get("phone"), "side": side,
			"lane": game_state.rng.randf_range(10.7, 13.7),
			"speed": game_state.rng.randf_range(1.05, 1.95),
			"phase": game_state.rng.randf_range(0.0, TAU),
			"scale": person_scale,
			"state": "walk", "timer": game_state.rng.randf_range(1.0, 9.0),
			"target": Vector3.ZERO, "velocity": Vector3.ZERO,
			"route": [], "destination": {}, "rescue": {},
			"reaction_delay": game_state.rng.randf_range(0.15, 1.4),
			"panic_timer": 0.0, "panic_direction": Vector3.ZERO,
			"partner": -1, "seed": game_state.rng.randi(),
			"stuck_window": 0.0, "stuck_anchor": root.position,
			"escape_timer": 0.0, "escape_direction": Vector3.ZERO,
			"counted": false, "home_position": root.position,
			"home_side": side, "queued": false, "variant": i % 5,
		}, true)
		npc_ai._npc_pick_target(entry, true)
		npcs.append(entry)
		destruction_registry.destructibles.append({
			"id": "npc_%d" % i, "kind": "npc", "node": root,
			"weight": DestructionCalculator.destruction_weight("npc"),
			"hp": 60.0, "position": root.position, "radius": 0.8,
			"npc": entry,
			"zone_id": String(EnvironmentData.zone_at_z(
				root.position.z)["id"]),
		})
	# A few chat pairs start facing each other on the sidewalk.
	for pair in 3:
		var a: Dictionary = npcs[pair * 2]
		var b: Dictionary = npcs[pair * 2 + 1]
		var z = -70.0 + float(pair) * 65.0 \
			+ game_state.rng.randf_range(-8.0, 8.0)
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
		hud_controller.show_message(
			"A bystander is down. Keep the monster away from people!", 2.4)
	var root: Node3D = npc["root"]
	root.visible = true
	root.rotation.x = -PI * 0.5
	root.position.y = 0.25
	npc["grounded"] = false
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


static func _find_lod_mesh(root: Node) -> MeshInstance3D:
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is MeshInstance3D and (node as MeshInstance3D).skin != null:
			return node as MeshInstance3D
	return null


## npc_lod_distance is real policy, not metadata decoration. Near
## NPCs animate and cast every frame, mid NPCs pose at half rate
## with no shadow, far NPCs pose at quarter rate with no foot rays.
## Counts, routes and rescue behavior never change with distance.
func _update_lod_bands() -> void:
	var focus := Vector3.ZERO
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera != null:
		focus = camera.global_position
	elif player_state != null and player_state.player != null:
		focus = player_state.player.global_position
	else:
		return
	var lod_distance := 110.0
	if settings_manager != null:
		lod_distance = float(settings_manager.current_npc_lod_distance)
	elif game_state != null and game_state.has_meta("npc_lod_distance"):
		lod_distance = float(game_state.get_meta("npc_lod_distance"))
	var near_distance := minf(55.0, lod_distance * 0.45)
	for npc in npcs:
		var root: Node3D = npc.get("root", null)
		if root == null:
			continue
		var distance := focus.distance_to(root.global_position)
		var band := 0 if distance <= near_distance else (1 if distance <= lod_distance else 2)
		npc["lod_band"] = band
		var mesh: MeshInstance3D = npc.get("lod_mesh", null)
		if mesh != null and is_instance_valid(mesh):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
				if band == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _update_npcs(delta: float) -> void:
	_lod_timer -= delta
	if _lod_timer <= 0.0:
		_lod_timer = 0.25
		_update_lod_bands()
	for npc in npcs:
		_update_npc(npc, delta)


func _route_desired(npc: Dictionary) -> Vector3:
	var root: Node3D = npc["root"]
	var route: Array = npc.get("route", [])
	while not route.is_empty():
		var point: Vector3 = route[0]
		var to_point := point - root.position
		to_point.y = 0.0
		var reach := 1.15
		if route.size() == 1:
			# Crowds squeeze through doors and the bus entrance; a
			# generous final reach avoids a permanent doorway jam.
			reach = 1.5 if String(npc["state"]) in ["panic", "enter"] \
				else 0.75
		if to_point.length() < reach:
			route.pop_front()
			continue
		return to_point.normalized()
	return Vector3.ZERO


func _update_npc(npc: Dictionary, delta: float) -> void:
	var root: Node3D = npc["root"]
	var npc_state := String(npc["state"])
	if npc_state in ["fallen", "escaped", "rescued"]:
		return
	var to_monster := root.position.distance_to(
		monster_controller.monster_root.position)
	if monster_controller.monster_state != "dead" and to_monster < 52.0 \
			and npc_state not in ["panic", "panic_pending", "inside"]:
		npc_ai._npc_start_panic(npc, monster_controller.monster_root.position)
		npc_state = String(npc["state"])
	var desired := Vector3.ZERO
	var speed := 0.0
	var clip := "Idle"
	npc["timer"] = float(npc["timer"]) - delta
	match npc_state:
		"panic_pending":
			npc["panic_timer"] = float(npc["panic_timer"]) - delta
			clip = "Point"
			var face = monster_controller.monster_root.position - root.position
			face.y = 0.0
			if face.length() > 0.1:
				root.rotation.y = lerp_angle(root.rotation.y,
					MovementRules.facing_yaw(face), 1.0 - exp(-8.0 * delta))
			if float(npc["panic_timer"]) <= 0.0:
				npc_ai._npc_begin_rescue_route(npc)
		"panic":
			if monster_controller.monster_state == "dead":
				# Threat gone before reaching shelter: calm down and
				# resume a normal district trip from here.
				npc_ai._npc_pick_target(npc)
			else:
				desired = _route_desired(npc)
				speed = float(npc["speed"]) * 2.45
				clip = "Panic"
				var rescue: Dictionary = npc.get("rescue", {})
				var route: Array = npc.get("route", [])
				if desired == Vector3.ZERO:
					# Inside the rescue destination at last.
					var kind := String(rescue.get("kind", "shelter"))
					_npc_finish(npc, kind in ["alley", "gate"])
					return
				# Brief wave at the shelter or bus door while queueing.
				if not bool(npc.get("queued", false)) \
						and route.size() == 2 \
						and String(rescue.get("kind", "")) in ["shelter", "bus"] \
						and int(npc["seed"]) % 3 == 0:
					npc["queued"] = true
					npc["state"] = "queue"
					npc["timer"] = 1.1
				if float(npc["timer"]) <= 0.0:
					# Route failed somehow: replan to the same exit.
					npc_ai._npc_begin_rescue_route(npc)
		"queue":
			clip = "Wave"
			if float(npc["timer"]) <= 0.0:
				npc["state"] = "panic"
				npc["timer"] = 60.0
		"enter":
			desired = _route_desired(npc)
			speed = float(npc["speed"]) * 0.9
			clip = "Walk"
			if desired == Vector3.ZERO:
				npc["state"] = "inside"
				npc["timer"] = game_state.rng.randf_range(6.0, 16.0)
				root.visible = false
		"inside":
			clip = "Idle"
			if float(npc["timer"]) <= 0.0:
				var destination: Dictionary = npc.get("destination", {})
				root.visible = true
				npc["state"] = "exit"
				npc["route"] = [destination.get("door", root.position),
					destination.get("approach", root.position)]
				npc["timer"] = 30.0
		"exit":
			desired = _route_desired(npc)
			speed = float(npc["speed"])
			clip = "Walk"
			if desired == Vector3.ZERO:
				npc_ai._npc_pick_target(npc)
		"phone":
			clip = "Phone"
			if float(npc["timer"]) <= 0.0:
				npc_ai._npc_pick_target(npc)
		"wave":
			clip = "Wave"
			if float(npc["timer"]) <= 0.0:
				npc_ai._npc_pick_target(npc)
		"idle":
			clip = "Idle"
			if float(npc["timer"]) <= 0.0:
				npc_ai._npc_pick_target(npc)
		"chat":
			clip = "Chat"
			var partner_index := int(npc["partner"])
			if partner_index >= 0 and partner_index < npcs.size():
				var partner: Dictionary = npcs[partner_index]
				if String(partner["state"]) == "chat":
					var face := (partner["root"] as Node3D).position \
						- root.position
					face.y = 0.0
					if face.length() > 0.1:
						root.rotation.y = lerp_angle(root.rotation.y,
							MovementRules.facing_yaw(face),
							1.0 - exp(-6.0 * delta))
				else:
					npc["partner"] = -1
					npc_ai._npc_pick_target(npc)
			if float(npc["timer"]) <= 0.0:
				npc["partner"] = -1
				npc_ai._npc_pick_target(npc)
		_: # walk and cross share route following
			desired = _route_desired(npc)
			speed = float(npc["speed"])
			clip = "Walk"
			if desired == Vector3.ZERO:
				npc_ai._npc_decide_next(npc)
			elif float(npc["timer"]) <= 0.0:
				npc_ai._npc_pick_target(npc)
	if speed > 0.0 and desired.length() > 0.01:
		npc_navigation._npc_steer(npc, desired, speed, delta)
	else:
		var velocity := MovementRules.accelerate_horizontal(
			npc.get("velocity", Vector3.ZERO), Vector3.ZERO, 8.0, delta)
		npc["velocity"] = velocity
		if npc_state != "inside":
			root.position += velocity * delta
			root.position.y = 0.1
	_animate_npc(npc, clip, speed, delta)


func _animate_npc(npc: Dictionary, clip: String, speed: float,
		delta: float) -> void:
	if bool(npc.get("glb", false)):
		var actual_speed := (npc.get("velocity", Vector3.ZERO) as Vector3).length()
		npc["grounded"] = String(npc["state"]) not in ["inside", "fallen"]
		if clip in ActorFactory.UPPER_CLIPS:
			ActorFactory.play_clip(npc, "Walk" if actual_speed > 0.35 else "Idle",
				clampf(actual_speed / 1.45, 0.65, 1.7) if actual_speed > 0.35 else 1.0)
			ActorFactory.play_upper(npc, clip, 1.0)
		else:
			ActorFactory.clear_upper(npc)
			var lower := clip
			if clip in ["Walk", "Run", "Panic"] and actual_speed < 0.28:
				lower = "Idle"
			var authored := 3.35 if clip == "Panic" else 2.8 if clip == "Run" else 1.45
			ActorFactory.play_clip(npc, lower,
				clampf(actual_speed / authored, 0.65, 1.7) if actual_speed > 0.28 else 1.0)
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
			if i == 1:
				arm.rotation.x = lerpf(arm.rotation.x, -1.05,
					1.0 - exp(-6.0 * delta))
				arm.rotation.z = -0.25
			else:
				arm.rotation.x = sin(game_state.elapsed * 1.3 + phase) * 0.08
				arm.rotation.z = 0.12
		elif npc_state == "chat" or npc_state == "wave":
			arm.rotation.x = sin(game_state.elapsed * 2.2 + phase
				+ float(i) * 1.7) * 0.45 - 0.25
			arm.rotation.z = (0.35 if i == 0 else -0.35) \
				+ sin(game_state.elapsed * 1.8 + phase) * 0.15
		elif moving:
			arm.rotation.z = 0.12 if i == 0 else -0.12
			arm.rotation.x = sin(phase + float(i) * PI) * 0.55
		else:
			arm.rotation.x = sin(game_state.elapsed * 1.1 + phase
				+ float(i)) * 0.06
			arm.rotation.z = 0.12 if i == 0 else -0.12
