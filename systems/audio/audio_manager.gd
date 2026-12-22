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
##   set_ambience_intensity(0..1) or set_ambience_levels(dict)
##   start_ambience() / stop_ambience()

const Synth := preload("res://systems/audio/synth_audio.gd")
const Director := preload("res://systems/progression/run_director.gd")

const PRIORITY: Dictionary = {
	"roar": 3, "explosion": 3, "crumble": 3,
	"bazooka": 2, "rocket": 2, "sniper": 2, "shotgun": 2, "stomp": 2,
	"grenade": 2, "railgun": 2,
	"laser": 1, "bow": 1, "sword": 1, "flesh_hit": 1, "core_hit": 1,
	"minigun": 1, "minigun_spin": 1, "cryo": 1, "cryo_hit": 1,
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
var _music_tween: Tween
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


func configure(settings: Dictionary) -> void:
	safe_mode = bool(settings.get("audio_safe_mode",
		OS.get_name() == "Android"))


func voice_limits() -> Dictionary:
	if safe_mode:
		return {"flat": 8, "positional": 12, "reserved": 4}
	if OS.get_name() == "Android":
		return {"flat": 10, "positional": 16, "reserved": 4}
	return {"flat": 14, "positional": 24, "reserved": 6}


func _retain_stream(player: Node, stream: AudioStreamWAV) -> void:
	# Keep an explicit strong reference for every stream handed to a
	# player. The synth caches already retain them, but playback lifetime
	# must not depend on cache implementation details.
	_retained_streams[player.get_instance_id()] = stream


func _assign_stream(player: Node, stream: AudioStreamWAV) -> void:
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
	_assign_stream(music_player, Synth.get_music_stem("menu"))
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
		"ambience:crowd", "ambience:siren", "ambience:alarm"])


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
		_assign_stream(player, Synth.get_ambience_loop(kind))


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
	})


# --- Music ------------------------------------------------------------------

func set_music_state(state: String, crossfade_seconds: float = 1.4) -> void:
	var target := state
	if target == "paused":
		target = "calm"
	if not Synth.MUSIC_STATES.has(target):
		target = "menu"
	if target == music_state and music_player != null \
			and (music_player.playing or not _music_started):
		return
	music_state = target
	if _music_players.is_empty():
		return
	if not _music_started:
		_assign_stream(music_player, Synth.get_music_stem(target))
		return
	var next_index := 1 - _active_music
	var next_player: AudioStreamPlayer = _music_players[next_index]
	var old_player: AudioStreamPlayer = _music_players[_active_music]
	_assign_stream(next_player, Synth.get_music_stem(target))
	next_player.volume_db = -60.0
	next_player.play()
	_active_music = next_index
	music_player = next_player
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = create_tween()
	_music_tween.set_parallel(true)
	_music_tween.tween_property(next_player, "volume_db", 0.0,
		crossfade_seconds)
	_music_tween.tween_property(old_player, "volume_db", -60.0,
		crossfade_seconds)
	_music_tween.chain().tween_callback(old_player.stop)


## Brief music dip under a roar or explosion so the big sound owns the
## moment, then the stem comes back.
func duck_music(amount_db: float = 7.0, seconds: float = 1.6) -> void:
	if music_player == null:
		return
	var tween := create_tween()
	tween.tween_property(music_player, "volume_db", -amount_db, 0.12)
	tween.tween_property(music_player, "volume_db", 0.0, seconds)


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
	var music_cutoff := 18000.0
	var sfx_cutoff := 18000.0
	if state == "paused":
		music_cutoff = 900.0
		sfx_cutoff = 1500.0
	elif state == "low_hp":
		music_cutoff = 5200.0
		sfx_cutoff = 6800.0
	for pair in [["Music", music_cutoff], ["SFX", sfx_cutoff]]:
		var bus_index := AudioServer.get_bus_index(String(pair[0]))
		if bus_index < 0:
			continue
		for effect_index in AudioServer.get_bus_effect_count(bus_index):
			var effect := AudioServer.get_bus_effect(bus_index, effect_index)
			if effect is AudioEffectLowPassFilter:
				(effect as AudioEffectLowPassFilter).cutoff_hz = float(pair[1])


func play_sound(effect: String, volume_db: float = 0.0,
		pitch: float = 1.0) -> bool:
	if audio_pool.is_empty():
		return false
	var priority := _priority_of(effect, -1)
	var node: AudioStreamPlayer = _pick_voice(audio_pool, priority, false)
	if node == null:
		return false
	audio_index = (audio_index + 1) % audio_pool.size()
	_assign_stream(node,
		Synth.get_stream_variant(effect, _next_variant(effect)))
	node.volume_db = volume_db + _rng.randf_range(-0.7, 0.7)
	var jitter := 0.10 if effect.begins_with("footstep") else 0.04
	node.pitch_scale = _safe_pitch(
		pitch * _rng.randf_range(1.0 - jitter, 1.0 + jitter))
	node.set_meta("priority", priority)
	node.set_meta("started_msec", Time.get_ticks_msec())
	node.play()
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
	_assign_stream(node,
		Synth.get_stream_variant(effect, _next_variant(effect)))
	node.volume_db = volume_db + _rng.randf_range(-0.7, 0.7)
	var doppler := doppler_pitch(position, source_velocity, listener,
		_listener_velocity)
	node.pitch_scale = _safe_pitch(pitch * doppler
		* _rng.randf_range(0.96, 1.04))
	node.max_distance = float(MAX_DISTANCE[priority])
	node.unit_size = 9.0 if priority >= 3 else 6.0
	node.set_meta("priority", priority)
	node.set_meta("started_msec", Time.get_ticks_msec())
	node.play()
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
			"laser", "stomp", "music:combat", "music:calm"])
		return
	_queue_prewarm(["ui_click", "alarm", "explosion", "roar", "bazooka",
		"rocket", "laser", "sniper", "shotgun", "stomp", "flesh_hit",
		"crumble", "music:combat", "music:calm", "music:kneel",
		"music:enrage", "music:climax", "music:victory", "music:defeat",
		"bow", "sword", "debris", "glass_shatter", "footstep",
		"footstep_run", "building_creak", "siren", "unlock",
		"checkpoint", "honk", "car_alarm", "scream", "reload",
		"minigun", "minigun_spin", "grenade", "railgun", "cryo", "cryo_hit"])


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
			Synth.get_music_stem(item.trim_prefix("music:"))
		elif item.begins_with("ambience:"):
			var kind := item.trim_prefix("ambience:")
			Synth.get_ambience_loop(kind)
			if ambience_players.has(kind):
				_ensure_ambience_stream(kind)
				_apply_ambience_levels()
		else:
			Synth.get_stream(item)
		# A music stem or ambience loop is a whole slice by itself.
		budget -= 2 if item.contains(":") else 1
	if _prewarm_queue.is_empty():
		_prewarm_running = false
	else:
		get_tree().create_timer(0.04).timeout.connect(
			_prewarm_step, CONNECT_ONE_SHOT)
