class_name SettingsManager
extends Node


const SETTINGS_PATH := "user://settings.cfg"
var environment_generator: Node
var game_state: Node

func setup(dependencies: Dictionary) -> void:
	environment_generator = dependencies["environment"]
	game_state = dependencies["state"]

var settings: Dictionary = SettingsRules.default_settings(OS.get_name())
var setting_controls: Dictionary = {}
## Live quality values other modules can read without reaching into the
## settings dictionary. Also mirrored into game_state metadata.
var current_visibility_distance := 560.0
var current_lod_bias := 1.0
var _applied_quality := -1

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
		viewport.scaling_3d_scale = float(profile["scaling"])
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
		# Never shorten a range another system set deliberately below the
		# profile distance (small props, particles); only cap the far end.
		if geometry.visibility_range_end <= 0.0 \
				or geometry.visibility_range_end > current_visibility_distance:
			geometry.visibility_range_end = current_visibility_distance
			geometry.visibility_range_end_margin = 24.0
	if node is MeshInstance3D:
		(node as MeshInstance3D).lod_bias = current_lod_bias
	for child in node.get_children():
		_apply_visibility_recursive(child)
