extends Control
## Weapon radial wheel. Sector zero is up and sectors run clockwise,
## matching GameRules.radial_index. Drawn with arcs so it stays crisp at
## any resolution, with weapon names placed around the ring.

var weapon_names: Array = []
var highlighted := -1
var current := 0


func setup(names: Array, current_index: int) -> void:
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
	draw_circle(center, radius + 64.0, Color(0.03, 0.05, 0.1, 0.72))
	draw_arc(center, radius + 64.0, 0.0, TAU, 72, Color(1, 1, 1, 0.35), 2.0)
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
		var offset := Vector2(sin(mid), -cos(mid)) * (radius + 34.0)
		var text := String(weapon_names[i])
		var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER,
			-1, 19)
		draw_string(font, center + offset - Vector2(text_size.x * 0.5, -6.0),
			text, HORIZONTAL_ALIGNMENT_CENTER, -1, 19,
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
