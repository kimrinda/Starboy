class_name GameState
extends Node
## Shared run state plus the 0.4.0 run director. The director is a plain
## state machine: MonsterAI feeds it a snapshot each physics frame and
## executes the events it returns, so this file stays free of scene deps
## and the act logic is testable from dictionaries alone.

var rng := RandomNumberGenerator.new()
var state := "menu" # menu, loading, playing, paused, settings, help, over
var settings_return := "menu"
var elapsed := 0.0
var autosave_timer := 0.0
var menu_orbit := 0.0
var game_over := false
var won := false
var effect_cap := 56
var particle_scale := 1.0

# --- Long run director ---------------------------------------------------------
var score := 0
var deaths := 0
var difficulty := 0
var replay_unlocked := false
var act_index := 0
var act_elapsed := 0.0
var objective_progress := 0.0
var objective_done := false
var calm_timer := 0.0
var pending_reward_context := ""
var pending_reward_choices: Array = []
var reward_wait_timer := 0.0
var chosen_rewards: Array = []
var build_modifiers: Dictionary = {}
var checkpoint: Dictionary = {}
var checkpoint_act := -1
var checkpoint_restores := 0
var checkpoint_restores_this_act := 0
var city_event_id := ""
var city_event_district := ""
var _act_start_staggers := 0
var _act_start_rescued := 0
var _act_start_part_breaks := 0
var _defend_timer := 0.0
var _director_started := false

func _init() -> void:
	rng.seed = 987654
	build_modifiers = _default_build_modifiers()

static func _default_build_modifiers() -> Dictionary:
	return {
		"heat_scale": 1.0, "cool_scale": 1.0, "core_damage": 1.0,
		"move_speed": 1.0, "dash_cooldown": 1.0, "rescue_score": 1.0,
		"rescue_repair": 0.0, "ammo_cap_bonus": 0,
	}

func reset_run_progress() -> void:
	score = 0
	deaths = 0
	act_index = 0
	act_elapsed = 0.0
	objective_progress = 0.0
	objective_done = false
	calm_timer = 0.0
	pending_reward_context = ""
	pending_reward_choices = []
	reward_wait_timer = 0.0
	chosen_rewards = []
	build_modifiers = _default_build_modifiers()
	checkpoint = {}
	checkpoint_act = -1
	checkpoint_restores = 0
	checkpoint_restores_this_act = 0
	city_event_id = ""
	city_event_district = ""
	_act_start_staggers = 0
	_act_start_rescued = 0
	_act_start_part_breaks = 0
	_defend_timer = 0.0
	_director_started = false

func current_act() -> Dictionary:
	return GameStateRules.act(act_index)

func objective_text() -> String:
	var data := current_act()
	var target := float(data["objective_target"])
	if String(data["objective"]) == "defend":
		return "%s  %d:%02d" % [String(data["objective_text"]),
			int(maxf(target - objective_progress, 0.0)) / 60,
			int(maxf(target - objective_progress, 0.0)) % 60]
	if String(data["objective"]) == "kill":
		return String(data["objective_text"])
	return "%s  %d / %d" % [String(data["objective_text"]),
		int(objective_progress), int(target)]

func add_score(points: int) -> int:
	var scaled := int(round(float(points)
		* float(GameStateRules.difficulty_multipliers(difficulty)["score"])))
	score = maxi(score + scaled, 0)
	return score

## One director tick. Snapshot keys: staggers_done, rescued_total,
## part_breaks, monster_hp, district_damage (0 to 1 for the act district).
## Returns event dictionaries for the caller to execute: act_started,
## objective_completed, reward_offered, auto_reward, calm_started,
## city_event, checkpoint.
func director_tick(delta: float, snapshot: Dictionary) -> Array:
	var events: Array = []
	if game_over:
		return events
	if not _director_started:
		_director_started = true
		_begin_act(snapshot, events, true)
	act_elapsed += delta
	if calm_timer > 0.0:
		calm_timer = maxf(calm_timer - delta, 0.0)
	if not pending_reward_choices.is_empty():
		reward_wait_timer += delta
		# No UI choice yet after a generous calm window: take the first
		# option so the run never stalls waiting on a menu.
		if reward_wait_timer > 40.0:
			events.append({"type": "auto_reward",
				"reward_id": String(pending_reward_choices[0])})
			reward_wait_timer = 0.0
	if objective_done:
		return events
	var data := current_act()
	var objective := String(data["objective"])
	var target := float(data["objective_target"])
	match objective:
		"stagger":
			objective_progress = float(int(snapshot.get("staggers_done", 0))
				- _act_start_staggers)
		"rescue":
			objective_progress = float(int(snapshot.get("rescued_total", 0))
				- _act_start_rescued)
		"part_break":
			var breaks := int(snapshot.get("part_breaks", 0)) - _act_start_part_breaks
			var staggers := int(snapshot.get("staggers_done", 0)) - _act_start_staggers
			objective_progress = float(maxi(breaks, 1 if staggers >= 2 else 0))
		"defend":
			# The clock only runs while the district is still worth
			# holding. Let it burn and the defense stalls, which is the
			# pressure, not a fail state.
			if float(snapshot.get("district_damage", 0.0)) < 0.72:
				_defend_timer += delta
			objective_progress = _defend_timer
		"kill":
			objective_progress = 1.0 - clampf(
				float(snapshot.get("monster_hp", 1.0)) / 24000.0, 0.0, 1.0)
	if objective != "kill" and objective_progress >= target:
		_complete_objective(snapshot, events)
	return events

func _begin_act(snapshot: Dictionary, events: Array, first: bool = false) -> void:
	var data := current_act()
	act_elapsed = 0.0
	objective_progress = 0.0
	objective_done = false
	_defend_timer = 0.0
	# First tick of a fresh run: counters were reset at run start, so
	# baseline zero. Capturing the snapshot here would swallow any
	# objective progress made before the first director tick.
	_act_start_staggers = 0 if first else int(snapshot.get("staggers_done", 0))
	_act_start_rescued = 0 if first else int(snapshot.get("rescued_total", 0))
	_act_start_part_breaks = 0 if first else int(snapshot.get("part_breaks", 0))
	checkpoint_restores_this_act = 0
	events.append({"type": "act_started", "act_index": act_index,
		"act_id": String(data["id"]), "district": String(data["district"]),
		"objective_text": String(data["objective_text"])})
	events.append({"type": "checkpoint", "act_index": act_index})
	match String(data["id"]):
		"rescue":
			city_event_id = "evacuation"
			city_event_district = String(data["district"])
			events.append({"type": "city_event", "event_id": city_event_id,
				"district": city_event_district})
		"adaptation":
			city_event_id = "gas_fire"
			city_event_district = String(data["district"])
			events.append({"type": "city_event", "event_id": city_event_id,
				"district": city_event_district})
		"district_defense":
			city_event_id = "traffic_panic"
			city_event_district = String(data["district"])
			events.append({"type": "city_event", "event_id": city_event_id,
				"district": city_event_district})
		"climax":
			city_event_id = "core_critical"
			city_event_district = String(data["district"])
			events.append({"type": "city_event", "event_id": city_event_id,
				"district": city_event_district})
	if first:
		events.append({"type": "tutorial", "act_index": act_index})

func _complete_objective(snapshot: Dictionary, events: Array) -> void:
	var data := current_act()
	objective_done = true
	events.append({"type": "objective_completed", "act_index": act_index,
		"objective": String(data["objective"])})
	add_score(750 + act_index * 250)
	var context := String(data["reward_context"])
	if act_index >= GameStateRules.act_count() - 1:
		return
	act_index += 1
	calm_timer = float(data["calm_time"])
	if calm_timer > 0.0:
		events.append({"type": "calm_started", "seconds": calm_timer,
			"act_index": act_index})
	if context != "":
		pending_reward_context = context
		pending_reward_choices = GameStateRules.reward_choices(context,
			snapshot.get("unlocked_ids", []))
		reward_wait_timer = 0.0
		events.append({"type": "reward_offered", "context": context,
			"choices": pending_reward_choices.duplicate()})
	_begin_act(snapshot, events)

## Validate and record a reward pick. The caller executes the effect
## through WeaponManager.apply_reward, which owns weapons and ammo.
func apply_reward_choice(reward_id: String) -> Dictionary:
	if reward_id not in pending_reward_choices:
		return {}
	pending_reward_choices = []
	pending_reward_context = ""
	reward_wait_timer = 0.0
	chosen_rewards.append(reward_id)
	match reward_id:
		"heat_sink":
			build_modifiers["heat_scale"] = float(build_modifiers["heat_scale"]) * 0.72
			build_modifiers["cool_scale"] = float(build_modifiers["cool_scale"]) * 1.3
		"core_lens":
			build_modifiers["core_damage"] = float(build_modifiers["core_damage"]) * 1.15
		"swift_boots":
			build_modifiers["move_speed"] = float(build_modifiers["move_speed"]) * 1.09
			build_modifiers["dash_cooldown"] = float(build_modifiers["dash_cooldown"]) * 0.8
		"citizen_guard":
			build_modifiers["rescue_score"] = 2.0
			build_modifiers["rescue_repair"] = 0.012
		"ammo_cache":
			build_modifiers["ammo_cap_bonus"] = int(build_modifiers["ammo_cap_bonus"]) + 1
	return GameStateRules.reward(reward_id)

func act_pressure() -> float:
	return GameStateRules.act_pressure(act_index, act_elapsed)

## Checkpoint Continue is generous on purpose: two restores per act, then
## the destruction defeat is real. Grade pays for every restore.
func checkpoint_available() -> bool:
	return not checkpoint.is_empty() and checkpoint_restores_this_act < 2

func capture_state() -> Dictionary:
	return {
		"score": score, "deaths": deaths, "difficulty": difficulty,
		"replay_unlocked": replay_unlocked, "act_index": act_index,
		"act_elapsed": act_elapsed, "objective_progress": objective_progress,
		"chosen_rewards": chosen_rewards.duplicate(),
		"build_modifiers": build_modifiers.duplicate(),
		"pending_reward_context": pending_reward_context,
		"pending_reward_choices": pending_reward_choices.duplicate(),
		"checkpoint_act": checkpoint_act,
		"checkpoint_restores": checkpoint_restores,
		"city_event_id": city_event_id,
		"city_event_district": city_event_district,
		"act_start_staggers": _act_start_staggers,
		"act_start_rescued": _act_start_rescued,
		"act_start_part_breaks": _act_start_part_breaks,
		"defend_timer": _defend_timer,
	}

func restore_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	score = int(data.get("score", score))
	deaths = int(data.get("deaths", deaths))
	difficulty = int(data.get("difficulty", difficulty))
	replay_unlocked = bool(data.get("replay_unlocked", replay_unlocked))
	act_index = clampi(int(data.get("act_index", act_index)), 0,
		GameStateRules.act_count() - 1)
	act_elapsed = float(data.get("act_elapsed", 0.0))
	objective_progress = float(data.get("objective_progress", 0.0))
	chosen_rewards = (data.get("chosen_rewards", []) as Array).duplicate()
	var saved_build: Dictionary = data.get("build_modifiers", {})
	for key in saved_build.keys():
		build_modifiers[key] = saved_build[key]
	pending_reward_context = String(data.get("pending_reward_context", ""))
	pending_reward_choices = (data.get("pending_reward_choices", []) as Array).duplicate()
	checkpoint_act = int(data.get("checkpoint_act", -1))
	checkpoint_restores = int(data.get("checkpoint_restores", 0))
	city_event_id = String(data.get("city_event_id", ""))
	city_event_district = String(data.get("city_event_district", ""))
	_act_start_staggers = int(data.get("act_start_staggers", 0))
	_act_start_rescued = int(data.get("act_start_rescued", 0))
	_act_start_part_breaks = int(data.get("act_start_part_breaks", 0))
	_defend_timer = float(data.get("defend_timer", 0.0))
	objective_done = false
	_director_started = true
