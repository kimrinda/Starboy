class_name GameRules
extends RefCounted
## Pure gameplay data and math for Starboy.
## Kept free of scene nodes so tests/test_gameplay.gd can validate it headless.

const WEAPONS: Array = [
	{
		"id": "bazooka", "name": "Bazooka", "damage": 95.0, "fire_rate": 0.85,
		"projectile_speed": 42.0, "pellets": 1, "spread_deg": 0.4,
		"splash_radius": 7.0, "range": 220.0, "auto": false, "zoom_fov": 58.0,
		"color": Color(1.0, 0.55, 0.2),
	},
	{
		"id": "laser", "name": "Laser Blaster", "damage": 16.0, "fire_rate": 0.09,
		"projectile_speed": 0.0, "pellets": 1, "spread_deg": 0.15,
		"splash_radius": 0.0, "range": 180.0, "auto": true, "zoom_fov": 55.0,
		"color": Color(0.3, 0.95, 1.0),
	},
	{
		"id": "rocket", "name": "Rocket Launcher", "damage": 70.0, "fire_rate": 0.55,
		"projectile_speed": 34.0, "pellets": 1, "spread_deg": 0.8,
		"splash_radius": 5.5, "range": 220.0, "auto": false, "zoom_fov": 58.0,
		"color": Color(1.0, 0.35, 0.3),
	},
	{
		"id": "sniper", "name": "Sniper Rifle", "damage": 150.0, "fire_rate": 1.25,
		"projectile_speed": 0.0, "pellets": 1, "spread_deg": 0.0,
		"splash_radius": 0.0, "range": 320.0, "auto": false, "zoom_fov": 26.0,
		"color": Color(0.85, 0.9, 1.0),
	},
	{
		"id": "shotgun", "name": "Shotgun", "damage": 13.0, "fire_rate": 0.8,
		"projectile_speed": 0.0, "pellets": 8, "spread_deg": 4.5,
		"splash_radius": 0.0, "range": 70.0, "auto": false, "zoom_fov": 62.0,
		"color": Color(1.0, 0.8, 0.35),
	},
	{
		"id": "bow", "name": "Star Bow", "damage": 55.0, "fire_rate": 0.45,
		"projectile_speed": 75.0, "pellets": 1, "spread_deg": 0.2,
		"splash_radius": 0.0, "range": 200.0, "auto": false, "zoom_fov": 50.0,
		"color": Color(0.6, 1.0, 0.55),
	},
	{
		"id": "sword", "name": "Iron Sword", "damage": 80.0, "fire_rate": 0.42,
		"projectile_speed": 0.0, "pellets": 1, "spread_deg": 0.0,
		"splash_radius": 3.2, "range": 6.5, "auto": false, "zoom_fov": 68.0,
		"color": Color(0.9, 0.95, 1.0),
	},
]

const MONSTER_MAX_HP := 4200.0
const MONSTER_SPEED := 3.1
const CITY_MAX_INTEGRITY := 100.0
const CITY_STOMP_DAMAGE := 4.0
const CITY_SMASH_DAMAGE := 7.0
const CORE_EXPOSED_TIME := 6.0
const KNEEL_TIME := 6.0

# Zone multipliers. Knees build stagger, the exposed core is the payoff,
# armored plates shrug off most damage.
const ZONE_MULTIPLIERS := {
	"body": 1.0,
	"knee": 1.5,
	"core": 3.0,
	"armor": 0.4,
	"head": 1.25,
}


static func weapon_count() -> int:
	return WEAPONS.size()


static func weapon(index: int) -> Dictionary:
	return WEAPONS[clampi(index, 0, WEAPONS.size() - 1)]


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


static func city_integrity_after(current: float, damage: float) -> float:
	return clampf(current - maxf(damage, 0.0), 0.0, CITY_MAX_INTEGRITY)


static func city_destroyed(integrity: float) -> bool:
	return integrity <= 0.0


static func monster_defeated(hp: float) -> bool:
	return hp <= 0.0


## Splash falloff: full damage at the center, 25 percent at the edge.
static func splash_damage(base_damage: float, distance: float, radius: float) -> float:
	if radius <= 0.0:
		return base_damage
	var t := clampf(distance / radius, 0.0, 1.0)
	return base_damage * lerpf(1.0, 0.25, t)


## Damage per second of one trigger pull cycle, used for balance checks.
static func weapon_dps(index: int) -> float:
	var w := weapon(index)
	var per_shot := float(w["damage"]) * float(int(w["pellets"]))
	return per_shot / maxf(float(w["fire_rate"]), 0.01)
