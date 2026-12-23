class_name GameStateRules
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it directly.

const VERSION := "0.11.0"

static func pause_transition(state: String, event: String) -> String:
	match event:
		"pause":
			return "paused" if state == "playing" else state
		"resume":
			return "playing" if state == "paused" else state
		"toggle_pause":
			if state == "playing":
				return "paused"
			if state == "paused":
				return "playing"
			return state
		"open_settings":
			return "settings" if state in ["menu", "paused"] else state
		"close_overlay":
			return "paused" if state == "settings" else state
		"start":
			return "loading"
		"loaded":
			return "playing" if state == "loading" else state
		"quit_to_menu":
			return "menu"
		"finish":
			return "over" if state == "playing" else state
	return state


# --- Settings ---------------------------------------------------------------

# --- Long run structure ---------------------------------------------------------
# A run is seven acts with a target clock, not a timer that fails anyone.
# Objectives advance the act. The clock only ramps pressure and paces the
# grade, so a skilled run lands near 27 minutes and a casual run near 35
# with checkpoints and rewards carrying it. Monster HP floors per act live
# in MonsterCombatRules.ACT_HP_FLOORS and match these act indexes.

const ACTS: Array = [
	{
		"id": "teach", "name": "First Contact", "district": "North Gate",
		"target_start": 0.0, "target_end": 180.0,
		"objective": "stagger", "objective_target": 1.0,
		"objective_text": "Break the fissure crystal until it staggers",
		"calm_time": 25.0, "reward_context": "unlock_choice_1",
	},
	{
		"id": "unlock_defend", "name": "Market Row", "district": "Market Row",
		"target_start": 180.0, "target_end": 420.0,
		"objective": "defend", "objective_target": 150.0,
		"objective_text": "Keep Market Row standing",
		"calm_time": 20.0, "reward_context": "build_choice_1",
	},
	{
		"id": "rescue", "name": "Get Them Out", "district": "Central Plaza",
		"target_start": 420.0, "target_end": 720.0,
		"objective": "rescue", "objective_target": 8.0,
		"objective_text": "Guide citizens to the alleys",
		"calm_time": 25.0, "reward_context": "unlock_choice_2",
	},
	{
		"id": "adaptation", "name": "It Is Learning", "district": "South Arcade",
		"target_start": 720.0, "target_end": 1020.0,
		"objective": "part_break", "objective_target": 1.0,
		"objective_text": "Break a body part. It adapts to one weapon",
		"calm_time": 30.0, "reward_context": "build_choice_2",
	},
	{
		"id": "calm_pressure", "name": "Breath, Then Teeth", "district": "Central Plaza",
		"target_start": 1020.0, "target_end": 1320.0,
		"objective": "stagger", "objective_target": 2.0,
		"objective_text": "It is hunting you now. Stagger it twice",
		"calm_time": 45.0, "reward_context": "build_choice_3",
	},
	{
		"id": "district_defense", "name": "Hold The Avenue", "district": "Harbor End",
		"target_start": 1320.0, "target_end": 1620.0,
		"objective": "defend", "objective_target": 180.0,
		"objective_text": "Hold Harbor End. Watch for thrown cars",
		"calm_time": 20.0, "reward_context": "build_choice_4",
	},
	{
		"id": "climax", "name": "Cracked Crystal", "district": "Central Plaza",
		"target_start": 1620.0, "target_end": 1920.0,
		"objective": "kill", "objective_target": 1.0,
		"objective_text": "Break the crystal guard and finish it",
		"calm_time": 0.0, "reward_context": "",
	},
]

const DISTRICTS: Array = [
	{"name": "North Gate", "z_min": -170.0, "z_max": -105.0},
	{"name": "Market Row", "z_min": -105.0, "z_max": -35.0},
	{"name": "Central Plaza", "z_min": -35.0, "z_max": 35.0},
	{"name": "South Arcade", "z_min": 35.0, "z_max": 105.0},
	{"name": "Harbor End", "z_min": 105.0, "z_max": 170.0},
]

static func act_count() -> int:
	return ACTS.size()

static func act(index: int) -> Dictionary:
	return ACTS[clampi(index, 0, ACTS.size() - 1)]

static func district_for_z(z: float) -> String:
	for district in DISTRICTS:
		if z >= float(district["z_min"]) and z < float(district["z_max"]):
			return String(district["name"])
	return "Harbor End"

static func district_bounds(district_name: String) -> Dictionary:
	for district in DISTRICTS:
		if String(district["name"]) == district_name:
			return district
	return DISTRICTS[2]

## Pressure ramp inside an act. Running long past the target end makes the
## monster meaner, running fast earns breathing room. Bounded both ways.
static func act_pressure(act_index: int, act_elapsed: float) -> float:
	var data := act(act_index)
	var budget := maxf(float(data["target_end"]) - float(data["target_start"]), 60.0)
	var ratio := act_elapsed / budget
	return clampf(0.9 + 0.35 * ratio, 0.9, 1.45)

# --- Reward choices ---------------------------------------------------------------
# Choose one of two or three between acts. Choices are the build: unlocks
# first, then handling, repair, ammo and survival tradeoffs. The UI worker
# renders pending choices from GameState and calls back with the chosen id.

const REWARDS := {
	"unlock_rocket": {"name": "Rocket Launcher", "kind": "unlock", "weapon": "rocket",
		"text": "Homing rockets. Steady pressure at any range."},
	"unlock_shotgun": {"name": "Shotgun", "kind": "unlock", "weapon": "shotgun",
		"text": "Pellet wall up close. Shell by shell reload."},
	"unlock_bow": {"name": "Star Bow", "kind": "unlock", "weapon": "bow",
		"text": "Held draw charge shot. Hunts eyes and jaws."},
	"unlock_sniper": {"name": "Sniper Rifle", "kind": "unlock", "weapon": "sniper",
		"text": "Long range weak point deletes. Slow and loud."},
	"unlock_minigun": {"name": "Minigun", "kind": "unlock", "weapon": "minigun",
		"text": "Spin up, then shred a body part. It eats ammo."},
	"unlock_grenade": {"name": "Grenade Launcher", "kind": "unlock", "weapon": "grenade",
		"text": "Arced shells bounce once, then burst. Watch the city."},
	"unlock_railgun": {"name": "Railgun", "kind": "unlock", "weapon": "railgun",
		"text": "Charge a piercing line through weak points. Scarce slugs."},
	"unlock_cryo": {"name": "Cryo Cannon", "kind": "unlock", "weapon": "cryo",
		"text": "Chill it slow, then break the brittle part."},
	"upgrade_current": {"name": "Weapon Upgrade", "kind": "upgrade",
		"text": "Upgrade the equipped weapon one tier."},
	"ammo_cache": {"name": "Ammo Cache", "kind": "ammo",
		"text": "Refill all reserve ammo and raise every cap."},
	"repair_district": {"name": "Repair Crews", "kind": "repair",
		"text": "Crews restore the most damaged district."},
	"medkit": {"name": "Field Medkit", "kind": "survival",
		"text": "Plus 25 max health and a full heal."},
	"heat_sink": {"name": "Laser Heat Sink", "kind": "build",
		"text": "Laser heats slower and vents faster."},
	"core_lens": {"name": "Core Lens", "kind": "build",
		"text": "Plus 15 percent damage to the exposed crystal."},
	"swift_boots": {"name": "Swift Boots", "kind": "build",
		"text": "Move 9 percent faster. Dash recharges sooner."},
	"citizen_guard": {"name": "Citizen Guard", "kind": "build",
		"text": "Every rescue repairs a little and scores double."},
}

## The choice set for a reward context. Unlock contexts offer the weapons
## the player does not own yet, so the first pick shapes the whole run and
## the second pick completes the set with a tradeoff attached.
static func reward_choices(context: String, unlocked_ids: Array) -> Array:
	match context:
		"unlock_choice_1":
			return ["unlock_minigun", "unlock_grenade", "unlock_rocket"]
		"unlock_choice_2":
			var choices: Array = []
			for reward_id in ["unlock_railgun", "unlock_cryo", "unlock_sniper", "unlock_bow", "unlock_shotgun", "unlock_minigun", "unlock_grenade", "unlock_rocket"]:
				var weapon_id := String(REWARDS[reward_id]["weapon"])
				if weapon_id not in unlocked_ids:
					choices.append(reward_id)
				if choices.size() >= 3:
					break
			if choices.size() < 3:
				choices.append("repair_district")
			return choices
		"build_choice_1":
			return _with_locked_unlock(
				["upgrade_current", "heat_sink", "repair_district"], unlocked_ids)
		"build_choice_2":
			return _with_locked_unlock(
				["core_lens", "medkit", "ammo_cache"], unlocked_ids)
		"build_choice_3":
			return _with_locked_unlock(
				["upgrade_current", "swift_boots", "citizen_guard"], unlocked_ids)
		"build_choice_4":
			return _with_locked_unlock(
				["repair_district", "medkit", "upgrade_current"], unlocked_ids)
	return []

static func _with_locked_unlock(choices: Array, unlocked_ids: Array) -> Array:
	for reward_id in ["unlock_cryo", "unlock_railgun", "unlock_shotgun", "unlock_bow", "unlock_sniper", "unlock_minigun", "unlock_grenade", "unlock_rocket"]:
		if String(REWARDS[reward_id]["weapon"]) not in unlocked_ids:
			var result := choices.duplicate()
			result[result.size() - 1] = reward_id
			return result
	return choices

static func reward(reward_id: String) -> Dictionary:
	return REWARDS.get(reward_id, {})

# --- Score and grade ---------------------------------------------------------------

## End of run grade. Destruction and casualties dominate, time and deaths
## polish. S is a fast clean save, D is a ruin that still counts as a win.
static func run_grade(destruction_percent: float, casualties: int,
		rescued: int, elapsed: float, deaths: int, checkpoint_restores: int) -> String:
	var score := grade_score(destruction_percent, casualties, rescued,
		elapsed, deaths, checkpoint_restores)
	if score >= 88.0:
		return "S"
	if score >= 74.0:
		return "A"
	if score >= 58.0:
		return "B"
	if score >= 40.0:
		return "C"
	return "D"

static func grade_score(destruction_percent: float, casualties: int,
		rescued: int, elapsed: float, deaths: int, checkpoint_restores: int) -> float:
	var score := 100.0
	score -= destruction_percent * 0.85
	score -= float(casualties) * 4.0
	score += minf(float(rescued) * 0.8, 12.0)
	score -= maxf(elapsed - 1620.0, 0.0) / 60.0 * 1.2
	score -= float(deaths) * 3.0
	score -= float(checkpoint_restores) * 5.0
	return clampf(score, 0.0, 100.0)

## Replay hook: finishing a run unlocks a harder director for the next one.
static func replay_difficulty(unlocked: bool, requested: int) -> int:
	return clampi(requested, 0, 2) if unlocked else 0

static func difficulty_multipliers(difficulty: int) -> Dictionary:
	match clampi(difficulty, 0, 2):
		1:
			return {"monster_hp": 1.15, "destruction": 1.12, "score": 1.25,
				"ammo": 0.9}
		2:
			return {"monster_hp": 1.32, "destruction": 1.25, "score": 1.6,
				"ammo": 0.8}
	return {"monster_hp": 1.0, "destruction": 1.0, "score": 1.0, "ammo": 1.0}
