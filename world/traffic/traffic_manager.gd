class_name TrafficManager
extends Node3D

const ActorKit := preload("res://factories/actor_factory.gd")

const MAX_CARS := 12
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

func _build_traffic() -> void:
	var colors: Array = [
		Color(0.9, 0.25, 0.2), Color(0.2, 0.45, 0.9), Color(0.95, 0.8, 0.25),
		Color(0.9, 0.9, 0.92), Color(0.25, 0.75, 0.45), Color(0.55, 0.35, 0.85),
		Color(0.95, 0.55, 0.2), Color(0.3, 0.32, 0.36),
	]
	for i in MAX_CARS:
		var direction := 1.0 if i % 2 == 0 else -1.0
		var lane_x := -4.4 if direction > 0.0 else 4.4
		var car := VehicleController.build_car(self, colors[i % colors.size()])
		var root: Node3D = car["root"]
		root.position = Vector3(lane_x + game_state.rng.randf_range(-0.5, 0.5), 0.05,
			-150.0 + float(i) * 26.0 + game_state.rng.randf_range(-5.0, 5.0))
		root.rotation.y = 0.0 if direction > 0.0 else PI
		var entry := {
			"root": root, "wheels": car["wheels"], "body": car.get("body"),
			"alarm": car.get("alarm"), "alarm_timer": 0.0,
			"direction": direction, "speed": game_state.rng.randf_range(8.0, 13.0),
			"current_speed": 0.0, "honk_cooldown": game_state.rng.randf_range(1.0, 5.0),
			"wrecked": false, "velocity": Vector3.ZERO, "spin": 0.0,
			"home_position": root.position, "home_rotation": root.rotation.y,
		}
		cars.append(entry)
		destruction_registry.destructibles.append({
			"id": "car_%d" % i, "kind": "car", "node": root,
			"weight": DestructionCalculator.destruction_weight("car"), "hp": 220.0,
			"position": root.position, "radius": 2.6, "car": entry,
		})

func _update_cars(delta: float) -> void:
	for car in cars:
		var root: Node3D = car["root"]
		if (car["velocity"] as Vector3) != Vector3.ZERO:
			var velocity: Vector3 = car["velocity"]
			velocity.y -= 22.0 * delta
			root.position += velocity * delta
			root.rotation.y += float(car["spin"]) * delta
			root.rotation.z += float(car["spin"]) * 0.6 * delta
			if root.position.y <= 0.05:
				root.position.y = 0.05
				if absf(velocity.y) > 3.0:
					velocity.y = -velocity.y * 0.32
					effect_manager.burst_kind("sparks", root.position + Vector3(0, 0.6, 0))
					audio_manager.play_sound("crumble", -10.0, 1.3)
				else:
					velocity = Vector3.ZERO
					root.rotation.z = clampf(root.rotation.z, -0.5, 0.5)
			car["velocity"] = velocity
			continue
		car["alarm_timer"] = maxf(float(car.get("alarm_timer", 0.0)) - delta, 0.0)
		var alarm_node: Node3D = car.get("alarm")
		if alarm_node != null:
			alarm_node.visible = float(car["alarm_timer"]) > 0.0 \
				and sin(game_state.elapsed * 14.0 + float(cars.find(car))) > 0.0
		if bool(car["wrecked"]):
			continue
		var direction := float(car["direction"])
		var target_speed := float(car["speed"])
		var gap_monster = (monster_controller.monster_root.position.z - root.position.z) * direction
		if monster_controller.monster_state != "dead" and absf(monster_controller.monster_root.position.x - root.position.x) < 9.0 \
				and gap_monster > 0.0 and gap_monster < 36.0:
			target_speed = 0.0
			car["honk_cooldown"] = float(car["honk_cooldown"]) - delta
			if float(car["honk_cooldown"]) <= 0.0:
				car["honk_cooldown"] = game_state.rng.randf_range(1.6, 4.5)
				audio_manager.play_sound("honk", -14.0, game_state.rng.randf_range(0.9, 1.15))
		for other in cars:
			if other == car:
				continue
			var other_root: Node3D = other["root"]
			if absf(other_root.position.x - root.position.x) < 1.6:
				var gap := (other_root.position.z - root.position.z) * direction
				if gap > 0.0 and gap < 8.5:
					target_speed = minf(target_speed, float(other["current_speed"]))
		var gap_player = (player_state.player.global_position.z - root.position.z) * direction
		if absf(player_state.player.global_position.x - root.position.x) < 1.8 \
				and gap_player > 0.0 and gap_player < 7.0:
			target_speed = 0.0
		# People crossing the road stop traffic too.
		for npc in npc_controller.npcs:
			if String(npc["state"]) in ["fallen", "escaped", "rescued"]:
				continue
			var npc_pos: Vector3 = (npc["root"] as Node3D).position
			if absf(npc_pos.x - root.position.x) < 1.8:
				var npc_gap := (npc_pos.z - root.position.z) * direction
				if npc_gap > 0.0 and npc_gap < 6.5:
					target_speed = 0.0
					break
		var current := lerpf(float(car["current_speed"]), target_speed,
			1.0 - exp(-2.6 * delta))
		car["current_speed"] = current
		root.position.z += direction * current * delta
		for wheel in car["wheels"]:
			(wheel as Node3D).rotation.x += direction * current * delta / 0.37
		if root.position.z > 168.0:
			root.position.z = -168.0
		elif root.position.z < -168.0:
			root.position.z = 168.0


# --- NPCs ----------------------------------------------------------------------------
# Pedestrians follow personal routes: stroll the sidewalk, stop to check a
# phone, chat in pairs, or cross at a crosswalk. Steering avoids lamps,
# trees, cars and each other, with an unstuck sidestep. When the monster
# gets close each person reacts after their own delay and scatters in
# their own direction toward the avenue ends or side alleys.
