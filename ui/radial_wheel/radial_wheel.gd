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
		names.append(String(WeaponData.weapon(i).get("short_name", WeaponData.weapon(i)["name"])))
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
	var radius := minf(size.x, size.y) * 0.36
	var count := weapon_names.size()
	var sector := TAU / float(count)
	# Dim backdrop disc.
	draw_circle(center, radius + 64.0, Color(0.03, 0.05, 0.1, 0.78))
	draw_arc(center, radius + 64.0, 0.0, TAU, 88, Color(1, 1, 1, 0.35), 2.0)
	draw_arc(center, radius - 62.0, 0.0, TAU, 88, Color(1, 1, 1, 0.25), 2.0)
	var font := get_theme_default_font()
	for i in count:
		# Angle zero is up in wheel space, draw_arc starts at +X axis.
		var mid := sector * float(i)
		var start := mid - sector * 0.5 - PI * 0.5
		var end := mid + sector * 0.5 - PI * 0.5
		var is_highlight := i == highlighted
		var is_current := i == current
		var locked: bool = weapon_manager != null and weapon_manager.has_method("is_unlocked") and not weapon_manager.is_unlocked(i)
		var weapon_color: Color = WeaponData.weapon(i)["color"]
		var color := Color(1.0, 0.78, 0.25, 0.95) if is_highlight else \
			Color(0.45, 0.85, 1.0, 0.85) if is_current else \
			Color(0.45, 0.45, 0.5, 0.35) if locked else Color(weapon_color, 0.62)
		draw_arc(center, radius, start + 0.035, end - 0.035, 24, color,
			36.0 if is_highlight else 24.0)
		var offset := Vector2(sin(mid), -cos(mid)) * (radius + 34.0)
		var text := String(weapon_names[i])
		var font_size := 15 if count > 8 else 17
		var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER,
			-1, font_size)
		draw_string(font, center + offset - Vector2(text_size.x * 0.5, -5.0),
			text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size,
			Color(1.0, 0.9, 0.55) if is_highlight else \
			Color(0.62, 0.62, 0.66) if locked else Color.WHITE)
		var ammo_text := "LOCKED" if locked else ""
		if not locked and weapon_manager != null and i < weapon_manager.ammo.size():
			ammo_text = "INF" if int(WeaponData.weapon(i)["magazine"]) <= 0 else "%d/%d" % [int(weapon_manager.ammo[i]), int(weapon_manager.reserve_ammo[i])]
		if ammo_text != "":
			var ammo_size := font.get_string_size(ammo_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
			draw_string(font, center + offset + Vector2(-ammo_size.x * 0.5, 19.0),
				ammo_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 11,
				Color(1.0, 0.55, 0.45) if locked else Color(1, 1, 1, 0.72))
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
	var center_sub := ""
	if highlighted >= 0 and highlighted < count:
		var highlighted_weapon := WeaponData.weapon(highlighted)
		center_text = String(highlighted_weapon["name"])
		center_sub = String(highlighted_weapon.get("role", ""))
		if weapon_manager != null and weapon_manager.has_method("is_unlocked") and not weapon_manager.is_unlocked(highlighted):
			center_sub = "Locked. Earn it at a reward choice."
	var center_size := font.get_string_size(center_text,
		HORIZONTAL_ALIGNMENT_CENTER, -1, 24)
	draw_string(font, center - Vector2(center_size.x * 0.5, 2.0), center_text,
		HORIZONTAL_ALIGNMENT_CENTER, -1, 24, Color(1.0, 0.92, 0.6))
	if center_sub != "":
		var sub_size := font.get_string_size(center_sub, HORIZONTAL_ALIGNMENT_CENTER, -1, 14)
		draw_string(font, center + Vector2(-sub_size.x * 0.5, 26.0), center_sub,
			HORIZONTAL_ALIGNMENT_CENTER, -1, 14, Color(1, 1, 1, 0.78))
