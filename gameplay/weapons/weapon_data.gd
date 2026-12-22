class_name WeaponData
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it directly.
##
## 0.4.0 roles, tuned for a 25 to 35 minute run:
## bazooka  starter stagger burst, dumbfire arc, scarce shells, big splash.
## laser    starter precision poker, hitscan, heat and overheat cap sustain.
## rocket   unlock choice, mild homing, faster cycle, smaller splash.
## sniper   unlock choice, long range weak point deletes, slow bolt and reload.
## shotgun  unlock choice, close range pellet wall, shell by shell reload.
## bow      unlock choice, held draw charge shot, quiet, strong eye and jaw hits.
## sword    starter melee, no ammo, huge leg stagger, real personal risk.
## Reserve ammo is finite for every gun. Staggers, rescues, calm phase
## caches and reward choices are the refill economy. The sword and a
## feathered laser are the always available floor so a dry run never softlocks.

const WEAPONS: Array = [
	{
		"id": "bazooka", "magazine": 4, "reload_time": 2.6, "name": "Bazooka", "short_name": "BAZOOKA", "damage": 105.0, "fire_rate": 1.05,
		"projectile_speed": 40.0, "pellets": 1, "spread_deg": 0.4,
		"splash_radius": 7.5, "range": 220.0, "auto": false, "zoom_fov": 58.0,
		"color": Color(1.0, 0.55, 0.2), "reserve_start": 10, "reserve_max": 26,
		"pickup_ammo": 4, "charge_time": 0.0, "role": "stagger burst",
	},
	{
		"id": "laser", "magazine": 40, "reload_time": 1.1, "name": "Laser Blaster", "short_name": "LASER", "damage": 11.0, "fire_rate": 0.09,
		"projectile_speed": 0.0, "pellets": 1, "spread_deg": 0.15,
		"splash_radius": 0.0, "range": 180.0, "auto": true, "zoom_fov": 55.0,
		"color": Color(0.3, 0.95, 1.0), "reserve_start": 160, "reserve_max": 320,
		"pickup_ammo": 60, "charge_time": 0.0, "role": "precision heat",
	},
	{
		"id": "rocket", "magazine": 6, "reload_time": 2.0, "name": "Rocket Launcher", "short_name": "ROCKET", "damage": 78.0, "fire_rate": 0.62,
		"projectile_speed": 36.0, "pellets": 1, "spread_deg": 0.8,
		"splash_radius": 5.5, "range": 220.0, "auto": false, "zoom_fov": 58.0,
		"color": Color(1.0, 0.35, 0.3), "reserve_start": 18, "reserve_max": 42,
		"pickup_ammo": 8, "charge_time": 0.0, "role": "homing pressure",
	},
	{
		"id": "sniper", "magazine": 5, "reload_time": 2.3, "name": "Sniper Rifle", "short_name": "SNIPER", "damage": 165.0, "fire_rate": 1.35,
		"projectile_speed": 0.0, "pellets": 1, "spread_deg": 0.0,
		"splash_radius": 0.0, "range": 340.0, "auto": false, "zoom_fov": 26.0,
		"color": Color(0.85, 0.9, 1.0), "reserve_start": 15, "reserve_max": 36,
		"pickup_ammo": 6, "charge_time": 0.85, "role": "weak point delete",
	},
	{
		"id": "shotgun", "magazine": 5, "reload_time": 0.45, "name": "Shotgun", "short_name": "SHOTGUN", "damage": 11.0, "fire_rate": 0.95,
		"projectile_speed": 0.0, "pellets": 8, "spread_deg": 4.5,
		"splash_radius": 0.0, "range": 60.0, "auto": false, "zoom_fov": 62.0,
		"color": Color(1.0, 0.8, 0.35), "reserve_start": 25, "reserve_max": 60,
		"pickup_ammo": 10, "charge_time": 0.0, "role": "close pellet wall",
	},
	{
		"id": "bow", "magazine": 1, "reload_time": 0.45, "name": "Star Bow", "short_name": "BOW", "damage": 58.0, "fire_rate": 0.5,
		"projectile_speed": 58.0, "pellets": 1, "spread_deg": 0.2,
		"splash_radius": 0.0, "range": 220.0, "auto": false, "zoom_fov": 50.0,
		"color": Color(0.6, 1.0, 0.55), "reserve_start": 30, "reserve_max": 72,
		"pickup_ammo": 12, "charge_time": 1.1, "role": "charged weak point",
	},
	{
		"id": "sword", "magazine": 0, "reload_time": 0.0, "name": "Iron Sword", "short_name": "SWORD", "damage": 72.0, "fire_rate": 0.42,
		"projectile_speed": 0.0, "pellets": 1, "spread_deg": 0.0,
		"splash_radius": 3.2, "range": 7.0, "auto": false, "zoom_fov": 68.0,
		"color": Color(0.9, 0.95, 1.0), "reserve_start": 0, "reserve_max": 0,
		"pickup_ammo": 0, "charge_time": 0.8, "role": "melee stagger",
	},
	{
		"id": "minigun", "magazine": 120, "reload_time": 2.8, "name": "Minigun", "short_name": "MINIGUN", "damage": 6.0, "fire_rate": 0.055,
		"projectile_speed": 0.0, "pellets": 1, "spread_deg": 2.2,
		"splash_radius": 0.0, "range": 150.0, "auto": true, "zoom_fov": 60.0,
		"color": Color(1.0, 0.72, 0.25), "reserve_start": 240, "reserve_max": 600,
		"pickup_ammo": 120, "charge_time": 0.0, "role": "spin up shredder",
	},
	{
		"id": "grenade", "magazine": 6, "reload_time": 2.4, "name": "Grenade Launcher", "short_name": "GRENADE", "damage": 88.0, "fire_rate": 0.72,
		"projectile_speed": 30.0, "pellets": 1, "spread_deg": 0.8,
		"splash_radius": 6.5, "range": 190.0, "auto": false, "zoom_fov": 58.0,
		"color": Color(0.55, 0.95, 0.35), "reserve_start": 18, "reserve_max": 42,
		"pickup_ammo": 8, "charge_time": 0.0, "role": "bouncing area denial",
	},
	{
		"id": "railgun", "magazine": 4, "reload_time": 2.8, "name": "Railgun", "short_name": "RAILGUN", "damage": 240.0, "fire_rate": 1.55,
		"projectile_speed": 0.0, "pellets": 1, "spread_deg": 0.0,
		"splash_radius": 0.0, "range": 360.0, "auto": false, "zoom_fov": 34.0,
		"color": Color(0.65, 0.45, 1.0), "reserve_start": 12, "reserve_max": 28,
		"pickup_ammo": 5, "charge_time": 1.0, "role": "charged piercing line",
	},
	{
		"id": "cryo", "magazine": 30, "reload_time": 1.7, "name": "Cryo Cannon", "short_name": "CRYO", "damage": 14.0, "fire_rate": 0.16,
		"projectile_speed": 0.0, "pellets": 1, "spread_deg": 1.1,
		"splash_radius": 0.0, "range": 95.0, "auto": true, "zoom_fov": 58.0,
		"color": Color(0.55, 0.9, 1.0), "reserve_start": 90, "reserve_max": 210,
		"pickup_ammo": 45, "charge_time": 0.0, "role": "chill and brittle setup",
	},
]

## Precision weapons converge exactly on the crosshair while aiming.
## Hip fire keeps the listed spread. The shotgun pellet cone and the
## homing rocket wobble are the weapon identity, so they keep spread
## even while aiming.
const PRECISION_AIM_IDS: Array = ["sniper", "laser", "bow", "bazooka", "railgun"]

static func effective_spread_deg(weapon: Dictionary, aiming: bool) -> float:
	if aiming and String(weapon.get("id", "")) in PRECISION_AIM_IDS:
		return 0.0
	return float(weapon.get("spread_deg", 0.0))

const SHORTCUT_WEAPON_COUNT := 4
const STARTER_WEAPON_IDS: Array = ["bazooka", "laser", "sword"]
const MAX_UPGRADE_TIER := 3

# Laser heat. Burst is strong, sustain is not: holding the trigger from cold
# overheats after roughly 17 shots, and feathering at the cooling rate caps
# sustained output near 55 damage per second before zone multipliers.
const LASER_HEAT_PER_SHOT := 6.0
const LASER_COOL_PER_SECOND := 30.0
const LASER_COOL_DELAY := 0.35
const LASER_OVERHEAT_VENT_TIME := 1.45
const LASER_OVERHEAT_CLEAR_HEAT := 28.0
const LASER_HOT_DAMAGE_BONUS := 0.25
const LASER_HOT_THRESHOLD := 70.0

static func weapon_count() -> int:
	return WEAPONS.size()

static func weapon(index: int) -> Dictionary:
	return WEAPONS[clampi(index, 0, WEAPONS.size() - 1)]

static func weapon_index_for_id(weapon_id: String) -> int:
	for i in WEAPONS.size():
		if String(WEAPONS[i]["id"]) == weapon_id:
			return i
	return -1

static func is_starter(weapon_id: String) -> bool:
	return weapon_id in STARTER_WEAPON_IDS

## Burst damage per second ignoring reload, heat and charge.
static func weapon_dps(index: int) -> float:
	var w := weapon(index)
	var per_shot := float(w["damage"]) * float(int(w["pellets"]))
	return per_shot / maxf(float(w["fire_rate"]), 0.01)

## Honest sustained damage per second: magazine cycle plus reload, and for
## the laser the heat budget instead of the magazine. Charge weapons use a
## half charge shot, which is what a pressured player actually lands.
static func sustained_dps(index: int) -> float:
	var w := weapon(index)
	var weapon_id := String(w["id"])
	if weapon_id == "laser":
		var shots_per_second := LASER_COOL_PER_SECOND / LASER_HEAT_PER_SHOT
		return float(w["damage"]) * shots_per_second
	var charge := 0.5 if float(w.get("charge_time", 0.0)) > 0.0 else 0.0
	var per_shot := float(w["damage"]) * float(int(w["pellets"])) \
		* charge_multiplier(weapon_id, charge)
	var magazine := maxi(int(w["magazine"]), 1)
	var cycle := float(w["fire_rate"]) + float(w.get("charge_time", 0.0)) * charge
	if weapon_id == "shotgun":
		# Shell by shell: a full tube costs one reload tick per shell.
		return per_shot * float(magazine) \
			/ (cycle * float(magazine) + float(w["reload_time"]) * float(magazine))
	if int(w["magazine"]) <= 0:
		return per_shot / maxf(cycle, 0.01)
	var total_time := cycle * float(magazine - 1) + float(w["reload_time"]) + cycle
	return per_shot * float(magazine) / maxf(total_time, 0.01)

static func shortcut_weapon_index(key_number: int) -> int:
	if key_number < 1 or key_number > SHORTCUT_WEAPON_COUNT:
		return -1
	return key_number - 1

## Held trigger charge. Tap is a real shot, full hold is the payoff, and the
## curve rewards committing without making tap fire useless.
static func charge_multiplier(weapon_id: String, charge_fraction: float) -> float:
	var t := clampf(charge_fraction, 0.0, 1.0)
	match weapon_id:
		"bow":
			return lerpf(0.85, 2.45, t * t * 0.55 + t * 0.45)
		"sniper":
			return lerpf(1.0, 1.55, t)
		"sword":
			return lerpf(1.0, 2.05, t * t)
		"railgun":
			return lerpf(0.55, 1.35, t * t * 0.65 + t * 0.35)
	return 1.0

static func charge_speed_multiplier(weapon_id: String, charge_fraction: float) -> float:
	if weapon_id == "bow":
		return lerpf(0.9, 1.65, clampf(charge_fraction, 0.0, 1.0))
	return 1.0

static func is_charge_weapon(weapon_id: String) -> bool:
	var index := weapon_index_for_id(weapon_id)
	return index >= 0 and float(WEAPONS[index].get("charge_time", 0.0)) > 0.0

## Heat after one laser shot, clamped to the 0 to 100 gauge.
static func heat_after_shot(heat: float, heat_scale: float = 1.0) -> float:
	return clampf(heat + LASER_HEAT_PER_SHOT * heat_scale, 0.0, 100.0)

## Heat after cooling for delta seconds. Overheated vents at double rate
## until the gauge falls to the clear point.
static func cooled_heat(heat: float, delta: float, overheated: bool,
		cool_scale: float = 1.0) -> float:
	var rate := LASER_COOL_PER_SECOND * cool_scale
	if overheated:
		rate *= 2.0
	return clampf(heat - rate * maxf(delta, 0.0), 0.0, 100.0)

static func laser_damage_multiplier(heat: float) -> float:
	return 1.0 + LASER_HOT_DAMAGE_BONUS if heat >= LASER_HOT_THRESHOLD else 1.0

## Rounds a reload actually moves from reserve into the magazine.
static func reload_amount(magazine: int, current: int, reserve: int) -> int:
	if magazine <= 0:
		return 0
	return clampi(mini(magazine - current, reserve), 0, magazine)

## Death tax on one reserve pool: a quarter, rounded up, never below zero.
static func reserve_after_death(reserve: int) -> int:
	return maxi(reserve - int(ceil(float(reserve) * 0.25)), 0)

## Modest upgrade tiers earned from staggers, core damage and part breaks.
## Tier 1 damage, tier 2 handling, tier 3 damage again. Never a new weapon.
static func upgrade_damage_multiplier(tier: int) -> float:
	return 1.0 + 0.08 * float(clampi(tier, 0, MAX_UPGRADE_TIER))

static func upgrade_reload_multiplier(tier: int) -> float:
	return 0.88 if tier >= 2 else 1.0

static func upgrade_heat_multiplier(tier: int) -> float:
	return 0.82 if tier >= 2 else 1.0

## Shotgun pellets fall off hard past point blank so the sword keeps a job.
static func pellet_falloff(distance: float) -> float:
	if distance <= 16.0:
		return 1.0
	if distance >= 48.0:
		return 0.25
	return lerpf(1.0, 0.25, (distance - 16.0) / 32.0)

## Four layer visual signature per weapon: muzzle, travel, impact,
## residual. PlayerCombat, ProjectileSystem and EffectManager split
## the work, this table is the contract tests pin.
const WEAPON_FX: Dictionary = {
	"bazooka": {"visual": ["muzzle_flash", "backblast", "smoke_trail",
		"smoke_ribbon", "motor_flame", "exhaust_flare", "spin", "fireball",
		"shockwave", "debris", "sparks", "dust", "scorch", "shake",
		"hitstop", "holder_recoil", "camera_kick", "hit_marker"],
		"audio": ["mechanical", "crack", "sub_body", "canyon_tail",
			"launch_thump", "backblast_whoosh", "motor_hiss"]},
	"rocket": {"visual": ["muzzle_flash", "backblast", "smoke_trail",
		"smoke_ribbon", "motor_flame", "exhaust_flare", "spiral_trail",
		"spin", "fireball", "shockwave", "debris", "sparks", "dust",
		"scorch", "shake", "holder_recoil", "camera_kick", "hit_marker"],
		"audio": ["mechanical", "crack", "sub_body", "canyon_tail",
			"launch_whoosh", "motor_hiss"]},
	"laser": {"visual": ["core_beam", "glow_beam", "helical_sparks",
		"muzzle_glow", "charge_ring", "melt_sparks", "impact_glow",
		"smoke_wisp", "holder_recoil", "camera_buzz", "hit_marker"],
		"audio": ["mechanical", "crack", "zap_body", "canyon_tail",
			"harmonic_whine", "impact_sizzle", "overheat_hiss"]},
	"sniper": {"visual": ["tracer", "muzzle_flash", "smoke_puff",
		"shell_eject", "shell_clink", "impact_dust", "scorch", "shake",
		"hitstop", "holder_recoil", "camera_kick", "hit_marker"],
		"audio": ["mechanical", "crack", "sub_body", "canyon_tail",
			"bolt_cycle", "shell_clink"]},
	"shotgun": {"visual": ["pellet_tracers", "cone_flash", "muzzle_flash",
		"smoke_cloud", "breech_smoke", "shell_eject", "shell_clink",
		"impact_sparks", "shake", "holder_recoil", "camera_kick",
		"hit_marker"],
		"audio": ["mechanical", "crack", "sub_body", "canyon_tail",
			"pellet_spread", "shell_reload"]},
	"bow": {"visual": ["arrow", "trail", "charge_ring", "release_ring",
		"impact_sparks", "dust", "holder_recoil", "hit_marker"],
		"audio": ["mechanical", "crack", "string_body", "canyon_tail",
			"draw_creak", "arrow_whoosh", "thock"]},
	"sword": {"visual": ["arc_trail", "arc_core", "impact_sparks",
		"dust", "hitstop", "holder_recoil", "camera_kick", "hit_marker"],
		"audio": ["mechanical", "crack", "whoosh_body", "canyon_tail",
			"ring", "flesh_cut", "armor_clang"]},
	"minigun": {"visual": ["spin_up", "tracer_stream", "shell_stream",
		"shell_clink", "muzzle_flash", "smoke_wisp", "impact_sparks",
		"holder_recoil", "camera_buzz", "hit_marker"],
		"audio": ["mechanical", "crack", "sub_body", "canyon_tail",
			"barrel_spin", "rapid_crack", "shell_rain"]},
	"grenade": {"visual": ["arced_shell", "fuse_glow", "fuse_trail",
		"bounce", "muzzle_smoke", "fireball", "shockwave", "debris",
		"dust", "scorch", "holder_recoil", "camera_kick", "hit_marker"],
		"audio": ["mechanical", "crack", "sub_body", "canyon_tail",
			"bounce_clink", "sub_boom"]},
	"railgun": {"visual": ["charge_coils", "helical_charge", "core_beam",
		"glow_beam", "piercing_beam", "ion_trail", "impact_glow",
		"sparks", "smoke_wisp", "shake", "hitstop", "holder_recoil",
		"camera_kick", "hit_marker"],
		"audio": ["mechanical", "crack", "zap_body", "canyon_tail",
			"capacitor_rise", "sonic_echo"]},
	"cryo": {"visual": ["frost_cone", "mist_trail", "ice_shards",
		"chill_coat", "cold_mist", "brittle_cracks", "holder_recoil",
		"camera_buzz", "hit_marker"],
		"audio": ["mechanical", "crack", "pressure_body", "canyon_tail",
			"ice_crackle", "cold_shatter"]},
}

## Tactile feel per weapon. holder_recoil feeds the holder dip channel
## movement code already reads, camera_kick is radians of pitch punch
## with partial recovery, hitstop only lands on weak point hits.
const WEAPON_FEEL: Dictionary = {
	"bazooka": {"holder_recoil": 0.85, "camera_kick": 0.045,
		"hitstop": 0.05, "shell": false, "shake": 0.16},
	"laser": {"holder_recoil": 0.08, "camera_kick": 0.004,
		"hitstop": 0.0, "shell": false, "shake": 0.0},
	"rocket": {"holder_recoil": 0.62, "camera_kick": 0.032,
		"hitstop": 0.04, "shell": false, "shake": 0.11},
	"sniper": {"holder_recoil": 0.95, "camera_kick": 0.055,
		"hitstop": 0.05, "shell": true, "shake": 0.14},
	"shotgun": {"holder_recoil": 0.9, "camera_kick": 0.05,
		"hitstop": 0.04, "shell": true, "shake": 0.18},
	"bow": {"holder_recoil": 0.22, "camera_kick": 0.008,
		"hitstop": 0.03, "shell": false, "shake": 0.0},
	"sword": {"holder_recoil": 0.3, "camera_kick": 0.012,
		"hitstop": 0.045, "shell": false, "shake": 0.05},
	"minigun": {"holder_recoil": 0.14, "camera_kick": 0.006,
		"hitstop": 0.0, "shell": true, "shake": 0.035},
	"grenade": {"holder_recoil": 0.55, "camera_kick": 0.028,
		"hitstop": 0.035, "shell": false, "shake": 0.11},
	"railgun": {"holder_recoil": 0.8, "camera_kick": 0.042,
		"hitstop": 0.055, "shell": false, "shake": 0.24},
	"cryo": {"holder_recoil": 0.12, "camera_kick": 0.005,
		"hitstop": 0.0, "shell": false, "shake": 0.0},
}

static func weapon_feel(weapon_id: String) -> Dictionary:
	return WEAPON_FEEL.get(weapon_id, {"holder_recoil": 0.2,
		"camera_kick": 0.01, "hitstop": 0.0, "shell": false,
		"shake": 0.0})


static func weapon_fx(weapon_id: String) -> Dictionary:
	return WEAPON_FX.get(weapon_id, {"visual": [], "audio": []})

const MINIGUN_SPIN_TIME := 0.55
const CRYO_MAX_STACKS := 5

static func minigun_ready(spin_time: float) -> bool:
	return spin_time >= MINIGUN_SPIN_TIME

static func chill_speed_multiplier(stacks: int) -> float:
	return 1.0 - 0.04 * float(clampi(stacks, 0, CRYO_MAX_STACKS))

static func brittle_damage_multiplier(stacks: int) -> float:
	return 1.0 + 0.03 * float(clampi(stacks, 0, CRYO_MAX_STACKS))


# --- Monster wounds -------------------------------------------------------------
