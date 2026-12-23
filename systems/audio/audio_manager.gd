class_name AudioManager
extends Node
## Buses, pooled 2D and positional 3D SFX with priority protection,
## crossfading music stems that follow the run timeline, layered city
## ambience, and deferred synthesis prewarm so first use never hitches.
##
## Integration API:
##   play_sound(effect, volume_db, pitch)        2D, existing callers
##   play_at(effect, position, volume_db, pitch, priority)
##   play_footstep(position, surface, running)
##   play_building_creak(position, intensity)
##   set_music_state(state)  menu calm combat kneel enrage climax
##                           victory defeat
##   set_ambient_only(bool)  Ambient Only / Music Off toggle
##   schedule_sound(effect, delay, volume_db, pitch, position)
##                           tactile beats timed after a shot
##   set_ambience_intensity(0..1) or set_ambience_levels(dict)
##   start_ambience() / stop_ambience()

const Synth := preload("res://systems/audio/synth_audio.gd")
const Cc0 := preload("res://systems/audio/cc0_audio.gd")
const Director := preload("res://systems/progression/run_director.gd")

const PRIORITY: Dictionary = {
	"roar": 3, "explosion": 3, "crumble": 3,
	"bazooka": 2, "rocket": 2, "sniper": 2, "shotgun": 2, "stomp": 2,
	"grenade": 2, "railgun": 2,
	"laser": 1, "bow": 1, "sword": 1, "flesh_hit": 1, "core_hit": 1,
	"minigun": 1, "minigun_spin": 1, "cryo": 1, "cryo_hit": 1,
	"armor_hit": 1, "overheat_hiss": 1, "sniper_bolt": 1,
	"shell_clink": 0, "reload_mag_out": 0, "reload_mag_in": 0,
	"reload_rack": 0, "reload_shell": 0, "bow_draw": 0,
	"rail_charge": 1, "charge_full": 0, "grenade_bounce": 0,
	"hit": 1, "debris": 1, "glass_shatter": 1, "alarm": 1,
	"siren": 1, "alarm_bell": 1, "unlock": 2, "checkpoint": 2,
}
const MAX_DISTANCE: Dictionary = {3: 420.0, 2: 260.0, 1: 150.0, 0: 90.0}

var game_state: Node
var monster_controller: Node
var player_state: Node
var _listener_position := Vector3.ZERO
var _listener_velocity := Vector3.ZERO
var _dsp_timer := 0.0
var _dsp_state := ""

func setup(dependencies: Dictionary) -> void:
	game_state = dependencies["state"]
	monster_controller = dependencies.get("monster")
	player_state = dependencies.get("player_state")

var music_player: AudioStreamPlayer
var _music_players: Array = []
var _active_music := 0
var music_state := "menu"
var audio_pool: Array = []
var audio_index := 0
var positional_pool: Array = []
var _variant_counters: Dictionary = {}
var ambience_players: Dictionary = {}
var ambience_enabled := true
var _ambience_intensity := 0.4
var _prewarm_queue: Array = []
var _prewarm_running := false
var _last_game_state := ""
var _last_phase_index := -1
var _event_timer := 9.0
var _rng := RandomNumberGenerator.new()
var safe_mode := OS.get_name() == "Android"
var _music_started := false
var _retained_streams: Dictionary = {}
var ambient_only := false
var _music_fade := 1.0
var _music_fade_seconds := 1.4
var _transient_duck_db := 0.0
var _idle_duck_db := 0.0
var _idle_seconds := 0.0
var _music_cutoff_current := 2800.0
var _scheduled: Array = []


func configure(settings: Dictionary) -> void:
	safe_mode = bool(settings.get("audio_safe_mode",
		OS.get_name() == "Android"))
	ambient_only = bool(settings.get("ambient_only", false))


func voice_limits() -> Dictionary:
	if safe_mode:
		return {"flat": 8, "positional": 12, "reserved": 4}
	if OS.get_name() == "Android":
		return {"flat": 10, "positional": 16, "reserved": 4}
	return {"flat": 14, "positional": 24, "reserved": 6}


func _retain_stream(player: Node, stream: AudioStream) -> void:
	# Keep an explicit strong reference for every stream handed to a
	# player. The synth caches already retain them, but playback lifetime
	# must not depend on cache implementation details.
	_retained_streams[player.get_instance_id()] = stream


func _assign_stream(player: Node, stream: AudioStream) -> void:
	if player.playing:
		player.stop()
	_retain_stream(player, stream)
	player.stream = stream


func _safe_pitch(pitch: float) -> float:
	return clampf(pitch, 0.5, 1.6)


func _setup_audio_buses() -> void:
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Music, SFX and Ambience come from default_bus_layout.tres, loaded
	# before the main scene. Do not mutate the bus graph at runtime while
	# the native audio callback may already be running.
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.bus = "Music" if AudioServer.get_bus_index("Music") >= 0 \
			else "Master"
		player.volume_db = 0.0 if i == 0 else -60.0
		add_child(player)
		_music_players.append(player)
	music_player = _music_players[0]
	_assign_stream(music_player, _music_stream_for("menu"))
	set_process(true)
	_start_prewarm()
	# Let the first scene, pools and Android audio route settle before
	# the first looping stream starts.
	get_tree().create_timer(0.75).timeout.connect(_start_music,
		CONNECT_ONE_SHOT)


func _start_music() -> void:
	if _music_started or music_player == null:
		return
	_music_started = true
	if ambient_only:
		return
	if not music_player.playing:
		music_player.play()


func build_pool() -> void:
	var limits := voice_limits()
	for i in int(limits["flat"]):
		var player_node := AudioStreamPlayer.new()
		player_node.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
		player_node.set_meta("priority", -1)
		player_node.set_meta("started_msec", 0)
		add_child(player_node)
		audio_pool.append(player_node)
	# Positional pool. Reserved voices are for priority 2 and up, so a
	# roar or explosion always has somewhere to land and is never stolen
	# by footsteps, honks or hits. Android safe mode keeps the total
	# simultaneous voice count deliberately small.
	for i in int(limits["positional"]):
		var player3d := AudioStreamPlayer3D.new()
		player3d.bus = "World" if AudioServer.get_bus_index("World") >= 0 else "SFX"
		player3d.attenuation_model = \
			AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		player3d.unit_size = 6.0
		player3d.max_distance = 260.0
		player3d.panning_strength = 1.0
		player3d.set_meta("priority", -1)
		player3d.set_meta("started_msec", 0)
		player3d.set_meta("reserved", i >= int(limits["positional"]) - int(limits["reserved"]))
		add_child(player3d)
		positional_pool.append(player3d)
	_build_ambience()


func _build_ambience() -> void:
	for kind in Synth.AMBIENCE_KINDS:
		var player := AudioStreamPlayer.new()
		player.bus = "Ambience" if AudioServer.get_bus_index("Ambience") >= 0 else "Master"
		player.volume_db = -60.0
		add_child(player)
		ambience_players[kind] = player
	_queue_prewarm(["ambience:traffic", "ambience:wind",
		"ambience:crowd", "ambience:siren", "ambience:alarm",
		"ambience:rain_spray", "ambience:monster_breath"])


func start_ambience() -> void:
	ambience_enabled = true
	_apply_ambience_levels()


func stop_ambience() -> void:
	ambience_enabled = false
	for kind in ambience_players.keys():
		(ambience_players[kind] as AudioStreamPlayer).volume_db = -60.0


## One knob for the director: traffic, wind and crowd form the bed,
## siren and alarm only surface as the city gets hurt.
func set_ambience_intensity(intensity: float) -> void:
	_ambience_intensity = clampf(intensity, 0.0, 1.0)
	_apply_ambience_levels()


func set_ambience_levels(levels: Dictionary) -> void:
	for kind in levels.keys():
		if ambience_players.has(kind):
			var player: AudioStreamPlayer = ambience_players[kind]
			_ensure_ambience_stream(kind)
			player.volume_db = float(levels[kind])
			if not player.playing and player.volume_db > -59.0:
				player.play()


func _ensure_ambience_stream(kind: String) -> void:
	var player: AudioStreamPlayer = ambience_players[kind]
	if player.stream == null:
		var cc0_loop := Cc0.ambience_stream(kind)
		_assign_stream(player, cc0_loop if cc0_loop != null else Synth.get_ambience_loop(kind))


func _apply_ambience_levels() -> void:
	if not ambience_enabled or ambience_players.is_empty():
		return
	var i := _ambience_intensity
	set_ambience_levels({
		"traffic": lerpf(-30.0, -17.0, i),
		"wind": lerpf(-32.0, -20.0, i),
		"crowd": lerpf(-34.0, -24.0, 1.0 - i * 0.6),
		"siren": -60.0 if i < 0.55 else lerpf(-34.0, -22.0, i),
		"alarm": -60.0 if i < 0.75 else lerpf(-36.0, -24.0, i),
		"rain_spray": lerpf(-31.0, -39.0, i),
		"monster_breath": lerpf(-44.0, -34.0, i),
	})


# --- Music ------------------------------------------------------------------

## Music bus low pass per state. Calm and menu sit far under SFX,
## combat opens up a little, tension states a little more. The filter
## itself is the predefined insert in default_bus_layout.tres; only
## its cutoff moves, smoothed in _process so there is no zipper noise.
static func music_cutoff_for_state(state: String) -> float:
	match state:
		"menu", "defeat":
			return 2600.0
		"calm", "victory":
			return 3000.0
		"combat":
			return 4500.0
		"kneel":
			return 4200.0
		"enrage":
			return 4700.0
		"climax":
			return 5000.0
	return 2800.0


## Extra music level per state before idle and transient ducking.
static func music_level_db_for_state(state: String) -> float:
	match state:
		"menu", "calm", "defeat":
			return -3.0
		"victory":
			return -2.0
		"combat", "kneel":
			return -1.0
	return 0.0


func _music_stream_for(state: String) -> AudioStream:
	var cc0_stream := Cc0.music_stream(state)
	return cc0_stream if cc0_stream != null else Synth.get_music_stem(state)


func set_music_state(state: String, crossfade_seconds: float = 1.4) -> void:
	var target := state
	if target == "paused":
		target = "calm"
	if not Synth.MUSIC_STATES.has(target):
		target = "menu"
	if target == music_state and music_player != null \
			and (music_player.playing or not _music_started \
				or ambient_only):
		return
	var previous_state := music_state
	music_state = target
	if Cc0.music_stem_name(previous_state) != "" \
			and Cc0.music_stem_name(previous_state) \
			== Cc0.music_stem_name(target) and _music_started \
			and not ambient_only and music_player != null \
			and music_player.playing:
		# Combat, enrage and climax share one CC0 loop. Intensity
		# changes move level and cutoff only, never restart it.
		return
	if _music_players.is_empty():
		return
	if not _music_started or ambient_only:
		# Record the state and preload its stem; playback starts when
		# the intro timer fires or Ambient Only is switched off.
		_assign_stream(music_player, _music_stream_for(target))
		return
	var next_index := 1 - _active_music
	var next_player: AudioStreamPlayer = _music_players[next_index]
	_assign_stream(next_player, _music_stream_for(target))
	next_player.volume_db = -60.0
	next_player.play()
	_active_music = next_index
	music_player = next_player
	_music_fade = 0.0
	_music_fade_seconds = maxf(crossfade_seconds, 0.05)


## Ambient Only / Music Off. Ambience and SFX keep playing, the music
## stem stops, and switching back resumes the current state stem.
## SettingsManager also mutes the Music bus, so the toggle holds even
## if a stem was mid crossfade.
func set_ambient_only(enabled: bool) -> void:
	if ambient_only == enabled and _music_started:
		return
	ambient_only = enabled
	if enabled:
		for player in _music_players:
			(player as AudioStreamPlayer).stop()
		start_ambience()
	elif _music_started and music_player != null:
		_assign_stream(music_player, _music_stream_for(music_state))
		music_player.volume_db = music_level_db_for_state(music_state)
		music_player.play()
		_music_fade = 1.0


## Brief music dip under a roar or explosion so the big sound owns the
## moment, then the stem comes back. Stored as a decaying duck value
## instead of a tween so crossfades and idle ducking compose cleanly.
func duck_music(amount_db: float = 7.0, seconds: float = 1.6) -> void:
	_transient_duck_db = maxf(_transient_duck_db, amount_db)
	# Decay rate is derived from the requested tail in _update_music_mix.
	_transient_duck_db = minf(_transient_duck_db,
		amount_db * clampf(seconds / 1.6, 0.5, 2.0))


## One mix pass per frame: manual crossfade, state level, idle and
## calm ducking, transient duck decay, and smoothed low pass cutoff.
## Idle means the hero has barely moved for several seconds during
## play; the stem sinks instead of looping at full presence.
func _update_music_mix(delta: float) -> void:
	if _music_players.is_empty():
		return
	_transient_duck_db = maxf(
		_transient_duck_db - delta * 5.5, 0.0)
	var idle_target := 0.0
	if game_state != null and String(game_state.state) == "playing" \
			and player_state != null \
			and float(player_state.get("ground_speed")) < 0.35 \
			and music_state in ["calm", "combat"]:
		_idle_seconds += delta
		if _idle_seconds > 6.0:
			idle_target = 6.0
	else:
		_idle_seconds = 0.0
	_idle_duck_db = lerpf(_idle_duck_db, idle_target,
		clampf(delta * 0.7, 0.0, 1.0))
	if _music_fade < 1.0:
		_music_fade = minf(_music_fade
			+ delta / _music_fade_seconds, 1.0)
	if not ambient_only and _music_started:
		var level := music_level_db_for_state(music_state) \
			- _transient_duck_db - _idle_duck_db
		for i in _music_players.size():
			var player: AudioStreamPlayer = _music_players[i]
			if i == _active_music:
				player.volume_db = lerpf(-42.0, level, _music_fade)
			elif player.playing:
				player.volume_db = lerpf(level, -60.0, _music_fade)
				if _music_fade >= 1.0:
					player.stop()
	# Smoothed cutoff toward the state target. Pause and low health
	# still win through _dsp_state, applied in _update_dsp_state.
	var cutoff_target := music_cutoff_for_state(music_state)
	if _dsp_state == "paused":
		cutoff_target = 900.0
	elif _dsp_state == "low_hp":
		cutoff_target = minf(cutoff_target, 2400.0)
	if absf(_music_cutoff_current - cutoff_target) > 4.0:
		_music_cutoff_current = lerpf(_music_cutoff_current,
			cutoff_target, clampf(delta * 1.8, 0.0, 1.0))
		_set_bus_lowpass("Music", _music_cutoff_current)


func _set_bus_lowpass(bus_name: String, cutoff_hz: float) -> void:
	var bus_index := AudioServer.get_bus_index(bus_name)
	if bus_index < 0:
		return
	for effect_index in AudioServer.get_bus_effect_count(bus_index):
		var effect := AudioServer.get_bus_effect(bus_index, effect_index)
		if effect is AudioEffectLowPassFilter:
			(effect as AudioEffectLowPassFilter).cutoff_hz = cutoff_hz


## Delayed tactile beat: shell clink after a shot, bolt cycle, reload
## magazine and rack beats timed across the reload. Capped so a burst
## of scheduling can never grow an unbounded queue on Android.
func schedule_sound(effect: String, delay_seconds: float,
		volume_db: float = 0.0, pitch: float = 1.0,
		position: Vector3 = Vector3.INF) -> void:
	if _scheduled.size() >= 24:
		_scheduled.pop_front()
	_scheduled.append({"effect": effect,
		"timer": maxf(delay_seconds, 0.0), "volume_db": volume_db,
		"pitch": pitch, "position": position})


func _update_scheduled(delta: float) -> void:
	for i in range(_scheduled.size() - 1, -1, -1):
		var entry: Dictionary = _scheduled[i]
		entry["timer"] = float(entry["timer"]) - delta
		if float(entry["timer"]) > 0.0:
			continue
		_scheduled.remove_at(i)
		var position: Vector3 = entry["position"]
		if position == Vector3.INF:
			play_sound(String(entry["effect"]),
				float(entry["volume_db"]), float(entry["pitch"]))
		else:
			play_at(String(entry["effect"]), position,
				float(entry["volume_db"]), float(entry["pitch"]), 0)


# --- SFX --------------------------------------------------------------------

func _priority_of(effect: String, override_priority: int) -> int:
	if override_priority >= 0:
		return clampi(override_priority, 0, 3)
	return int(PRIORITY.get(effect, 0))


func _next_variant(effect: String) -> int:
	var variant := int(_variant_counters.get(effect, 0))
	_variant_counters[effect] = variant + 1
	return variant


func _pick_voice(pool: Array, priority: int, positional: bool) -> Node:
	var best: Node = null
	var best_priority := 99
	var best_started := 0
	for node in pool:
		if positional and bool(node.get_meta("reserved", false)) \
				and priority < 2:
			continue
		if not node.playing:
			return node
		var voice_priority := int(node.get_meta("priority", 0))
		# Never steal an equal or higher priority voice. Roars and
		# explosions (3) can only be replaced by another 3, oldest first.
		if voice_priority > priority:
			continue
		if voice_priority == priority and priority < 3:
			continue
		var started := int(node.get_meta("started_msec", 0))
		if voice_priority < best_priority \
				or (voice_priority == best_priority
					and started < best_started):
			best = node
			best_priority = voice_priority
			best_started = started
	return best


## Bus choice for a world sound. Occlusion wins, then distance.
## Pure so tests can pin the routing without an audio device.
static func bus_for(distance: float, occluded: bool) -> String:
	if occluded:
		return "Occluded"
	if distance > 55.0:
		return "Distant"
	return "World"


## Doppler pitch factor for a moving source, clamped so thrown cars
## and traffic bend pitch without cartoon chipmunk extremes.
static func doppler_pitch(source_position: Vector3,
		source_velocity: Vector3, listener_position: Vector3,
		listener_velocity: Vector3) -> float:
	var to_listener := listener_position - source_position
	var distance := to_listener.length()
	if distance < 0.5:
		return 1.0
	var direction := to_listener / distance
	var closing := source_velocity.dot(direction) \
		- listener_velocity.dot(direction)
	var speed_of_sound := 343.0
	var factor := speed_of_sound / maxf(speed_of_sound - closing, 120.0)
	return clampf(factor, 0.85, 1.18)


func _listener() -> Vector3:
	if player_state != null and player_state.camera != null:
		return player_state.camera.global_position
	return _listener_position


func _is_occluded(position: Vector3, distance: float) -> bool:
	if player_state == null or player_state.camera == null \
			or player_state.player == null or distance < 9.0:
		return false
	var from: Vector3 = player_state.camera.global_position
	var query := PhysicsRayQueryParameters3D.create(from, position, 1)
	query.exclude = [player_state.player.get_rid()]
	var hit: Dictionary = player_state.player.get_world_3d() \
		.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	return from.distance_to(hit["position"]) < distance * 0.90


## Pause and low health muffle through the predefined Music and SFX
## lowpass inserts. Only effect parameters change at runtime. The
## bus graph itself is never mutated while audio may be running.
func _update_dsp_state(delta: float) -> void:
	_dsp_timer -= delta
	if _dsp_timer > 0.0 or game_state == null:
		return
	_dsp_timer = 0.20
	var state := "open"
	if String(game_state.state) == "paused":
		state = "paused"
	elif player_state != null and float(player_state.player_hp) < 30.0 \
			and String(game_state.state) == "playing":
		state = "low_hp"
	if state == _dsp_state:
		return
	_dsp_state = state
	# Music cutoff follows the stem state in _update_music_mix, which
	# also applies the pause and low health ceilings. SFX stays here.
	var sfx_cutoff := 18000.0
	if state == "paused":
		sfx_cutoff = 1500.0
	elif state == "low_hp":
		sfx_cutoff = 6800.0
	_set_bus_lowpass("SFX", sfx_cutoff)


func _pick_free_voice(pool: Array, priority: int,
		positional: bool) -> Node:
	for node in pool:
		if positional and bool(node.get_meta("reserved", false)) \
				and priority < 2:
			continue
		if not node.playing:
			return node
	return null


## CC0 layer voices never steal. If the pool is full, especially in
## Android safe mode, the synth body still plays and the sample layer
## is dropped instead of evicting a higher value sound.
func _play_cc0_layers(effect: String, variant: int, volume_db: float,
		pitch: float, priority: int, positional: bool,
		position: Vector3, bus: String, doppler: float) -> void:
	var entry := Cc0.effect_entry(effect)
	if entry.is_empty():
		return
	var streams: Array = []
	if String(entry[0]) == "layer":
		streams.append([Cc0.effect_stream(effect, variant),
			float(entry[1]), float(entry[2])])
	var extra := Cc0.extra_stream(effect, variant)
	if extra != null:
		streams.append([extra, -11.0, 0.78 if effect == "roar" else 1.0])
	for item in streams:
		var stream: AudioStream = item[0]
		if stream == null:
			continue
		var pool := positional_pool if positional else audio_pool
		var node: Node = _pick_free_voice(pool, priority, positional)
		if node == null:
			return
		if positional:
			var node3d := node as AudioStreamPlayer3D
			node3d.bus = bus if AudioServer.get_bus_index(bus) >= 0 else "SFX"
			node3d.global_position = position
			node3d.max_distance = float(MAX_DISTANCE[priority])
			node3d.unit_size = 9.0 if priority >= 3 else 6.0
		_assign_stream(node, stream)
		node.volume_db = volume_db + float(item[1])
		node.pitch_scale = _safe_pitch(pitch * doppler * float(item[2])
			* _rng.randf_range(0.97, 1.03))
		node.set_meta("priority", priority)
		node.set_meta("started_msec", Time.get_ticks_msec())
		node.play()


func _primary_stream(effect: String, variant: int) -> Array:
	var entry := Cc0.effect_entry(effect)
	if not entry.is_empty() and String(entry[0]) == "replace":
		var sample := Cc0.effect_stream(effect, variant)
		if sample != null:
			return [sample, float(entry[1]), float(entry[2])]
	return [Synth.get_stream_variant(effect, variant), 0.0, 1.0]


func play_sound(effect: String, volume_db: float = 0.0,
		pitch: float = 1.0) -> bool:
	if audio_pool.is_empty():
		return false
	var priority := _priority_of(effect, -1)
	var node: AudioStreamPlayer = _pick_voice(audio_pool, priority, false)
	if node == null:
		return false
	audio_index = (audio_index + 1) % audio_pool.size()
	var variant := _next_variant(effect)
	var primary := _primary_stream(effect, variant)
	_assign_stream(node, primary[0])
	node.volume_db = volume_db + float(primary[1]) \
		+ _rng.randf_range(-0.7, 0.7)
	var jitter := 0.10 if effect.begins_with("footstep") else 0.04
	node.pitch_scale = _safe_pitch(pitch * float(primary[2])
		* _rng.randf_range(1.0 - jitter, 1.0 + jitter))
	node.set_meta("priority", priority)
	node.set_meta("started_msec", Time.get_ticks_msec())
	node.play()
	_play_cc0_layers(effect, variant, volume_db, pitch, priority,
		false, Vector3.ZERO, "SFX", 1.0)
	if priority >= 3:
		duck_music()
	return true


## World SFX with distance attenuation, urban reverb send, distance
## and occlusion lowpass routing, and Doppler for moving sources.
func play_at(effect: String, position: Vector3,
		volume_db: float = 0.0, pitch: float = 1.0,
		priority_override: int = -1,
		source_velocity: Vector3 = Vector3.ZERO) -> bool:
	if positional_pool.is_empty():
		return play_sound(effect, volume_db, pitch)
	var priority := _priority_of(effect, priority_override)
	var node: AudioStreamPlayer3D = _pick_voice(
		positional_pool, priority, true)
	if node == null:
		return false
	var listener := _listener()
	var distance := listener.distance_to(position)
	var occluded := priority >= 1 and _is_occluded(position, distance)
	var bus := bus_for(distance, occluded)
	node.bus = bus if AudioServer.get_bus_index(bus) >= 0 else "SFX"
	node.global_position = position
	var variant := _next_variant(effect)
	var primary := _primary_stream(effect, variant)
	_assign_stream(node, primary[0])
	node.volume_db = volume_db + float(primary[1]) \
		+ _rng.randf_range(-0.7, 0.7)
	var doppler := doppler_pitch(position, source_velocity, listener,
		_listener_velocity)
	node.pitch_scale = _safe_pitch(pitch * doppler * float(primary[2])
		* _rng.randf_range(0.96, 1.04))
	node.max_distance = float(MAX_DISTANCE[priority])
	node.unit_size = 9.0 if priority >= 3 else 6.0
	node.set_meta("priority", priority)
	node.set_meta("started_msec", Time.get_ticks_msec())
	node.play()
	_play_cc0_layers(effect, variant, volume_db, pitch, priority,
		true, position, bus, doppler)
	if priority >= 3:
		duck_music()
	return true


func play_footstep(position: Vector3, surface: String = "concrete",
		running: bool = false) -> bool:
	var effect := "footstep_run" if running else "footstep"
	if surface in ["debris", "rubble", "glass"]:
		effect = "footstep_debris"
	return play_at(effect, position, -13.0 if running else -17.0,
		_rng.randf_range(0.92, 1.1), 0)


func play_building_creak(position: Vector3,
		intensity: float = 0.5) -> bool:
	return play_at("building_creak", position,
		lerpf(-16.0, -5.0, clampf(intensity, 0.0, 1.0)),
		_rng.randf_range(0.85, 1.1), 1)


# --- Director tick and prewarm ------------------------------------------------

func _process(delta: float) -> void:
	if player_state != null and player_state.camera != null and delta > 0.0:
		var camera_position: Vector3 = player_state.camera.global_position
		if _listener_position != Vector3.ZERO:
			_listener_velocity = (camera_position - _listener_position) / delta
			if _listener_velocity.length() > 40.0:
				_listener_velocity = _listener_velocity.limit_length(40.0)
		_listener_position = camera_position
	_update_dsp_state(delta)
	_update_music_mix(delta)
	_update_scheduled(delta)
	if game_state == null:
		return
	var state := String(game_state.state)
	if state != _last_game_state:
		_last_game_state = state
		if state == "menu":
			set_music_state("menu")
			set_ambience_intensity(0.3)
		elif state == "playing":
			_last_phase_index = -1
	if state != "playing":
		return
	# Music and ambience follow the run timeline, with the kneel window
	# and low monster health overriding the phase stem.
	var phase := Director.phase_for_elapsed(float(game_state.elapsed))
	var phase_index := int(phase["index"])
	if phase_index != _last_phase_index:
		_last_phase_index = phase_index
		set_ambience_intensity(float(phase["intensity"]))
	var target_music := String(phase["music"])
	if monster_controller != null:
		if String(monster_controller.monster_state) == "kneel":
			target_music = "kneel"
		elif String(monster_controller.monster_state) == "dead":
			target_music = "victory"
		elif float(monster_controller.monster_hp) \
				< MonsterCombatRules.MONSTER_MAX_HP * 0.25 \
				and target_music == "combat":
			target_music = "enrage"
	set_music_state(target_music)
	# Sparse distant city events so the avenue feels alive between fights.
	_event_timer -= delta
	if _event_timer <= 0.0:
		_event_timer = _rng.randf_range(7.0, 16.0)
		var spot := Vector3(_rng.randf_range(-18.0, 18.0), 2.0,
			_rng.randf_range(-130.0, 70.0))
		var roll := _rng.randf()
		if roll < 0.4:
			play_at("honk", spot, -18.0, _rng.randf_range(0.9, 1.15), 0)
		elif roll < 0.65 and _ambience_intensity > 0.5:
			play_at("siren", spot + Vector3(0, 6, 0), -20.0, 1.0, 0)
		elif roll < 0.85:
			play_building_creak(spot + Vector3(0, 14, 0),
				_ambience_intensity)
		else:
			play_at("car_alarm", spot, -20.0, 1.0, 0)


func _start_prewarm() -> void:
	if safe_mode:
		_queue_prewarm(["ui_click", "explosion", "roar", "bazooka",
			"laser", "sniper", "shotgun", "stomp", "shell_clink",
			"reload_rack", "music:combat", "music:calm",
			"variant:minigun:1", "variant:minigun:2",
			"variant:laser:1", "variant:cryo:1"])
		return
	_queue_prewarm(["ui_click", "alarm", "explosion", "roar", "bazooka",
		"rocket", "laser", "sniper", "shotgun", "stomp", "flesh_hit",
		"crumble", "music:combat", "music:calm", "music:kneel",
		"music:enrage", "music:climax", "music:victory", "music:defeat",
		"bow", "sword", "debris", "glass_shatter", "footstep",
		"footstep_run", "building_creak", "siren", "unlock",
		"checkpoint", "honk", "car_alarm", "scream", "reload",
		"minigun", "minigun_spin", "grenade", "railgun", "cryo", "cryo_hit",
		"shell_clink", "sniper_bolt", "reload_mag_out", "reload_mag_in",
		"reload_rack", "reload_shell", "overheat_hiss", "bow_draw",
		"rail_charge", "armor_hit", "grenade_bounce",
		"variant:minigun:1", "variant:minigun:2", "variant:minigun:3",
		"variant:laser:1", "variant:laser:2", "variant:cryo:1",
		"variant:cryo:2", "variant:sniper:1", "variant:shotgun:1"])


func _queue_prewarm(items: Array) -> void:
	for item in items:
		if not _prewarm_queue.has(item):
			_prewarm_queue.append(item)
	if not _prewarm_running and is_inside_tree():
		_prewarm_running = true
		_prewarm_step.call_deferred()


## Two syntheses per idle slice, off the critical path. A sound needed
## before its turn still generates on demand exactly as before.
func _prewarm_step() -> void:
	var budget := 2
	while budget > 0 and not _prewarm_queue.is_empty():
		var item := String(_prewarm_queue.pop_front())
		if item.begins_with("music:"):
			_music_stream_for(item.trim_prefix("music:"))
		elif item.begins_with("variant:"):
			var parts := item.split(":")
			Synth.get_stream_variant(parts[1], int(parts[2]))
		elif item.begins_with("ambience:"):
			var kind := item.trim_prefix("ambience:")
			var cc0_loop := Cc0.ambience_stream(kind)
			if cc0_loop == null:
				Synth.get_ambience_loop(kind)
			if ambience_players.has(kind):
				_ensure_ambience_stream(kind)
				_apply_ambience_levels()
		else:
			Synth.get_stream(item)
			Cc0.prewarm_effect(item)
		# A music stem or ambience loop is a whole slice by itself.
		budget -= 2 if item.contains(":") else 1
	if _prewarm_queue.is_empty():
		_prewarm_running = false
	else:
		get_tree().create_timer(0.04).timeout.connect(
			_prewarm_step, CONNECT_ONE_SHOT)
