class_name RadialWheel
extends Control


var weapon_manager: Node

func setup(dependencies: Dictionary) -> void:
	weapon_manager = dependencies["weapons"]

var radial_open := false
var radial_offset := Vector2.ZERO
var radial_touch := false

func _open_radial(from_touch: bool) -> void:
	radial_open = true
	radial_touch = from_touch
	radial_offset = Vector2.ZERO
	var names: Array = []
	for i in WeaponData.weapon_count():
		names.append(String(WeaponData.weapon(i)["name"]))
	setup_wheel(names, weapon_manager.weapon_index)
	visible = true

func _update_radial_highlight() -> void:
	var index := RadialMath.radial_index(radial_offset, WeaponData.weapon_count())
	set_highlighted(index if index >= 0 else weapon_manager.weapon_index)

func _close_radial(equip: bool) -> void:
	if not radial_open:
		return
	var index := RadialMath.radial_index(radial_offset, WeaponData.weapon_count())
	radial_open = false
	radial_touch = false
	visible = false
	if equip and index >= 0:
		weapon_manager.equip_weapon(index)

var weapon_names: Array = []
var highlighted := -1
var current := 0


func setup_wheel(names: Array, current_index: int) -> void:
	weapon_names = names
	current = current_index
	highlighted = current_index
	queue_redraw()


func set_highlighted(index: int) -> void:
	if highlighted != index:
		highlighted = index
		queue_redraw()


func _draw() -> void:
	if weapon_names.is_empty():
		return
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.34
	var count := weapon_names.size()
	var sector := TAU / float(count)
	# Dim backdrop disc.
	draw_circle(center, radius + 58.0, Color(0.03, 0.05, 0.1, 0.72))
	draw_arc(center, radius + 58.0, 0.0, TAU, 72, Color(1, 1, 1, 0.35), 2.0)
	draw_arc(center, radius - 58.0, 0.0, TAU, 72, Color(1, 1, 1, 0.25), 2.0)
	var font := get_theme_default_font()
	for i in count:
		# Angle zero is up in wheel space, draw_arc starts at +X axis.
		var mid := sector * float(i)
		var start := mid - sector * 0.5 - PI * 0.5
		var end := mid + sector * 0.5 - PI * 0.5
		var is_highlight := i == highlighted
		var is_current := i == current
		var color := Color(1.0, 0.78, 0.25, 0.95) if is_highlight else \
			Color(0.45, 0.85, 1.0, 0.8) if is_current else Color(1, 1, 1, 0.4)
		draw_arc(center, radius, start + 0.03, end - 0.03, 24, color,
			34.0 if is_highlight else 22.0)
		var offset := Vector2(sin(mid), -cos(mid)) * (radius + 30.0)
		var text := String(weapon_names[i])
		var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER,
			-1, 17)
		draw_string(font, center + offset - Vector2(text_size.x * 0.5, -6.0),
			text, HORIZONTAL_ALIGNMENT_CENTER, -1, 17,
			Color(1.0, 0.9, 0.55) if is_highlight else Color.WHITE)
		if i < 4:
			var key_text := str(i + 1)
			var key_size := font.get_string_size(key_text,
				HORIZONTAL_ALIGNMENT_CENTER, -1, 15)
			var key_offset := Vector2(sin(mid), -cos(mid)) * (radius - 34.0)
			draw_string(font, center + key_offset - Vector2(key_size.x * 0.5, -5.0),
				key_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 15,
				Color(1, 1, 1, 0.75))
	# Center label shows the highlighted weapon or the release hint.
	var center_text := "Release to equip"
	if highlighted >= 0 and highlighted < count:
		center_text = String(weapon_names[highlighted])
	var center_size := font.get_string_size(center_text,
		HORIZONTAL_ALIGNMENT_CENTER, -1, 24)
	draw_string(font, center - Vector2(center_size.x * 0.5, -8.0), center_text,
		HORIZONTAL_ALIGNMENT_CENTER, -1, 24, Color(1.0, 0.92, 0.6))
