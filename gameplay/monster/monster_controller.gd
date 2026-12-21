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
var staggers_done := 0
var monster_state := "walk" # walk, kneel, dead
var kneel_timer := 0.0
var walk_phase := 0.0
var last_step_sign := 1.0
var smash_timer := 0.0
var smash_anim := 0.0
var attack_timer := 0.0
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

func _build_monster() -> void:
	monster = ActorFactory.build_monster(self)
	monster_root = monster["root"]
	monster_root.position = City.MONSTER_SPAWN
	_update_core_visual()

func _update_core_visual() -> void:
	if monster.is_empty():
		return
	var core: Node3D = monster["core"]
	var exposed := monster_state == "kneel"
	core.scale = Vector3.ONE * (1.3 if exposed else 0.55)
	core.visible = monster_state != "dead"

func _pose_monster(delta: float, kneeling: bool) -> void:
	if monster.get("glb", false):
		var clip := "Walk"
		if kneeling:
			clip = "Kneel"
		elif attack_timer > 0.0:
			clip = "Attack"
		elif monster_hurt_timer > 0.25:
			clip = "Hurt"
		ActorFactory.play_clip(monster, clip, 0.9)
		var target_y := -1.2 if kneeling else 0.0
		monster_root.position.y = lerpf(monster_root.position.y, target_y,
			1.0 - exp(-4.0 * delta))
		if monster_state != "dead":
			monster_root.rotation.x = lerpf(monster_root.rotation.x,
				0.16 if kneeling else 0.0, 1.0 - exp(-4.0 * delta))
			var limp_tilt := sin(walk_phase) * 0.05 if limp_timer > 0.0 else 0.0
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


# --- Cars ----------------------------------------------------------------------------
