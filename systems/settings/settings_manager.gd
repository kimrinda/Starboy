class_name SettingsManager
extends Node


const SETTINGS_PATH := "user://settings.cfg"
var environment_generator: Node
var game_state: Node

func setup(dependencies: Dictionary) -> void:
	environment_generator = dependencies["environment"]
	game_state = dependencies["state"]

var settings: Dictionary = SettingsRules.default_settings()
var setting_controls: Dictionary = {}

func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		var raw := {}
		for key in SettingsRules.default_settings().keys():
			raw[key] = config.get_value("settings", key, SettingsRules.default_settings()[key])
		settings = SettingsRules.normalize_settings(raw)

func _save_settings() -> void:
	var config := ConfigFile.new()
	for key in settings.keys():
		config.set_value("settings", key, settings[key])
	config.save(SETTINGS_PATH)

func _apply_settings() -> void:
	var volumes := {
		"Master": float(settings["master_volume"]),
		"Music": float(settings["music_volume"]),
		"SFX": float(settings["sfx_volume"]),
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
	if environment_generator.sun != null:
		# Low quality keeps a shorter shadow range instead of dropping
		# shadows, so shade and contact stay readable on Android.
		environment_generator.sun.shadow_enabled = true
		environment_generator.sun.directional_shadow_max_distance = float(profile["shadow_distance"])
	if environment_generator.world_environment != null and environment_generator.world_environment.environment != null:
		environment_generator.world_environment.environment.glow_enabled = bool(profile["glow"])
	var viewport := get_viewport()
	if viewport != null:
		viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X,
			Viewport.MSAA_4X][quality]
		viewport.scaling_3d_scale = float(profile["scaling"])
	if OS.get_name() != "Android":
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if bool(settings["fullscreen"])
			else DisplayServer.WINDOW_MODE_WINDOWED)
