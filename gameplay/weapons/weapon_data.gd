class_name WeaponData
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it directly.


const WEAPONS: Array = [
	{
		"id": "bazooka", "magazine": 6, "reload_time": 1.4, "name": "Bazooka", "damage": 95.0, "fire_rate": 0.85,
		"projectile_speed": 42.0, "pellets": 1, "spread_deg": 0.4,
		"splash_radius": 7.0, "range": 220.0, "auto": false, "zoom_fov": 58.0,
		"color": Color(1.0, 0.55, 0.2),
	},
	{
		"id": "laser", "magazine": 60, "reload_time": 1.4, "name": "Laser Blaster", "damage": 16.0, "fire_rate": 0.09,
		"projectile_speed": 0.0, "pellets": 1, "spread_deg": 0.15,
		"splash_radius": 0.0, "range": 180.0, "auto": true, "zoom_fov": 55.0,
		"color": Color(0.3, 0.95, 1.0),
	},
	{
		"id": "rocket", "magazine": 8, "reload_time": 1.4, "name": "Rocket Launcher", "damage": 70.0, "fire_rate": 0.55,
		"projectile_speed": 34.0, "pellets": 1, "spread_deg": 0.8,
		"splash_radius": 5.5, "range": 220.0, "auto": false, "zoom_fov": 58.0,
		"color": Color(1.0, 0.35, 0.3),
	},
	{
		"id": "sniper", "magazine": 5, "reload_time": 1.4, "name": "Sniper Rifle", "damage": 150.0, "fire_rate": 1.25,
		"projectile_speed": 0.0, "pellets": 1, "spread_deg": 0.0,
		"splash_radius": 0.0, "range": 320.0, "auto": false, "zoom_fov": 26.0,
		"color": Color(0.85, 0.9, 1.0),
	},
	{
		"id": "shotgun", "magazine": 6, "reload_time": 1.4, "name": "Shotgun", "damage": 13.0, "fire_rate": 0.8,
		"projectile_speed": 0.0, "pellets": 8, "spread_deg": 4.5,
		"splash_radius": 0.0, "range": 70.0, "auto": false, "zoom_fov": 62.0,
		"color": Color(1.0, 0.8, 0.35),
	},
	{
		"id": "bow", "magazine": 12, "reload_time": 1.4, "name": "Star Bow", "damage": 55.0, "fire_rate": 0.45,
		"projectile_speed": 75.0, "pellets": 1, "spread_deg": 0.2,
		"splash_radius": 0.0, "range": 200.0, "auto": false, "zoom_fov": 50.0,
		"color": Color(0.6, 1.0, 0.55),
	},
	{
		"id": "sword", "magazine": 0, "reload_time": 0.0, "name": "Iron Sword", "damage": 80.0, "fire_rate": 0.42,
		"projectile_speed": 0.0, "pellets": 1, "spread_deg": 0.0,
		"splash_radius": 3.2, "range": 6.5, "auto": false, "zoom_fov": 68.0,
		"color": Color(0.9, 0.95, 1.0),
	},
]

const SHORTCUT_WEAPON_COUNT := 4

# Zone multipliers. Knees build stagger, the exposed core is the payoff,
# armored plates shrug off most damage.

static func weapon_count() -> int:
	return WeaponData.WEAPONS.size()

static func weapon(index: int) -> Dictionary:
	return WEAPONS[clampi(index, 0, WeaponData.WEAPONS.size() - 1)]

static func weapon_dps(index: int) -> float:
	var w := weapon(index)
	var per_shot := float(w["damage"]) * float(int(w["pellets"]))
	return per_shot / maxf(float(w["fire_rate"]), 0.01)


# --- Destruction registry math -------------------------------------------
# Entries are dictionaries with "kind", "weight" and "damage" (0 to 1).
# The percent is the weighted share of the whole registered city that is
# damaged, so one tower counts far more than one tree.

static func shortcut_weapon_index(key_number: int) -> int:
	if key_number < 1 or key_number > SHORTCUT_WEAPON_COUNT:
		return -1
	return key_number - 1


## Wheel sector for an offset from the wheel center. Sector zero is up and
## sectors run clockwise. Returns -1 inside the dead zone.

const WEAPON_FX: Dictionary = {
	"bazooka": {"visual": ["muzzle_flash", "backblast", "smoke_trail",
		"motor_flame", "spin", "fireball", "shockwave", "debris", "sparks",
		"dust", "scorch", "shake", "hitstop"],
		"audio": ["launch_thump", "backblast_whoosh", "motor_hiss",
			"sub_boom", "crackle", "debris_fall"]},
	"rocket": {"visual": ["muzzle_flash", "backblast", "smoke_trail",
		"motor_flame", "spin", "fireball", "shockwave", "debris", "sparks",
		"dust", "scorch", "shake"],
		"audio": ["launch_whoosh", "motor_hiss", "sub_boom", "crackle",
			"debris_fall"]},
	"laser": {"visual": ["core_beam", "glow_beam", "muzzle_glow",
		"melt_sparks", "impact_glow", "smoke_wisp"],
		"audio": ["zap", "harmonic_whine", "impact_sizzle"]},
	"sniper": {"visual": ["tracer", "muzzle_flash", "smoke_puff",
		"shell_eject", "impact_dust", "shake"],
		"audio": ["crack", "body_thump", "echo", "bolt_click"]},
	"shotgun": {"visual": ["pellet_tracers", "muzzle_flash", "smoke_cloud",
		"shell_eject", "impact_sparks", "shake"],
		"audio": ["blast", "pellet_spread", "pump_click", "echo"]},
	"bow": {"visual": ["arrow", "trail", "impact_sparks", "dust"],
		"audio": ["string_release", "arrow_whoosh", "thock"]},
	"sword": {"visual": ["arc_trail", "impact_sparks", "dust"],
		"audio": ["whoosh", "ring", "flesh_cut"]},
}

static func weapon_fx(weapon_id: String) -> Dictionary:
	return WEAPON_FX.get(weapon_id, {"visual": [], "audio": []})


# --- Monster wounds -------------------------------------------------------------
