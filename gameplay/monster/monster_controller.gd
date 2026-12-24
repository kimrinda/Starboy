class_name MonsterController
extends Node3D

const ActorKit := preload("res://factories/actor_factory.gd")
const City := preload("res://world/city/city_builder.gd")

var game_state: Node

func setup(dependencies: Dictionary) -> void:
	game_state = dependencies["state"]

var monster: Dictionary = {}
var monster_root: Node3D
var monster_hp := MonsterCombatRules.MONSTER_MAX_HP
var leg_damage := 0.0
var leg_damage_idle := 0.0
var staggers_done := 0
var monster_state := "walk" # walk, kneel, retreat, dead
var kneel_timer := 0.0
var kneel_elapsed := 0.0
var walk_phase := 0.0
var last_step_sign := 1.0
var smash_timer := 0.0
var smash_anim := 0.0
var attack_timer := 0.0
var action_clip := ""
var action_timer := 0.0
var ground_speed := 0.0
var monster_hurt_timer := 0.0
var monster_target: Dictionary = {}
var monster_target_timer := 0.0
var monster_direction := 1.0
var death_timer := 0.0
var wound_counts: Dictionary = {}
var wound_decals: Array = []
var limp_timer := 0.0
var head_flinch_timer := 0.0
var bite_timer := 0.0
var roar_cooldown := 0.0
# 0.4.0 persistent combat state.
var body_parts: Dictionary = {}
var phase := 1
var recent_damage := 0.0
var damage_history: Dictionary = {}
var adapted_weapon := ""
var adapt_timer := 0.0
var adapt_cooldown := 0.0
var aggro_player := false
var throw_cooldown := 0.0
var climb_cooldown := 0.0
var climb_timer := 0.0
var stagger_clip_timer := 0.0
var retreat_timer := 0.0
var pending_impacts: Array = []
var weak_point_markers: Dictionary = {}
var skeleton: Skeleton3D = null
var look_target := Vector3.ZERO
var last_hurt_part := ""
var hurt_part_timer := 0.0
var chill_stacks := 0
var chill_timer := 0.0
var attack_locked := false
var target_age := 0.0
var target_anchor := Vector3.ZERO
var stall_timer := 0.0
var advance_target: Dictionary = {}
var foot_contact_state: Dictionary = {}
var step_counter := 0
# 0.8.0 anti loop state. Two consecutive whiffs on one target
# blacklist it for 12 seconds, the attack bag never repeats a clip
# back to back, and a roam waypoint keeps the giant moving when no
# target is reachable instead of freezing at a facade corner.
var consecutive_whiffs := 0
var whiff_target_id := ""
var target_blacklist: Dictionary = {}
var whiff_reposition := false
var attack_bag: Array = []
var last_attack_clip := ""
var roam_target := Vector3.ZERO
var roam_timer := 0.0
var roam_priority := false
var _bone_index_cache: Dictionary = {}
var _segment_cache: Array = []
var _segment_cache_frame := -1
var _segment_cache_transform := Transform3D.IDENTITY
var segment_rebuild_count := 0

const PART_NAMES: Array = ["eye", "jaw", "arm_left", "arm_right",
	"leg_left", "leg_right", "core", "head", "body"]
# Bone names in giant_monster.glb. Left markers ride the .L bones and
# right markers the .R bones, matching body_segments, the authored
# fallback offsets and wound classification. The old table crossed
# the sides, so a left leg wound decal rode the right shin.
const MARKER_BONES := {
	"head": "neck3", "jaw": "jaw_upper",
	"core": "neck1",
	"arm_left": "leg_front_lower.L", "arm_right": "leg_front_lower.R",
	"hand_left": "leg_front_foot.L", "hand_right": "leg_front_foot.R",
	"leg_left": "leg_back_lower.L", "leg_right": "leg_back_lower.R",
	"foot_left": "leg_back_foot.L", "foot_right": "leg_back_foot.R",
	"body": "back2",
}
const MARKER_FALLBACKS := {
	"head": Vector3(0, 15.5, 6.5), "jaw": Vector3(0, 15.0, 8.0),
	"core": Vector3(0, 8.5, 2.0),
	"arm_left": Vector3(-2.8, 3.0, 4.5), "arm_right": Vector3(2.8, 3.0, 4.5),
	"hand_left": Vector3(-2.8, 0.5, 5.2), "hand_right": Vector3(2.8, 0.5, 5.2),
	"leg_left": Vector3(-3.0, 3.2, -3.5), "leg_right": Vector3(3.0, 3.2, -3.5),
	"foot_left": Vector3(-3.0, 0.5, -2.8), "foot_right": Vector3(3.0, 0.5, -2.8),
	"body": Vector3(0, 8.0, -1.0),
}

func _init() -> void:
	reset_combat_state()

func reset_combat_state() -> void:
	monster_hp = MonsterCombatRules.MONSTER_MAX_HP
	leg_damage = 0.0
	leg_damage_idle = 0.0
	staggers_done = 0
	monster_state = "walk"
	kneel_timer = 0.0
	kneel_elapsed = 0.0
	smash_timer = 0.0
	smash_anim = 0.0
	attack_timer = 0.0
	action_clip = ""
	action_timer = 0.0
	ground_speed = 0.0
	monster_hurt_timer = 0.0
	monster_target = {}
	monster_direction = 1.0
	death_timer = 0.0
	wound_counts = {}
	limp_timer = 0.0
	head_flinch_timer = 0.0
	bite_timer = 0.0
	roar_cooldown = 0.0
	body_parts = {}
	for part in PART_NAMES:
		body_parts[part] = {"damage": 0.0, "stage": 0}
	phase = 1
	recent_damage = 0.0
	damage_history = {}
	adapted_weapon = ""
	adapt_timer = 0.0
	adapt_cooldown = 0.0
	aggro_player = false
	throw_cooldown = 0.0
	climb_cooldown = 0.0
	climb_timer = 0.0
	stagger_clip_timer = 0.0
	retreat_timer = 0.0
	pending_impacts = []
	attack_locked = false
	target_age = 0.0
	stall_timer = 0.0
	advance_target = {}
	foot_contact_state = {}
	consecutive_whiffs = 0
	whiff_target_id = ""
	target_blacklist = {}
	whiff_reposition = false
	attack_bag = []
	last_attack_clip = ""
	roam_target = Vector3.ZERO
	roam_timer = 0.0
	roam_priority = false
	last_hurt_part = ""
	hurt_part_timer = 0.0
	chill_stacks = 0
	chill_timer = 0.0
	for decal in wound_decals:
		if is_instance_valid(decal):
			(decal as Node).queue_free()
	wound_decals = []
	if monster_root != null:
		monster_root.rotation = Vector3.ZERO
		_update_core_visual()

func part_stage(part: String) -> int:
	return int((body_parts.get(part, {}) as Dictionary).get("stage", 0))

func part_stages() -> Dictionary:
	var stages: Dictionary = {}
	for part in PART_NAMES:
		stages[part] = part_stage(part)
	return stages

func consequences() -> Dictionary:
	return MonsterCombatRules.part_consequences(part_stages())

func part_break_count() -> int:
	var count := 0
	for part in PART_NAMES:
		if part_stage(part) >= 2:
			count += 1
	return count


const WHIFF_BLACKLIST_LIMIT := 2
const WHIFF_BLACKLIST_SECONDS := 12.0


## Pure whiff accounting. Returns the new consecutive count and
## whether this whiff crosses the blacklist threshold. A whiff on a
## different target restarts the count at one.
static func whiff_update(consecutive: int, last_target_id: String,
		target_id: String) -> Dictionary:
	var next := consecutive + 1 if target_id == last_target_id else 1
	return {"consecutive": next,
		"blacklist": next >= WHIFF_BLACKLIST_LIMIT}


## Pure blacklist check against an id to expiry dictionary.
static func blacklist_active(blacklist: Dictionary, target_id: String,
		elapsed: float) -> bool:
	return float(blacklist.get(target_id, -1.0)) > elapsed


func is_blacklisted(target_id: String, elapsed: float) -> bool:
	return blacklist_active(target_blacklist, target_id, elapsed)


## Records a whiffed attack. On the second consecutive whiff against
## the same target the target is blacklisted for 12 seconds and the
## AI is told to roar, reposition laterally and pick a new target.
## Returns true when the blacklist triggered.
func register_whiff(target_id: String, elapsed: float) -> bool:
	var result := whiff_update(consecutive_whiffs, whiff_target_id,
		target_id)
	consecutive_whiffs = int(result["consecutive"])
	whiff_target_id = target_id
	if bool(result["blacklist"]):
		target_blacklist[target_id] = elapsed + WHIFF_BLACKLIST_SECONDS
		consecutive_whiffs = 0
		whiff_target_id = ""
		whiff_reposition = true
		return true
	return false


func register_hit() -> void:
	consecutive_whiffs = 0
	whiff_target_id = ""

func _build_monster() -> void:
	monster = ActorFactory.build_monster(self)
	monster_root = monster["root"]
	monster_root.position = City.MONSTER_SPAWN
	_build_weak_point_markers()
	_update_core_visual()

## Weak points ride the animated skeleton when the GLB provides one, so
## knees, jaw and forearms track the walk, attack and stagger clips.
## Procedural fallback keeps marker nodes at the authored offsets and the
## pose code moves them with the limbs.
func _build_weak_point_markers() -> void:
	weak_point_markers = {}
	skeleton = _find_skeleton(monster.get("model"))
	for marker_name in MARKER_BONES.keys():
		var bone_name := String(MARKER_BONES[marker_name])
		if skeleton != null and skeleton.find_bone(bone_name) >= 0:
			var attachment := BoneAttachment3D.new()
			attachment.name = "WeakPoint_" + marker_name
			skeleton.add_child(attachment)
			attachment.bone_name = bone_name
			weak_point_markers[marker_name] = attachment
		else:
			var marker := Marker3D.new()
			marker.name = "WeakPoint_" + marker_name
			marker.position = MARKER_FALLBACKS[marker_name]
			monster_root.add_child(marker)
			weak_point_markers[marker_name] = marker

func _find_skeleton(node: Variant) -> Skeleton3D:
	if node == null or not (node is Node):
		return null
	if node is Skeleton3D:
		return node
	for child in (node as Node).get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

## World position of a weak point marker, or the authored fallback offset
## rotated into world space when markers were never built.
func marker_position(marker_name: String) -> Vector3:
	var marker: Node3D = weak_point_markers.get(marker_name)
	if marker != null and is_instance_valid(marker):
		return marker.global_position
	var local: Vector3 = MARKER_FALLBACKS.get(marker_name, Vector3.ZERO)
	return monster_root.global_transform * local

func _bone_index(bone_name: String) -> int:
	if skeleton == null:
		return -1
	var idx := int(_bone_index_cache.get(bone_name, -2))
	if idx == -2:
		idx = skeleton.find_bone(bone_name)
		_bone_index_cache[bone_name] = idx
	return idx


func bone_world_position(bone_name: String, fallback: Vector3) -> Vector3:
	if skeleton != null:
		var idx := _bone_index(bone_name)
		if idx >= 0:
			return skeleton.global_transform \
				* skeleton.get_bone_global_pose(idx).origin
	return monster_root.global_transform * fallback


## Real body segments for contact. Radii cover the visible limb
## volume, not just the bone line. Hand segments extend past the hand
## bone to the claw tips so a smash contacts when claws land.
func invalidate_body_segments() -> void:
	_segment_cache_frame = -1


## Cached once per physics tick. Root transform is part of the key,
## so the first contact query after the monster moves rebuilds and
## every later query in the same tick (leg contact per car, bite,
## throw search, projectile zones, hero capsule) reads the same
## 17 segment dictionaries instead of rebuilding them per caller.
func body_segments() -> Array:
	var frame := Engine.get_physics_frames()
	var root_transform := monster_root.global_transform \
		if monster_root != null else Transform3D.IDENTITY
	if frame == _segment_cache_frame and not _segment_cache.is_empty() \
			and root_transform.is_equal_approx(_segment_cache_transform):
		return _segment_cache
	segment_rebuild_count += 1
	var segments: Array = []
	var specs := [
		["thigh_left", "leg_back_hip.L", "leg_back_lower.L", 1.35, Vector3(-3.0, 6.5, -3.5), Vector3(-3.0, 3.2, -3.5)],
		["shin_left", "leg_back_lower.L", "leg_back_foot.L", 1.05, Vector3(-3.0, 3.2, -3.5), Vector3(-3.0, 0.5, -2.8)],
		["foot_left", "leg_back_foot.L", "leg_back_foot.L", 0.85, Vector3(-3.0, 0.5, -2.8), Vector3(-3.0, 0.4, -1.6)],
		["thigh_right", "leg_back_hip.R", "leg_back_lower.R", 1.35, Vector3(3.0, 6.5, -3.5), Vector3(3.0, 3.2, -3.5)],
		["shin_right", "leg_back_lower.R", "leg_back_foot.R", 1.05, Vector3(3.0, 3.2, -3.5), Vector3(3.0, 0.5, -2.8)],
		["foot_right", "leg_back_foot.R", "leg_back_foot.R", 0.85, Vector3(3.0, 0.5, -2.8), Vector3(3.0, 0.4, -1.6)],
		["upper_arm_left", "leg_front_shoulder.L", "leg_front_lower.L", 1.20, Vector3(-2.8, 6.5, 4.0), Vector3(-2.8, 3.0, 4.5)],
		["forearm_left", "leg_front_lower.L", "leg_front_foot.L", 1.00, Vector3(-2.8, 3.0, 4.5), Vector3(-2.8, 0.5, 5.2)],
		["upper_arm_right", "leg_front_shoulder.R", "leg_front_lower.R", 1.20, Vector3(2.8, 6.5, 4.0), Vector3(2.8, 3.0, 4.5)],
		["forearm_right", "leg_front_lower.R", "leg_front_foot.R", 1.00, Vector3(2.8, 3.0, 4.5), Vector3(2.8, 0.5, 5.2)],
		["hand_left", "leg_front_foot.L", "leg_front_foot.L", 0.90, Vector3(-2.8, 0.5, 5.2), Vector3(-2.8, 0.4, 6.4)],
		["hand_right", "leg_front_foot.R", "leg_front_foot.R", 0.90, Vector3(2.8, 0.5, 5.2), Vector3(2.8, 0.4, 6.4)],
		["chest", "base", "neck1", 3.1, Vector3(0.0, 6.2, 3.6), Vector3(0.0, 8.5, 1.9)],
		["head", "neck2", "neck3", 2.0, Vector3(0.0, 12.0, 4.5), Vector3(0.0, 15.5, 6.5)],
		["jaw", "neck3", "jaw_upper", 1.55, Vector3(0.0, 15.5, 6.5), Vector3(0.0, 15.0, 8.2)],
		["tail", "tail1", "tail2", 1.15, Vector3(0.0, 6.0, -5.0), Vector3(0.0, 4.0, -10.0)],
		["tail_mid", "tail2", "tail3", 0.85, Vector3(0.0, 4.0, -10.0), Vector3(0.0, 2.5, -15.0)],
	]
	for spec in specs:
		var a := bone_world_position(String(spec[1]), spec[4])
		var b := bone_world_position(String(spec[2]), spec[5])
		if String(spec[0]).begins_with("hand_"):
			# Real Hand bone to claw tip segment. Without Hand bones
			# the forearm extension below already ends at the claw,
			# so the hand segment reuses that synthesized tip.
			if skeleton != null and _bone_index(String(spec[1])) >= 0:
				var elbow_bone := "Forearm.L" \
					if String(spec[1]).ends_with(".L") else "Forearm.R"
				var elbow: Vector3 = bone_world_position(elbow_bone, spec[4])
				var hand_dir := a - elbow
				if hand_dir.length() < 0.01:
					hand_dir = Vector3(0, -1, 0.2)
				b = a + hand_dir.normalized() * 0.4
			else:
				var upper_bone := "UpperArm.L" \
					if String(spec[1]).ends_with(".L") else "UpperArm.R"
				var forearm_bone := "Forearm.L" \
					if String(spec[1]).ends_with(".L") else "Forearm.R"
				var elbow_pos: Vector3 = bone_world_position(
					forearm_bone, spec[4])
				var shoulder_pos: Vector3 = bone_world_position(
					upper_bone, spec[4])
				var arm_dir := elbow_pos - shoulder_pos
				if arm_dir.length() < 0.01:
					arm_dir = Vector3(0, -1, 0.2)
				a = elbow_pos + arm_dir.normalized() * 4.2
				b = elbow_pos + arm_dir.normalized() * 5.6
		if String(spec[0]).begins_with("forearm"):
			if skeleton == null or _bone_index(String(spec[2])) < 0:
				# No Hand bones in the monster GLB. Extend the upper
				# arm line on the same side instead of falling back
				# to an opposite side point across the torso.
				var upper_bone := "UpperArm.L" if String(spec[1]).ends_with(".L") else "UpperArm.R"
				var elbow_from: Vector3 = bone_world_position(upper_bone, spec[4])
				var direction := a - elbow_from
				if direction.length() < 0.01:
					direction = Vector3(0, -1, 0.2)
				b = a + direction.normalized() * 5.6
			else:
				# Claws extend past the hand bone along the forearm line.
				b = b + (b - a).normalized() * 0.25
		if String(spec[0]).begins_with("foot"):
			b = b + (b - a).normalized() * 0.25
		segments.append({"name": String(spec[0]), "a": a, "b": b,
			"radius": float(spec[3])})
	_segment_cache = segments
	_segment_cache_frame = frame
	_segment_cache_transform = root_transform
	return segments


func leg_segments() -> Array:
	var legs: Array = []
	for segment in body_segments():
		if String(segment["name"]).begins_with("thigh") \
				or String(segment["name"]).begins_with("shin") \
				or String(segment["name"]).begins_with("foot"):
			legs.append(segment)
	return legs


func segment_named(segment_name: String) -> Dictionary:
	for segment in body_segments():
		if String(segment["name"]) == segment_name:
			return segment
	return {}


func _update_core_visual() -> void:
	if monster.is_empty():
		return
	var core: Node3D = monster["core"]
	var exposed := monster_state == "kneel"
	var crack_scale := 1.0 + 0.18 * float(part_stage("core"))
	core.scale = Vector3.ONE * (1.3 if exposed else 0.55) * crack_scale
	core.visible = monster_state != "dead"

func _pose_monster(delta: float, kneeling: bool) -> void:
	_update_wound_decal_positions()
	if monster.get("glb", false):
		var clip := "Walk"
		if kneeling and kneel_elapsed < 1.15:
			# The stagger clip actually plays on the way down, then the
			# kneel holds the core window open.
			clip = "Stagger"
		elif kneeling:
			clip = "Kneel"
		elif stagger_clip_timer > 0.0:
			clip = "Stagger"
		elif action_timer > 0.0 and action_clip != "":
			clip = action_clip
		elif climb_timer > 0.0:
			clip = "Climb"
		elif attack_timer > 0.0:
			clip = action_clip if action_clip != "" else "Attack"
		elif monster_hurt_timer > 0.25:
			clip = "Hurt"
		elif ground_speed < 0.25:
			clip = "Idle"
		var speed := 0.9
		if clip == "Walk":
			speed = clampf(ground_speed / 3.6, 0.42, 1.35)
		elif clip == "Idle":
			speed = 1.0
		if clip == "Idle" and not ActorFactory.has_clip(monster, "Idle"):
			# Synthesized breathing and head scan while the real
			# Idle clip is absent, so the giant never stands frozen
			# on the last attack frame. Scale is about the ground
			# origin, so the feet stay planted.
			var breath := sin(game_state.elapsed * 0.85)
			monster_root.scale = Vector3(1.0 + breath * 0.008,
				1.0 + breath * 0.011, 1.0)
			monster_root.rotation.y += sin(game_state.elapsed * 0.32) * 0.035
		elif monster_root.scale != Vector3.ONE:
			monster_root.scale = Vector3.ONE
		monster["look_target"] = look_target
		monster["flinch_part"] = last_hurt_part if hurt_part_timer > 0.0 else ""
		monster["flinch_strength"] = clampf(hurt_part_timer / 0.55, 0.0, 1.0)
		ActorFactory.play_clip(monster, clip, speed)
		var target_y := -0.35 if kneeling else 0.0
		if climb_timer > 0.0:
			# Climbing the facade before the slam: body rises and leans in.
			var climb_t := clampf(1.0 - climb_timer
				/ MonsterCombatRules.impact_delay("climb_slam"), 0.0, 1.0)
			target_y = sin(climb_t * PI * 0.5) * 5.5
		monster_root.position.y = lerpf(monster_root.position.y, target_y,
			1.0 - exp(-4.0 * delta))
		if monster_state != "dead":
			var lean := 0.16 if kneeling else 0.0
			if climb_timer > 0.0:
				lean = 0.34
			monster_root.rotation.x = lerpf(monster_root.rotation.x,
				lean, 1.0 - exp(-4.0 * delta))
			var leg_stages := part_stage("leg_left") + part_stage("leg_right")
			var limp_tilt := sin(walk_phase) * (0.03 + 0.035 * float(leg_stages)) \
				if limp_timer > 0.0 or leg_stages > 0 else 0.0
			var flinch := sin(game_state.elapsed * 26.0) * 0.035 \
				if head_flinch_timer > 0.0 else 0.0
			monster_root.rotation.z = lerpf(monster_root.rotation.z,
				limp_tilt + flinch, 1.0 - exp(-8.0 * delta))
		return
	var body: Node3D = monster["body"]
	var leg_left: Node3D = monster["leg_left"]
	var leg_right: Node3D = monster["leg_right"]
	var arm_left: Node3D = monster["arm_left"]
	var arm_right: Node3D = monster["arm_right"]
	var plate: Node3D = monster["chest_plate"]
	var blend := 1.0 - exp(-5.0 * delta)
	if kneeling:
		body.position.y = lerpf(body.position.y, -4.6, blend)
		body.rotation.x = lerpf(body.rotation.x, 0.22, blend)
		leg_left.rotation.x = lerpf(leg_left.rotation.x, -0.85, blend)
		leg_right.rotation.x = lerpf(leg_right.rotation.x, 0.55, blend)
		arm_left.rotation.x = lerpf(arm_left.rotation.x, -0.5, blend)
		arm_right.rotation.x = lerpf(arm_right.rotation.x, -0.5, blend)
		plate.position.x = lerpf(plate.position.x, 4.4, blend)
		plate.rotation.y = lerpf(plate.rotation.y, 0.9, blend)
	else:
		var swing := sin(walk_phase) * 0.42
		body.position.y = absf(cos(walk_phase)) * 0.55
		body.rotation.x = lerpf(body.rotation.x, 0.05, blend)
		body.rotation.z = sin(walk_phase) * 0.045
		leg_left.rotation.x = swing
		leg_right.rotation.x = -swing
		arm_left.rotation.x = -swing * 0.75
		arm_right.rotation.x = swing * 0.75
		if smash_anim > 0.0:
			var slam := sin((1.0 - smash_anim) * PI)
			arm_left.rotation.x = lerpf(arm_left.rotation.x, -2.2 * slam, 0.65)
			arm_right.rotation.x = lerpf(arm_right.rotation.x, -2.2 * slam, 0.65)
			body.rotation.x += slam * 0.14
		plate.position.x = lerpf(plate.position.x, 0.0, blend)
		plate.rotation.y = lerpf(plate.rotation.y, 0.0, blend)

## Wound decals are parented to the root for scale sanity, so each frame
## they are re-anchored to their body part marker. A jaw wound stays on
## the jaw through the bite, a knee wound rides the leg swing.
func _update_wound_decal_positions() -> void:
	if monster_root == null:
		return
	for decal in wound_decals:
		if not is_instance_valid(decal):
			continue
		var part := String((decal as Node).get_meta("wound_part", ""))
		if part == "" or not weak_point_markers.has(part):
			continue
		var offset: Vector3 = (decal as Node).get_meta("wound_offset",
			Vector3.ZERO)
		var world := marker_position(part) + offset
		(decal as Node3D).global_position = world

func capture_state() -> Dictionary:
	var parts: Dictionary = {}
	for part in PART_NAMES:
		parts[part] = float((body_parts.get(part, {}) as Dictionary).get("damage", 0.0))
	return {
		"monster_hp": monster_hp, "monster_state": monster_state,
		"staggers_done": staggers_done, "leg_damage": leg_damage,
		"body_parts": parts, "phase": phase,
		"adapted_weapon": adapted_weapon, "adapt_timer": adapt_timer,
		"chill_stacks": chill_stacks, "chill_timer": chill_timer,
		"position": [monster_root.position.x, monster_root.position.y,
			monster_root.position.z] if monster_root != null else [0.0, 0.0, -152.0],
		"rotation_y": monster_root.rotation.y if monster_root != null else 0.0,
	}

func restore_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	monster_hp = clampf(float(data.get("monster_hp", monster_hp)), 1.0,
		MonsterCombatRules.MONSTER_MAX_HP)
	monster_state = String(data.get("monster_state", "walk"))
	if monster_state not in ["walk", "kneel", "retreat"]:
		monster_state = "walk"
	staggers_done = maxi(int(data.get("staggers_done", 0)), 0)
	leg_damage = maxf(float(data.get("leg_damage", 0.0)), 0.0)
	var saved_parts: Dictionary = data.get("body_parts", {})
	for part in PART_NAMES:
		var damage := maxf(float(saved_parts.get(part, 0.0)), 0.0)
		body_parts[part] = {"damage": damage,
			"stage": MonsterCombatRules.part_stage(part, damage)}
	phase = MonsterCombatRules.phase_for_hp(monster_hp)
	adapted_weapon = String(data.get("adapted_weapon", ""))
	adapt_timer = maxf(float(data.get("adapt_timer", 0.0)), 0.0)
	chill_stacks = clampi(int(data.get("chill_stacks", 0)), 0, WeaponData.CRYO_MAX_STACKS)
	chill_timer = maxf(float(data.get("chill_timer", 0.0)), 0.0)
	kneel_timer = MonsterCombatRules.core_window(staggers_done,
		part_stage("core")) if monster_state == "kneel" else 0.0
	kneel_elapsed = 0.0
	pending_impacts = []
	var pos: Array = data.get("position", [])
	if monster_root != null and pos.size() >= 3:
		monster_root.position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
		monster_root.rotation.y = float(data.get("rotation_y", 0.0))
	_update_core_visual()
