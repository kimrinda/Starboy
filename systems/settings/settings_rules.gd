class_name SettingsRules
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it directly.

## Quality tiers: 0 low, 1 medium, 2 high. Android starts on low on first
## run so a mid range phone gets a smooth first impression; the player can
## raise it in Settings and that choice then persists. Desktop starts on
## medium. An existing settings file always wins over these defaults.
static func default_settings(platform_name: String = "") -> Dictionary:
	return {
		"master_volume": 0.9,
		"music_volume": 0.30,
		"sfx_volume": 0.9,
		"ambience_volume": 0.7,
		"sensitivity": 1.0,
		"quality": 0 if platform_name == "Android" else 1,
		"fullscreen": false,
		"performance_overlay": false,
		"audio_safe_mode": platform_name == "Android",
		# Ambient Only / Music Off: city ambience and SFX stay, the
		# music stem stops. Persisted like every other setting.
		"ambient_only": false,
	}

static func _number(value: Variant, fallback: float) -> float:
	if value is int or value is float:
		var number := float(value)
		return number if is_finite(number) else fallback
	return fallback

static func normalize_settings(raw: Dictionary,
		platform_name: String = "") -> Dictionary:
	var result := default_settings(platform_name)
	for key in result.keys():
		if raw.has(key):
			result[key] = raw[key]
	for key in ["master_volume", "music_volume", "sfx_volume",
			"ambience_volume"]:
		result[key] = clampf(_number(result[key],
			float(default_settings(platform_name)[key])), 0.0, 1.0)
	result["sensitivity"] = clampf(_number(result["sensitivity"], 1.0),
		0.25, 2.5)
	result["quality"] = clampi(int(_number(result["quality"],
		float(default_settings(platform_name)["quality"]))), 0, 2)
	result["fullscreen"] = bool(result["fullscreen"]) \
		if result["fullscreen"] is bool else false
	result["performance_overlay"] = bool(result["performance_overlay"]) \
		if result["performance_overlay"] is bool else false
	result["audio_safe_mode"] = bool(result["audio_safe_mode"]) \
		if result["audio_safe_mode"] is bool else platform_name == "Android"
	result["ambient_only"] = bool(result["ambient_only"]) \
		if result["ambient_only"] is bool else false
	return result


# --- Quality profiles ---------------------------------------------------------
# One profile drives render scale, shadows, particles, effect caps, MSAA,
# visibility range and mesh LOD bias together, so the tiers stay coherent.
# visibility_distance is applied to GeometryInstance3D visibility ranges by
# SettingsManager; lod_bias below 1 swaps to cheaper mesh LODs sooner.

const QUALITY_PROFILES: Array = [
	{"shadow_distance": 80.0, "msaa": 0, "scaling": 0.78,
		"particle_scale": 0.45, "effect_cap": 34, "glow": false,
		"visibility_distance": 340.0, "lod_bias": 0.65,
		"positional_shadow_atlas": 512, "audio_voices": 16,
		"shadow_mode": 1, "shadow_split_1": 0.14,
		"shadow_split_2": 0.36, "shadow_split_3": 0.62,
		"shadow_bias": 0.055, "shadow_normal_bias": 0.85,
		"shadow_blur": 1.35, "shadow_atlas": 1024,
		"shadow_filter": 1, "reflection_probes": 0,
		"occlusion_culling": false, "cloud_coverage": 0.52,
		"max_render_width": 1440.0, "scale_floor": 0.68,
		"wet_reflection_tier": 0, "npc_lod_distance": 95.0},
	{"shadow_distance": 120.0, "msaa": 2, "scaling": 0.92,
		"particle_scale": 0.75, "effect_cap": 56, "glow": true,
		"visibility_distance": 560.0, "lod_bias": 1.0,
		"positional_shadow_atlas": 1024, "audio_voices": 24,
		"shadow_mode": 2, "shadow_split_1": 0.08,
		"shadow_split_2": 0.22, "shadow_split_3": 0.48,
		"shadow_bias": 0.04, "shadow_normal_bias": 0.65,
		"shadow_blur": 1.15, "shadow_atlas": 2048,
		"shadow_filter": 2, "reflection_probes": 3,
		"occlusion_culling": true, "cloud_coverage": 0.46,
		"max_render_width": 1760.0, "scale_floor": 0.78,
		"wet_reflection_tier": 1, "npc_lod_distance": 135.0},
	{"shadow_distance": 170.0, "msaa": 4, "scaling": 1.0,
		"particle_scale": 1.0, "effect_cap": 80, "glow": true,
		"visibility_distance": 900.0, "lod_bias": 1.5,
		"positional_shadow_atlas": 2048, "audio_voices": 32,
		"shadow_mode": 2, "shadow_split_1": 0.06,
		"shadow_split_2": 0.18, "shadow_split_3": 0.42,
		"shadow_bias": 0.032, "shadow_normal_bias": 0.5,
		"shadow_blur": 0.9, "shadow_atlas": 2048,
		"shadow_filter": 3, "reflection_probes": 5,
		"occlusion_culling": true, "cloud_coverage": 0.42,
		"max_render_width": 2240.0, "scale_floor": 0.86,
		"wet_reflection_tier": 2, "npc_lod_distance": 180.0},
]

static func quality_profile(quality: int) -> Dictionary:
	return QUALITY_PROFILES[clampi(quality, 0, QUALITY_PROFILES.size() - 1)]


## Width capped render scale. The profile scale is the ceiling, the
## width cap stops wide phones and 4K desktops paying for pixels the
## avenue does not need, and the floor keeps signs and facades from
## collapsing into a soft low resolution read.
static func render_scale(profile: Dictionary, viewport_width: float) -> float:
	var ceiling := float(profile.get("scaling", 0.92))
	var cap := float(profile.get("max_render_width", 1760.0))
	var floor_scale := float(profile.get("scale_floor", 0.68))
	var width_scale := cap / maxf(viewport_width, 1.0)
	return clampf(minf(ceiling, width_scale), floor_scale, ceiling)


## Frame stability governor step. Drops are fast, rises are slow, and
## the result never leaves the profile floor and width cap ceiling.
static func adaptive_scale(profile: Dictionary, viewport_width: float,
		current_scale: float, frame_ms_ema: float,
		slow_seconds: float, fast_seconds: float) -> float:
	var ceiling := render_scale(profile, viewport_width)
	var floor_scale := float(profile.get("scale_floor", 0.68))
	var next := clampf(current_scale, floor_scale, ceiling)
	if frame_ms_ema > 20.0 and slow_seconds >= 0.45:
		next -= 0.06
	elif frame_ms_ema < 13.5 and fast_seconds >= 4.0:
		next += 0.02
	return clampf(next, floor_scale, ceiling)


## Aspect compensated vertical FOV. Preserves the 16:9 horizontal
## framing, narrows ultrawide edge stretch, and widens narrow views,
## all inside a six degree guardrail.
static func fov_for_aspect(aspect: float, reference_fov: float = 68.0) -> float:
	var safe_aspect := clampf(aspect, 0.8, 2.6)
	var reference_aspect := 16.0 / 9.0
	var half_horizontal_tan := tan(deg_to_rad(reference_fov) * 0.5) \
		* reference_aspect
	var vertical := rad_to_deg(2.0 * atan(half_horizontal_tan / safe_aspect))
	return clampf(vertical, reference_fov - 6.0, reference_fov + 6.0)
