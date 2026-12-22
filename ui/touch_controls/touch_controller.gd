class_name TouchController
extends Control

var game_manager: Node
var player_state: Node
var radial_wheel_node: Node
var settings_manager: Node
var game_state: Node

func setup(dependencies: Dictionary) -> void:
	game_manager = dependencies["manager"]
	player_state = dependencies["player_state"]
	radial_wheel_node = dependencies["radial"]
	settings_manager = dependencies["settings"]
	game_state = dependencies["state"]

var touch_aim := false
var touch_fire := false
var touch_jump := false
var touch_dash := false
var touch_root: Control
var joystick_base: Panel
var joystick_knob: Panel
var joystick_vector := Vector2.ZERO
var joystick_touch_id := -1
var camera_touch_id := -1
var touch_mode := false
var touch_buttons: Array = []

func set_touch_mode(enabled: bool) -> void:
	touch_mode = enabled
	if touch_root != null:
		touch_root.visible = enabled and game_state.state == "playing"
	if enabled:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _touch_button(parent: Control, text: String, pos: Vector2,
		size: Vector2, anchor: int = Control.PRESET_BOTTOM_RIGHT) -> Button:
	var button := Button.new()
	button.text = text
	button.set_anchors_preset(anchor, false)
	button.offset_left = pos.x
	button.offset_top = pos.y
	button.offset_right = pos.x + size.x
	button.offset_bottom = pos.y + size.y
	button.custom_minimum_size = size
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 16)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.1, 0.18, 0.45)
	style.border_color = Color(1, 1, 1, 0.5)
	style.set_border_width_all(2)
	style.set_corner_radius_all(int(size.x * 0.5))
	button.add_theme_stylebox_override("normal", style)
	var pressed := style.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(1.0, 0.75, 0.25, 0.55)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover", style)
	parent.add_child(button)
	touch_buttons.append(button)
	return button


## True when a screen point lands inside any of the given rects. Pure
## so the button versus camera split can be tested headless.
static func point_in_rects(point: Vector2, rects: Array) -> bool:
	for rect in rects:
		if (rect as Rect2).has_point(point):
			return true
	return false


## True when a touch starts on a HUD button such as FIRE, AIM, JUMP,
## DASH, WEAPON or pause. GameManager forwards screen touches from
## _input, which runs before GUI button handling, so without this
## check a press on a right side button also claimed the camera drag
## and rotating the view fought the button hold.
func _is_on_touch_button(screen_pos: Vector2) -> bool:
	var rects: Array = []
	for button in touch_buttons:
		if is_instance_valid(button) and (button as Button).is_visible_in_tree():
			rects.append((button as Button).get_global_rect())
	return point_in_rects(screen_pos, rects)

func _build_touch_controls(root: Control) -> void:
	touch_root = Control.new()
	touch_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	touch_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(touch_root)
	joystick_base = Panel.new()
	joystick_base.set_anchors_preset(Control.PRESET_BOTTOM_LEFT, false)
	joystick_base.offset_left = 34.0
	joystick_base.offset_top = -190.0
	joystick_base.offset_right = 184.0
	joystick_base.offset_bottom = -40.0
	joystick_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var base_style := StyleBoxFlat.new()
	base_style.bg_color = Color(0.05, 0.1, 0.18, 0.35)
	base_style.border_color = Color(1, 1, 1, 0.4)
	base_style.set_border_width_all(2)
	base_style.set_corner_radius_all(75)
	joystick_base.add_theme_stylebox_override("panel", base_style)
	touch_root.add_child(joystick_base)
	joystick_knob = Panel.new()
	joystick_knob.size = Vector2(62, 62)
	joystick_knob.position = Vector2(44, 44)
	joystick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var knob_style := StyleBoxFlat.new()
	knob_style.bg_color = Color(1, 1, 1, 0.45)
	knob_style.set_corner_radius_all(31)
	joystick_knob.add_theme_stylebox_override("panel", knob_style)
	joystick_base.add_child(joystick_knob)
	var fire := _touch_button(touch_root, "FIRE", Vector2(-150, -190), Vector2(112, 112))
	fire.button_down.connect(func() -> void: touch_fire = true)
	fire.button_up.connect(func() -> void: touch_fire = false)
	var jump := _touch_button(touch_root, "JUMP", Vector2(-268, -140), Vector2(84, 84))
	jump.button_down.connect(func() -> void: touch_jump = true)
	var dash := _touch_button(touch_root, "DASH", Vector2(-240, -248), Vector2(84, 84))
	dash.button_down.connect(func() -> void: touch_dash = true)
	var aim := _touch_button(touch_root, "AIM", Vector2(-140, -300), Vector2(76, 76))
	aim.button_down.connect(func() -> void: touch_aim = not touch_aim)
	# Hold to open the radial wheel, drag to a weapon, release to equip.
	var weapon_button := _touch_button(touch_root, "WEAPON",
		Vector2(-370, -120), Vector2(88, 88))
	weapon_button.button_down.connect(func() -> void:
		if game_state.state == "playing":
			radial_wheel_node._open_radial(true))
	weapon_button.button_up.connect(func() -> void:
		if radial_wheel_node.radial_open and radial_wheel_node.radial_touch:
			radial_wheel_node._close_radial(true))
	var pause := _touch_button(touch_root, "II", Vector2(-84, 14), Vector2(64, 64),
		Control.PRESET_TOP_RIGHT)
	pause.button_down.connect(func() -> void: game_manager._set_paused(true))

func _handle_touch(event: InputEventScreenTouch) -> void:
	if game_state.state != "playing":
		return
	if not touch_mode:
		set_touch_mode(true)
	var viewport := get_viewport().get_visible_rect().size
	if event.pressed:
		if radial_wheel_node.radial_open:
			radial_wheel_node.radial_offset = event.position - viewport * 0.5
			radial_wheel_node._update_radial_highlight()
		elif _is_on_touch_button(event.position):
			# The button owns this touch. Claiming it for the joystick
			# or camera as well made drags starting on FIRE, AIM, JUMP,
			# DASH or WEAPON rotate the camera while held.
			pass
		elif event.position.x < viewport.x * 0.42 and event.position.y > viewport.y * 0.35 \
				and joystick_touch_id == -1:
			joystick_touch_id = event.index
			_update_joystick(event.position)
		elif event.position.x >= viewport.x * 0.42 and camera_touch_id == -1:
			camera_touch_id = event.index
	else:
		if event.index == joystick_touch_id:
			joystick_touch_id = -1
			joystick_vector = Vector2.ZERO
			joystick_knob.position = Vector2(44, 44)
		if event.index == camera_touch_id:
			camera_touch_id = -1

func _handle_drag(event: InputEventScreenDrag) -> void:
	if radial_wheel_node.radial_open and radial_wheel_node.radial_touch:
		var viewport := get_viewport().get_visible_rect().size
		radial_wheel_node.radial_offset = event.position - viewport * 0.5
		radial_wheel_node._update_radial_highlight()
	elif event.index == joystick_touch_id:
		_update_joystick(event.position)
	elif event.index == camera_touch_id:
		var sensitivity := float(settings_manager.settings["sensitivity"])
		player_state.cam_yaw -= event.relative.x * 0.005 * sensitivity
		player_state.cam_pitch = clampf(player_state.cam_pitch - event.relative.y * 0.004 * sensitivity,
			-0.95, 1.05)

func _update_joystick(screen_pos: Vector2) -> void:
	var center := joystick_base.global_position + joystick_base.size * 0.5
	var offset := screen_pos - center
	var max_radius := 52.0
	if offset.length() > max_radius:
		offset = offset.normalized() * max_radius
	joystick_vector = offset / max_radius
	joystick_knob.position = Vector2(44, 44) + offset


# --- Menus ---------------------------------------------------------------------------------
