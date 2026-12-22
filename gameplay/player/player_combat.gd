class_name PlayerCombat
extends Node3D


var audio_manager: Node
var effect_manager: Node
var monster_combat: Node
var player_state: Node
var projectile_system: Node
var game_state: Node
var weapon_manager: Node
var _camera_kick_recover := 0.0


## Camera recoil recovery: most of the pitch punch settles back over
## a third of a second, the rest stays as real aim displacement the
## player pulls down themselves, like a heavy weapon should feel.
func _process(delta: float) -> void:
	if player_state == null or _camera_kick_recover <= 0.0:
		return
	var step := minf(_camera_kick_recover, delta * 0.16)
	_camera_kick_recover -= step
	player_state.cam_pitch = clampf(player_state.cam_pitch - step,
		-1.2, 1.2)

func setup(dependencies: Dictionary) -> void:
	audio_manager = dependencies["audio"]
	effect_manager = dependencies["effects"]
	monster_combat = dependencies["monster_combat"]
	player_state = dependencies["player_state"]
	projectile_system = dependencies["projectiles"]
	game_state = dependencies["state"]
	weapon_manager = dependencies["weapons"]


func _muzzle_position() -> Vector3:
	var holder: Node3D = player_state.player_parts["weapon_holder"]
	return holder.global_position + Vector3(0, 0.12, 0)

func _crosshair_ray(max_range: float) -> Dictionary:
	var camera: Camera3D = player_state.camera
	var viewport_size := camera.get_viewport().get_visible_rect().size
	var center := viewport_size * 0.5
	var origin := camera.project_ray_origin(center)
	var dir := camera.project_ray_normal(center).normalized()
	var target := origin + dir * max_range
	var target_distance := max_range
	var monster_hit: Dictionary = monster_combat._raycast_monster(origin, dir, max_range, 0.32)
	if float(monster_hit["distance"]) < target_distance:
		target = monster_hit["point"]
		target_distance = float(monster_hit["distance"])
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * max_range, 1)
	if player_state.player != null:
		query.exclude = [player_state.player.get_rid()]
	var physics_hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not physics_hit.is_empty():
		var point: Vector3 = physics_hit["position"]
		var distance := origin.distance_to(point)
		if distance < target_distance - 0.05:
			target = point
			target_distance = distance
	return {"origin": origin, "dir": dir, "target": target,
		"distance": target_distance, "monster_hit": monster_hit}


func _spread_direction(base_dir: Vector3, spread_deg: float) -> Vector3:
	var dir := base_dir.normalized()
	if spread_deg > 0.0:
		var spread := deg_to_rad(spread_deg)
		var right := MovementRules.camera_right(player_state.cam_yaw)
		dir = dir.rotated(right, game_state.rng.randf_range(-spread, spread))
		dir = dir.rotated(Vector3.UP, game_state.rng.randf_range(-spread, spread))
	return dir.normalized()


func _aim_direction(spread_deg: float) -> Vector3:
	var ray := _crosshair_ray(240.0)
	return _spread_direction(ray["dir"], spread_deg)

static func is_weak_zone(zone: String, part: String = "") -> bool:
	return zone in ["knee", "core", "head"] or part in ["eye", "jaw"]


## Recoil, camera kick and shake from the weapon feel table. Charge
## shots kick harder, rapid weapons buzz instead of punching.
func _apply_recoil(weapon: Dictionary) -> void:
	var weapon_id := String(weapon["id"])
	var feel := WeaponData.weapon_feel(weapon_id)
	var charge := float(weapon.get("charge_fraction", 0.0))
	var scale := 0.75 + 0.55 * charge
	if weapon_manager != null \
			and weapon_manager.has_method("add_holder_recoil"):
		weapon_manager.add_holder_recoil(
			float(feel["holder_recoil"]) * scale)
	var kick := float(feel["camera_kick"]) * scale
	player_state.cam_pitch = clampf(player_state.cam_pitch + kick,
		-1.2, 1.2)
	_camera_kick_recover += kick * 0.65
	if weapon_id in ["minigun", "laser", "cryo"]:
		player_state.cam_yaw += game_state.rng.randf_range(
			-kick * 0.7, kick * 0.7)
	if float(feel["shake"]) > 0.0:
		effect_manager.add_shake(float(feel["shake"]) * scale)


## Weak point confirmation: hitstop plus a localized flash. The cross
## hair hit marker itself is shown by MonsterCombat on damage.
func _weak_point_feedback(weapon: Dictionary, point: Vector3,
		zone: String, part: String = "") -> void:
	if not is_weak_zone(zone, part):
		return
	var hitstop := float(WeaponData.weapon_feel(
		String(weapon["id"]))["hitstop"])
	if hitstop > 0.0:
		effect_manager._hitstop(hitstop)
	effect_manager._spawn_effect("glow", point,
		Color(1.0, 0.72, 0.3), 1.0, 0.18)
	effect_manager.burst_kind("sparks", point)


## Held charge dressing, ticked by WeaponManager while charging:
## bow ring tightens, railgun sparks helix around the barrel, sniper
## glints, sword gathers a pale arc glow.
func charge_fx(weapon_id: String, fraction: float, color: Color) -> void:
	var muzzle := _muzzle_position()
	var aim := MovementRules.aim_direction(player_state.cam_yaw,
		player_state.cam_pitch)
	match weapon_id:
		"bow":
			effect_manager.spawn_charge_ring(muzzle + aim * 0.35,
				color, lerpf(0.95, 0.38, fraction), 0.2)
		"railgun":
			effect_manager.spawn_helical_sparks(muzzle, aim, color,
				3 + int(fraction * 5.0), lerpf(0.42, 0.2, fraction))
			effect_manager._spawn_effect("glow", muzzle, color,
				0.35 + fraction * 0.55, 0.16)
		"sniper":
			effect_manager.spawn_charge_ring(muzzle + aim * 0.3,
				color, lerpf(0.5, 0.24, fraction), 0.18)
		"sword":
			effect_manager._spawn_effect("glow",
				player_state.player.global_position
					+ Vector3(0, 1.3, 0) + aim * 0.8,
				color, 0.4 + fraction * 0.7, 0.18)


func _fire_weapon(weapon: Dictionary) -> void:
	var weapon_id := String(weapon["id"])
	# Every shot snaps the body to the crosshair first, so attacks follow
	# aim even when the camera started behind or beside the hero. The GLB
	# child yaw correction makes the visual face match this root yaw.
	player_state.player.rotation.y = MovementRules.facing_yaw(MovementRules.camera_forward(player_state.cam_yaw))
	player_state.shoot_timer = 0.28
	audio_manager.play_sound(weapon_id, -4.0)
	_apply_recoil(weapon)
	var muzzle := _muzzle_position()
	var crosshair := _crosshair_ray(float(weapon["range"]))
	var aim: Vector3 = crosshair["dir"]
	effect_manager._flash(muzzle, weapon["color"], 1.6)
	_muzzle_fx(weapon_id, muzzle, aim, weapon["color"])
	var origin: Vector3 = crosshair["origin"]
	# Aiming removes spread for precision weapons so the shot lands
	# exactly on the crosshair. Shotgun pellets and the homing rocket
	# keep their spread by design.
	var spread_deg := WeaponData.effective_spread_deg(weapon,
		player_state.aiming)
	match weapon_id:
		"sword":
			weapon_manager.sword_swing = 1.0
			_sword_arc_fx()
			_sword_attack(weapon)
		"bazooka", "rocket", "bow", "grenade":
			var target: Vector3 = crosshair["target"]
			var projectile_dir := (target - muzzle).normalized()
			projectile_system._spawn_projectile(weapon, muzzle,
				_spread_direction(projectile_dir, spread_deg))
		"minigun", "cryo":
			var dir := _spread_direction(aim, spread_deg)
			var hit = monster_combat._raycast_monster(origin, dir, float(weapon["range"]), 0.18)
			var end: Vector3 = hit["point"]
			if weapon_id == "minigun":
				effect_manager.spawn_tracer(muzzle, end,
					weapon["color"], 0.016, 0.09)
				if game_state.rng.randf() < 0.4:
					effect_manager.spawn_shell_casing(
						muzzle + MovementRules.camera_right(
							player_state.cam_yaw) * 0.28,
						MovementRules.camera_right(player_state.cam_yaw),
						0.13, game_state.rng.randf() < 0.3)
			else:
				for i in 3:
					var cone_end := end + Vector3(game_state.rng.randf_range(-0.7, 0.7), game_state.rng.randf_range(-0.5, 0.7), game_state.rng.randf_range(-0.7, 0.7))
					effect_manager._beam(muzzle, cone_end, weapon["color"], 0.045, 0.11)
				# Cold mist hanging along the cone path.
				for i in 2:
					effect_manager._spawn_effect("puff",
						muzzle.lerp(end, 0.35 + float(i) * 0.3),
						Color(0.72, 0.94, 1.0, 0.4), 0.55, 0.5)
			_impact_fx(end, weapon_id, bool(hit["hit"]),
				String(hit.get("zone", "")), String(hit.get("part", "")))
			if hit["hit"]:
				monster_combat._damage_monster(float(weapon["damage"]), String(hit["zone"]), end, weapon_id, String(hit.get("part", "")))
			else:
				projectile_system._collateral_at(end, weapon, 1.4)
		"railgun":
			var dir := _spread_direction(aim, spread_deg)
			var hit = monster_combat._raycast_monster(origin, dir, float(weapon["range"]), 0.3)
			var end: Vector3 = hit["point"]
			var through := end + dir * (26.0 if hit["hit"] else 0.0)
			effect_manager.spawn_beam_layers(muzzle, through,
				weapon["color"], 0.055, 0.15, 0.24, 7)
			_impact_fx(end, weapon_id, bool(hit["hit"]),
				String(hit.get("zone", "")), String(hit.get("part", "")))
			if hit["hit"]:
				_weak_point_feedback(weapon, end,
					String(hit["zone"]), String(hit.get("part", "")))
				monster_combat._damage_monster(float(weapon["damage"]), String(hit["zone"]), end, weapon_id, String(hit.get("part", "")))
				projectile_system._collateral_at(through, weapon, 3.2)
			else:
				projectile_system._collateral_at(end, weapon, 2.6)
		"laser":
			var dir := _spread_direction(aim, spread_deg)
			var hit = monster_combat._raycast_monster(origin, dir, float(weapon["range"]), 0.32)
			var end: Vector3 = hit["point"]
			# White hot core, glow sleeve, helical charge sparks.
			effect_manager.spawn_beam_layers(muzzle, end,
				weapon["color"], 0.035, 0.1, 0.11, 4)
			_impact_fx(end, weapon_id, bool(hit["hit"]),
				String(hit.get("zone", "")), String(hit.get("part", "")))
			if hit["hit"]:
				monster_combat._damage_monster(float(weapon["damage"]), String(hit["zone"]), end, weapon_id, String(hit.get("part", "")))
			else:
				projectile_system._collateral_at(end, weapon, 1.6)
		_: # sniper and shotgun hitscan, blocked by building facades
			var pellets := int(weapon["pellets"])
			for i in pellets:
				var dir := _spread_direction(aim, spread_deg)
				var hit = monster_combat._raycast_monster(origin, dir, float(weapon["range"]), 0.28 if weapon_id == "sniper" else 0.12)
				var end: Vector3 = hit["point"]
				effect_manager.spawn_tracer(muzzle, end,
					weapon["color"],
					0.02 if weapon_id == "sniper" else 0.013,
					0.18 if weapon_id == "sniper" else 0.1)
				if i == 0:
					_impact_fx(end, weapon_id, bool(hit["hit"]),
						String(hit.get("zone", "")),
						String(hit.get("part", "")))
					if hit["hit"]:
						_weak_point_feedback(weapon, end,
							String(hit["zone"]),
							String(hit.get("part", "")))
				if hit["hit"]:
					var pellet_damage := float(weapon["damage"])
					if weapon_id == "shotgun":
						pellet_damage *= WeaponData.pellet_falloff(float(hit["distance"]))
					monster_combat._damage_monster(pellet_damage, String(hit["zone"]), end, weapon_id, String(hit.get("part", "")))
				elif i == 0:
					projectile_system._collateral_at(end, weapon, 1.8)
			if weapon_id == "sniper" \
					and audio_manager.has_method("schedule_sound"):
				# Bolt cycles after the shot, shell clinks on asphalt.
				audio_manager.schedule_sound("sniper_bolt", 0.42, -9.0)


## Muzzle dressing per weapon: shaped flash cone, smoke, backblast behind
## the tube for launchers, ejected shells for guns.

func _muzzle_fx(weapon_id: String, muzzle: Vector3, aim: Vector3,
		color: Color) -> void:
	match weapon_id:
		"bazooka", "rocket":
			effect_manager._spawn_directional("muzzle", muzzle + aim * 0.5, aim,
				Color(1.0, 0.62, 0.25), 0.55, 0.12)
			# Backblast: flame cone and smoke jet behind the shooter.
			effect_manager._spawn_directional("muzzle", muzzle - aim * 0.8, -aim,
				Color(1.0, 0.55, 0.2), 0.7, 0.16)
			for i in 5:
				effect_manager.spawn_smoke_ribbon(
					muzzle - aim * (0.6 + float(i) * 0.55)
						+ Vector3(game_state.rng.randf_range(-0.2, 0.2),
							game_state.rng.randf_range(0.0, 0.3),
							game_state.rng.randf_range(-0.2, 0.2)),
					-aim * (2.2 - float(i) * 0.3) + Vector3(0, 0.7, 0),
					Color(0.62, 0.61, 0.59, 0.34),
					0.65 + float(i) * 0.22, 1.15)
			effect_manager._spawn_effect("glow", muzzle + aim * 0.4,
				Color(1.0, 0.62, 0.25), 0.8, 0.14)
			effect_manager.burst_kind("dust", muzzle - aim * 1.6 + Vector3(0, -0.6, 0))
		"minigun":
			effect_manager._spawn_directional("muzzle", muzzle + aim * 0.55, aim, Color(1.0, 0.72, 0.28), 0.38, 0.07)
		"grenade":
			effect_manager._spawn_directional("muzzle", muzzle + aim * 0.45, aim, Color(0.75, 0.95, 0.4), 0.42, 0.1)
			effect_manager.spawn_charge_ring(muzzle + aim * 0.4,
				Color(0.75, 0.95, 0.4, 0.7), 0.5, 0.2)
			for i in 3:
				effect_manager._spawn_effect("smoke", muzzle + aim * (0.4 + float(i) * 0.3), Color(0.62, 0.64, 0.58, 0.34), 0.5, 0.8)
		"railgun":
			effect_manager._spawn_effect("glow", muzzle, color, 0.85, 0.2)
			for i in 5:
				effect_manager._spawn_effect("sparks", muzzle + aim * float(i) * 0.28, color, 0.32, 0.28)
		"cryo":
			for i in 4:
				effect_manager._spawn_effect("puff", muzzle + aim * (0.35 + float(i) * 0.32), Color(0.72, 0.94, 1.0, 0.55), 0.42 + float(i) * 0.12, 0.42)
		"sniper", "shotgun":
			# Shotgun flash is a wide cone, sniper a tight lance.
			effect_manager._spawn_directional("muzzle", muzzle + aim * 0.45, aim,
				Color(1.0, 0.78, 0.35),
				0.72 if weapon_id == "shotgun" else 0.42,
				0.11 if weapon_id == "shotgun" else 0.09)
			if weapon_id == "shotgun":
				effect_manager._spawn_directional("muzzle",
					muzzle + aim * 0.3, aim, Color(1.0, 0.6, 0.22),
					0.95, 0.08)
			for i in 3:
				effect_manager.spawn_smoke_ribbon(muzzle + aim * 0.5
					+ Vector3(game_state.rng.randf_range(-0.15, 0.15),
						game_state.rng.randf_range(0.0, 0.25), game_state.rng.randf_range(-0.15, 0.15)),
					aim * 1.1 + Vector3(0, 0.8, 0),
					Color(0.66, 0.66, 0.64, 0.34), 0.55, 0.95)
			effect_manager.spawn_shell_casing(
				muzzle + MovementRules.camera_right(
					player_state.cam_yaw) * 0.25,
				MovementRules.camera_right(player_state.cam_yaw),
				0.17 if weapon_id == "shotgun" else 0.15, true)
		"laser":
			effect_manager._spawn_effect("glow", muzzle, color, 0.4, 0.12)
			effect_manager.spawn_helical_sparks(muzzle, aim, color, 4, 0.22)
		"bow":
			effect_manager._spawn_effect("puff", muzzle, Color(0.7, 0.95, 0.6, 0.5), 0.4, 0.25)
			effect_manager.spawn_charge_ring(muzzle + aim * 0.35,
				color, 0.34, 0.22)

func _sword_arc_fx() -> void:
	var center = player_state.player.global_position + Vector3(0, 1.25, 0) \
		+ MovementRules.camera_forward(player_state.cam_yaw) * 1.1
	var arc = effect_manager._spawn_effect("arc", center, Color(0.85, 0.95, 1.0, 0.75),
		2.6, 0.22)
	arc.rotation.y = player_state.player.rotation.y
	arc.rotation.z = 0.7
	var core = effect_manager._spawn_effect("arc", center,
		Color(1.0, 1.0, 1.0, 0.9), 1.9, 0.16)
	core.rotation.y = player_state.player.rotation.y
	core.rotation.z = 0.55


## Impact dressing shared by hitscan weapons.

func _impact_fx(point: Vector3, weapon_id: String, hit_monster: bool,
		zone: String = "", part: String = "") -> void:
	# Meaty crunch on flesh and weak points, muted clang on armor.
	if hit_monster and weapon_id not in ["cryo", "laser"]:
		if zone == "armor":
			audio_manager.play_at("armor_hit", point, -10.0, 1.0, 1)
		elif is_weak_zone(zone, part):
			audio_manager.play_at("flesh_hit", point, -9.0, 1.05, 1)
	match weapon_id:
		"laser":
			effect_manager.burst_kind("sparks", point)
			effect_manager._spawn_effect("glow", point, Color(0.4, 0.95, 1.0), 0.8, 0.22)
			effect_manager._spawn_effect("smoke", point, Color(0.5, 0.5, 0.52, 0.5), 0.7, 0.8)
			audio_manager.play_at("sizzle", point, -12.0, 1.0, 1)
		"sniper":
			effect_manager.burst_kind("dust", point)
			if not hit_monster:
				effect_manager._spawn_effect("scorch", point + Vector3(0, 0.03, 0),
					Color(0.05, 0.05, 0.05, 0.7), 0.7, 6.0)
		"shotgun", "minigun":
			effect_manager.burst_kind("sparks", point)
			effect_manager.burst_kind("dust", point)
		"railgun":
			effect_manager.burst_kind("sparks", point)
			effect_manager._spawn_effect("glow", point, Color(0.72, 0.55, 1.0), 1.15, 0.3)
			effect_manager._spawn_effect("smoke", point, Color(0.45, 0.42, 0.55, 0.5), 0.9, 0.9)
		"cryo":
			audio_manager.play_at("cryo_hit", point, -11.0, 1.0, 1)
			for i in 5:
				effect_manager._spawn_effect("shard", point + Vector3(game_state.rng.randf_range(-0.7, 0.7), game_state.rng.randf_range(-0.5, 0.8), game_state.rng.randf_range(-0.7, 0.7)), Color(0.72, 0.94, 1.0, 0.9), game_state.rng.randf_range(0.3, 0.65), 0.8)
			effect_manager._spawn_effect("puff", point, Color(0.78, 0.95, 1.0, 0.5), 1.0, 0.7)

func _sword_attack(weapon: Dictionary) -> void:
	var reach := float(weapon["range"]) * (1.0 + 0.35 * float(weapon.get("charge_fraction", 0.0)))
	var center = player_state.player.global_position + Vector3(0, 1.2, 0)
	var facing := MovementRules.camera_forward(player_state.cam_yaw)
	var best_zone := ""
	var best_point := Vector3.ZERO
	var best_dist := reach + 6.0
	for zone in monster_combat._monster_zones():
		var point: Vector3 = zone["center"]
		if not MovementRules.in_attack_cone(center, facing, point,
				reach + float(zone["radius"]), 80.0):
			continue
		var dist = center.distance_to(point) - float(zone["radius"])
		if dist < best_dist:
			best_dist = dist
			best_zone = String(zone["zone"])
			best_point = point
	if best_zone != "" and best_dist <= reach:
		if best_zone == "armor":
			audio_manager.play_sound("armor_hit", -6.0, 1.1)
		else:
			audio_manager.play_sound("flesh_hit", -6.0, 1.15)
		_weak_point_feedback(weapon, best_point, best_zone)
		effect_manager.burst_kind("sparks", best_point)
		monster_combat._damage_monster(float(weapon["damage"]), best_zone, best_point, String(weapon["id"]))
	projectile_system._collateral_at(center + facing * 2.2, weapon, 2.4)

func _glass_shatter_fx(point: Vector3) -> void:
	audio_manager.play_sound("glass_shatter", -10.0)
	for i in 6:
		effect_manager._spawn_effect("shard", point + Vector3(game_state.rng.randf_range(-0.4, 0.4),
			game_state.rng.randf_range(-0.4, 0.4), game_state.rng.randf_range(-0.4, 0.4)),
			Color(0.65, 0.85, 0.98, 0.85), game_state.rng.randf_range(0.25, 0.6), 0.9)
	effect_manager.burst_kind("sparks", point)
