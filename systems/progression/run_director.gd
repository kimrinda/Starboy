class_name RunDirector
extends RefCounted
## The 30 minute run structure as pure data and math, so HUD, audio, save
## and tests all read the same timeline. A run is a sequence of named
## phases with one clear objective each, a build reward every five
## minutes, a calm breather before the climax, and a score grade at the
## end. The reason to keep playing is always visible: finish this phase,
## pick the next upgrade, protect the next district, beat the grade.

const RUN_LENGTH_SECONDS := 1800.0

## start, id, title, objective, music state, ambience intensity 0..1
const PHASES: Array = [
	[0.0, "arrival", "THE MONSTER IS HERE",
		"Shoot its glowing knees to make it kneel", "combat", 0.45],
	[120.0, "first_kneel", "FIRST OPENING",
		"Blast the exposed core while it kneels", "combat", 0.55],
	[300.0, "district_one", "DISTRICT 1 UNDER ATTACK",
		"Hold destruction down and get people to safety", "combat", 0.65],
	[600.0, "escalation", "IT IS GETTING ANGRY",
		"Keep staggering it before it reaches the plaza", "enrage", 0.75],
	[900.0, "breather", "A BRIEF CALM",
		"Rescue who you can. Reload. Breathe.", "calm", 0.3],
	[1080.0, "district_two", "DISTRICT 2 ON THE LINE",
		"Protect the towers and the rescue routes", "combat", 0.8],
	[1200.0, "climax", "FINAL STAND",
		"Every core window counts now", "climax", 0.95],
	[1500.0, "last_core", "BRING IT DOWN",
		"Finish it before the city reaches the limit", "climax", 1.0],
]

const REWARD_TIMES: Array = [300.0, 600.0, 900.0, 1200.0, 1500.0]

## start, end, prompt. Paced so a new player learns one thing at a time
## while already playing, never in a wall of text before the fun.
const TUTORIAL_PROMPTS: Array = [
	[2.0, 16.0, "WASD or left stick: move. Mouse or drag: camera."],
	[18.0, 34.0, "Hold right mouse or AIM, then fire at the glowing knees."],
	[40.0, 58.0, "Knee hits build stagger. When it kneels, shoot the core."],
	[70.0, 88.0, "Keys 1 to 4 swap weapons. Hold Tab or WEAPON for the wheel."],
	[100.0, 118.0, "R reloads. Shift dashes. Your splash damage hurts the city too."],
	[140.0, 160.0, "People run for alleys and avenue ends. Keep the monster busy."],
	[200.0, 220.0, "Watch city destruction. At the limit, the city is lost."],
]

## id, name, description, modifier key, multiplier per pick, max picks
const UPGRADES: Array = [
	["heavy_rounds", "Heavy Rounds", "+12% weapon damage",
		"damage", 1.12, 5],
	["core_hunter", "Core Hunter", "+25% damage to the exposed core",
		"core_damage", 1.25, 4],
	["swift_boots", "Swift Boots", "+8% move speed",
		"move_speed", 1.08, 4],
	["rapid_reload", "Rapid Reload", "Reload 18% faster",
		"reload_time", 0.82, 4],
	["coolant", "Weapon Coolant", "Fire 10% faster",
		"fire_rate", 0.90, 4],
	["jacket", "Reinforced Jacket", "+25 max health, heal 25 now",
		"max_hp", 1.25, 3],
	["rescue_radio", "Rescue Radio", "People reach safety 20% faster, +50% rescue score",
		"rescue", 1.20, 3],
	["lucky_star", "Lucky Star", "+6% critical chance for double damage",
		"crit_chance", 1.0, 4],
	["city_guard", "City Guard", "Your splash hurts the city 30% less",
		"collateral", 0.70, 3],
]


static func phase_index_for_elapsed(elapsed: float) -> int:
	var index := 0
	for i in PHASES.size():
		if elapsed >= float(PHASES[i][0]):
			index = i
	return index


static func phase_for_elapsed(elapsed: float) -> Dictionary:
	var row: Array = PHASES[phase_index_for_elapsed(elapsed)]
	return {"start": float(row[0]), "id": String(row[1]),
		"title": String(row[2]), "objective": String(row[3]),
		"music": String(row[4]), "intensity": float(row[5]),
		"index": phase_index_for_elapsed(elapsed)}


static func next_reward_time(elapsed: float) -> float:
	for reward_time in REWARD_TIMES:
		if elapsed < float(reward_time):
			return float(reward_time)
	return -1.0


static func tutorial_prompt(elapsed: float) -> String:
	for row in TUTORIAL_PROMPTS:
		if elapsed >= float(row[0]) and elapsed <= float(row[1]):
			return String(row[2])
	return ""


static func upgrade_by_id(upgrade_id: String) -> Dictionary:
	for row in UPGRADES:
		if String(row[0]) == upgrade_id:
			return {"id": String(row[0]), "name": String(row[1]),
				"description": String(row[2]),
				"modifier": String(row[3]),
				"multiplier": float(row[4]), "max_picks": int(row[5])}
	return {}


## Deterministic three choices for a reward slot, skipping maxed upgrades.
## Deterministic so a checkpoint reload offers the same choice instead of
## letting players reroll by quitting.
static func reward_choices(slot: int, build: Dictionary) -> Array:
	var available: Array = []
	for row in UPGRADES:
		var upgrade := upgrade_by_id(String(row[0]))
		if int(build.get(upgrade["id"], 0)) < int(upgrade["max_picks"]):
			available.append(upgrade)
	var choices: Array = []
	if available.is_empty():
		return choices
	var start := absi(slot * 3 + 1) % available.size()
	for offset in mini(3, available.size()):
		choices.append(available[(start + offset * 3) % available.size()])
	# The stride can repeat when few upgrades remain; top up in order.
	for upgrade in available:
		if choices.size() >= 3:
			break
		if not choices.has(upgrade):
			choices.append(upgrade)
	return choices


## Aggregated build modifiers for gameplay integration. Multipliers start
## at 1.0; crit_chance is an absolute chance.
static func build_modifiers(build: Dictionary) -> Dictionary:
	var modifiers := {"damage": 1.0, "core_damage": 1.0, "move_speed": 1.0,
		"reload_time": 1.0, "fire_rate": 1.0, "max_hp": 1.0,
		"rescue": 1.0, "crit_chance": 0.0, "collateral": 1.0,
		"score": 1.0}
	for upgrade_id in build.keys():
		var upgrade := upgrade_by_id(String(upgrade_id))
		if upgrade.is_empty():
			continue
		var picks := clampi(int(build[upgrade_id]), 0,
			int(upgrade["max_picks"]))
		var key := String(upgrade["modifier"])
		if key == "crit_chance":
			modifiers[key] = float(modifiers[key]) + 0.06 * float(picks)
		else:
			modifiers[key] = float(modifiers[key]) \
				* pow(float(upgrade["multiplier"]), float(picks))
		if upgrade_id == "rescue_radio":
			modifiers["score"] = float(modifiers["score"]) \
				* pow(1.5, float(picks))
	return modifiers


static func build_summary(build: Dictionary) -> String:
	if build.is_empty():
		return "No upgrades yet"
	var parts: Array = []
	for upgrade_id in build.keys():
		var upgrade := upgrade_by_id(String(upgrade_id))
		if not upgrade.is_empty() and int(build[upgrade_id]) > 0:
			parts.append("%s x%d" % [String(upgrade["name"]),
				int(build[upgrade_id])])
	return ", ".join(parts) if not parts.is_empty() else "No upgrades yet"


## Score rewards saving the city and people, not just shooting. A fast
## win with a ruined city grades below a slower win with streets intact.
static func score_run(stats: Dictionary) -> Dictionary:
	var destruction := clampf(float(stats.get("destruction_percent", 0.0)),
		0.0, 100.0)
	var rescued := maxi(int(stats.get("npc_rescued", 0)), 0)
	var escaped := maxi(int(stats.get("npc_escaped", 0)), 0)
	var casualties := maxi(int(stats.get("npc_casualties", 0)), 0)
	var staggers := maxi(int(stats.get("staggers_done", 0)), 0)
	var elapsed := maxf(float(stats.get("timer", 0.0)), 0.0)
	var won := bool(stats.get("won", false))
	var monster_hp_fraction := clampf(
		float(stats.get("monster_hp_fraction", 1.0)), 0.0, 1.0)
	var build: Dictionary = stats.get("build", {})
	var modifiers := build_modifiers(build)
	var city_points := int(round((100.0 - destruction) * 40.0))
	var people_points := int(round(float(rescued * 150 + escaped * 100
		- casualties * 200) * float(modifiers["score"])))
	var stagger_points := staggers * 250
	var damage_points := int(round((1.0 - monster_hp_fraction) * 3000.0))
	var time_points := int(round(maxf(RUN_LENGTH_SECONDS - elapsed, 0.0)
		* 1.5)) if won else int(round(elapsed * 0.5))
	var victory_points := 5000 if won else 0
	var total := maxi(city_points + people_points + stagger_points
		+ damage_points + time_points + victory_points, 0)
	return {"total": total, "grade": grade_for_score(total, won),
		"city_points": city_points, "people_points": people_points,
		"stagger_points": stagger_points, "damage_points": damage_points,
		"time_points": time_points, "victory_points": victory_points}


static func grade_for_score(total: int, won: bool) -> String:
	if won and total >= 14000:
		return "S"
	if total >= 11000:
		return "A"
	if total >= 8000:
		return "B"
	if total >= 5000:
		return "C"
	return "D"


static func checkpoint_label(elapsed: float, score: int) -> String:
	var phase := phase_for_elapsed(elapsed)
	return "Checkpoint: %s, %d:%02d, score %d" % [
		String(phase["title"]).to_lower().capitalize(),
		int(elapsed) / 60, int(elapsed) % 60, score]
