class_name SettingsManager
extends Node


const SETTINGS_PATH := "user://settings.cfg"
var environment_generator: Node
var game_state: Node

func setup(dependencies: Dictionary) -> void:
	environment_generator = dependencies["environment"]
	game_state = dependencies["state"]
	if not _resize_connected and get_tree() != null:
		get_tree().root.size_changed.connect(_apply_render_scale)
		_resize_connected = true

var settings: Dictionary = SettingsRules.default_settings(OS.get_name())
var setting_controls: Dictionary = {}
## Live quality values other modules can read without reaching into the
## settings dictionary. Also mirrored into game_state metadata.
var current_visibility_distance := 560.0
var current_lod_bias := 1.0
var _applied_quality := -1
var _adaptive_scale := -1.0
var _frame_ms_ema := 16.7
var _slow_seconds := 0.0
var _fast_seconds := 0.0
var _resize_connected := false

func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		var raw := {}
		var defaults := SettingsRules.default_settings(OS.get_name())
		for key in defaults.keys():
			raw[key] = config.get_value("settings", key, defaults[key])
		settings = SettingsRules.normalize_settings(raw, OS.get_name())
	else:
		# First run: Android starts on low quality, desktop on medium.
		# Persist immediately so the choice is stable and visible in the
		# settings screen instead of being recomputed every launch.
		settings = SettingsRules.default_settings(OS.get_name())
		_save_settings()

func is_ambient_only() -> bool:
	return bool(settings.get("ambient_only", false))


func _save_settings() -> void:
	var config := ConfigFile.new()
	for key in settings.keys():
		config.set_value("settings", key, settings[key])
	config.save(SETTINGS_PATH)

func _apply_settings() -> void:
	# Ambient Only silences the Music bus without erasing the saved
	# music volume, so turning it back off restores the slider value.
	var ambient_only := bool(settings.get("ambient_only", false))
	var volumes := {
		"Master": float(settings["master_volume"]),
		"Music": 0.0 if ambient_only else float(settings["music_volume"]),
		"SFX": float(settings["sfx_volume"]),
		"Ambience": float(settings.get("ambience_volume", 0.7)),
	}
	for bus_name in volumes.keys():
		var index := AudioServer.get_bus_index(bus_name)
		if index >= 0:
			var value: float = volumes[bus_name]
			AudioServer.set_bus_volume_db(index,
				linear_to_db(maxf(value, 0.001)))
			AudioServer.set_bus_mute(index, value <= 0.01)
	var quality := int(settings["quality"])
	var profile := SettingsRules.quality_profile(quality)
	game_state.particle_scale = float(profile["particle_scale"])
	game_state.effect_cap = int(profile["effect_cap"])
	current_visibility_distance = float(profile["visibility_distance"])
	current_lod_bias = float(profile["lod_bias"])
	game_state.set_meta("visibility_distance", current_visibility_distance)
	game_state.set_meta("lod_bias", current_lod_bias)
	game_state.set_meta("audio_voices", int(profile["audio_voices"]))
	game_state.set_meta("wet_reflection_tier",
		int(profile.get("wet_reflection_tier", 1)))
	game_state.set_meta("npc_lod_distance",
		float(profile.get("npc_lod_distance", 135.0)))
	if environment_generator.sun != null:
		# Low quality keeps a shorter shadow range instead of dropping
		# shadows, so shade and contact stay readable on Android. Split
		# placement, bias and normal bias are quality data because the
		# acne fix that is safe at 80 m peter-pans at 170 m.
		var sun: DirectionalLight3D = environment_generator.sun
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = float(profile["shadow_distance"])
		sun.directional_shadow_mode = int(profile["shadow_mode"])
		sun.directional_shadow_split_1 = float(profile["shadow_split_1"])
		sun.directional_shadow_split_2 = float(profile["shadow_split_2"])
		sun.directional_shadow_split_3 = float(profile["shadow_split_3"])
		sun.directional_shadow_blend_splits = true
		sun.directional_shadow_fade_start = 0.86
		sun.shadow_bias = float(profile["shadow_bias"])
		sun.shadow_normal_bias = float(profile["shadow_normal_bias"])
		sun.shadow_blur = float(profile["shadow_blur"])
		sun.shadow_contact_shadows_allow = true
		sun.shadow_contact_shadows_blur = 1.15
		RenderingServer.directional_shadow_atlas_set_size(
			int(profile["shadow_atlas"]), true)
		RenderingServer.directional_soft_shadow_filter_set_quality(
			int(profile["shadow_filter"]))
		RenderingServer.positional_soft_shadow_filter_set_quality(
			int(profile["shadow_filter"]))
	if environment_generator.world_environment != null and environment_generator.world_environment.environment != null:
		environment_generator.world_environment.environment.glow_enabled = bool(profile["glow"])
	if environment_generator.has_method("apply_quality_profile"):
		environment_generator.apply_quality_profile(profile)
	var viewport := get_viewport()
	if viewport != null:
		viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X,
			Viewport.MSAA_4X][quality]
		_adaptive_scale = -1.0
		_apply_render_scale()
		viewport.positional_shadow_atlas_size = int(
			profile["positional_shadow_atlas"])
		viewport.use_occlusion_culling = bool(profile["occlusion_culling"])
	if OS.get_name() != "Android":
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if bool(settings["fullscreen"])
			else DisplayServer.WINDOW_MODE_WINDOWED)
	if quality != _applied_quality:
		_applied_quality = quality
		# Traversing the world is only worth it when the tier changes,
		# not on every volume slider tick.
		apply_visibility_hooks.call_deferred()


## Applies the quality profile visibility range and mesh LOD bias to the
## built world. Safe to call again after a world rebuild; modules that
## spawn new geometry later can call apply_visibility_hooks(new_root).
func apply_visibility_hooks(root: Node = null) -> void:
	var target := root
	if target == null:
		target = get_tree().current_scene
	if target == null:
		return
	_apply_visibility_recursive(target)


func _apply_visibility_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		var geometry := node as GeometryInstance3D
		# Store the authored range once so raising quality restores
		# skyline and prop ranges instead of leaving the Low cap stuck.
		if not geometry.has_meta("authored_visibility_end"):
			geometry.set_meta("authored_visibility_end",
				geometry.visibility_range_end)
		var authored := float(geometry.get_meta("authored_visibility_end"))
		geometry.visibility_range_end = current_visibility_distance \
			if authored <= 0.0 else minf(authored, current_visibility_distance)
		geometry.visibility_range_end_margin = 24.0
	if node is MeshInstance3D:
		(node as MeshInstance3D).lod_bias = current_lod_bias
	for child in node.get_children():
		_apply_visibility_recursive(child)


func _apply_render_scale() -> void:
	var viewport := get_viewport()
	if viewport == null:
		return
	var profile := SettingsRules.quality_profile(int(settings["quality"]))
	var width := viewport.get_visible_rect().size.x
	var ceiling := SettingsRules.render_scale(profile, width)
	if _adaptive_scale < 0.0:
		_adaptive_scale = ceiling
	_adaptive_scale = clampf(_adaptive_scale,
		float(profile.get("scale_floor", 0.68)), ceiling)
	viewport.scaling_3d_scale = _adaptive_scale


## Frame stability governor. It only moves 3D render scale inside the
## quality floor and width cap. HUD stays native resolution, and the
## floor prevents the soft 144p failure mode.
func _process(delta: float) -> void:
	if delta <= 0.001 or delta > 0.1:
		return
	var frame_ms := delta * 1000.0
	_frame_ms_ema = lerpf(_frame_ms_ema, frame_ms, 0.06)
	if _frame_ms_ema > 20.0:
		_slow_seconds += delta
		_fast_seconds = 0.0
	elif _frame_ms_ema < 13.5:
		_fast_seconds += delta
		_slow_seconds = 0.0
	else:
		_slow_seconds = 0.0
		_fast_seconds = 0.0
	if _slow_seconds < 0.45 and _fast_seconds < 4.0:
		return
	var viewport := get_viewport()
	if viewport == null:
		return
	var profile := SettingsRules.quality_profile(int(settings["quality"]))
	var width := viewport.get_visible_rect().size.x
	var next := SettingsRules.adaptive_scale(profile, width,
		_adaptive_scale if _adaptive_scale > 0.0 else viewport.scaling_3d_scale,
		_frame_ms_ema, _slow_seconds, _fast_seconds)
	_slow_seconds = 0.0
	_fast_seconds = 0.0
	if absf(next - viewport.scaling_3d_scale) > 0.001:
		_adaptive_scale = next
		viewport.scaling_3d_scale = next
