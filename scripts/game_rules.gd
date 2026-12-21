class_name GameRules
extends RefCounted
## Pure gameplay data and math for Starboy.
## Kept free of scene nodes so tests/test_gameplay.gd can validate it headless.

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

const VERSION := "0.3.0"
const MONSTER_MAX_HP := 4200.0
const MONSTER_SPEED := 3.8
const CORE_EXPOSED_TIME := 6.0
const KNEEL_TIME := 6.0
# The city is lost once weighted destruction reaches this percent.
const DESTRUCTION_LIMIT_PERCENT := 60.0
# Relative weight of one fully destroyed entry per category. Buildings
# dominate the score, people matter more than a single tree or car.
const DESTRUCTION_WEIGHTS := {
	"building": 30.0,
	"road": 8.0,
	"tree": 3.0,
	"car": 5.0,
	"npc": 9.0,
}
const SHORTCUT_WEAPON_COUNT := 4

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


# --- Destruction registry math -------------------------------------------
# Entries are dictionaries with "kind", "weight" and "damage" (0 to 1).
# The percent is the weighted share of the whole registered city that is
# damaged, so one tower counts far more than one tree.

static func destruction_weight(kind: String) -> float:
	return float(DESTRUCTION_WEIGHTS.get(kind, 1.0))


static func destruction_percent(entries: Array) -> float:
	var total := 0.0
	var damaged := 0.0
	for entry in entries:
		var weight := float(entry.get("weight", destruction_weight(String(entry.get("kind", "")))))
		total += weight
		damaged += weight * clampf(float(entry.get("damage", 0.0)), 0.0, 1.0)
	if total <= 0.0:
		return 0.0
	return clampf(damaged / total * 100.0, 0.0, 100.0)


static func category_destruction_percent(entries: Array, kind: String) -> float:
	var total := 0.0
	var damaged := 0.0
	for entry in entries:
		if String(entry.get("kind", "")) != kind:
			continue
		var weight := float(entry.get("weight", destruction_weight(kind)))
		total += weight
		damaged += weight * clampf(float(entry.get("damage", 0.0)), 0.0, 1.0)
	if total <= 0.0:
		return 0.0
	return clampf(damaged / total * 100.0, 0.0, 100.0)


static func destruction_defeat(percent: float) -> bool:
	return percent >= DESTRUCTION_LIMIT_PERCENT


## Fraction of one entry health removed by a weapon blast at a distance.
## Splash weapons chip the city, direct hits on a building hurt more, and
## hitscan or melee weapons barely scratch structures.
static func collateral_damage(weapon_id: String, distance: float, radius: float) -> float:
	var base := 0.0
	match weapon_id:
		"bazooka":
			base = 0.34
		"rocket":
			base = 0.26
		"shotgun":
			base = 0.05
		"sniper":
			base = 0.04
		"laser", "bow":
			base = 0.02
		"sword":
			base = 0.03
	if radius > 0.0:
		var t := clampf(distance / radius, 0.0, 1.0)
		return base * lerpf(1.0, 0.2, t)
	return base


# --- Facing, aim and locomotion ------------------------------------------

## Horizontal facing yaw for a direction, matching Node3D rotation.y where
## the character model faces -Z at yaw zero.
static func facing_yaw(direction: Vector3) -> float:
	return atan2(-direction.x, -direction.z)


## Camera aim direction from yaw and pitch. Pitch positive looks up.
static func aim_direction(cam_yaw: float, cam_pitch: float) -> Vector3:
	return Vector3(-sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch),
		-cos(cam_yaw) * cos(cam_pitch)).normalized()


static func camera_forward(cam_yaw: float) -> Vector3:
	return Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))


static func camera_right(cam_yaw: float) -> Vector3:
	return Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))


## Wish direction in world space from camera relative input. Input y is
## negative when pushing forward, matching screen space stick input.
static func wish_direction(input: Vector2, cam_yaw: float) -> Vector3:
	var wish := camera_right(cam_yaw) * input.x - camera_forward(cam_yaw) * input.y
	if wish.length() > 1.0:
		wish = wish.normalized()
	return wish


## Animation clip for the hero. While aiming the body faces the crosshair,
## so sideways input strafes and backward input backpedals. Without aim the
## body turns into the move direction and simply runs.
static func locomotion_clip(aiming: bool, input: Vector2, speed: float,
		airborne: bool, dashing: bool, shooting: bool) -> String:
	if dashing:
		return "Dash"
	if airborne:
		return "Jump"
	if shooting:
		return "Shoot"
	if speed < 0.4:
		return "Aim" if aiming else "Idle"
	if not aiming:
		return "Run" if speed > 4.2 else "Walk"
	if absf(input.x) > 0.45 and absf(input.x) >= absf(input.y):
		return "StrafeLeft" if input.x < 0.0 else "StrafeRight"
	if input.y > 0.4:
		return "Backpedal"
	return "Walk"


## True when a target point sits inside the attack cone in front of the
## hero, used so melee and shots follow facing, including behind the
## starting camera.
static func in_attack_cone(from: Vector3, facing: Vector3, target: Vector3,
		reach: float, cone_degrees: float = 75.0) -> bool:
	var to_target := target - from
	to_target.y = 0.0
	var flat_facing := Vector3(facing.x, 0.0, facing.z)
	if to_target.length() > reach or flat_facing.length() < 0.01:
		return false
	if to_target.length() < 0.01:
		return true
	var angle := rad_to_deg(flat_facing.normalized().angle_to(to_target.normalized()))
	return angle <= cone_degrees


# --- NPC steering ---------------------------------------------------------
# Obstacles are dictionaries with "position" (Vector3) and "radius".

## Steering push away from nearby obstacles, strongest dead ahead. Returns
## a horizontal vector to add to the desired direction.
static func avoidance_vector(position: Vector3, desired: Vector3,
		obstacles: Array, personal_radius: float = 0.45) -> Vector3:
	var push := Vector3.ZERO
	var flat_desired := Vector3(desired.x, 0.0, desired.z)
	for obstacle in obstacles:
		var center: Vector3 = obstacle.get("position", Vector3.ZERO)
		var radius := float(obstacle.get("radius", 0.5)) + personal_radius
		var away := position - center
		away.y = 0.0
		var dist := away.length()
		if dist < 0.001 or dist > radius + 2.6:
			continue
		var strength := clampf(1.0 - (dist - radius) / 2.6, 0.0, 1.0)
		# Obstacles in the path push harder than ones already passed.
		if flat_desired.length() > 0.01:
			var ahead := flat_desired.normalized().dot(-away.normalized())
			strength *= clampf(0.45 + ahead, 0.15, 1.45)
		push += away.normalized() * strength * 1.8
		# Tangential slide so nobody grinds straight into a lamp post.
		var tangent := Vector3(-away.z, 0.0, away.x).normalized()
		if flat_desired.length() > 0.01 and tangent.dot(flat_desired) < 0.0:
			tangent = -tangent
		push += tangent * strength * 0.9
	return push


## An NPC counts as stuck when it wants to move but barely displaced over
## the sample window. The caller then picks an escape heading.
static func is_stuck(wants_move: bool, displacement: float, window: float) -> bool:
	return wants_move and window >= 0.9 and displacement < 0.18


## Deterministic sideways escape heading, alternating side by seed so a
## crowd does not all sidestep the same way.
static func unstuck_direction(desired: Vector3, seed_value: int) -> Vector3:
	var flat := Vector3(desired.x, 0.0, desired.z)
	if flat.length() < 0.01:
		flat = Vector3.FORWARD
	flat = flat.normalized()
	var side := 1.0 if seed_value % 2 == 0 else -1.0
	return (flat.rotated(Vector3.UP, side * deg_to_rad(115.0)) + flat * 0.25).normalized()


# --- Weapon wheel and shortcuts ------------------------------------------

## Only keys 1 to 4 are direct shortcuts. The rest live on the wheel.
static func shortcut_weapon_index(key_number: int) -> int:
	if key_number < 1 or key_number > SHORTCUT_WEAPON_COUNT:
		return -1
	return key_number - 1


## Wheel sector for an offset from the wheel center. Sector zero is up and
## sectors run clockwise. Returns -1 inside the dead zone.
static func radial_index(offset: Vector2, count: int, deadzone: float = 26.0) -> int:
	if count <= 0 or offset.length() < deadzone:
		return -1
	var angle := atan2(offset.x, -offset.y) # 0 up, clockwise positive
	if angle < 0.0:
		angle += TAU
	var sector := TAU / float(count)
	return int(floor((angle + sector * 0.5) / sector)) % count


static func radial_offset_for_index(index: int, count: int, radius: float) -> Vector2:
	var angle := TAU * float(index) / float(maxi(count, 1))
	return Vector2(sin(angle), -cos(angle)) * radius


# --- Pause and menu state --------------------------------------------------
# States: menu, loading, playing, paused, settings, help, over.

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

static func default_settings() -> Dictionary:
	return {
		"master_volume": 0.9,
		"music_volume": 0.55,
		"sfx_volume": 0.9,
		"sensitivity": 1.0,
		"quality": 1, # 0 low, 1 medium, 2 high
		"fullscreen": false,
	}


static func normalize_settings(raw: Dictionary) -> Dictionary:
	var result := default_settings()
	for key in result.keys():
		if raw.has(key):
			result[key] = raw[key]
	for key in ["master_volume", "music_volume", "sfx_volume"]:
		result[key] = clampf(float(result[key]), 0.0, 1.0)
	result["sensitivity"] = clampf(float(result["sensitivity"]), 0.25, 2.5)
	result["quality"] = clampi(int(result["quality"]), 0, 2)
	result["fullscreen"] = bool(result["fullscreen"])
	return result


# --- Save game --------------------------------------------------------------
# A run save is a plain dictionary so it round trips through JSON on disk.

static func serialize_run(state: Dictionary) -> String:
	return JSON.stringify(normalize_run(state))


static func deserialize_run(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return {}
	var parsed: Dictionary = json.data
	return normalize_run(parsed)


static func normalize_run(raw: Dictionary) -> Dictionary:
	var player_pos: Array = raw.get("player_position", [0.0, 0.2, 64.0])
	var monster_pos: Array = raw.get("monster_position", [0.0, 0.0, -152.0])
	return {
		"version": String(raw.get("version", VERSION)),
		"timer": maxf(float(raw.get("timer", 0.0)), 0.0),
		"weapon_index": clampi(int(raw.get("weapon_index", 0)), 0, WEAPONS.size() - 1),
		"ammo": raw.get("ammo", []),
		"player_hp": clampf(float(raw.get("player_hp", 100.0)), 1.0, 100.0),
		"player_position": _vec3_array(player_pos, Vector3(0, 0.2, 64)),
		"cam_yaw": float(raw.get("cam_yaw", 0.0)),
		"monster_hp": clampf(float(raw.get("monster_hp", MONSTER_MAX_HP)), 1.0, MONSTER_MAX_HP),
		"monster_position": _vec3_array(monster_pos, Vector3(0, 0, -152)),
		"monster_state": String(raw.get("monster_state", "walk")),
		"staggers_done": maxi(int(raw.get("staggers_done", 0)), 0),
		"leg_damage": maxf(float(raw.get("leg_damage", 0.0)), 0.0),
		"destruction_percent": clampf(float(raw.get("destruction_percent", 0.0)), 0.0, 100.0),
		"destructibles": raw.get("destructibles", {}),
		"npc_casualties": maxi(int(raw.get("npc_casualties", 0)), 0),
		"npc_rescued": maxi(int(raw.get("npc_rescued", 0)), 0),
		"npc_escaped": maxi(int(raw.get("npc_escaped", 0)), 0),
		"npc_states": raw.get("npc_states", []),
		"car_states": raw.get("car_states", []),
	}


static func _vec3_array(raw: Variant, fallback: Vector3) -> Array:
	if raw is Array and raw.size() >= 3:
		return [float(raw[0]), float(raw[1]), float(raw[2])]
	return [fallback.x, fallback.y, fallback.z]


static func array_to_vec3(raw: Variant, fallback: Vector3) -> Vector3:
	var values := _vec3_array(raw, fallback)
	return Vector3(values[0], values[1], values[2])


# --- Orientation contract -----------------------------------------------------
# Blender characters are authored facing -Y, which the glTF exporter maps to
# +Z in Godot. Evidence in starboy.glb: lens and mouth sit at positive Z,
# the backpack at negative Z. The gameplay root convention is the Godot
# standard: a root at yaw zero faces -Z, and facing_yaw() returns that yaw.
# GLB children therefore carry a PI child yaw so the visual face, the root
# forward, the velocity and the aim all agree. The monster is the exception
# by design: its root convention is +Z (weak points, jaw and core at +Z,
# tail at -Z), so its model child yaw is zero.
const MODEL_FORWARD := Vector3(0.0, 0.0, 1.0)
const MODEL_CHILD_YAW := PI
const MONSTER_MODEL_CHILD_YAW := 0.0
const WEAPON_CHILD_YAW := PI


## Forward of a gameplay root at the given yaw. Root faces -Z at yaw zero.
static func root_forward(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


## Forward of the monster root. The monster faces +Z at yaw zero.
static func monster_forward(yaw: float) -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))


## Where the model face actually points in world space for a root yaw and
## the child yaw correction applied to the GLB node.
static func visual_forward(root_yaw: float, child_yaw: float = MODEL_CHILD_YAW) -> Vector3:
	return Vector3(sin(root_yaw + child_yaw), 0.0, cos(root_yaw + child_yaw))


# --- City palette -------------------------------------------------------------
# Asphalt is near black blue gray. Green must never dominate a road,
# sidewalk or plaza material.
const ASPHALT_COLOR := Color(0.085, 0.09, 0.105)
const ASPHALT_PATCH_COLOR := Color(0.13, 0.135, 0.15)
const SIDEWALK_COLOR := Color(0.4, 0.41, 0.43)
const CURB_COLOR := Color(0.55, 0.55, 0.53)
const URBAN_GROUND_COLOR := Color(0.3, 0.32, 0.34)
const PLAZA_COLOR := Color(0.38, 0.4, 0.43)
const ROAD_MARKING_WHITE := Color(0.92, 0.92, 0.88)
const ROAD_MARKING_YELLOW := Color(0.95, 0.72, 0.16)
# Facade palette: blue gray glass, steel and cool concrete. No orange or
# cream tower bodies; warm color lives only in signs and awnings.
const BUILDING_PALETTE: Array = [
	Color(0.32, 0.42, 0.55), Color(0.42, 0.5, 0.6), Color(0.36, 0.4, 0.46),
	Color(0.5, 0.55, 0.6), Color(0.28, 0.38, 0.5), Color(0.55, 0.58, 0.62),
	Color(0.4, 0.47, 0.52), Color(0.3, 0.34, 0.42),
]
const GLASS_TINTS: Array = [
	Color(0.3, 0.5, 0.72), Color(0.24, 0.42, 0.64), Color(0.38, 0.58, 0.78),
	Color(0.2, 0.36, 0.58),
]


static func is_asphalt(color: Color) -> bool:
	return maxf(color.r, maxf(color.g, color.b)) < 0.24 \
		and color.g <= color.b + 0.03


static func is_warm_dominant(color: Color) -> bool:
	# Orange and cream bodies read warm: red clearly above blue at mid value.
	return color.r > color.b + 0.12 and color.r > 0.45


# --- Trees --------------------------------------------------------------------
# Species vary trunk lean, branch count, cluster count and leaf palette so
# no tree is a trunk with one green ball on top.
const TREE_SPECIES: Array = [
	{"name": "oak", "branches": 6, "clusters": 8, "lean": 0.06,
		"leaf": Color(0.16, 0.42, 0.2), "leaf_light": Color(0.3, 0.58, 0.28),
		"trunk": Color(0.32, 0.22, 0.15)},
	{"name": "maple", "branches": 5, "clusters": 7, "lean": -0.09,
		"leaf": Color(0.24, 0.46, 0.2), "leaf_light": Color(0.62, 0.42, 0.18),
		"trunk": Color(0.38, 0.27, 0.19)},
	{"name": "pine", "branches": 7, "clusters": 6, "lean": 0.03,
		"leaf": Color(0.1, 0.34, 0.22), "leaf_light": Color(0.18, 0.46, 0.3),
		"trunk": Color(0.3, 0.2, 0.14)},
	{"name": "cherry", "branches": 5, "clusters": 9, "lean": 0.11,
		"leaf": Color(0.55, 0.42, 0.42), "leaf_light": Color(0.85, 0.62, 0.68),
		"trunk": Color(0.26, 0.18, 0.16)},
	{"name": "plane", "branches": 6, "clusters": 7, "lean": -0.05,
		"leaf": Color(0.2, 0.48, 0.24), "leaf_light": Color(0.38, 0.62, 0.3),
		"trunk": Color(0.45, 0.4, 0.34)},
]


static func tree_species(index: int) -> Dictionary:
	return TREE_SPECIES[abs(index) % TREE_SPECIES.size()]


# --- Weapon feel --------------------------------------------------------------
# Every weapon declares its visual layers and audio layers so tests can
# prove no weapon is a bare beam or a single beep.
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
const LIGHTING_PROFILE: Dictionary = {
	"sun_energy": 1.18, "sun_color": Color(1.0, 0.93, 0.82),
	"ambient_energy": 0.27, "exposure": 0.9, "saturation": 1.0,
	"contrast": 1.06, "fog_density": 0.00045,
	"fog_color": Color(0.62, 0.74, 0.88), "glow_intensity": 0.18,
	"shadow_opacity": 0.88,
}

const QUALITY_PROFILES: Array = [
	{"shadow_distance": 95.0, "msaa": 0, "scaling": 0.78,
		"particle_scale": 0.45, "effect_cap": 34, "glow": false},
	{"shadow_distance": 150.0, "msaa": 2, "scaling": 0.92,
		"particle_scale": 0.75, "effect_cap": 56, "glow": true},
	{"shadow_distance": 200.0, "msaa": 4, "scaling": 1.0,
		"particle_scale": 1.0, "effect_cap": 80, "glow": true},
]


static func quality_profile(quality: int) -> Dictionary:
	return QUALITY_PROFILES[clampi(quality, 0, QUALITY_PROFILES.size() - 1)]


# --- Hitscan blocking -----------------------------------------------------------
## Nearest distance along a ray to any axis aligned box, or -1 when the ray
## misses every box. Boxes are dictionaries with center and size Vector3s.
## This is what stops hitscan and tracers at building facades.
static func ray_aabb_distance(origin: Vector3, direction: Vector3,
		boxes: Array, max_range: float) -> float:
	var best := -1.0
	var dir := direction.normalized()
	for box in boxes:
		var center: Vector3 = box.get("center", Vector3.ZERO)
		var half: Vector3 = Vector3(box.get("size", Vector3.ZERO)) * 0.5
		var t_min := 0.0
		var t_max := max_range
		var hit := true
		for axis in 3:
			var o := origin[axis]
			var d := dir[axis]
			var lo := center[axis] - half[axis]
			var hi := center[axis] + half[axis]
			if absf(d) < 0.00001:
				if o < lo or o > hi:
					hit = false
					break
			else:
				var t1 := (lo - o) / d
				var t2 := (hi - o) / d
				if t1 > t2:
					var swap := t1
					t1 = t2
					t2 = swap
				t_min = maxf(t_min, t1)
				t_max = minf(t_max, t2)
				if t_min > t_max:
					hit = false
					break
		if hit and t_min <= max_range and (best < 0.0 or t_min < best):
			best = t_min
	return best


static func point_in_boxes(point: Vector3, boxes: Array, pad: float = 0.0) -> bool:
	for box in boxes:
		var center: Vector3 = box.get("center", Vector3.ZERO)
		var half: Vector3 = Vector3(box.get("size", Vector3.ZERO)) * 0.5 \
			+ Vector3.ONE * pad
		if absf(point.x - center.x) <= half.x \
				and absf(point.y - center.y) <= half.y \
				and absf(point.z - center.z) <= half.z:
			return true
	return false


# --- Version compare for the update notifier --------------------------------

static func parse_version(text: String) -> Array:
	var cleaned := text.strip_edges().trim_prefix("v").trim_prefix("V")
	var parts := cleaned.split("-")[0].split(".")
	var numbers: Array = []
	for part in parts:
		numbers.append(int(part) if part.is_valid_int() else 0)
	while numbers.size() < 3:
		numbers.append(0)
	return numbers


## Returns 1 when a is newer, -1 when b is newer, 0 when equal.
static func compare_versions(a: String, b: String) -> int:
	var left := parse_version(a)
	var right := parse_version(b)
	for i in maxi(left.size(), right.size()):
		var l := int(left[i]) if i < left.size() else 0
		var r := int(right[i]) if i < right.size() else 0
		if l != r:
			return 1 if l > r else -1
	return 0


static func is_newer_version(candidate: String, current: String) -> bool:
	return compare_versions(candidate, current) > 0
