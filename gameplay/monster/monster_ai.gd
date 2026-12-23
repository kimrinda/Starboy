class_name MonsterAI
extends Node
## Monster behavior plus run director execution. GameState decides act
## transitions from snapshots, this node makes them physical: retreats,
## calm caches, reward effects, checkpoints, city events, rescue guiding.
## Attacks are scheduled here and land in MonsterDestruction on their
## animation impact frames.

const ActorKit := preload("res://factories/actor_factory.gd")

var audio_manager: Node
var destruction_manager: Node
var hud_controller: Node
var monster_controller: Node
var monster_combat: Node
var monster_destruction: Node
var player_controller: Node
var player_state: Node
var destruction_registry: Node
var game_state: Node
var weapon_manager: Node
var npc_controller: Node
var effect_manager: Node
var event_bus: Node

func setup(dependencies: Dictionary) -> void:
	audio_manager = dependencies["audio"]
	destruction_manager = dependencies["destruction"]
	hud_controller = dependencies["hud"]
	monster_controller = dependencies["monster"]
	monster_combat = dependencies["monster_combat"]
	monster_destruction = dependencies["monster_destruction"]
	player_controller = dependencies["player"]
	player_state = dependencies["player_state"]
	destruction_registry = dependencies["registry"]
	game_state = dependencies["state"]
	weapon_manager = dependencies.get("weapons")
	npc_controller = dependencies.get("npc")
	effect_manager = dependencies.get("effects")
	event_bus = dependencies.get("events")

var _director_clock := 0.0
var _fire_clock := 0.0
var _last_rescued_total := 0


## Attack clips allowed per target kind. Buildings take swipes, whose
## hand reach the stance is computed from. Ground targets also take
## stomps and tail sweeps. Bite stays a player attack, and Roar is a
## breathing beat in the bag, never a damage source.
const ATTACKS_BY_KIND := {
	"building": ["Attack_Swipe_L", "Attack_Swipe_R", "Roar"],
	"car": ["Attack_Stomp", "Attack_Swipe_L", "Attack_Swipe_R",
		"Attack_TailSweep", "Roar"],
	"tree": ["Attack_Swipe_L", "Attack_Swipe_R", "Attack_TailSweep"],
	"prop": ["Attack_Stomp", "Attack_TailSweep", "Attack_Swipe_R"],
}


## Pure non repeating bag draw. The bag refills from the allowed set
## when empty, the previous clip is removed from the refill when an
## alternative exists, and roll picks deterministically inside the
## bag so tests can prove no back to back repeat over a long run.
static func draw_attack_clip(bag: Array, last_clip: String,
		allowed: Array, roll: int) -> Dictionary:
	var next_bag := bag.duplicate()
	# Drop clips the current target kind does not allow.
	for i in range(next_bag.size() - 1, -1, -1):
		if String(next_bag[i]) not in allowed:
			next_bag.remove_at(i)
	if next_bag.is_empty():
		next_bag = allowed.duplicate()
		if next_bag.size() > 1 and last_clip in next_bag:
			next_bag.erase(last_clip)
	var index := absi(roll) % next_bag.size()
	var clip := String(next_bag[index])
	next_bag.remove_at(index)
	if clip == last_clip and allowed.size() > 1:
		# Bag held only the repeat, for example after a kind switch.
		for candidate in allowed:
			if String(candidate) != last_clip:
				clip = String(candidate)
				break
	return {"clip": clip, "bag": next_bag}


func _next_attack_clip(kind: String) -> String:
	var allowed: Array = ATTACKS_BY_KIND.get(kind,
		ATTACKS_BY_KIND["prop"])
	var drawn := draw_attack_clip(monster_controller.attack_bag,
		monster_controller.last_attack_clip, allowed,
		game_state.rng.randi())
	monster_controller.attack_bag = drawn["bag"]
	monster_controller.last_attack_clip = String(drawn["clip"])
	return String(drawn["clip"])


## Lateral reposition after a blacklist: step 8 to 12 meters along
## the avenue and roar, so the giant visibly gives up on the facade
## it cannot reach instead of looping the same whiff.
func _handle_whiff_reposition() -> void:
	if not monster_controller.whiff_reposition:
		return
	monster_controller.whiff_reposition = false
	monster_controller.monster_target = {}
	monster_controller.advance_target = {}
	var root: Node3D = monster_controller.monster_root
	var lateral: float = game_state.rng.randf_range(8.0, 12.0) \
		* (1.0 if game_state.rng.randf() < 0.5 else -1.0)
	monster_controller.roam_target = Vector3(
		clampf(root.position.x * 0.4, -6.0, 6.0), 0.0,
		clampf(root.position.z + lateral, -155.0, 155.0))
	monster_controller.roam_timer = 6.0
	monster_controller.roam_priority = true
	monster_controller.action_clip = "Roar"
	monster_controller.action_timer = MonsterCombatRules.attack_duration(
		"Roar")
	monster_controller.last_attack_clip = "Roar"
	if monster_combat != null and monster_combat.has_method("_monster_roar"):
		monster_combat._monster_roar(0.8, "whiff")
	_pick_monster_target()


func _pick_monster_target() -> void:
	var best: Dictionary = {}
	var best_score := 1e9
	var act_district := String(game_state.current_act()["district"])
	var bounds := GameStateRules.district_bounds(act_district)
	var monster_pos: Vector3 = monster_controller.monster_root.position
	for entry in destruction_registry.destructibles:
		var kind := String(entry["kind"])
		if kind in ["npc", "road"] or float(entry["damage"]) > 0.92:
			continue
		if monster_controller.is_blacklisted(String(entry.get("id", "")),
				game_state.elapsed):
			continue
		var pos: Vector3 = destruction_manager._entry_position(entry)
		# Reachable targets only. Side road cars and far props are
		# never smashed from an avenue stance shadow.
		if absf(pos.x) > 16.5:
			continue
		if kind == "car":
			var car: Dictionary = entry.get("car", {})
			if float(car.get("current_speed", 0.0)) > 3.5:
				continue
		if kind == "prop" and monster_pos.distance_to(pos) > 26.0:
			continue
		var stance := MonsterContactRules.stance_point(entry, pos, monster_pos)
		var score := monster_pos.distance_to(stance)
		if kind == "building":
			score -= 30.0
		elif kind == "car":
			score -= 7.0
		elif kind == "tree":
			score -= 3.0
		if pos.z >= float(bounds["z_min"]) and pos.z < float(bounds["z_max"]):
			score -= 42.0
		score += game_state.rng.randf_range(0.0, 10.0)
		if score < best_score:
			best_score = score
			best = entry
	monster_controller.monster_target = best
	monster_controller.target_age = 0.0
	monster_controller.stall_timer = 0.0
	monster_controller.target_anchor = monster_pos
	if best.is_empty() and monster_controller.roam_timer <= 0.0:
		# Nothing reachable, or everything reachable is blacklisted.
		# Roam the avenue instead of standing frozen: walk to a
		# waypoint, then pick again with fresh eyes.
		var direction := 1.0 if monster_pos.z < 0.0 else -1.0
		monster_controller.roam_target = Vector3(
			clampf(monster_pos.x * 0.3, -5.0, 5.0), 0.0,
			clampf(monster_pos.z + direction
				* game_state.rng.randf_range(28.0, 44.0),
				-155.0, 155.0))
		monster_controller.roam_timer = 9.0


func _monster_attack_point(entry: Dictionary) -> Vector3:
	var pos: Vector3 = destruction_manager._entry_position(entry)
	return MonsterContactRules.stance_point(entry, pos,
		monster_controller.monster_root.position)

# --- Run director execution -------------------------------------------------------

func _director_snapshot() -> Dictionary:
	var rescued_total := 0
	if npc_controller != null:
		rescued_total = int(npc_controller.npc_rescued) \
			+ int(npc_controller.npc_escaped)
	return {
		"staggers_done": monster_controller.staggers_done,
		"rescued_total": rescued_total,
		"part_breaks": monster_controller.part_break_count(),
		"monster_hp": monster_controller.monster_hp,
		"district_damage": destruction_manager.district_damage(
			String(game_state.current_act()["district"])),
		"unlocked_ids": weapon_manager.unlocked_ids() if weapon_manager != null else [],
	}

func _run_director(delta: float) -> void:
	_director_clock += delta
	player_controller._update_respawn(delta)
	_guide_citizens(delta)
	_city_event_tick(delta)
	if _director_clock < 0.25:
		return
	var step := _director_clock
	_director_clock = 0.0
	var snapshot := _director_snapshot()
	# Rescue rewards land as citizens reach safety, not at act end.
	var rescued_total := int(snapshot["rescued_total"])
	if rescued_total > _last_rescued_total:
		var gained := rescued_total - _last_rescued_total
		game_state.add_score(int(120.0 * float(gained)
			* float(game_state.build_modifiers.get("rescue_score", 1.0))))
		var repair := float(game_state.build_modifiers.get("rescue_repair", 0.0))
		if repair > 0.0:
			destruction_manager.repair_district("", repair * float(gained))
		if weapon_manager != null and gained > 0:
			weapon_manager.grant_ammo(0.25 * float(gained))
	_last_rescued_total = rescued_total
	for event in game_state.director_tick(step, snapshot):
		_execute_director_event(event)
	if event_bus != null:
		var data: Dictionary = game_state.current_act()
		event_bus.objective_changed.emit(game_state.act_index,
			String(data["objective"]), game_state.objective_progress,
			float(data["objective_target"]))

func _execute_director_event(event: Dictionary) -> void:
	match String(event.get("type", "")):
		"act_started":
			var data: Dictionary = game_state.current_act()
			hud_controller.show_message("%s: %s" % [String(data["name"]),
				String(data["objective_text"])], 4.0)
			if event_bus != null:
				event_bus.act_started.emit(game_state.act_index,
					String(data["id"]))
		"objective_completed":
			hud_controller.show_message("Objective complete.", 2.4)
			audio_manager.play_sound("core_hit", -5.0, 1.1)
			if event_bus != null:
				event_bus.objective_completed.emit(
					int(event["act_index"]), String(event["objective"]))
		"calm_started":
			# Calm is earned: the monster retreats armored, caches drop,
			# and the player picks a build before pressure returns.
			monster_controller.monster_state = "retreat"
			monster_controller.retreat_timer = float(event["seconds"])
			monster_controller.pending_impacts = []
			monster_controller.aggro_player = false
			monster_combat._monster_roar(0.7, "retreat")
			if weapon_manager != null:
				var at: Vector3 = player_state.player.global_position
				weapon_manager.spawn_ammo_pickup(at + Vector3(4.0, 0, 3.0), 1.2)
				weapon_manager.spawn_ammo_pickup(at + Vector3(-4.0, 0, -3.0), 1.0)
			if event_bus != null:
				event_bus.monster_retreated.emit(game_state.act_index)
		"reward_offered":
			hud_controller.show_message(
				"Choose a reward. The city breathes for a moment.", 3.4)
			if event_bus != null:
				event_bus.reward_offered.emit(String(event["context"]),
					event["choices"])
		"auto_reward":
			apply_reward_choice(String(event["reward_id"]))
		"city_event":
			if event_bus != null:
				event_bus.city_event.emit(String(event["event_id"]),
					String(event["district"]))
			match String(event["event_id"]):
				"evacuation":
					hud_controller.show_message(
						"Evacuation in Central Plaza. Guide people to alleys.", 3.6)
				"gas_fire":
					hud_controller.show_message(
						"A gas main ruptured in South Arcade. Buildings are burning.", 3.6)
					audio_manager.play_sound("alarm", -5.0)
				"traffic_panic":
					hud_controller.show_message(
						"Traffic panic at Harbor End. Cars are weapons now.", 3.6)
				"core_critical":
					hud_controller.show_message(
						"The core is cracked open. Finish it.", 3.6)
		"checkpoint":
			capture_checkpoint()
		"tutorial":
			hud_controller.show_message(
				"Break the fissure crystal. Hold fire to charge the sword.", 4.5)

## Public reward entry for the UI worker. GameState validates the pick,
## WeaponManager applies weapon effects, this node applies city and
## survival effects that need destruction and player nodes.
func apply_reward_choice(reward_id: String) -> bool:
	var reward: Dictionary = game_state.apply_reward_choice(reward_id)
	if reward.is_empty():
		return false
	if weapon_manager != null:
		weapon_manager.apply_reward(reward_id)
	match reward_id:
		"repair_district":
			var removed: float = destruction_manager.repair_district("", 0.3)
			hud_controller.show_message(
				"Repair crews restored %.1f percent of the city." % removed, 2.8)
		"medkit":
			player_state.max_hp = minf(player_state.max_hp + 25.0, 250.0)
			player_state.player_hp = player_state.max_hp
			hud_controller.show_message("Max health up. Fully healed.", 2.6)
		"heat_sink", "core_lens", "swift_boots", "citizen_guard":
			hud_controller.show_message(
				String(reward.get("name", reward_id)) + " installed.", 2.6)
	game_state.add_score(250)
	return true

func capture_checkpoint() -> void:
	game_state.checkpoint = {
		"act_index": game_state.act_index,
		"elapsed": game_state.elapsed,
		"game_state": game_state.capture_state(),
		"weapons": weapon_manager.capture_state() if weapon_manager != null else {},
		"monster": monster_controller.capture_state(),
		"player": player_state.capture_state(),
		"destruction": destruction_manager.capture_state(),
	}
	game_state.checkpoint_act = game_state.act_index
	if event_bus != null:
		event_bus.checkpoint_saved.emit(game_state.act_index)

## Checkpoint Continue. Restores the act boundary snapshot with a score
## tax. Destruction defeat routes here from DestructionManager, the UI
## can offer it manually after a death streak.
func restore_checkpoint(reason: String) -> bool:
	if game_state.checkpoint.is_empty():
		return false
	var checkpoint: Dictionary = game_state.checkpoint
	game_state.checkpoint_restores += 1
	game_state.checkpoint_restores_this_act += 1
	game_state.restore_state(checkpoint.get("game_state", {}))
	game_state.elapsed = float(checkpoint.get("elapsed", game_state.elapsed))
	game_state.score = int(float(game_state.score) * 0.9)
	game_state.game_over = false
	game_state.state = "playing"
	if weapon_manager != null:
		weapon_manager.restore_state(checkpoint.get("weapons", {}))
	monster_controller.restore_state(checkpoint.get("monster", {}))
	player_state.restore_state(checkpoint.get("player", {}))
	destruction_manager.restore_state(checkpoint.get("destruction", {}))
	monster_controller.monster_target = {}
	monster_controller.pending_impacts = []
	_last_rescued_total = int(_director_snapshot()["rescued_total"])
	hud_controller.show_message(
		"Checkpoint restored at %s. The city gets another chance."
		% String(game_state.current_act()["name"]), 3.4)
	audio_manager.play_sound("alarm", -7.0)
	if event_bus != null:
		event_bus.checkpoint_restored.emit(game_state.act_index, reason)
		event_bus.score_changed.emit(game_state.score)
	return true

## Standing near a panicking citizen points them at the nearest alley and
## keeps them moving. Rescue is a position game, not a button prompt.
func _guide_citizens(_delta: float) -> void:
	if npc_controller == null or player_state.respawn_timer > 0.0:
		return
	var player_pos: Vector3 = player_state.player.global_position
	for npc in npc_controller.npcs:
		if String(npc["state"]) not in ["panic", "panic_pending"]:
			continue
		var root: Node3D = npc["root"]
		if root.position.distance_to(player_pos) > 6.5:
			continue
		var alley_side := signf(root.position.x) if absf(root.position.x) > 1.0 else 1.0
		npc["panic_direction"] = Vector3(alley_side, 0.0, 0.15).normalized()
		npc["state"] = "panic"
		npc["timer"] = maxf(float(npc["timer"]), 3.0)

func _city_event_tick(delta: float) -> void:
	if game_state.city_event_id != "gas_fire":
		return
	if game_state.act_index != 3 or monster_controller.monster_state == "retreat":
		return
	_fire_clock += delta
	if _fire_clock < 2.0:
		return
	_fire_clock = 0.0
	# Burning buildings tick down until the act objective ends the event.
	for entry in destruction_manager.district_buildings("South Arcade"):
		if float(entry["damage"]) > 0.15 and float(entry["damage"]) < 0.95:
			destruction_manager._damage_entry(entry, 0.006,
				destruction_manager._entry_position(entry), true)
			if effect_manager != null:
				effect_manager.burst_kind("fire",
					destruction_manager._entry_position(entry) + Vector3(0, 6, 0))

# --- Monster update -----------------------------------------------------------------

func _update_monster(delta: float) -> void:
	if monster_controller.monster_state == "dead":
		monster_controller.death_timer += delta
		if monster_controller.monster.get("glb", false):
			ActorFactory.play_clip(monster_controller.monster, "Death", 0.8)
		# The Death clip owns the collapse. Rotating and lowering the
		# root on top of it buried the body through the street.
		monster_controller.monster_root.rotation.x = lerpf(
			monster_controller.monster_root.rotation.x, 0.0,
			1.0 - exp(-3.0 * delta))
		monster_controller.monster_root.position.y = lerpf(
			monster_controller.monster_root.position.y, 0.0,
			1.0 - exp(-3.0 * delta))
		return
	if game_state.state == "playing":
		_run_director(delta)
	monster_destruction._update_pending_impacts(delta)
	monster_controller.monster_hurt_timer = maxf(monster_controller.monster_hurt_timer - delta, 0.0)
	monster_controller.hurt_part_timer = maxf(monster_controller.hurt_part_timer - delta, 0.0)
	if monster_controller.chill_timer > 0.0:
		monster_controller.chill_timer -= delta
		if monster_controller.chill_timer <= 0.0:
			monster_controller.chill_stacks = maxi(monster_controller.chill_stacks - 1, 0)
			monster_controller.chill_timer = 2.2 if monster_controller.chill_stacks > 0 else 0.0
	monster_controller.attack_timer = maxf(monster_controller.attack_timer - delta, 0.0)
	monster_controller.action_timer = maxf(monster_controller.action_timer - delta, 0.0)
	monster_controller.ground_speed = 0.0
	monster_controller.limp_timer = maxf(monster_controller.limp_timer - delta, 0.0)
	monster_controller.head_flinch_timer = maxf(monster_controller.head_flinch_timer - delta, 0.0)
	monster_controller.bite_timer = maxf(monster_controller.bite_timer - delta, 0.0)
	monster_controller.roar_cooldown = maxf(monster_controller.roar_cooldown - delta, 0.0)
	monster_controller.throw_cooldown = maxf(monster_controller.throw_cooldown - delta, 0.0)
	monster_controller.climb_cooldown = maxf(monster_controller.climb_cooldown - delta, 0.0)
	monster_controller.stagger_clip_timer = maxf(monster_controller.stagger_clip_timer - delta, 0.0)
	monster_controller.climb_timer = maxf(monster_controller.climb_timer - delta, 0.0)
	monster_controller.recent_damage = maxf(
		monster_controller.recent_damage - delta * 90.0, 0.0)
	# Adaptation and history decay so resistance is a window, not a verdict.
	if monster_controller.adapt_timer > 0.0:
		monster_controller.adapt_timer -= delta
		if monster_controller.adapt_timer <= 0.0:
			monster_controller.adapted_weapon = ""
			monster_controller.adapt_cooldown = MonsterCombatRules.ADAPT_COOLDOWN
			hud_controller.show_message("Its adaptation faded.", 1.8)
	monster_controller.adapt_cooldown = maxf(
		monster_controller.adapt_cooldown - delta, 0.0)
	for weapon_id in monster_controller.damage_history.keys():
		var decayed := float(monster_controller.damage_history[weapon_id]) \
			* exp(-delta / 45.0)
		if decayed < 5.0:
			monster_controller.damage_history.erase(weapon_id)
		else:
			monster_controller.damage_history[weapon_id] = decayed
	# Leg damage decays if the player stops working the knees.
	monster_controller.leg_damage_idle += delta
	if monster_controller.leg_damage_idle > 18.0 and monster_controller.leg_damage > 0.0:
		monster_controller.leg_damage = maxf(
			monster_controller.leg_damage - delta * 14.0, 0.0)
	var core_pulse := 1.0 + sin(game_state.elapsed * 5.0) * 0.08
	var core: Node3D = monster_controller.monster["core"]
	var crack_scale := 1.0 + 0.18 * float(monster_controller.part_stage("core"))
	core.scale = Vector3.ONE * (1.3 if monster_controller.monster_state == "kneel" else 0.55) * crack_scale * core_pulse
	for knee_name in ["knee_left", "knee_right"]:
		var knee: Node3D = monster_controller.monster[knee_name]
		knee.scale = Vector3.ONE * (1.0 + sin(game_state.elapsed * 4.0) * 0.07)
	if monster_controller.monster_state == "kneel":
		monster_controller.kneel_elapsed += delta
		monster_controller.kneel_timer -= delta
		monster_controller._pose_monster(delta, true)
		if monster_controller.kneel_timer <= 0.0:
			monster_controller.monster_state = "walk"
			monster_controller._update_core_visual()
			monster_combat._monster_roar(0.7, "rise")
			hud_controller.show_message("It is back on its feet. Break its knees again!", 2.6)
		return
	if game_state.state != "playing":
		monster_controller._pose_monster(delta, false)
		return
	var consequences: Dictionary = monster_controller.consequences()
	var to_player: Vector3 = player_state.player.global_position - monster_controller.monster_root.position
	to_player.y = 0.0
	var player_distance: float = to_player.length()
	monster_controller.look_target = player_state.player.global_position + Vector3(0, 1.4, 0)
	# Provocation flips the target from city to player and back, but
	# never interrupts a locked windup. A scheduled smash lands or
	# whiffs on its contact frame before behavior changes.
	if not monster_controller.attack_locked:
		if MonsterCombatRules.provoked(monster_controller.recent_damage,
				player_distance, monster_controller.phase) \
				and player_state.respawn_timer <= 0.0:
			if not monster_controller.aggro_player:
				hud_controller.show_message("It is coming for you.", 2.0)
			monster_controller.aggro_player = true
		elif player_distance > 68.0 or player_state.respawn_timer > 0.0:
			monster_controller.aggro_player = false
	# Bite scheduling: jaw contact is rechecked on the impact frame.
	if monster_controller.monster_state == "walk" \
			and not monster_controller.attack_locked \
			and monster_controller.bite_timer <= 0.0:
		var facing_dot := MonsterContactRules.facing_dot(
			monster_controller.monster_root.rotation.y,
			monster_controller.monster_root.position,
			player_state.player.global_position)
		if player_distance < 12.0 and player_distance > 0.1 and facing_dot > 0.55:
			monster_controller.bite_timer = 2.6 \
				* float(consequences["bite_cooldown_multiplier"]) \
				* MonsterCombatRules.phase_attack_cooldown_multiplier(monster_controller.phase)
			monster_controller.attack_timer = MonsterCombatRules.attack_duration(
				"Attack_Bite")
			monster_controller.action_clip = "Attack_Bite"
			monster_controller.action_timer = monster_controller.attack_timer
			monster_controller.last_attack_clip = "Attack_Bite"
			audio_manager.play_sound("roar", -8.0, 1.35)
			monster_destruction.schedule_bite()
	# Thrown cars only when a hand can truly grab one. No teleporting
	# a car from thirty meters away into the claw.
	if monster_controller.phase >= 2 \
			and monster_controller.monster_state == "walk" \
			and not monster_controller.attack_locked \
			and monster_controller.throw_cooldown <= 0.0 \
			and player_distance > 18.0 and player_distance < 72.0 \
			and player_state.respawn_timer <= 0.0 \
			and monster_destruction.has_throwable_car():
		monster_controller.throw_cooldown = MonsterCombatRules.THROW_COOLDOWN \
			* MonsterCombatRules.phase_attack_cooldown_multiplier(monster_controller.phase)
		monster_controller.attack_timer = 1.1
		monster_controller.action_clip = "Throw"
		monster_controller.action_timer = 1.25
		monster_destruction.schedule_throw()
	# Target retention: keep working one reachable target until it is
	# destroyed, times out, or the approach stalls. No six second
	# repick abandoning a half crushed building mid windup.
	monster_controller.target_age += delta
	if not monster_controller.attack_locked:
		if not monster_controller.advance_target.is_empty() \
				and float(monster_controller.advance_target.get("damage", 1.0)) <= 0.92:
			monster_controller.monster_target = monster_controller.advance_target
		elif monster_controller.monster_target.is_empty() \
				or float(monster_controller.monster_target.get("damage", 1.0)) > 0.92 \
				or monster_controller.target_age > 16.0:
			monster_controller.advance_target = {}
			_pick_monster_target()
	monster_controller.smash_timer -= delta * WeaponData.chill_speed_multiplier(monster_controller.chill_stacks)
	monster_controller.roam_timer = maxf(
		monster_controller.roam_timer - delta, 0.0)
	if not monster_controller.attack_locked:
		_handle_whiff_reposition()
	var move_dir := Vector3.ZERO
	var move_speed_scale := 1.0
	var in_range := false
	var face_target := Vector3.ZERO
	var retreating: bool = monster_controller.monster_state == "retreat"
	if retreating:
		monster_controller.retreat_timer -= delta
		var retreat_point := Vector3(0, 0, -148.0)
		var to_retreat: Vector3 = retreat_point - monster_controller.monster_root.position
		to_retreat.y = 0.0
		move_dir = to_retreat.normalized() if to_retreat.length() > 4.0 else Vector3.ZERO
		if monster_controller.retreat_timer <= 0.0:
			monster_controller.monster_state = "walk"
			monster_controller.monster_target = {}
			monster_combat._monster_roar(0.85, "return")
			hud_controller.show_message("It is back. " + game_state.objective_text(), 3.0)
	elif monster_controller.attack_locked:
		# Planted during windup and strike. The claw reach is the
		# animation, not the root sliding into the facade. The tail
		# sweep clip owns its 180 degree pivot, so the root keeps
		# facing the target and the animated tail does the turning.
		if not monster_controller.monster_target.is_empty():
			face_target = destruction_manager._entry_position(
				monster_controller.monster_target)
		else:
			face_target = player_state.player.global_position
	elif monster_controller.aggro_player:
		face_target = player_state.player.global_position
		if player_distance > 8.2:
			move_dir = to_player.normalized()
	elif monster_controller.roam_timer > 0.0 \
			and (monster_controller.monster_target.is_empty()
				or monster_controller.roam_priority):
		# Roam fallback: patrol the avenue while targets are
		# blacklisted or unreachable, then repick on arrival.
		face_target = monster_controller.roam_target
		var to_roam: Vector3 = monster_controller.roam_target \
			- monster_controller.monster_root.position
		to_roam.y = 0.0
		if to_roam.length() > 2.5:
			move_dir = to_roam.normalized()
		else:
			monster_controller.roam_timer = 0.0
			monster_controller.roam_priority = false
			if monster_controller.monster_target.is_empty():
				_pick_monster_target()
	elif not monster_controller.monster_target.is_empty():
		var target_entry: Dictionary = monster_controller.monster_target
		var target_pos: Vector3 = destruction_manager._entry_position(target_entry)
		face_target = target_pos
		monster_controller.look_target = target_pos + Vector3(0, 6.0, 0)
		var stance := _monster_attack_point(target_entry)
		var to_stance: Vector3 = stance - monster_controller.monster_root.position
		to_stance.y = 0.0
		var stance_distance := to_stance.length()
		var facing_dot := MonsterContactRules.facing_dot(
			monster_controller.monster_root.rotation.y,
			monster_controller.monster_root.position, target_pos)
		if stance_distance <= 1.7 and facing_dot > 0.52:
			in_range = true
			monster_controller.stall_timer = 0.0
		else:
			move_dir = to_stance.normalized() if stance_distance > 0.05 else Vector3.ZERO
			# Ease into the stance so the last meters lumber instead
			# of sliding at full speed into the facade.
			move_speed_scale = clampf(stance_distance / 7.0, 0.38, 1.0)
			# Stall watchdog: no progress toward the stance means
			# reposition once along the avenue, then repick.
			monster_controller.stall_timer += delta
			if monster_controller.stall_timer >= 3.0:
				var displacement: float = monster_controller.monster_root.position.distance_to(
					monster_controller.target_anchor)
				if displacement < 1.2 and stance_distance > 2.5:
					monster_controller.monster_root.position.z += \
						6.0 if monster_controller.monster_root.position.z < target_pos.z else -6.0
					monster_controller.target_age = 12.0
				monster_controller.stall_timer = 0.0
				monster_controller.target_anchor = monster_controller.monster_root.position
	if face_target != Vector3.ZERO:
		var face: Vector3 = face_target - monster_controller.monster_root.position
		face.y = 0.0
		if face.length() > 0.5:
			var turn_rate := 3.2 if in_range or monster_controller.attack_locked else 2.4
			monster_controller.monster_root.rotation.y = lerp_angle(
				monster_controller.monster_root.rotation.y,
				atan2(face.x, face.z),
				1.0 - exp(-turn_rate * delta * float(consequences["turn_multiplier"])))
	if in_range and not retreating and not monster_controller.attack_locked:
		if monster_controller.smash_timer <= 0.0 and not game_state.game_over:
			var cooldown_scale := MonsterCombatRules.phase_attack_cooldown_multiplier(
				monster_controller.phase) \
				* float(consequences["smash_cooldown_multiplier"]) \
				* float(consequences["enrage_attack_multiplier"])
			if monster_controller.phase >= 2 \
					and monster_controller.climb_cooldown <= 0.0 \
					and String(monster_controller.monster_target.get("kind", "")) == "building":
				monster_controller.climb_cooldown = MonsterCombatRules.CLIMB_COOLDOWN
				monster_controller.smash_timer = 3.4 * cooldown_scale
				monster_controller.smash_anim = 1.0
				monster_controller.attack_timer = 1.9
				monster_controller.action_clip = "Climb"
				monster_controller.action_timer = 2.0
				monster_destruction.schedule_climb_slam(monster_controller.monster_target)
				hud_controller.show_message("It is climbing the building!", 1.8)
			else:
				var target_kind := String(
					monster_controller.monster_target.get("kind", "prop"))
				var clip := _next_attack_clip(target_kind)
				monster_controller.smash_anim = 1.0
				monster_controller.action_clip = clip
				monster_controller.action_timer = \
					MonsterCombatRules.attack_duration(clip)
				monster_controller.attack_timer = \
					monster_controller.action_timer
				if clip == "Roar":
					# Breathing beat from the bag: no damage, no
					# whiff accounting, next attack comes sooner.
					monster_controller.smash_timer = 1.5 * cooldown_scale
					if monster_combat != null \
							and monster_combat.has_method("_monster_roar"):
						monster_combat._monster_roar(0.75, "bag")
				else:
					monster_controller.smash_timer = game_state.rng.randf_range(2.45, 3.15) * cooldown_scale
					monster_destruction._monster_smash(clip)
	elif move_dir.length() > 0.05:
		var speed := MonsterCombatRules.MONSTER_SPEED \
			* MonsterCombatRules.phase_speed_multiplier(monster_controller.phase) \
			* float(consequences["speed_multiplier"]) \
			* float(consequences["enrage_speed_multiplier"]) \
			* move_speed_scale \
			* WeaponData.chill_speed_multiplier(monster_controller.chill_stacks)
		if monster_controller.limp_timer > 0.0:
			speed *= 0.62
		if retreating:
			speed = 6.2
		if not monster_controller.advance_target.is_empty():
			speed *= 1.32
		var position_before: Vector3 = monster_controller.monster_root.position
		monster_controller.monster_root.position += move_dir * speed * delta
		monster_controller.monster_root.position.x = clampf(monster_controller.monster_root.position.x, -11.5, 11.5)
		monster_controller.monster_root.position.z = clampf(monster_controller.monster_root.position.z, -160.0, 160.0)
		var displacement: Vector3 = monster_controller.monster_root.position - position_before
		displacement.y = 0.0
		monster_controller.ground_speed = displacement.length() / maxf(delta, 0.001)
		if absf(monster_controller.monster_root.position.z) > 158.0 and not retreating:
			monster_controller.monster_direction = -signf(monster_controller.monster_root.position.z)
			monster_controller.monster_target = {}
			monster_controller.advance_target = {}
		monster_controller.walk_phase += delta * MonsterCombatRules.walk_phase_rate(
			monster_controller.ground_speed, monster_controller.part_stage("leg_left"),
			monster_controller.part_stage("leg_right"),
			monster_controller.walk_phase)
	monster_controller._pose_monster(delta, false)
	monster_destruction._update_foot_contacts(delta)
	monster_controller.smash_anim = maxf(monster_controller.smash_anim - delta * 1.4, 0.0)
