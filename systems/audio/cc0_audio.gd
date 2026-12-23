class_name Cc0Audio
extends RefCounted
## Shipping CC0 sample catalog. Every file here is listed with author,
## source URL, license, access date and edit notes in
## docs/AUDIO_LICENSES.md. Samples either replace a synth effect or
## layer over it. The synth profile stays as the fallback if a file
## ever fails to load, so audio can never go silent from a bad import.

const DIR := "res://assets/audio/cc0/"

## effect: [mode, gain_db, pitch, [file stems]]
## mode replace: sample only. mode layer: synth body plus sample.
const EFFECTS: Dictionary = {
	"bazooka": ["layer", -5.0, 0.92, ["cannon_01", "cannon_03", "cannon_04", "cannon_02"]],
	"rocket": ["layer", -6.0, 1.0, ["cannon_03", "cannon_04", "cannon_01", "cannon_02"]],
	"shotgun": ["layer", -4.0, 0.9, ["shot_01", "shot_02", "shot_03", "bang_02"]],
	"sniper": ["layer", -3.0, 0.72, ["shot_01", "cannon_03", "shot_02", "cannon_04"]],
	"minigun": ["layer", -9.0, 1.18, ["shot_03", "shot_02", "shot_01", "shot_03"]],
	"grenade": ["layer", -6.0, 0.95, ["bang_01", "bang_03", "bang_04", "bang_02"]],
	"explosion": ["layer", -3.0, 0.9, ["explosion_large", "bang_01", "explosion_small", "bang_03"]],
	"laser": ["layer", -8.0, 1.0, ["laser_01", "laser_02", "laser_03", "laser_01"]],
	"railgun": ["layer", -6.0, 0.9, ["railgun_01", "railgun_02", "railgun_01", "laser_02"]],
	"rail_charge": ["layer", -10.0, 1.0, ["rail_charge"]],
	"cryo": ["layer", -9.0, 1.0, ["cryo_01", "cryo_02", "cryo_03", "cryo_01"]],
	"cryo_hit": ["layer", -9.0, 1.0, ["cryo_hit"]],
	"sword": ["replace", -3.0, 1.0, ["sword_01", "sword_02", "sword_03", "sword_01"]],
	"glass_shatter": ["replace", -4.0, 1.0, ["glass_01", "glass_02", "glass_03", "glass_04"]],
	"debris": ["replace", -6.0, 0.95, ["rock_fall_01", "rock_fall_02", "glass_fall_02", "rock_break_02"]],
	"crumble": ["layer", -5.0, 0.82, ["collapse_01", "collapse_02", "collapse_03", "rock_break_01"]],
	"building_creak": ["layer", -10.0, 0.8, ["wood_break_01", "wood_hit", "wood_break_02", "collapse_02"]],
	"flesh_hit": ["layer", -8.0, 0.9, ["flesh_01", "flesh_02", "flesh_03", "flesh_01"]],
	"armor_hit": ["layer", -7.0, 1.0, ["metal_hit_01", "metal_hit_02", "impact_metal_01", "impact_metal_heavy_01"]],
	"thock": ["layer", -8.0, 0.9, ["impact_wood_01", "impact_plate_01", "rock_break_02", "wood_break_02"]],
	"sizzle": ["layer", -12.0, 1.0, ["fire_01", "fire_02", "fire_01", "fire_02"]],
	"roar": ["layer", -4.0, 0.68, ["roar_01", "roar_02", "roar_03", "monster_voice_02"]],
	"stomp": ["layer", -4.0, 0.8, ["stomp"]],
	"scream": ["layer", -9.0, 1.0, ["human_01", "human_02", "human_01", "human_02"]],
	"crowd_gasp": ["layer", -10.0, 1.0, ["human_02", "human_01", "human_02", "human_01"]],
	"honk": ["replace", -5.0, 1.0, ["honk"]],
	"siren": ["layer", -12.0, 1.0, ["siren_layer"]],
	"ui_click": ["replace", -9.0, 1.0, ["ui_click_kenney", "ui_click", "ui_select_kenney", "ui_click_kenney"]],
	"ui_select": ["replace", -10.0, 1.0, ["ui_select_kenney"]],
	"ui_back": ["replace", -10.0, 1.0, ["ui_back_kenney"]],
	"ui_error": ["replace", -10.0, 1.0, ["ui_error_kenney"]],
	"ui_open": ["replace", -10.0, 1.0, ["ui_open_kenney"]],
	"ui_close": ["replace", -10.0, 1.0, ["ui_close_kenney"]],
	"unlock": ["layer", -9.0, 1.0, ["ui_confirm_kenney", "stinger_pizzi_00", "ui_unlock", "ui_confirm_kenney"]],
	"checkpoint": ["layer", -10.0, 1.0, ["stinger_steel_00", "ui_confirm_kenney", "stinger_steel_04", "ui_unlock"]],
	"act_clear": ["layer", -9.0, 1.0, ["stinger_steel_04", "stinger_steel_00"]],
	"victory_stinger": ["layer", -8.0, 1.0, ["stinger_steel_00", "stinger_pizzi_00"]],
	"defeat_stinger": ["layer", -9.0, 0.92, ["stinger_steel_04"]],
	"shell_clink": ["layer", -10.0, 1.25, ["lock_01", "lock_02", "lock_03", "metal_03"]],
	"sniper_bolt": ["layer", -8.0, 1.0, ["lock_02", "metal_01", "lock_03", "metal_02"]],
	"reload": ["layer", -8.0, 1.0, ["lock_01", "metal_02", "lock_03", "metal_01"]],
	"reload_mag_out": ["layer", -9.0, 1.0, ["lock_01", "metal_03", "lock_02", "metal_01"]],
	"reload_mag_in": ["layer", -9.0, 1.0, ["metal_02", "lock_03", "metal_01", "lock_01"]],
	"reload_rack": ["layer", -8.0, 1.0, ["metal_01", "lock_02", "metal_03", "lock_03"]],
	"reload_shell": ["layer", -9.0, 1.1, ["lock_03", "metal_03", "lock_01", "metal_02"]],
	"footstep": ["layer", -13.0, 1.0, ["footstep_concrete_01", "footstep_concrete_02", "footstep_concrete_03", "footstep_concrete_04"]],
	"footstep_run": ["layer", -12.0, 1.04, ["footstep_concrete_02", "footstep_concrete_04", "footstep_concrete_01", "footstep_concrete_03"]],
	"footstep_debris": ["layer", -10.0, 1.0, ["rubble_step_01", "rubble_step_02", "rubble_step_03", "rubble_step_01"]],
}

## Extra one shot layers for the monster voice. The roar synth sub and
## the CC0 roar carry the body; a grunt at lower gain adds throat.
const EXTRA_LAYERS: Dictionary = {
	"sword": ["sword_draw_01"],
	"roar": ["monster_grunt_01", "monster_grunt_02", "monster_attack", "monster_voice_03", "monster_voice_01"],
	"explosion": ["crackle_01", "crackle_02", "glass_fall_01", "rock_fall_02"],
	"crumble": ["glass_fall_02", "rock_fall_01", "glass_fall_03", "metal_fall"],
	"glass_shatter": ["impact_glass_01", "impact_glass_heavy_01"],
}

## Music states served by CC0 loops. Combat, enrage and climax share
## one orchestral loop so intensity changes never restart the track;
## AudioManager only moves level and lowpass between those states.
## Victory and defeat keep the synth stems for the long tail, with
## short Kenney steel and pizzicato stingers layered at the result
## screen only, so the ear fatigue guard stays intact.
const MUSIC: Dictionary = {
	"menu": "music_menu",
	"calm": "music_calm",
	"combat": "music_combat",
	"kneel": "music_kneel",
	"enrage": "music_combat",
	"climax": "music_combat",
}

const AMBIENCE: Dictionary = {
	"traffic": "ambience_city",
	"crowd": "ambience_crowd",
	"siren": "ambience_siren",
}

static var _cache: Dictionary = {}
static var _misses: Dictionary = {}


static func effect_entry(effect: String) -> Array:
	return EFFECTS.get(effect, [])


static func variant_count(effect: String) -> int:
	var entry := effect_entry(effect)
	if entry.is_empty():
		return 0
	return (entry[3] as Array).size()


static func shipped_stems() -> Array:
	var stems: Array = []
	for effect in EFFECTS.keys():
		for stem in EFFECTS[effect][3]:
			if stem not in stems:
				stems.append(stem)
	for effect in EXTRA_LAYERS.keys():
		for stem in EXTRA_LAYERS[effect]:
			if stem not in stems:
				stems.append(stem)
	for stem in MUSIC.values():
		if stem not in stems:
			stems.append(stem)
	for stem in AMBIENCE.values():
		if stem not in stems:
			stems.append(stem)
	stems.sort()
	return stems


static func _load_stem(stem: String, looping: bool) -> AudioStream:
	var key := stem + ("#loop" if looping else "#one")
	if _cache.has(key):
		return _cache[key]
	if _misses.has(key):
		return null
	var path := DIR + stem + ".ogg"
	if ResourceLoader.exists(path):
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is AudioStream:
			var stream := (loaded as AudioStream).duplicate() as AudioStream
			if looping and stream is AudioStreamOggVorbis:
				var ogg := stream as AudioStreamOggVorbis
				ogg.loop = true
				# Godot OGG loops the whole stream from loop_offset.
				# The shipped loops are crossfaded excerpts, so the
				# seam is already blended and offset zero is exact.
				ogg.loop_offset = 0.0
			_cache[key] = stream
			return stream
	_misses[key] = true
	return null


static func effect_stream(effect: String, variant: int) -> AudioStream:
	var entry := effect_entry(effect)
	if entry.is_empty():
		return null
	var stems: Array = entry[3]
	return _load_stem(String(stems[posmod(variant, stems.size())]), false)


static func extra_stream(effect: String, variant: int) -> AudioStream:
	if not EXTRA_LAYERS.has(effect):
		return null
	var stems: Array = EXTRA_LAYERS[effect]
	return _load_stem(String(stems[posmod(variant, stems.size())]), false)


static func music_stream(state: String) -> AudioStream:
	if not MUSIC.has(state):
		return null
	return _load_stem(String(MUSIC[state]), true)


static func music_stem_name(state: String) -> String:
	return String(MUSIC.get(state, ""))


static func ambience_stream(kind: String) -> AudioStream:
	if not AMBIENCE.has(kind):
		return null
	return _load_stem(String(AMBIENCE[kind]), true)


static func prewarm_effect(effect: String) -> void:
	effect_stream(effect, 0)
	extra_stream(effect, 0)
