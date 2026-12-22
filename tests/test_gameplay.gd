extends "res://tests/test_harness.gd"
## Gameplay suite. Run with:
##   godot --headless --path . --script tests/test_gameplay.gd


func _init() -> void:
	_test_npc_steering()
	_test_aim_and_facing()
	_test_pause_state()
	_test_radial_and_shortcuts()
	_test_save_roundtrip()
	_test_settings()
	_test_touch_button_rects()
	_test_camera_collision_math()
	_test_camera_framing()
	finish("GAMEPLAY", 105)


func _test_npc_steering() -> void:
	var lamp := {"position": Vector3(0, 0, -3), "radius": 0.35}
	# Walking straight at a lamp produces a sideways push.
	var push := NpcNavigationRules.avoidance_vector(Vector3.ZERO, Vector3(0, 0, -1), [lamp])
	check(push.length() > 0.2, "avoidance pushes away from a lamp ahead")
	check(absf(push.x) > 0.05, "avoidance slides tangentially, no grinding")
	# Far obstacles are ignored.
	var far := NpcNavigationRules.avoidance_vector(Vector3.ZERO, Vector3(0, 0, -1),
		[{"position": Vector3(0, 0, -30), "radius": 0.35}])
	check_near(far.length(), 0.0, "far obstacles do not steer")
	# A crowd pushes apart.
	var crowd := NpcNavigationRules.avoidance_vector(Vector3.ZERO, Vector3(0, 0, -1),
		[{"position": Vector3(0.4, 0, -0.6), "radius": 0.42}])
	check(crowd.x < 0.0, "avoidance moves away from a nearby person")
	# Unstuck detection and escape headings.
	check(NpcNavigationRules.is_stuck(true, 0.05, 1.0), "barely moving counts as stuck")
	check(not NpcNavigationRules.is_stuck(true, 1.2, 1.0), "moving well is not stuck")
	check(not NpcNavigationRules.is_stuck(false, 0.0, 2.0), "standing still on purpose is fine")
	check(not NpcNavigationRules.is_stuck(true, 0.0, 0.4), "short window is not stuck yet")
	var escape_a := NpcNavigationRules.unstuck_direction(Vector3(0, 0, -1), 2)
	var escape_b := NpcNavigationRules.unstuck_direction(Vector3(0, 0, -1), 3)
	check(escape_a.x * escape_b.x < 0.0,
		"escape side alternates so crowds do not sidestep together")
	check(escape_a.length() > 0.99 and escape_a.length() < 1.01,
		"escape direction is normalized")

func _test_aim_and_facing() -> void:
	# Camera yaw zero aims down -Z, yaw PI aims back toward +Z, which is
	# behind the starting camera. Attacks must follow either way.
	var forward := MovementRules.aim_direction(0.0, 0.0)
	check_near(forward.z, -1.0, "aim forward at yaw zero")
	var backward := MovementRules.aim_direction(PI, 0.0)
	check_near(backward.z, 1.0, "aim backward at yaw PI")
	var side := MovementRules.aim_direction(PI * 0.5, 0.0)
	check_near(side.x, -1.0, "aim sideways at yaw half PI")
	check_near(MovementRules.facing_yaw(Vector3(0, 0, -1)), 0.0, "facing -Z is yaw zero")
	check_near(absf(MovementRules.facing_yaw(Vector3(0, 0, 1))), PI,
		"facing +Z is yaw PI")
	# Wish direction follows the camera, including backward input.
	var wish_back := MovementRules.wish_direction(Vector2(0, 1), 0.0)
	check_near(wish_back.z, 1.0, "S key walks toward the camera at yaw zero")
	var wish_turned := MovementRules.wish_direction(Vector2(0, -1), PI)
	check_near(wish_turned.z, 1.0, "W walks +Z after turning the camera around")
	# Sword cone respects facing behind the starting camera.
	check(MovementRules.in_attack_cone(Vector3.ZERO, Vector3(0, 0, 1),
		Vector3(0, 0, 4), 6.5), "attack cone hits behind starting camera")
	check(not MovementRules.in_attack_cone(Vector3.ZERO, Vector3(0, 0, 1),
		Vector3(0, 0, -4), 6.5), "attack cone misses the opposite side")
	check(not MovementRules.in_attack_cone(Vector3.ZERO, Vector3(0, 0, 1),
		Vector3(0, 0, 40), 6.5), "attack cone respects reach")
	# Locomotion clips: strafe and backpedal only while aiming.
	check(MovementRules.locomotion_clip(true, Vector2(-1, 0), 4.0, false, false, false)
		== "StrafeLeft", "aim plus left strafes left")
	check(MovementRules.locomotion_clip(true, Vector2(1, 0), 4.0, false, false, false)
		== "StrafeRight", "aim plus right strafes right")
	check(MovementRules.locomotion_clip(true, Vector2(0, 1), 3.0, false, false, false)
		== "Backpedal", "aim plus back backpedals")
	check(MovementRules.locomotion_clip(false, Vector2(-1, 0), 7.0, false, false, false)
		== "Run", "free movement runs into its direction")
	check(MovementRules.locomotion_clip(true, Vector2.ZERO, 0.0, false, false, false)
		== "Idle", "aiming still settles legs to Idle")
	check(MovementRules.upper_overlay_clip(true, false, false, false) == "Aim",
		"aim lives on the upper body overlay")
	check(MovementRules.lower_locomotion_clip(true, Vector2.ZERO, false, false, "Run")
		== "Idle", "stopping while aiming does not walk in place")
	check(MovementRules.lower_locomotion_clip(false, Vector2(0.1, 0.1), false, false, "Walk")
		== "Idle", "actual velocity below stop threshold settles feet")
	check(MovementRules.lower_locomotion_clip(false, Vector2(0.3, 0.0), false, false, "Idle")
		== "Idle", "idle hysteresis ignores tiny drift")
	check(MovementRules.accelerate_horizontal(Vector3(4, 0, 0), Vector3.ZERO, 46.0, 0.1).length() < 0.01,
		"braking reaches a real stop")
	check(MovementRules.foot_plant_offset(0.2, -0.1, 1.0) > 0.29,
		"foot plant lifts a sunk sole to ground")
	check(MovementRules.blend_step(0.0, 1.0, 0.09, 0.18) == 0.5,
		"clip crossfade advances halfway in half its duration")
	check(MovementRules.locomotion_clip(false, Vector2.ZERO, 0.0, false, false, false)
		== "Idle", "standing uses Idle")
	check(MovementRules.locomotion_clip(false, Vector2(0, -1), 2.0, false, false, false)
		== "Walk", "slow movement walks")

func _test_pause_state() -> void:
	check(GameStateRules.pause_transition("playing", "pause") == "paused", "Esc pauses")
	check(GameStateRules.pause_transition("paused", "resume") == "playing", "resume plays")
	check(GameStateRules.pause_transition("playing", "toggle_pause") == "paused",
		"toggle pauses")
	check(GameStateRules.pause_transition("paused", "toggle_pause") == "playing",
		"toggle resumes")
	check(GameStateRules.pause_transition("menu", "pause") == "menu",
		"pause does nothing in the menu")
	check(GameStateRules.pause_transition("paused", "open_settings") == "settings",
		"settings open from pause")
	check(GameStateRules.pause_transition("menu", "start") == "loading",
		"new game goes through loading")
	check(GameStateRules.pause_transition("loading", "loaded") == "playing",
		"loading finishes into play")
	check(GameStateRules.pause_transition("paused", "quit_to_menu") == "menu",
		"quit to menu from pause")
	check(GameStateRules.pause_transition("playing", "finish") == "over",
		"finish ends the run")

func _test_radial_and_shortcuts() -> void:
	# Only keys 1 to 4 are shortcuts; the rest live on the wheel.
	check(WeaponData.shortcut_weapon_index(1) == 0, "key 1 is the first weapon")
	check(WeaponData.shortcut_weapon_index(4) == 3, "key 4 is the fourth weapon")
	check(WeaponData.shortcut_weapon_index(5) == -1, "key 5 is not a shortcut")
	check(WeaponData.shortcut_weapon_index(7) == -1, "key 7 is not a shortcut")
	check(WeaponData.shortcut_weapon_index(0) == -1, "key 0 is not a shortcut")
	# Wheel sectors: up is zero, clockwise after that, center is dead zone.
	check(RadialMath.radial_index(Vector2(0, -100), 11) == 0, "wheel up is sector 0")
	check(RadialMath.radial_index(Vector2(100, 0), 11) == 3, "wheel right sector")
	check(RadialMath.radial_index(Vector2(0, 100), 11) == 6, "wheel down sector")
	check(RadialMath.radial_index(Vector2(-100, 0), 11) == 8, "wheel left sector")
	check(RadialMath.radial_index(Vector2(3, -4), 11) == -1, "wheel center is dead zone")
	for i in 11:
		var offset := RadialMath.radial_offset_for_index(i, 11, 120.0)
		check(RadialMath.radial_index(offset, 11) == i,
			"wheel sector %d round trips" % i)

func _test_save_roundtrip() -> void:
	var state := {
		"version": GameStateRules.VERSION, "timer": 123.5, "weapon_index": 5,
		"ammo": [6, 40, 8, 5, 6, 9, 0], "player_hp": 72.0,
		"player_position": [3.5, 0.2, -40.0], "cam_yaw": 1.25,
		"monster_hp": 2100.0, "monster_position": [-2.0, 0.0, -60.0],
		"monster_state": "kneel", "staggers_done": 2, "leg_damage": 40.0,
		"destruction_percent": 23.4,
		"destructibles": {"building_3": 0.7, "tree_9": 1.0},
		"npc_casualties": 2, "npc_rescued": 3, "npc_escaped": 4,
		"npc_states": [{"position": [11.0, 0.1, 20.0], "state": "fallen",
			"counted": true}],
		"car_states": [{"position": [-4.4, 0.05, 10.0], "rotation_y": 0.5,
			"wrecked": true}],
	}
	var restored := SaveFormat.deserialize_run(SaveFormat.serialize_run(state))
	check(not restored.is_empty(), "save round trips through JSON")
	check_near(float(restored["timer"]), 123.5, "timer survives save")
	check(int(restored["weapon_index"]) == 5, "weapon survives save")
	check_near(float(restored["monster_hp"]), 2100.0, "monster HP survives")
	check(String(restored["monster_state"]) == "kneel", "monster state survives")
	check_near(float(restored["destruction_percent"]), 23.4,
		"destruction survives save")
	check(int(restored["npc_casualties"]) == 2, "casualties survive save")
	check(int(restored["npc_rescued"]) == 3, "rescued survive save")
	check(int(restored["npc_escaped"]) == 4, "escaped survive save")
	var pos := SaveFormat.array_to_vec3(restored["player_position"], Vector3.ZERO)
	check_near(pos.x, 3.5, "player position x survives")
	check_near(pos.z, -40.0, "player position z survives")
	var damage: Dictionary = restored["destructibles"]
	check_near(float(damage["building_3"]), 0.7, "entry damage survives")
	check(SaveFormat.deserialize_run("not json").is_empty(),
		"corrupt save loads as empty")
	check(SaveFormat.deserialize_run("[1,2]").is_empty(),
		"non dictionary save loads as empty")
	var clamped := SaveFormat.normalize_run({"weapon_index": 99, "player_hp": 500.0})
	check(int(clamped["weapon_index"]) == WeaponData.weapon_count() - 1,
		"weapon index clamps in save")
	check_near(float(clamped["player_hp"]), 100.0, "player HP clamps in save")

func _test_settings() -> void:
	var normalized := SettingsRules.normalize_settings({
		"master_volume": 2.0, "music_volume": -1.0, "sensitivity": 99.0,
		"quality": 7, "fullscreen": true,
	})
	check_near(float(normalized["master_volume"]), 1.0, "volume clamps high")
	check_near(float(normalized["music_volume"]), 0.0, "volume clamps low")
	check_near(float(normalized["sensitivity"]), 2.5, "sensitivity clamps")
	check(int(normalized["quality"]) == 2, "quality clamps")
	check(bool(normalized["fullscreen"]), "fullscreen survives")
	var defaults := SettingsRules.normalize_settings({})
	check(defaults.has("sfx_volume"), "missing settings get defaults")

func _test_touch_button_rects() -> void:
	# Right side button cluster on a 1280 by 720 landscape screen.
	var fire := Rect2(1130, 530, 112, 112)
	var weapon := Rect2(910, 600, 88, 88)
	var rects: Array = [fire, weapon]
	check(TouchController.point_in_rects(Vector2(1186, 586), rects),
		"touch starting on FIRE is claimed by the button")
	check(TouchController.point_in_rects(Vector2(954, 644), rects),
		"touch starting on WEAPON is claimed by the button")
	check(not TouchController.point_in_rects(Vector2(900, 300), rects),
		"empty right side still belongs to the camera drag")
	check(not TouchController.point_in_rects(Vector2(1186, 586), []),
		"no buttons means no button claim")

func _test_camera_collision_math() -> void:
	var pivot := Vector3(0, 1.6, 0)
	var desired := Vector3(0, 1.6, 5.7)
	check(MovementRules.camera_position_before_hit(pivot, desired,
		Vector3.ZERO, false) == desired,
		"camera keeps desired position with no hit")
	check(MovementRules.camera_position_before_hit(pivot, desired,
		Vector3(0, 1.6, 9.0), true) == desired,
		"camera ignores hits past the desired position")
	var pulled := MovementRules.camera_position_before_hit(pivot, desired,
		Vector3(0, 1.6, 3.0), true)
	check_near(pulled.z, 2.78, "camera stops one margin before the facade")
	check_near(pulled.x, 0.0, "camera pull back stays on the pivot ray")
	var tight := MovementRules.camera_position_before_hit(pivot, desired,
		Vector3(0, 1.6, 0.3), true)
	check_near(tight.z, 0.35, "camera keeps minimum distance from the head")
	var diagonal := MovementRules.camera_position_before_hit(pivot,
		Vector3(3.0, 1.6, 4.0), Vector3(1.5, 1.6, 2.0), true)
	check_near(diagonal.distance_to(pivot), 2.28,
		"diagonal camera pull back measures along the ray")


func _test_camera_framing() -> void:
	var far: Dictionary = MovementRules.monster_framing(90.0, 0.0, false)
	check_near(float(far["pullback"]), 0.0, "far monster keeps base camera")
	var near: Dictionary = MovementRules.monster_framing(18.0, 0.45, false)
	check(float(near["pullback"]) > 1.8, "close monster pulls camera back")
	check(float(near["fov_add"]) > 4.0, "close monster widens FOV")
	var aiming: Dictionary = MovementRules.monster_framing(18.0, 0.45, true)
	check(float(aiming["pullback"]) <= 0.55, "aiming pullback stays bounded")
	var shake_a := MovementRules.trauma_shake(0.8, 1.0)
	var shake_b := MovementRules.trauma_shake(0.8, 1.016)
	check(shake_a.length() > 0.001, "trauma shake moves the camera")
	check(shake_a.distance_to(shake_b) < 0.02,
		"trauma shake is smooth between frames")
	check(MovementRules.trauma_shake(0.0, 3.0) == Vector3.ZERO,
		"zero trauma means zero shake")
	check(MovementRules.stride_length(6.0) > MovementRules.stride_length(2.0),
		"stride length grows with speed")
