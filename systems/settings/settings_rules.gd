class_name SettingsRules
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it directly.

## Quality tiers: 0 low, 1 medium, 2 high. Android starts on low on first
## run so a mid range phone gets a smooth first impression; the player can
## raise it in Settings and that choice then persists. Desktop starts on
## medium. An existing settings file always wins over these defaults.
static func default_settings(platform_name: String = "") -> Dictionary:
	return {
		"settings_version": 2,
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
	result["settings_version"] = 2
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

# Android and desktop deliberately use different honest profiles. A
# stored Medium or High choice keeps its tier name after an update, but
# on Android it now means the phone profile below instead of inheriting
# desktop MSAA, glow, PSSM 4 shadows and a render floor that defeated
# the width cap. Render width is the contract: target for sustained
# play, temporary for a spike, emergency as the lowest governor step.
# There is no scale floor, so a floor can never defeat the width cap.
const QUALITY_PROFILES: Array = [
	{"shadow_distance": 55.0, "msaa": 0,
		"render_width_target": 1440.0, "render_width_temp": 1280.0,
		"render_width_emergency": 1080.0,
		"particle_scale": 0.45, "effect_cap": 34, "glow": false,
		"visibility_distance": 220.0, "lod_bias": 0.65,
		"positional_shadow_atlas": 512, "audio_voices": 16,
		"shadow_mode": 1, "shadow_split_1": 0.18,
		"shadow_split_2": 0.42, "shadow_split_3": 0.70,
		"shadow_bias": 0.055, "shadow_normal_bias": 0.65,
		"shadow_blur": 1.2, "shadow_atlas": 1024,
		"shadow_filter": 1, "reflection_probes": 0,
		"occlusion_culling": false, "cloud_coverage": 0.52,
		"wet_reflection_tier": 0, "npc_lod_distance": 80.0},
	{"shadow_distance": 80.0, "msaa": 0,
		"render_width_target": 1600.0, "render_width_temp": 1440.0,
		"render_width_emergency": 1280.0,
		"particle_scale": 0.70, "effect_cap": 50, "glow": false,
		"visibility_distance": 250.0, "lod_bias": 0.85,
		"positional_shadow_atlas": 512, "audio_voices": 24,
		"shadow_mode": 1, "shadow_split_1": 0.14,
		"shadow_split_2": 0.38, "shadow_split_3": 0.68,
		"shadow_bias": 0.04, "shadow_normal_bias": 0.55,
		"shadow_blur": 1.05, "shadow_atlas": 2048,
		"shadow_filter": 1, "reflection_probes": 0,
		"occlusion_culling": false, "cloud_coverage": 0.46,
		"wet_reflection_tier": 1, "npc_lod_distance": 110.0},
	{"shadow_distance": 115.0, "msaa": 2,
		"render_width_target": 1920.0, "render_width_temp": 1600.0,
		"render_width_emergency": 1440.0,
		"particle_scale": 0.90, "effect_cap": 70, "glow": true,
		"visibility_distance": 280.0, "lod_bias": 1.0,
		"positional_shadow_atlas": 1024, "audio_voices": 32,
		"shadow_mode": 1, "shadow_split_1": 0.12,
		"shadow_split_2": 0.36, "shadow_split_3": 0.66,
		"shadow_bias": 0.032, "shadow_normal_bias": 0.45,
		"shadow_blur": 0.9, "shadow_atlas": 2048,
		"shadow_filter": 2, "reflection_probes": 3,
		"occlusion_culling": false, "cloud_coverage": 0.42,
		"wet_reflection_tier": 2, "npc_lod_distance": 150.0},
]

const DESKTOP_QUALITY_PROFILES: Array = [
	{"shadow_distance": 55.0, "msaa": 0,
		"render_width_target": 1440.0, "render_width_temp": 1280.0,
		"render_width_emergency": 1080.0,
		"particle_scale": 0.45, "effect_cap": 34, "glow": false,
		"visibility_distance": 240.0, "lod_bias": 0.65,
		"positional_shadow_atlas": 512, "audio_voices": 16,
		"shadow_mode": 1, "shadow_split_1": 0.18,
		"shadow_split_2": 0.42, "shadow_split_3": 0.70,
		"shadow_bias": 0.055, "shadow_normal_bias": 0.65,
		"shadow_blur": 1.2, "shadow_atlas": 1024,
		"shadow_filter": 1, "reflection_probes": 0,
		"occlusion_culling": false, "cloud_coverage": 0.52,
		"wet_reflection_tier": 0, "npc_lod_distance": 90.0},
	{"shadow_distance": 100.0, "msaa": 2,
		"render_width_target": 1760.0, "render_width_temp": 1600.0,
		"render_width_emergency": 1440.0,
		"particle_scale": 0.75, "effect_cap": 56, "glow": true,
		"visibility_distance": 300.0, "lod_bias": 1.0,
		"positional_shadow_atlas": 1024, "audio_voices": 24,
		"shadow_mode": 2, "shadow_split_1": 0.08,
		"shadow_split_2": 0.22, "shadow_split_3": 0.48,
		"shadow_bias": 0.04, "shadow_normal_bias": 0.55,
		"shadow_blur": 1.05, "shadow_atlas": 2048,
		"shadow_filter": 2, "reflection_probes": 3,
		"occlusion_culling": true, "cloud_coverage": 0.46,
		"wet_reflection_tier": 1, "npc_lod_distance": 130.0},
	{"shadow_distance": 140.0, "msaa": 4,
		"render_width_target": 2240.0, "render_width_temp": 1920.0,
		"render_width_emergency": 1600.0,
		"particle_scale": 1.0, "effect_cap": 80, "glow": true,
		"visibility_distance": 360.0, "lod_bias": 1.25,
		"positional_shadow_atlas": 2048, "audio_voices": 32,
		"shadow_mode": 2, "shadow_split_1": 0.06,
		"shadow_split_2": 0.18, "shadow_split_3": 0.42,
		"shadow_bias": 0.032, "shadow_normal_bias": 0.45,
		"shadow_blur": 0.9, "shadow_atlas": 2048,
		"shadow_filter": 3, "reflection_probes": 5,
		"occlusion_culling": true, "cloud_coverage": 0.42,
		"wet_reflection_tier": 2, "npc_lod_distance": 170.0},
]

static func quality_profile(quality: int,
		platform_name: String = "") -> Dictionary:
	var profiles := QUALITY_PROFILES if platform_name == "Android" \
		else DESKTOP_QUALITY_PROFILES
	return profiles[clampi(quality, 0, profiles.size() - 1)]


static func governor_width(profile: Dictionary, level: int) -> float:
	match clampi(level, 0, 2):
		1:
			return float(profile.get("render_width_temp", 1440.0))
		2:
			return float(profile.get("render_width_emergency", 1280.0))
		_:
			return float(profile.get("render_width_target", 1600.0))


static func governor_level_name(level: int) -> String:
	return ["TARGET", "TEMP", "EMERGENCY"][clampi(level, 0, 2)]


## Width based render scale. The selected governor width always wins;
## a viewport narrower than the width renders native and is never
## upscaled past 1.0.
static func render_scale(profile: Dictionary, viewport_width: float,
		level: int = 0) -> float:
	return minf(1.0, governor_width(profile, level)
		/ maxf(viewport_width, 1.0))


static func governor_state_new() -> Dictionary:
	return {
		"level": 0, "ema_ms": 16.7, "cpu_ema_ms": 8.0,
		"slow_s": 0.0, "severe_s": 0.0, "fast_s": 0.0,
		"cooldown_s": 0.0, "grace_s": 1.5, "backoff_s": 6.0,
		"since_rise_s": 999.0, "rise_age_s": 999.0,
	}


## Discrete three level governor. Few large render target changes beat
## many small reallocations. Frame EMA decides drops; CPU headroom is
## also required for rises because a vsync locked 60 FPS frame is
## always 16.7 ms and can never prove headroom by itself. Menu and
## pause freeze the level and reset accumulators, so cheap menu frames
## cannot raise the scale before gameplay starts.
static func governor_step(state: Dictionary, frame_ms: float,
		cpu_ms: float, delta: float, playing: bool) -> Dictionary:
	var next := state.duplicate()
	if delta <= 0.0:
		return next
	var sample_ms := clampf(frame_ms, 0.0, 50.0)
	var alpha := 1.0 - exp(-delta / 0.30)
	next["ema_ms"] = lerpf(float(next.get("ema_ms", 16.7)), sample_ms, alpha)
	next["cpu_ema_ms"] = lerpf(float(next.get("cpu_ema_ms", 8.0)),
		clampf(cpu_ms, 0.0, 50.0), alpha)
	next["since_rise_s"] = float(next.get("since_rise_s", 999.0)) + delta
	next["rise_age_s"] = float(next.get("rise_age_s", 999.0)) + delta
	next["cooldown_s"] = maxf(float(next.get("cooldown_s", 0.0)) - delta, 0.0)
	if float(next["rise_age_s"]) >= 20.0:
		next["backoff_s"] = 6.0
	if not playing:
		next["slow_s"] = 0.0
		next["severe_s"] = 0.0
		next["fast_s"] = 0.0
		next["grace_s"] = maxf(float(next.get("grace_s", 0.0)), 0.75)
		return next
	if float(next.get("grace_s", 0.0)) > 0.0:
		next["grace_s"] = maxf(float(next["grace_s"]) - delta, 0.0)
		next["slow_s"] = 0.0
		next["severe_s"] = 0.0
		next["fast_s"] = 0.0
		return next
	var ema := float(next["ema_ms"])
	var level := clampi(int(next.get("level", 0)), 0, 2)
	if ema > 28.0:
		next["severe_s"] = float(next.get("severe_s", 0.0)) + delta
	else:
		next["severe_s"] = 0.0
	if ema > 20.0:
		next["slow_s"] = float(next.get("slow_s", 0.0)) + delta
	else:
		next["slow_s"] = 0.0
	if ema <= 17.2 and float(next["cpu_ema_ms"]) <= 11.0:
		next["fast_s"] = float(next.get("fast_s", 0.0)) + delta
	else:
		next["fast_s"] = 0.0
	var dropped := false
	if level < 2 and float(next["severe_s"]) >= 0.25:
		level = 2
		dropped = true
	elif level < 2 and float(next["slow_s"]) >= 0.45 \
			and float(next["cooldown_s"]) <= 0.0:
		level += 1
		dropped = true
	if dropped:
		if float(next["since_rise_s"]) < 10.0:
			next["backoff_s"] = minf(float(next.get("backoff_s", 6.0)) * 2.0,
				30.0)
		next["level"] = level
		next["slow_s"] = 0.0
		next["severe_s"] = 0.0
		next["fast_s"] = 0.0
		next["cooldown_s"] = 1.2
		next["rise_age_s"] = 999.0
		return next
	if level > 0 and float(next["fast_s"]) >= float(next.get("backoff_s", 6.0)):
		next["level"] = level - 1
		next["fast_s"] = 0.0
		next["slow_s"] = 0.0
		next["severe_s"] = 0.0
		next["cooldown_s"] = 1.2
		next["since_rise_s"] = 0.0
		next["rise_age_s"] = 0.0
	return next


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
