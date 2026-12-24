class_name SettingsManager
extends Node


const SETTINGS_PATH := "user://settings.cfg"
var environment_generator: Node
var game_state: Node

func setup(dependencies: Dictionary) -> void:
	environment_generator = dependencies["environment"]
	game_state = dependencies["state"]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			# Fixed camera staging must not change resolution mid shot.
			_governor_enabled = false
	if not _resize_connected and get_tree() != null:
		get_tree().root.size_changed.connect(_apply_render_scale)
		_resize_connected = true

var settings: Dictionary = SettingsRules.default_settings(OS.get_name())
var setting_controls: Dictionary = {}
## Live quality values other modules can read without reaching into the
## settings dictionary. Also mirrored into game_state metadata.
var current_visibility_distance := 250.0
var current_lod_bias := 1.0
var current_npc_lod_distance := 110.0
var performance_metrics := PerformanceMetrics.new()
var _applied_quality := -1
var _governor: Dictionary = SettingsRules.governor_state_new()
var _governor_enabled := true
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
	var profile := SettingsRules.quality_profile(quality, OS.get_name())
	game_state.particle_scale = float(profile["particle_scale"])
	game_state.effect_cap = int(profile["effect_cap"])
	current_visibility_distance = float(profile["visibility_distance"])
	current_lod_bias = float(profile["lod_bias"])
	game_state.set_meta("visibility_distance", current_visibility_distance)
	game_state.set_meta("lod_bias", current_lod_bias)
	game_state.set_meta("audio_voices", int(profile["audio_voices"]))
	game_state.set_meta("wet_reflection_tier",
		int(profile.get("wet_reflection_tier", 1)))
	current_npc_lod_distance = float(profile.get("npc_lod_distance", 110.0))
	game_state.set_meta("npc_lod_distance", current_npc_lod_distance)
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
	if environment_generator.has_method("apply_quality_profile"):
		environment_generator.apply_quality_profile(profile)
	var viewport := get_viewport()
	if viewport != null:
		viewport.msaa_3d = {0: Viewport.MSAA_DISABLED,
			2: Viewport.MSAA_2X, 4: Viewport.MSAA_4X}.get(
			int(profile.get("msaa", 0)), Viewport.MSAA_DISABLED)
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		if quality != _applied_quality:
			_governor = SettingsRules.governor_state_new()
		_apply_render_scale()
		viewport.positional_shadow_atlas_size = int(
			profile["positional_shadow_atlas"])
		viewport.use_occlusion_culling = bool(profile["occlusion_culling"])
	# Android target is a stable 60. Rendering a high refresh panel
	# past the 60 Hz simulation only burns thermal budget.
	Engine.max_fps = 60 if OS.get_name() == "Android" else 0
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
	if node is Label3D:
		var label := node as Label3D
		if not label.has_meta("authored_visibility_end"):
			label.set_meta("authored_visibility_end",
				label.visibility_range_end)
		var label_authored := float(label.get_meta("authored_visibility_end"))
		label.visibility_range_end = minf(
			label_authored if label_authored > 0.0 else 110.0,
			current_visibility_distance)
		label.visibility_range_end_margin = 6.0
	if node is GeometryInstance3D:
		var geometry := node as GeometryInstance3D
		# Store the authored range once so raising quality restores
		# skyline and prop ranges instead of leaving the Low cap stuck.
		# Authored mass ranges at 300 m or more are skyline, building
		# mass and avenue terminus geometry. The quality value caps
		# detail, it must not delete the far city silhouette.
		if not geometry.has_meta("authored_visibility_end"):
			geometry.set_meta("authored_visibility_end",
				geometry.visibility_range_end)
		var authored := float(geometry.get_meta("authored_visibility_end"))
		if authored >= 300.0:
			geometry.visibility_range_end = authored
		else:
			geometry.visibility_range_end = current_visibility_distance \
				if authored <= 0.0 else minf(authored,
					current_visibility_distance)
		# Margin is still submitted geometry. A blanket 24 m
		# margin defeated every authored detail range and wheel
		# LOD. Preserve the authored margin, capped at 6 m.
		var authored_margin := float(geometry.get_meta(
			"authored_visibility_margin", 6.0)) \
			if geometry.has_meta("authored_visibility_margin") else 6.0
		geometry.visibility_range_end_margin = minf(authored_margin, 6.0)
		geometry.visibility_range_begin_margin = minf(authored_margin, 6.0)
	if node is MeshInstance3D:
		(node as MeshInstance3D).lod_bias = current_lod_bias
	for child in node.get_children():
		_apply_visibility_recursive(child)


func _profile() -> Dictionary:
	return SettingsRules.quality_profile(int(settings["quality"]),
		OS.get_name())


func _viewport_width() -> float:
	var window_size := DisplayServer.window_get_size()
	if window_size.x > 0:
		return float(window_size.x)
	var viewport := get_viewport()
	return viewport.get_visible_rect().size.x if viewport != null else 1280.0


func _apply_render_scale() -> void:
	var viewport := get_viewport()
	if viewport == null:
		return
	var scale := SettingsRules.render_scale(_profile(), _viewport_width(),
		int(_governor.get("level", 0)))
	if absf(scale - viewport.scaling_3d_scale) > 0.001:
		viewport.scaling_3d_scale = scale


func debug_state() -> Dictionary:
	var profile := _profile()
	var viewport := get_viewport()
	var window_size := DisplayServer.window_get_size()
	var view_width := float(window_size.x) if window_size.x > 0 \
		else _viewport_width()
	var view_height := float(window_size.y) if window_size.y > 0 \
		else (viewport.get_visible_rect().size.y if viewport != null else 720.0)
	var scale := viewport.scaling_3d_scale if viewport != null else 1.0
	var level := int(_governor.get("level", 0))
	return {
		"quality": int(settings["quality"]),
		"quality_name": ["Low", "Medium", "High"][int(settings["quality"])],
		"platform": OS.get_name(),
		"viewport_width": view_width, "viewport_height": view_height,
		"render_width": view_width * scale,
		"render_height": view_height * scale,
		"render_scale": scale, "governor_level": level,
		"governor_name": SettingsRules.governor_level_name(level),
		"governor_width": SettingsRules.governor_width(profile, level),
		"ema_ms": float(_governor.get("ema_ms", 16.7)),
		"cpu_ema_ms": float(_governor.get("cpu_ema_ms", 0.0)),
		"msaa": int(profile.get("msaa", 0)),
		"glow": bool(profile.get("glow", false)),
		"shadow_distance": float(profile.get("shadow_distance", 0.0)),
		"shadow_atlas": int(profile.get("shadow_atlas", 0)),
		"shadow_mode": int(profile.get("shadow_mode", 1)),
	}


## Frame stability governor. It only runs during play, never in menu,
## pause or fixed camera capture. Drops are fast, rises require CPU
## headroom as well as a stable frame EMA, and the three widths are
## the exact quality contract.
func _process(delta: float) -> void:
	if delta <= 0.0 or game_state == null:
		return
	if bool(settings.get("performance_overlay", false)):
		performance_metrics.record_frame(delta)
	if not _governor_enabled:
		return
	var playing := String(game_state.state) == "playing"
	var cpu_ms := (Performance.get_monitor(Performance.TIME_PROCESS)
		+ Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	var before_level := int(_governor.get("level", 0))
	_governor = SettingsRules.governor_step(_governor, delta * 1000.0,
		cpu_ms, delta, playing)
	if int(_governor.get("level", 0)) != before_level:
		_apply_render_scale()
