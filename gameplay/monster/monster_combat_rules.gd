class_name MonsterCombatRules
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it directly.
##
## 0.4.0 long run shape: the monster is not one health bar to melt. Each act
## has an HP floor. Damage past the floor converts to score and stagger
## progress while the monster turns armored and retreats, so a skilled player
## cannot skip the rescue, defense and build choice beats, and a casual
## player gets checkpoints and rewards instead of a wall. Weak points always
## pay full damage. Body shots are chipped by act armor so aim matters more
## than trigger time over a 25 to 35 minute run.

const MONSTER_MAX_HP := 24000.0
const MONSTER_SPEED := 3.6
const CORE_EXPOSED_TIME := 5.2
const KNEEL_TIME := 5.2

# Act HP floors as a fraction of max HP. Index matches GameStateRules acts.
# The climax act floor is zero: only there can the monster actually die.
const ACT_HP_FLOORS: Array = [0.86, 0.72, 0.57, 0.42, 0.29, 0.16, 0.0]

const ZONE_MULTIPLIERS := {
	"body": 1.0,
	"knee": 1.5,
	"core": 3.0,
	"armor": 0.4,
	"head": 1.25,
}

static func zone_multiplier(zone: String) -> float:
	return float(ZONE_MULTIPLIERS.get(zone, 1.0))

static func apply_damage(base_damage: float, zone: String, core_exposed: bool) -> float:
	if zone == "core" and not core_exposed:
		# The chest plate covers the core until the monster kneels.
		return base_damage * zone_multiplier("armor")
	return base_damage * zone_multiplier(zone)

static func act_hp_floor(act_index: int) -> float:
	var i := clampi(act_index, 0, ACT_HP_FLOORS.size() - 1)
	return MONSTER_MAX_HP * float(ACT_HP_FLOORS[i])

## Damage that actually leaves the health bar this act. The rest is overflow
## the caller converts to score so big hits at a gate never feel wasted.
static func gated_damage(hp: float, damage: float, act_index: int) -> float:
	return clampf(minf(damage, hp - act_hp_floor(act_index)), 0.0, damage)

## Act armor chips lazy body fire. Knees, eye, jaw and the exposed core are
## the intended targets for the whole run and never get chipped.
static func act_armor_multiplier(zone: String, wound: String, act_index: int,
		core_exposed: bool) -> float:
	if core_exposed and zone == "core":
		return 1.0
	if wound in ["eye", "jaw", "leg_left", "leg_right"] or zone == "knee":
		return 1.0
	if zone == "head":
		return 0.85
	if zone == "armor":
		return 1.0 # already resisted by the zone multiplier
	var chip := [0.62, 0.58, 0.54, 0.5, 0.46, 0.42, 0.4]
	return float(chip[clampi(act_index, 0, chip.size() - 1)])

## Weapon identity against specific wounds. Bow and sniper are the eye and
## jaw tools, the sword is the leg tool, explosives crack the core plate.
static func weapon_wound_multiplier(weapon_id: String, wound: String) -> float:
	match weapon_id:
		"bow", "sniper":
			return 1.35 if wound in ["eye", "jaw"] else 1.0
		"sword":
			return 1.3 if wound in ["leg_left", "leg_right"] else 1.0
		"bazooka", "rocket":
			return 1.2 if wound == "core" else 1.0
		"shotgun":
			return 1.2 if wound in ["arm_left", "arm_right"] else 1.0
		"minigun":
			return 1.15 if wound in ["arm_left", "arm_right", "leg_left", "leg_right"] else 1.0
		"grenade":
			return 1.15 if wound == "core" else 1.0
		"railgun":
			return 1.25 if wound in ["eye", "jaw", "core"] else 1.0
		"cryo":
			return 1.2 if wound in ["leg_left", "leg_right"] else 1.0
	return 1.0

## Leg damage needed for the next stagger. Each stagger is harder, capped so
## late climax staggers stay reachable with a broken leg and upgrades.
static func stagger_threshold(staggers_done: int) -> float:
	var n := maxi(staggers_done, 0)
	return minf(380.0 + 150.0 * float(n) + 18.0 * float(n * n), 1500.0)

static func should_stagger(leg_damage: float, staggers_done: int) -> bool:
	return leg_damage >= stagger_threshold(staggers_done)

## Core window shrinks as the monster learns, core cracks pry it back open.
static func core_window(staggers_done: int, core_crack_stage: int) -> float:
	var base := maxf(5.2 - 0.32 * float(maxi(staggers_done, 0)), 3.1)
	return base + 0.45 * float(clampi(core_crack_stage, 0, 2))

static func monster_defeated(hp: float) -> bool:
	return hp <= 0.0

## Splash falloff: full damage at the center, 25 percent at the edge.
static func splash_damage(base_damage: float, distance: float, radius: float) -> float:
	if radius <= 0.0:
		return base_damage
	var t := clampf(distance / radius, 0.0, 1.0)
	return base_damage * lerpf(1.0, 0.25, t)

# --- Phases -------------------------------------------------------------------
# Phase is read from HP fraction so save restore and checkpoint restore can
# never disagree with the health bar. Act gates pace the phases across the
# run: phase 2 lands in the adaptation act, phase 3 in district defense.

static func phase_for_hp(hp: float) -> int:
	var fraction := clampf(hp / MONSTER_MAX_HP, 0.0, 1.0)
	if fraction > 0.62:
		return 1
	if fraction > 0.32:
		return 2
	return 3

static func phase_speed_multiplier(phase: int) -> float:
	return [1.0, 1.0, 1.08, 1.17][clampi(phase, 0, 3)]

static func phase_attack_cooldown_multiplier(phase: int) -> float:
	return [1.0, 1.0, 0.88, 0.76][clampi(phase, 0, 3)]

static func phase_destruction_multiplier(phase: int) -> float:
	return [1.0, 0.85, 1.0, 1.18][clampi(phase, 0, 3)]

# --- Persistent body parts ------------------------------------------------------
# Damage accumulates per part for the whole run. Stage 1 is hurt, stage 2 is
# broken. Consequences are real multipliers the AI and attacks read every
# frame, so target selection is a build decision, not flavor.

const PART_STAGE_THRESHOLDS := {
	"eye": [420.0, 950.0],
	"jaw": [520.0, 1150.0],
	"arm_left": [700.0, 1500.0],
	"arm_right": [700.0, 1500.0],
	"leg_left": [800.0, 1700.0],
	"leg_right": [800.0, 1700.0],
	"core": [900.0, 2000.0],
	"head": [900.0, 2000.0],
	"body": [1600.0, 3400.0],
}

static func part_stage(part: String, damage: float) -> int:
	var thresholds: Array = PART_STAGE_THRESHOLDS.get(part, [1e9, 2e9])
	if damage >= float(thresholds[1]):
		return 2
	if damage >= float(thresholds[0]):
		return 1
	return 0

## Every consequence in one dictionary so AI, attacks and HUD read the same
## numbers. Stages come from a part to stage dictionary.
static func part_consequences(stages: Dictionary) -> Dictionary:
	var eye := int(stages.get("eye", 0))
	var jaw := int(stages.get("jaw", 0))
	var arm := int(stages.get("arm_left", 0)) + int(stages.get("arm_right", 0))
	var leg := int(stages.get("leg_left", 0)) + int(stages.get("leg_right", 0))
	var core := int(stages.get("core", 0))
	return {
		# Blinded monster turns slower and throws wide.
		"turn_multiplier": [1.0, 0.72, 0.48][eye],
		"throw_spread": [1.5, 4.5, 8.0][eye],
		# Broken jaw bites soft and snaps less often.
		"bite_damage": [17.0, 11.0, 7.0][jaw],
		"bite_cooldown_multiplier": [1.0, 1.35, 1.8][jaw],
		# Each hurt arm weakens and slows the smash and the wall slam.
		"smash_multiplier": clampf(1.0 - 0.14 * float(arm), 0.44, 1.0),
		"smash_cooldown_multiplier": 1.0 + 0.16 * float(arm),
		# Limp is persistent and stacks across both legs.
		"speed_multiplier": clampf(1.0 - 0.11 * float(leg), 0.56, 1.0),
		"stagger_threshold_multiplier": clampf(1.0 - 0.09 * float(leg), 0.64, 1.0),
		# Cracked core takes more and stays open longer, but enrages it.
		"core_damage_multiplier": 1.0 + 0.12 * float(core),
		"core_window_bonus": 0.45 * float(core),
		"enrage_speed_multiplier": 1.0 + 0.05 * float(core),
		"enrage_attack_multiplier": 1.0 - 0.07 * float(core),
	}

# --- Adaptation -----------------------------------------------------------------
# Leaning on one weapon teaches the monster. History is weapon id to recent
# damage, decayed by the caller. Resistance is temporary and announced, so
# the answer is switching, which the unlock and ammo economy already wants.

const ADAPT_MIN_DAMAGE := 1400.0
const ADAPT_SHARE := 0.55
const ADAPT_RESISTANCE := 0.62
const ADAPT_DURATION := 14.0
const ADAPT_COOLDOWN := 10.0

static func adaptation_target(history: Dictionary) -> String:
	var total := 0.0
	var best_id := ""
	var best_damage := 0.0
	for weapon_id in history.keys():
		var dealt := float(history[weapon_id])
		total += dealt
		if dealt > best_damage:
			best_damage = dealt
			best_id = String(weapon_id)
	if total < ADAPT_MIN_DAMAGE or best_damage < ADAPT_MIN_DAMAGE * ADAPT_SHARE:
		return ""
	if total > 0.0 and best_damage / total >= ADAPT_SHARE:
		return best_id
	return ""

static func adaptation_multiplier(weapon_id: String, adapted_weapon: String,
		adapt_timer: float) -> float:
	if adapt_timer > 0.0 and weapon_id != "" and weapon_id == adapted_weapon:
		return ADAPT_RESISTANCE
	return 1.0

# --- Attack timing ----------------------------------------------------------------
# Damage lands on the animation impact frame, never on the trigger frame.
# These delays are the contract between AI scheduling and destruction.

# Authored contact frames at 24 fps: Attack lunge lands on frame 16,
# Throw releases on frame 26, Climb slam ends the clip.
const IMPACT_DELAYS := {
	"smash": 0.66,
	"bite": 0.66,
	"throw_release": 1.02,
	"wall_slam": 1.55,
	"climb_slam": 1.9,
	# 0.8.0 attack set. Delays land on the strike frames of the new
	# clips: swipe strike at 0.45 to 0.70, stomp slam, bite lunge,
	# tail whip after the pivot.
	"Attack_Swipe_L": 0.72,
	"Attack_Swipe_R": 0.72,
	"Attack_Stomp": 0.72,
	"Attack_Bite": 0.62,
	"Attack_TailSweep": 0.95,
	"Roar": 0.4,
}

## Clip durations and the body segments allowed to deal damage for
## each attack. Contact stays honest per limb: a stomp cannot damage
## with the jaw, a tail sweep cannot damage with the hand.
const ATTACK_PROFILES := {
	"Attack_Swipe_L": {"duration": 1.6,
		"segments": ["hand_left", "forearm_left", "upper_arm_left"]},
	"Attack_Swipe_R": {"duration": 1.6,
		"segments": ["hand_right", "forearm_right", "upper_arm_right"]},
	"Attack_Stomp": {"duration": 1.4,
		"segments": ["foot_left", "foot_right", "shin_left",
			"shin_right"]},
	"Attack_Bite": {"duration": 1.3, "segments": ["jaw", "head"]},
	"Attack_TailSweep": {"duration": 1.8,
		"segments": ["tail", "tail_mid"]},
	"Roar": {"duration": 2.2, "segments": []},
	"Attack": {"duration": 1.2,
		"segments": ["forearm_left", "forearm_right",
			"upper_arm_left", "upper_arm_right"]},
}


static func attack_profile(clip: String) -> Dictionary:
	return ATTACK_PROFILES.get(clip, ATTACK_PROFILES["Attack"])


static func attack_duration(clip: String) -> float:
	return float(attack_profile(clip).get("duration", 1.2))


static func attack_segments(clip: String) -> Array:
	return attack_profile(clip).get("segments", [])


## Contact acceptance expansion per attack. Swipe and tail arcs
## sweep laterally through the facade plane between frames, so
## their impact frame segment can sit just past the building edge
## after truly crossing it. The expansion covers that sweep, it
## does not resurrect remote damage from down the avenue.
static func attack_contact_expansion(clip: String) -> float:
	match clip:
		"Attack_Swipe_L", "Attack_Swipe_R", "Attack_TailSweep":
			return 1.1
		"Attack_Stomp":
			return 0.85
		_:
			return 0.55
const THROW_COOLDOWN := 10.0
const CLIMB_COOLDOWN := 16.0
const STRIDE_LENGTH := 4.4

static func impact_delay(attack: String) -> float:
	return float(IMPACT_DELAYS.get(attack, 0.4))

## Walk cycle phase rate from real ground speed, so footfalls, leg swing
## and travel distance can never drift apart. A hurt leg swings quicker
## through its half of the cycle, which reads as a limp.
static func walk_phase_rate(speed: float, leg_stage_left: int,
		leg_stage_right: int, phase: float) -> float:
	var rate := PI * maxf(speed, 0.0) / STRIDE_LENGTH
	var injured := leg_stage_left if sin(phase) > 0.0 else leg_stage_right
	return rate * (1.0 + 0.22 * float(clampi(injured, 0, 2)))

## Provocation: recent damage plus closeness decides when the monster stops
## eating the city and comes for the player instead.
static func provoked(recent_damage: float, player_distance: float,
		phase: int) -> bool:
	if player_distance > 62.0:
		return false
	if phase >= 3 and player_distance < 44.0 and recent_damage > 250.0:
		return true
	return recent_damage > 650.0 and player_distance < 48.0

const WOUND_REACTIONS: Dictionary = {
	"head": "flinch", "eye": "blind_flinch", "jaw": "bite_roar",
	"arm_left": "arm_guard", "arm_right": "arm_guard",
	"knee": "limp", "leg_left": "limp", "leg_right": "limp",
	"core": "core_crack", "body": "bleed", "armor": "spark_bleed",
}


## Refines a coarse hit zone with the hit point in monster local space
## (x sideways, y height) so head hits can become eye or jaw wounds and
## body hits can become arm wounds.

static func classify_wound(zone: String, local_x: float, local_y: float) -> String:
	if zone == "head":
		if local_y > 25.2 and absf(local_x) > 0.55:
			return "eye"
		if local_y < 23.9:
			return "jaw"
		return "head"
	if zone == "body" and absf(local_x) > 4.4 and local_y > 10.0:
		return "arm_left" if local_x < 0.0 else "arm_right"
	if zone == "knee":
		return "leg_left" if local_x < 0.0 else "leg_right"
	return zone

static func wound_reaction(wound: String) -> String:
	return String(WOUND_REACTIONS.get(wound, "bleed"))


# --- Roar ---------------------------------------------------------------------

const ROAR_PROFILE: Dictionary = {
	"rings": 3, "ring_speed": 26.0, "panic_radius": 78.0,
	"alarm_radius": 64.0, "shake": 0.55, "dust_bursts": 5,
	"audio": ["fundamental_growl", "harmonic_snarl", "breath_noise",
		"sub_rumble", "street_echo"],
}


# --- Lighting and quality -------------------------------------------------------
# One sun, sky ambient, ACES tonemap at natural exposure. Saturation stays
# near 1 so asphalt stays black and glass stays blue, never neon or washed.
