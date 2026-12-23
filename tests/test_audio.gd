extends "res://tests/test_harness.gd"
## Audio contract suite for the Android native callback hotfix.
## Run with:
##   godot --headless --path . --script tests/test_audio.gd

const Synth := preload("res://systems/audio/synth_audio.gd")
const AudioManagerScript := preload("res://systems/audio/audio_manager.gd")
const Cc0 := preload("res://systems/audio/cc0_audio.gd")
const CC0_CHECK_COUNT := 426


func _init() -> void:
	_test_stream_contract()
	_test_loop_bounds()
	_test_voice_limits_and_safe_mode()
	_test_bus_layout_and_project_settings()
	_test_dsp_routing()
	_test_music_and_weapon_stages()
	_test_cc0_catalog()
	finish("AUDIO", 93 + CC0_CHECK_COUNT)


func _check_stream(stream: AudioStreamWAV, label: String) -> void:
	check(stream.mix_rate == 44100, label + " uses 44100 Hz")
	check(stream.stereo, label + " is stereo")
	check(stream.data.size() % 4 == 0,
		label + " data is whole 16 bit stereo frames")
	check(Synth.stream_is_safe(stream), label + " stream contract is safe")


func _test_stream_contract() -> void:
	check(Synth.SAMPLE_RATE == 44100, "synth sample rate is 44100")
	check(Synth.CHANNELS == 2, "synth channel count is stereo")
	_check_stream(Synth.get_stream("explosion"), "explosion")
	_check_stream(Synth.get_stream_variant("roar", 2), "roar variant")
	_check_stream(Synth.get_music_stem("menu"), "menu music")
	_check_stream(Synth.get_ambience_loop("traffic"), "traffic ambience")
	check("rain_spray" in Synth.AMBIENCE_KINDS,
		"rain spray synth ambience exists")
	check("monster_breath" in Synth.AMBIENCE_KINDS,
		"monster breath synth ambience exists")
	check("crackle" in Synth.profile_layer_kinds("footstep"),
		"wet footstep has a crackle layer")


func _test_loop_bounds() -> void:
	for state_name in Synth.MUSIC_STATES:
		var stream := Synth.get_music_stem(state_name)
		check(stream.loop_end == Synth.frame_count(stream) - 1,
			"music " + state_name + " loop ends on last valid frame")
	for kind in Synth.AMBIENCE_KINDS:
		var stream := Synth.get_ambience_loop(kind)
		check(stream.loop_end == Synth.frame_count(stream) - 1,
			"ambience " + kind + " loop ends on last valid frame")
	var one_shot := Synth.get_stream("laser")
	check(one_shot.loop_mode == AudioStreamWAV.LOOP_DISABLED,
		"one shot effects do not loop")


func _test_voice_limits_and_safe_mode() -> void:
	var defaults := SettingsRules.default_settings("Android")
	check(bool(defaults["audio_safe_mode"]),
		"Android defaults to audio safe mode")
	var normalized := SettingsRules.normalize_settings({}, "Android")
	check(bool(normalized["audio_safe_mode"]),
		"missing Android setting keeps safe mode")
	var manager = AudioManagerScript.new()
	manager.configure({"audio_safe_mode": true})
	var safe_limits: Dictionary = manager.voice_limits()
	check(int(safe_limits["flat"]) == 8, "safe mode flat voice cap")
	check(int(safe_limits["positional"]) == 12,
		"safe mode positional voice cap")
	check(int(safe_limits["reserved"]) == 4,
		"safe mode reserved priority voices")
	check(manager._safe_pitch(99.0) <= 1.6, "pitch is clamped high")
	check(manager._safe_pitch(0.01) >= 0.5, "pitch is clamped low")
	manager.free()


func _test_bus_layout_and_project_settings() -> void:
	check(FileAccess.file_exists("res://default_bus_layout.tres"),
		"audio bus layout is predefined")
	var layout := FileAccess.get_file_as_string(
		"res://default_bus_layout.tres")
	for bus_name in ["Music", "SFX", "Ambience"]:
		check(layout.contains(bus_name), "bus layout defines " + bus_name)
	var project := FileAccess.get_file_as_string("res://project.godot")
	check(project.contains("driver/mix_rate=44100"),
		"project mix rate is 44100")
	check(project.contains("default_bus_layout"),
		"project loads the predefined bus layout")
	var manager_source := FileAccess.get_file_as_string(
		"res://systems/audio/audio_manager.gd")
	check(not manager_source.contains("AudioServer.add_bus"),
		"audio manager does not mutate buses at runtime")
	check(manager_source.contains("_retained_streams"),
		"active streams keep explicit references")
	check(manager_source.contains("player.stop()"),
		"players stop before stream replacement")


func _test_dsp_routing() -> void:
	var layout := FileAccess.get_file_as_string(
		"res://default_bus_layout.tres")
	for bus_name in ["World", "Distant", "Occluded"]:
		check(layout.contains(bus_name), "bus layout defines " + bus_name)
	check(layout.contains("AudioEffectLimiter"), "master limiter exists")
	check(layout.contains("AudioEffectReverb"), "urban reverb exists")
	check(layout.contains("AudioEffectLowPassFilter"),
		"lowpass inserts exist")
	check(AudioManagerScript.bus_for(10.0, false) == "World",
		"near sound routes to World")
	check(AudioManagerScript.bus_for(80.0, false) == "Distant",
		"far sound routes to Distant")
	check(AudioManagerScript.bus_for(10.0, true) == "Occluded",
		"blocked sound routes to Occluded")
	var approaching := AudioManagerScript.doppler_pitch(
		Vector3(0, 0, 30), Vector3(0, 0, -25), Vector3.ZERO, Vector3.ZERO)
	var receding := AudioManagerScript.doppler_pitch(
		Vector3(0, 0, 30), Vector3(0, 0, 25), Vector3.ZERO, Vector3.ZERO)
	check(approaching > 1.0, "approaching source pitches up")
	check(receding < 1.0, "receding source pitches down")
	check(AudioManagerScript.doppler_pitch(Vector3.ZERO,
		Vector3(0, 0, -500), Vector3(0, 0, 10), Vector3.ZERO) <= 1.18,
		"doppler pitch is clamped")
	var manager_source := FileAccess.get_file_as_string(
		"res://systems/audio/audio_manager.gd")
	check(manager_source.contains("_update_dsp_state"),
		"pause and low HP lowpass state exists")
	check(not manager_source.contains("AudioServer.add_bus_effect"),
		"DSP graph is predefined, never mutated at runtime")


func _test_music_and_weapon_stages() -> void:
	for state_name in ["menu", "calm", "combat", "kneel", "enrage", "climax"]:
		var duration: float = Synth.music_stem_duration(state_name)
		check(duration >= 16.0 and duration <= 32.0, state_name + " stem is long form")
		check(Synth.music_stem_layers(state_name).size() >= 3, state_name + " stem is layered")
	check(AudioManagerScript.music_cutoff_for_state("menu") <= 3200.0, "menu music lowpass sits under SFX")
	check(AudioManagerScript.music_cutoff_for_state("combat") == 4500.0, "combat music cutoff")
	for weapon_id in ["bazooka", "rocket", "laser", "sniper", "shotgun", "bow", "sword", "minigun", "grenade", "railgun", "cryo"]:
		check(Synth.weapon_stage_layers(weapon_id).size() == 4, weapon_id + " has four audio stages")
	check(Synth.sample_slot_path("bazooka", 1).begins_with("res://assets/audio/weapons/"), "optional sample slot path")

func _test_cc0_catalog() -> void:
	var stems := Cc0.shipped_stems()
	check(stems.size() == 106, "CC0 shipping set is lean at 106 files")
	var ledger := FileAccess.get_file_as_string(
		"res://docs/AUDIO_LICENSES.md")
	for stem in stems:
		check(FileAccess.file_exists(Cc0.DIR + stem + ".ogg"),
			"CC0 file exists " + stem)
		check(ledger.contains("assets/audio/cc0/" + stem + ".ogg")
			and ledger.contains("CC0 1.0"),
			"CC0 ledger covers " + stem)
	for effect in Cc0.EFFECTS.keys():
		var entry: Array = Cc0.EFFECTS[effect]
		check(String(entry[0]) in ["replace", "layer"],
			effect + " CC0 mode is replace or layer")
		check(float(entry[1]) <= 0.0 and float(entry[1]) >= -14.0,
			effect + " CC0 gain is clipping safe")
		check(float(entry[2]) >= 0.5 and float(entry[2]) <= 1.6,
			effect + " CC0 pitch is inside the safe clamp")
		check(Cc0.effect_stream(effect, 1) != null
			and Cc0.variant_count(effect) >= 1,
			effect + " CC0 variant resolves")
	for state_name in Cc0.MUSIC.keys():
		var stream := Cc0.music_stream(state_name) as AudioStreamOggVorbis
		check(stream != null and stream.loop,
			state_name + " CC0 music loops")
		check(stream.loop_offset == 0.0
			and stream.get_length() > 10.0,
			state_name + " CC0 loop is a long crossfaded excerpt")
	for kind in Cc0.AMBIENCE.keys():
		var stream := Cc0.ambience_stream(kind) as AudioStreamOggVorbis
		check(stream != null and stream.loop,
			kind + " CC0 ambience loops")
		check(stream.loop_offset == 0.0
			and stream.get_length() > 10.0,
			kind + " CC0 ambience loop is a long crossfaded excerpt")
	check(Cc0.music_stem_name("combat")
		== Cc0.music_stem_name("enrage")
		and Cc0.music_stem_name("combat")
		== Cc0.music_stem_name("climax"),
		"combat enrage climax share one loop without restart")
	check(Cc0.music_stream("victory") == null,
		"victory keeps the synth stem")
	check(Cc0.music_stream("defeat") == null,
		"defeat keeps the synth stem")
