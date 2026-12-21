class_name SettingsRules
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it directly.

static func default_settings() -> Dictionary:
	return {
		"master_volume": 0.9,
		"music_volume": 0.55,
		"sfx_volume": 0.9,
		"sensitivity": 1.0,
		"quality": 1, # 0 low, 1 medium, 2 high
		"fullscreen": false,
	}

static func normalize_settings(raw: Dictionary) -> Dictionary:
	var result := default_settings()
	for key in result.keys():
		if raw.has(key):
			result[key] = raw[key]
	for key in ["master_volume", "music_volume", "sfx_volume"]:
		result[key] = clampf(float(result[key]), 0.0, 1.0)
	result["sensitivity"] = clampf(float(result["sensitivity"]), 0.25, 2.5)
	result["quality"] = clampi(int(result["quality"]), 0, 2)
	result["fullscreen"] = bool(result["fullscreen"])
	return result


# --- Save game --------------------------------------------------------------
# A run save is a plain dictionary so it round trips through JSON on disk.

const QUALITY_PROFILES: Array = [
	{"shadow_distance": 95.0, "msaa": 0, "scaling": 0.78,
		"particle_scale": 0.45, "effect_cap": 34, "glow": false},
	{"shadow_distance": 150.0, "msaa": 2, "scaling": 0.92,
		"particle_scale": 0.75, "effect_cap": 56, "glow": true},
	{"shadow_distance": 200.0, "msaa": 4, "scaling": 1.0,
		"particle_scale": 1.0, "effect_cap": 80, "glow": true},
]

static func quality_profile(quality: int) -> Dictionary:
	return QUALITY_PROFILES[clampi(quality, 0, QUALITY_PROFILES.size() - 1)]


# --- Hitscan blocking -----------------------------------------------------------
## Nearest distance along a ray to any axis aligned box, or -1 when the ray
## misses every box. Boxes are dictionaries with center and size Vector3s.
## This is what stops hitscan and tracers at building facades.
