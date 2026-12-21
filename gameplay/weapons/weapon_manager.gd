class_name WeaponManager
extends Node

var audio_manager: Node
var hud_controller: Node
var player_combat: Node
var player_state: Node
var radial_wheel_node: Node
var touch_controller: Node

var event_bus: Node

func setup(dependencies: Dictionary) -> void:
	event_bus = dependencies.get("events")
	audio_manager = dependencies["audio"]
	hud_controller = dependencies["hud"]
	player_combat = dependencies["player_combat"]
	player_state = dependencies["player_state"]
	radial_wheel_node = dependencies["radial"]
	touch_controller = dependencies["touch"]

var weapon_index := 0
var fire_cooldown := 0.0
var ammo: Array = []
var reload_timer := 0.0
var sword_swing := 0.0
var holder_dip := 0.0

func _reset_ammo() -> void:
	ammo.clear()
	for i in WeaponData.weapon_count():
		ammo.append(int(WeaponData.weapon(i)["magazine"]))

func equip_weapon(index: int, silent: bool = false) -> void:
	weapon_index = clampi(index, 0, WeaponData.weapon_count() - 1)
	holder_dip = 1.0
	reload_timer = 0.0
	WeaponBase.build_weapon_visual(player_state.player_parts["weapon_holder"],
		String(WeaponData.weapon(weapon_index)["id"]))
	if not silent:
		audio_manager.play_sound("swap", -10.0)
	hud_controller._refresh_slots()
	if event_bus != null:
		event_bus.weapon_equipped.emit(weapon_index)

func _start_reload() -> void:
	var weapon := WeaponData.weapon(weapon_index)
	var magazine := int(weapon["magazine"])
	if magazine <= 0 or reload_timer > 0.0 or int(ammo[weapon_index]) >= magazine:
		return
	reload_timer = float(weapon["reload_time"])
	audio_manager.play_sound("reload", -8.0)

func _update_combat(delta: float) -> void:
	fire_cooldown = maxf(fire_cooldown - delta, 0.0)
	if reload_timer > 0.0:
		reload_timer -= delta
		if reload_timer <= 0.0:
			ammo[weapon_index] = int(WeaponData.weapon(weapon_index)["magazine"])
			audio_manager.play_sound("swap", -12.0, 1.2)
	if radial_wheel_node.radial_open:
		return
	var weapon := WeaponData.weapon(weapon_index)
	var trigger = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not touch_controller.touch_mode \
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	trigger = trigger or touch_controller.touch_fire \
		or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.35
	if trigger and fire_cooldown <= 0.0:
		var magazine := int(weapon["magazine"])
		if magazine > 0 and int(ammo[weapon_index]) <= 0:
			audio_manager.play_sound("empty", -8.0)
			fire_cooldown = 0.3
			_start_reload()
			return
		if reload_timer > 0.0:
			return
		fire_cooldown = float(weapon["fire_rate"])
		if magazine > 0:
			ammo[weapon_index] = int(ammo[weapon_index]) - 1
		player_combat._fire_weapon(weapon)
