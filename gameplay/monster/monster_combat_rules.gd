class_name MonsterCombatRules
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it directly.


const MONSTER_MAX_HP := 4200.0

const MONSTER_SPEED := 3.8

const CORE_EXPOSED_TIME := 6.0

const KNEEL_TIME := 6.0
# The city is lost once weighted destruction reaches this percent.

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


## Leg damage needed for the next stagger. Each stagger is harder than the last.

static func stagger_threshold(staggers_done: int) -> float:
	return 260.0 + 140.0 * float(maxi(staggers_done, 0))


## Returns true when accumulated leg damage crosses the stagger threshold.

static func should_stagger(leg_damage: float, staggers_done: int) -> bool:
	return leg_damage >= stagger_threshold(staggers_done)

static func monster_defeated(hp: float) -> bool:
	return hp <= 0.0


## Splash falloff: full damage at the center, 25 percent at the edge.

static func splash_damage(base_damage: float, distance: float, radius: float) -> float:
	if radius <= 0.0:
		return base_damage
	var t := clampf(distance / radius, 0.0, 1.0)
	return base_damage * lerpf(1.0, 0.25, t)


## Damage per second of one trigger pull cycle, used for balance checks.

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
