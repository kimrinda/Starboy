class_name WeaponManager
extends Node
## Weapon state and trigger logic. Owns unlocks, reserve ammo, laser heat,
## held charge, upgrade tiers and ammo pickups. PlayerCombat owns what a
## shot does, MonsterCombat owns what a hit earns, this node owns whether
## a shot may happen and what it costs.

const MF := preload("res://factories/mesh_factory.gd")

var audio_manager: Node
var hud_controller: Node
var player_combat: Node
var player_state: Node
var radial_wheel_node: Node
var touch_controller: Node
var game_state: Node
var monster_controller: Node
var event_bus: Node

func setup(dependencies: Dictionary) -> void:
	event_bus = dependencies.get("events")
	audio_manager = dependencies["audio"]
	hud_controller = dependencies["hud"]
	player_combat = dependencies["player_combat"]
	player_state = dependencies["player_state"]
	radial_wheel_node = dependencies["radial"]
	touch_controller = dependencies["touch"]
	game_state = dependencies.get("state")
	monster_controller = dependencies.get("monster")

var weapon_index := 0
var fire_cooldown := 0.0
var ammo: Array = []
var reserve_ammo: Array = []
var unlocked: Array = []
var upgrade_tiers: Array = []
var reload_timer := 0.0
var reload_shells_left := 0
var sword_swing := 0.0
var holder_dip := 0.0
var recoil_kick := 0.0
var _charge_fx_timer := 0.0
var _charge_full_played := false
var equip_timer := 0.0
var spin_time := 0.0
var heat := 0.0
var overheated := false
var overheat_timer := 0.0
var _heat_delay := 0.0
var charge_time := 0.0
var charging := false
var _trigger_was_down := false
var upgrade_points_banked := 0
var _core_damage_since_upgrade := 0.0
var pickups: Array = []
var _pickup_clock := 0.0

## Full run reset. GameManager calls this on new run and on save apply
## before overriding saved fields, so progression resets live here too.
func _reset_ammo() -> void:
	ammo.clear()
	reserve_ammo.clear()
	unlocked.clear()
	upgrade_tiers.clear()
	for i in WeaponData.weapon_count():
		var weapon := WeaponData.weapon(i)
		ammo.append(int(weapon["magazine"]))
		reserve_ammo.append(int(weapon.get("reserve_start", 0)))
		unlocked.append(WeaponData.is_starter(String(weapon["id"])))
		upgrade_tiers.append(0)
	weapon_index = 0
	fire_cooldown = 0.0
	reload_timer = 0.0
	reload_shells_left = 0
	heat = 0.0
	overheated = false
	overheat_timer = 0.0
	charge_time = 0.0
	charging = false
	equip_timer = 0.0
	spin_time = 0.0
	_trigger_was_down = false
	upgrade_points_banked = 0
	_core_damage_since_upgrade = 0.0
	for pickup in pickups:
		(pickup["node"] as Node).queue_free()
	pickups.clear()
	if game_state != null and game_state.has_method("reset_run_progress"):
		game_state.reset_run_progress()
	if monster_controller != null and monster_controller.has_method("reset_combat_state"):
		monster_controller.reset_combat_state()
	if player_state != null and player_state.has_method("reset_run_state"):
		player_state.reset_run_state()

func is_unlocked(index: int) -> bool:
	if index < 0 or index >= unlocked.size():
		return false
	return bool(unlocked[index])

func unlocked_ids() -> Array:
	var ids: Array = []
	for i in WeaponData.weapon_count():
		if is_unlocked(i):
			ids.append(String(WeaponData.weapon(i)["id"]))
	return ids

func weapon_display_name(index: int) -> String:
	var weapon := WeaponData.weapon(index)
	if not is_unlocked(index):
		return String(weapon["name"]) + " LOCKED"
	var tier := int(upgrade_tiers[index]) if index < upgrade_tiers.size() else 0
	return String(weapon["name"]) + (" +" + str(tier) if tier > 0 else "")

## Holder recoil through the dip channel movement code already reads
## (holder lowers and pitches, then springs back), plus a local z
## kick for the procedural fallback rig. Camera kick lives in
## PlayerCombat where the shot is resolved.
func add_holder_recoil(amount: float) -> void:
	recoil_kick = clampf(recoil_kick + amount, 0.0, 1.2)
	holder_dip = clampf(holder_dip + amount, 0.0, 1.2)
	if player_state != null and player_state.player_parts.has("weapon_holder"):
		var holder: Node3D = player_state.player_parts["weapon_holder"]
		holder.position.z = -0.25 + recoil_kick * 0.16


func charge_fraction() -> float:
	var weapon := WeaponData.weapon(weapon_index)
	var full := float(weapon.get("charge_time", 0.0))
	if full <= 0.0 or not charging:
		return 0.0
	return clampf(charge_time / full, 0.0, 1.0)

## Equip respects locks for player driven picks (radial, shortcuts, touch).
## Silent equips are system restores, capture staging and save apply, and
## they grant the unlock so an old save can never strand the player.
func equip_weapon(index: int, silent: bool = false) -> bool:
	index = clampi(index, 0, WeaponData.weapon_count() - 1)
	if not is_unlocked(index):
		if silent:
			unlocked[index] = true
		else:
			audio_manager.play_sound("empty", -8.0, 0.7)
			hud_controller.show_message(
				String(WeaponData.weapon(index)["name"])
				+ " is locked. Earn it at the next reward choice.", 2.0)
			if event_bus != null:
				event_bus.weapon_locked_attempt.emit(index,
					String(WeaponData.weapon(index)["id"]))
			return false
	weapon_index = index
	holder_dip = 1.0
	equip_timer = 0.0 if silent else 0.38
	spin_time = 0.0
	reload_timer = 0.0
	reload_shells_left = 0
	charging = false
	charge_time = 0.0
	WeaponBase.build_weapon_visual(player_state.player_parts["weapon_holder"],
		String(WeaponData.weapon(weapon_index)["id"]))
	if not silent:
		audio_manager.play_sound("swap", -10.0)
	hud_controller._refresh_slots()
	if event_bus != null:
		event_bus.weapon_equipped.emit(weapon_index)
		_emit_ammo()
	return true

func unlock_weapon(weapon_id: String, announce: bool = true) -> bool:
	var index := WeaponData.weapon_index_for_id(weapon_id)
	if index < 0 or is_unlocked(index):
		return false
	unlocked[index] = true
	# A fresh unlock arrives loaded with a starter reserve so the choice
	# pays off immediately instead of after the next cache.
	ammo[index] = int(WeaponData.weapon(index)["magazine"])
	reserve_ammo[index] = maxi(int(reserve_ammo[index]),
		int(WeaponData.weapon(index).get("reserve_start", 0)))
	if announce:
		audio_manager.play_sound("core_hit", -6.0, 1.25)
		hud_controller.show_message(
			String(WeaponData.weapon(index)["name"]) + " unlocked!", 2.6)
	if event_bus != null:
		event_bus.weapon_unlocked.emit(index, weapon_id)
	return true

func _reserve_cap(index: int) -> int:
	var weapon := WeaponData.weapon(index)
	var cap := int(weapon.get("reserve_max", 0))
	if game_state != null:
		cap += int(game_state.build_modifiers.get("ammo_cap_bonus", 0)) \
			* int(weapon.get("pickup_ammo", 0))
	return cap

func grant_ammo(scale: float = 1.0, announce: bool = false) -> void:
	for i in WeaponData.weapon_count():
		if not is_unlocked(i):
			continue
		var grant := int(round(float(WeaponData.weapon(i).get("pickup_ammo", 0)) * scale))
		reserve_ammo[i] = mini(int(reserve_ammo[i]) + grant, _reserve_cap(i))
	if announce:
		hud_controller.show_message("Ammo cache collected.", 1.8)
	_emit_ammo()

func _emit_ammo() -> void:
	if event_bus != null and weapon_index < ammo.size():
		event_bus.ammo_changed.emit(weapon_index, int(ammo[weapon_index]),
			int(reserve_ammo[weapon_index]))

## Earned progression hook called by MonsterCombat on every damaging hit.
## Staggers and part breaks are announced through their own methods below.
func award_progress(damage: float, zone: String, core_exposed: bool) -> void:
	if core_exposed and zone == "core":
		_core_damage_since_upgrade += damage
		if _core_damage_since_upgrade >= 1600.0:
			_core_damage_since_upgrade = 0.0
			award_upgrade_point("core damage")

func award_upgrade_point(reason: String) -> void:
	# Auto spend on the equipped weapon so the reward is felt at once. A
	# maxed equipped weapon passes the point to the weakest unlocked one.
	var target := weapon_index
	if int(upgrade_tiers[target]) >= WeaponData.MAX_UPGRADE_TIER:
		target = -1
		var lowest := WeaponData.MAX_UPGRADE_TIER
		for i in WeaponData.weapon_count():
			if is_unlocked(i) and int(upgrade_tiers[i]) < lowest:
				lowest = int(upgrade_tiers[i])
				target = i
	if target < 0:
		upgrade_points_banked += 1
		grant_ammo(0.6)
		return
	upgrade_tiers[target] = int(upgrade_tiers[target]) + 1
	audio_manager.play_sound("core_hit", -8.0, 1.4)
	hud_controller.show_message("%s upgraded to tier %d (%s)." % [
		String(WeaponData.weapon(target)["name"]),
		int(upgrade_tiers[target]), reason], 2.4)
	if event_bus != null:
		event_bus.weapon_upgraded.emit(target, int(upgrade_tiers[target]))

## Reward choice execution. GameState validates and records the pick,
## this node applies the physical effect.
func apply_reward(reward_id: String) -> bool:
	var reward: Dictionary = GameStateRules.reward(reward_id)
	if reward.is_empty():
		return false
	match String(reward.get("kind", "")):
		"unlock":
			unlock_weapon(String(reward["weapon"]))
		"upgrade":
			award_upgrade_point("reward choice")
		"ammo":
			for i in WeaponData.weapon_count():
				if is_unlocked(i):
					reserve_ammo[i] = _reserve_cap(i)
			hud_controller.show_message("Reserve ammo refilled.", 2.0)
		"repair", "survival", "build":
			# District repair and survival effects need nodes this manager
			# does not own. MonsterAI executes those after this returns.
			pass
	if event_bus != null:
		event_bus.reward_chosen.emit(reward_id)
	_emit_ammo()
	return true

## Ammo pickups are physical crates dropped by staggers and calm caches.
## Walking over one refills every unlocked reserve pool.
func spawn_ammo_pickup(at: Vector3, scale: float = 1.0) -> void:
	var node := Node3D.new()
	node.position = Vector3(clampf(at.x, -12.5, 12.5), 0.55,
		clampf(at.z, -158.0, 158.0))
	add_child(node)
	MF.box(node, Vector3(0.85, 0.6, 0.85), Vector3.ZERO, Color(0.24, 0.42, 0.26))
	MF.box(node, Vector3(0.9, 0.14, 0.9), Vector3(0, 0.36, 0), Color(0.95, 0.72, 0.25), 0.5, 0.7)
	MF.sphere(node, 0.16, Vector3(0, 0.62, 0), Color(0.45, 0.95, 1.0), 1.6)
	pickups.append({"node": node, "scale": scale, "base_y": 0.55})

func _update_pickups(delta: float) -> void:
	_pickup_clock += delta
	if player_state == null or player_state.player == null:
		return
	for i in range(pickups.size() - 1, -1, -1):
		var pickup: Dictionary = pickups[i]
		var node: Node3D = pickup["node"]
		node.position.y = float(pickup["base_y"]) + sin(_pickup_clock * 2.6 + float(i)) * 0.14
		node.rotation.y += delta * 1.8
		if node.global_position.distance_to(player_state.player.global_position) < 2.3:
			grant_ammo(float(pickup["scale"]), true)
			audio_manager.play_sound("swap", -6.0, 1.5)
			if game_state != null:
				game_state.add_score(60)
			if event_bus != null:
				event_bus.pickup_collected.emit("ammo")
			node.queue_free()
			pickups.remove_at(i)

func _start_reload() -> void:
	var weapon := WeaponData.weapon(weapon_index)
	var magazine := int(weapon["magazine"])
	if magazine <= 0 or reload_timer > 0.0:
		return
	if int(ammo[weapon_index]) >= magazine or int(reserve_ammo[weapon_index]) <= 0:
		if int(reserve_ammo[weapon_index]) <= 0 and int(ammo[weapon_index]) < magazine:
			audio_manager.play_sound("empty", -8.0, 0.8)
			hud_controller.show_message("No reserve ammo. Stagger it or find a cache.", 1.8)
		return
	var tier := int(upgrade_tiers[weapon_index])
	reload_timer = float(weapon["reload_time"]) \
		* WeaponData.upgrade_reload_multiplier(tier)
	if String(weapon["id"]) == "shotgun":
		reload_shells_left = WeaponData.reload_amount(magazine,
			int(ammo[weapon_index]), int(reserve_ammo[weapon_index]))
	# Magazine out now, rack mid reload, magazine in at the end, so
	# the hands and the sound agree across the whole reload time.
	if String(weapon["id"]) == "shotgun":
		audio_manager.play_sound("reload_shell", -9.0)
	else:
		audio_manager.play_sound("reload_mag_out", -8.0)
		if audio_manager.has_method("schedule_sound"):
			audio_manager.schedule_sound("reload_rack",
				reload_timer * 0.45, -8.0)
			audio_manager.schedule_sound("reload_mag_in",
				maxf(reload_timer - 0.22, 0.05), -8.0)

func _finish_reload_tick() -> void:
	var weapon := WeaponData.weapon(weapon_index)
	var magazine := int(weapon["magazine"])
	if String(weapon["id"]) == "shotgun" and reload_shells_left > 0:
		# One shell per tick. Firing interrupts with whatever is loaded.
		ammo[weapon_index] = int(ammo[weapon_index]) + 1
		reserve_ammo[weapon_index] = int(reserve_ammo[weapon_index]) - 1
		reload_shells_left -= 1
		audio_manager.play_sound("reload_shell", -10.0, 1.15)
		if reload_shells_left > 0:
			reload_timer = float(weapon["reload_time"]) \
				* WeaponData.upgrade_reload_multiplier(int(upgrade_tiers[weapon_index]))
		_emit_ammo()
		return
	var moved := WeaponData.reload_amount(magazine, int(ammo[weapon_index]),
		int(reserve_ammo[weapon_index]))
	ammo[weapon_index] = int(ammo[weapon_index]) + moved
	reserve_ammo[weapon_index] = int(reserve_ammo[weapon_index]) - moved
	audio_manager.play_sound("swap", -12.0, 1.2)
	_emit_ammo()

func _trigger_down() -> bool:
	var trigger = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
		and not touch_controller.touch_mode \
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	trigger = trigger or touch_controller.touch_fire \
		or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.35
	return trigger

func _effective_weapon(charge: float) -> Dictionary:
	var weapon := WeaponData.weapon(weapon_index).duplicate()
	var weapon_id := String(weapon["id"])
	var tier := int(upgrade_tiers[weapon_index])
	var multiplier := WeaponData.upgrade_damage_multiplier(tier) \
		* WeaponData.charge_multiplier(weapon_id, charge)
	if weapon_id == "laser":
		multiplier *= WeaponData.laser_damage_multiplier(heat)
	weapon["damage"] = float(weapon["damage"]) * multiplier
	weapon["projectile_speed"] = float(weapon["projectile_speed"]) \
		* WeaponData.charge_speed_multiplier(weapon_id, charge)
	weapon["charge_fraction"] = charge
	weapon["upgrade_tier"] = tier
	return weapon

func _try_fire(charge: float) -> bool:
	var weapon := WeaponData.weapon(weapon_index)
	var weapon_id := String(weapon["id"])
	if weapon_id == "laser" and overheated:
		audio_manager.play_sound("empty", -10.0, 0.6)
		return false
	var magazine := int(weapon["magazine"])
	if magazine > 0 and int(ammo[weapon_index]) <= 0:
		audio_manager.play_sound("empty", -8.0)
		fire_cooldown = 0.3
		_start_reload()
		return false
	if reload_timer > 0.0 and weapon_id != "shotgun":
		return false
	if reload_timer > 0.0 and weapon_id == "shotgun":
		# Interrupt the shell reload and fire what is loaded.
		reload_timer = 0.0
		reload_shells_left = 0
	fire_cooldown = float(weapon["fire_rate"])
	if weapon_id == "sword" and charge >= 0.99:
		fire_cooldown = 0.85
	if magazine > 0:
		ammo[weapon_index] = int(ammo[weapon_index]) - 1
	if weapon_id == "laser":
		var heat_scale := WeaponData.upgrade_heat_multiplier(
			int(upgrade_tiers[weapon_index]))
		if game_state != null:
			heat_scale *= float(game_state.build_modifiers.get("heat_scale", 1.0))
		heat = WeaponData.heat_after_shot(heat, heat_scale)
		_heat_delay = WeaponData.LASER_COOL_DELAY
		if heat >= 100.0:
			overheated = true
			overheat_timer = WeaponData.LASER_OVERHEAT_VENT_TIME
			audio_manager.play_sound("overheat_hiss", -5.0)
			hud_controller.show_message("Laser overheated. Venting.", 1.4)
		if event_bus != null:
			event_bus.heat_changed.emit(heat, overheated)
	player_combat._fire_weapon(_effective_weapon(charge))
	_emit_ammo()
	return true

func _update_combat(delta: float) -> void:
	fire_cooldown = maxf(fire_cooldown - delta, 0.0)
	if recoil_kick > 0.0:
		recoil_kick = maxf(recoil_kick - delta * 4.2, 0.0)
		if player_state != null \
				and player_state.player_parts.has("weapon_holder"):
			var holder: Node3D = \
				player_state.player_parts["weapon_holder"]
			holder.position.z = -0.25 + recoil_kick * 0.16
	equip_timer = maxf(equip_timer - delta, 0.0)
	_update_pickups(delta)
	# Laser cooling runs whether or not the laser is equipped, slower when
	# holstered so swapping is a real vent decision.
	_heat_delay = maxf(_heat_delay - delta, 0.0)
	if heat > 0.0 and _heat_delay <= 0.0:
		var cool_scale := 1.0
		if game_state != null:
			cool_scale *= float(game_state.build_modifiers.get("cool_scale", 1.0))
		if String(WeaponData.weapon(weapon_index)["id"]) != "laser":
			cool_scale *= 0.55
		heat = WeaponData.cooled_heat(heat, delta, overheated, cool_scale)
		if overheated:
			overheat_timer -= delta
			if heat <= WeaponData.LASER_OVERHEAT_CLEAR_HEAT or overheat_timer <= 0.0:
				overheated = false
				heat = minf(heat, WeaponData.LASER_OVERHEAT_CLEAR_HEAT)
				audio_manager.play_sound("swap", -10.0, 1.6)
		if event_bus != null:
			event_bus.heat_changed.emit(heat, overheated)
	if reload_timer > 0.0:
		reload_timer -= delta
		if reload_timer <= 0.0:
			_finish_reload_tick()
	if radial_wheel_node.radial_open:
		charging = false
		charge_time = 0.0
		_trigger_was_down = _trigger_down()
		return
	if player_state != null and float(player_state.get("respawn_timer")) > 0.0:
		charging = false
		charge_time = 0.0
		_trigger_was_down = _trigger_down()
		return
	var weapon := WeaponData.weapon(weapon_index)
	var weapon_id := String(weapon["id"])
	var trigger := _trigger_down()
	var pressed := trigger and not _trigger_was_down
	var released := not trigger and _trigger_was_down
	_trigger_was_down = trigger
	if WeaponData.is_charge_weapon(weapon_id):
		if pressed and fire_cooldown <= 0.0 and reload_timer <= 0.0:
			if int(weapon["magazine"]) > 0 and int(ammo[weapon_index]) <= 0:
				_try_fire(0.0)
			else:
				charging = true
				charge_time = 0.0
				_charge_fx_timer = 0.0
				_charge_full_played = false
				if weapon_id == "bow":
					audio_manager.play_sound("bow_draw", -9.0)
				elif weapon_id == "railgun":
					audio_manager.play_sound("rail_charge", -8.0)
		if charging and trigger:
			charge_time = minf(charge_time + delta,
				float(weapon["charge_time"]))
			_charge_fx_timer -= delta
			if _charge_fx_timer <= 0.0:
				_charge_fx_timer = 0.09
				if player_combat != null \
						and player_combat.has_method("charge_fx"):
					player_combat.charge_fx(weapon_id,
						charge_fraction(), weapon["color"])
			if charge_fraction() >= 0.99 and not _charge_full_played:
				_charge_full_played = true
				audio_manager.play_sound("charge_full", -11.0)
			if event_bus != null:
				event_bus.charge_changed.emit(charge_fraction())
			# Sword heavy and sniper breath auto release at full so holding
			# forever is never the safe play. The bow can hold its draw.
			if weapon_id in ["sword", "sniper", "railgun"] \
					and charge_time >= float(weapon["charge_time"]):
				charging = false
				_try_fire(1.0)
				charge_time = 0.0
		elif charging and released:
			var fraction := charge_fraction()
			charging = false
			charge_time = 0.0
			if event_bus != null:
				event_bus.charge_changed.emit(0.0)
			_try_fire(fraction)
		return
	if weapon_id == "minigun":
		if trigger and reload_timer <= 0.0:
			if spin_time <= 0.01:
				audio_manager.play_sound("minigun_spin", -9.0)
			spin_time = minf(spin_time + delta, WeaponData.MINIGUN_SPIN_TIME + 0.25)
		else:
			if spin_time > WeaponData.MINIGUN_SPIN_TIME * 0.8 \
					and not trigger:
				audio_manager.play_sound("minigun_spin", -13.0, 0.55)
				spin_time = WeaponData.MINIGUN_SPIN_TIME * 0.8
			spin_time = maxf(spin_time - delta * 1.8, 0.0)
		if trigger and fire_cooldown <= 0.0 and WeaponData.minigun_ready(spin_time):
			_try_fire(0.0)
	elif bool(weapon["auto"]):
		if trigger and fire_cooldown <= 0.0:
			_try_fire(0.0)
	elif pressed and fire_cooldown <= 0.0:
		_try_fire(0.0)
	elif trigger and fire_cooldown <= 0.0 and weapon_id in ["rocket", "shotgun", "grenade"]:
		# Rocket and shotgun cycle while held. Bazooka stays deliberate.
		_try_fire(0.0)

## Death tax: reserve ammo and one upgrade tier. Called by PlayerController.
func apply_death_penalty() -> void:
	for i in reserve_ammo.size():
		reserve_ammo[i] = WeaponData.reserve_after_death(int(reserve_ammo[i]))
	var best := -1
	var best_tier := 0
	for i in upgrade_tiers.size():
		if int(upgrade_tiers[i]) > best_tier:
			best_tier = int(upgrade_tiers[i])
			best = i
	if best >= 0:
		upgrade_tiers[best] = best_tier - 1
	heat = 0.0
	overheated = false
	spin_time = 0.0
	equip_timer = 0.0
	charging = false
	charge_time = 0.0
	_emit_ammo()

func capture_state() -> Dictionary:
	return {
		"weapon_index": weapon_index, "ammo": ammo.duplicate(),
		"reserve_ammo": reserve_ammo.duplicate(),
		"unlocked": unlocked.duplicate(),
		"upgrade_tiers": upgrade_tiers.duplicate(),
		"heat": heat, "overheated": overheated,
		"upgrade_points_banked": upgrade_points_banked,
	}

func restore_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	# Always start from defaults so an old save with fewer weapon
	# slots cannot inherit unlocks from the current run.
	_reset_ammo()
	var saved_ammo: Array = data.get("ammo", [])
	for i in mini(saved_ammo.size(), ammo.size()):
		ammo[i] = int(saved_ammo[i])
	var saved_reserve: Array = data.get("reserve_ammo", [])
	for i in mini(saved_reserve.size(), reserve_ammo.size()):
		reserve_ammo[i] = clampi(int(saved_reserve[i]), 0, _reserve_cap(i))
	var saved_unlocked: Array = data.get("unlocked", [])
	for i in mini(saved_unlocked.size(), unlocked.size()):
		unlocked[i] = bool(saved_unlocked[i])
	var saved_tiers: Array = data.get("upgrade_tiers", [])
	for i in mini(saved_tiers.size(), upgrade_tiers.size()):
		upgrade_tiers[i] = clampi(int(saved_tiers[i]), 0,
			WeaponData.MAX_UPGRADE_TIER)
	heat = clampf(float(data.get("heat", 0.0)), 0.0, 100.0)
	overheated = bool(data.get("overheated", false))
	upgrade_points_banked = int(data.get("upgrade_points_banked", 0))
	equip_weapon(int(data.get("weapon_index", weapon_index)), true)
