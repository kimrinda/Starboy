class_name Crosshair
extends Control

var scope := false
var hit_timer := 0.0
var hit_strong := false
var charge_fraction := 0.0
var charge_color := Color(0.6, 1.0, 0.55)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0

func show_hit(strong: bool = false) -> void:
	hit_timer = 0.28
	hit_strong = strong
	queue_redraw()


## Charge ring tightens around the crosshair as a held shot winds up.
## Bow green, railgun violet, sniper pale, sword white by caller color.
func set_charge(fraction: float, color: Color = Color(0.6, 1.0, 0.55)) -> void:
	var clamped := clampf(fraction, 0.0, 1.0)
	if absf(clamped - charge_fraction) > 0.01 or color != charge_color:
		charge_fraction = clamped
		charge_color = color
		queue_redraw()

func tick(delta: float) -> void:
	if hit_timer > 0.0:
		hit_timer = maxf(hit_timer - delta, 0.0)
		queue_redraw()

func set_scope(enabled: bool) -> void:
	if scope != enabled:
		scope = enabled
		queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	if scope:
		var radius := minf(size.x, size.y) * 0.42
		# Dark vignette outside the scope circle, drawn as four panels
		# plus a ring so the center stays perfectly clear.
		var dark := Color(0.0, 0.0, 0.0, 0.78)
		var strip := 8.0
		var y := 0.0
		while y < size.y:
			var dy := y + strip * 0.5 - center.y
			if absf(dy) >= radius:
				draw_rect(Rect2(0, y, size.x, strip), dark)
			else:
				var dx := sqrt(radius * radius - dy * dy)
				draw_rect(Rect2(0, y, center.x - dx, strip), dark)
				draw_rect(Rect2(center.x + dx, y, size.x - center.x - dx, strip), dark)
			y += strip
		draw_arc(center, radius, 0.0, TAU, 96, Color(0, 0, 0, 0.9), 5.0)
		draw_line(center + Vector2(-radius, 0), center + Vector2(radius, 0), Color(0, 0, 0, 0.85), 2.0)
		draw_line(center + Vector2(0, -radius), center + Vector2(0, radius), Color(0, 0, 0, 0.85), 2.0)
		for i in range(-3, 4):
			if i == 0:
				continue
			var offset := float(i) * radius * 0.16
			draw_line(center + Vector2(offset, -7), center + Vector2(offset, 7), Color(0, 0, 0, 0.8), 2.0)
			draw_line(center + Vector2(-7, offset), center + Vector2(7, offset), Color(0, 0, 0, 0.8), 2.0)
	else:
		var gap := 9.0
		var length := 18.0
		var shadow := Color(0, 0, 0, 0.75)
		var line := Color(1, 1, 1, 0.96)
		for spec in [[Vector2(-gap - length, 0), Vector2(-gap, 0)], [Vector2(gap, 0), Vector2(gap + length, 0)], [Vector2(0, -gap - length), Vector2(0, -gap)], [Vector2(0, gap), Vector2(0, gap + length)]]:
			draw_line(center + spec[0] + Vector2(1, 1), center + spec[1] + Vector2(1, 1), shadow, 5.0)
			draw_line(center + spec[0], center + spec[1], line, 3.0)
		draw_circle(center, 3.4, shadow)
		draw_circle(center, 2.4, Color(1.0, 0.82, 0.25, 1.0))
	if charge_fraction > 0.02 and not scope:
		var ring_radius := lerpf(46.0, 20.0, charge_fraction)
		var ring_color := charge_color
		ring_color.a = 0.35 + 0.6 * charge_fraction
		draw_arc(center, ring_radius, -PI * 0.5,
			-PI * 0.5 + TAU * charge_fraction, 48, ring_color, 3.5)
		if charge_fraction >= 0.99:
			draw_arc(center, ring_radius + 5.0, 0.0, TAU, 48,
				Color(1, 1, 1, 0.75), 2.0)
	if hit_timer > 0.0:
		var hit_t := clampf(hit_timer / 0.28, 0.0, 1.0)
		var color := Color(1.0, 0.35, 0.2, hit_t) if hit_strong \
			else Color(1, 1, 1, hit_t)
		var inner := lerpf(17.0, 10.0, hit_t)
		var outer := inner + lerpf(11.0, 7.0, hit_t)
		for dir in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			draw_line(center + dir * inner, center + dir * outer,
				color, 4.0 if hit_strong else 3.0)
