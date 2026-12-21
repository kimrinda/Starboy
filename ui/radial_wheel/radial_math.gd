class_name RadialMath
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it directly.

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
