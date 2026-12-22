class_name SynthAudio
extends RefCounted
## Procedural sound effects generated as AudioStreamWAV data at runtime.
## No audio files are shipped; every effect is a small synthesized buffer.

const SAMPLE_RATE := 44100
const CHANNELS := 2
const BYTES_PER_FRAME := 4 # 16 bit stereo

static var _cache: Dictionary = {}
static var _ambience_cache: Dictionary = {}
static var _music_cache_by_state: Dictionary = {}


## Layered effect profiles. Each layer is
## [kind, delay, duration, freq_start, freq_end, volume, decay] where kind
## is tone, sub, noise, crackle or growl. A bazooka is a launch thump plus
## backblast whoosh plus motor hiss, an explosion is sub boom plus crack
## plus debris crackle, a roar is growl plus snarl harmonics plus breath.
const PROFILES: Dictionary = {
	"bazooka": [1.1, [["sub", 0.0, 0.5, 150.0, 42.0, 0.95, 2.2], ["noise", 0.0, 0.7, 900.0, 300.0, 0.65, 1.6], ["noise", 0.06, 0.9, 2400.0, 700.0, 0.3, 1.2], ["crackle", 0.05, 0.8, 0.0, 0.0, 0.3, 1.4]]],
	"rocket": [1.0, [["noise", 0.0, 0.8, 1600.0, 500.0, 0.6, 1.4], ["tone", 0.0, 0.5, 320.0, 110.0, 0.5, 1.8], ["noise", 0.1, 0.8, 3000.0, 900.0, 0.26, 1.1], ["sub", 0.0, 0.35, 120.0, 50.0, 0.6, 2.4]]],
	"laser": [0.3, [["tone", 0.0, 0.18, 1500.0, 340.0, 0.5, 1.6], ["tone", 0.0, 0.14, 2900.0, 900.0, 0.22, 2.0], ["noise", 0.0, 0.1, 4000.0, 1500.0, 0.18, 2.2]]],
	"sniper": [1.2, [["noise", 0.0, 0.16, 5000.0, 1200.0, 0.95, 2.6], ["sub", 0.0, 0.45, 180.0, 48.0, 0.9, 2.4], ["noise", 0.22, 0.5, 2200.0, 600.0, 0.3, 1.6], ["noise", 0.48, 0.6, 1500.0, 400.0, 0.16, 1.4], ["tone", 0.34, 0.08, 900.0, 1400.0, 0.2, 2.0]]],
	"shotgun": [0.9, [["noise", 0.0, 0.35, 2600.0, 500.0, 0.95, 2.2], ["sub", 0.0, 0.4, 150.0, 44.0, 0.9, 2.4], ["crackle", 0.02, 0.4, 0.0, 0.0, 0.35, 1.8], ["noise", 0.3, 0.45, 1200.0, 350.0, 0.2, 1.5], ["tone", 0.42, 0.1, 500.0, 900.0, 0.22, 2.0]]],
	"bow": [0.45, [["tone", 0.0, 0.12, 620.0, 1180.0, 0.4, 2.2], ["noise", 0.03, 0.3, 1800.0, 700.0, 0.22, 1.5], ["sub", 0.0, 0.14, 210.0, 120.0, 0.35, 2.6]]],
	"sword": [0.4, [["noise", 0.0, 0.24, 3200.0, 900.0, 0.45, 1.6], ["tone", 0.02, 0.3, 2100.0, 1500.0, 0.18, 1.8], ["tone", 0.0, 0.16, 900.0, 500.0, 0.2, 2.2]]],
	"minigun": [0.22, [["noise", 0.0, 0.12, 3600.0, 900.0, 0.72, 2.6], ["sub", 0.0, 0.14, 170.0, 70.0, 0.55, 2.6], ["crackle", 0.03, 0.12, 0.0, 0.0, 0.2, 2.2]]],
	"minigun_spin": [0.65, [["tone", 0.0, 0.58, 240.0, 980.0, 0.34, 1.1], ["noise", 0.0, 0.58, 900.0, 2600.0, 0.28, 1.2], ["tone", 0.08, 0.45, 480.0, 1500.0, 0.16, 1.2]]],
	"grenade": [0.75, [["sub", 0.0, 0.32, 190.0, 62.0, 0.85, 2.3], ["noise", 0.0, 0.42, 1300.0, 380.0, 0.55, 1.7], ["tone", 0.05, 0.3, 520.0, 260.0, 0.22, 1.8]]],
	"railgun": [1.15, [["tone", 0.0, 0.42, 2600.0, 180.0, 0.72, 1.7], ["noise", 0.0, 0.28, 6200.0, 900.0, 0.9, 2.3], ["sub", 0.0, 0.62, 150.0, 34.0, 0.9, 2.0], ["tone", 0.1, 0.7, 3400.0, 900.0, 0.24, 1.5]]],
	"cryo": [0.42, [["noise", 0.0, 0.34, 5200.0, 1800.0, 0.5, 1.5], ["tone", 0.0, 0.3, 1800.0, 2600.0, 0.24, 1.6], ["crackle", 0.04, 0.3, 0.0, 0.0, 0.28, 1.8]]],
	"cryo_hit": [0.5, [["crackle", 0.0, 0.42, 0.0, 0.0, 0.5, 1.7], ["tone", 0.0, 0.34, 2800.0, 1500.0, 0.28, 1.8], ["noise", 0.0, 0.24, 6000.0, 2400.0, 0.3, 2.0]]],
	"explosion": [2.2, [["sub", 0.0, 1.4, 110.0, 26.0, 1.0, 1.7], ["noise", 0.0, 0.5, 3000.0, 300.0, 0.85, 2.0], ["noise", 0.08, 1.6, 700.0, 120.0, 0.55, 1.3], ["crackle", 0.15, 1.8, 0.0, 0.0, 0.42, 1.1], ["sub", 0.3, 1.2, 64.0, 30.0, 0.6, 1.5]]],
	"debris": [1.4, [["crackle", 0.0, 1.2, 0.0, 0.0, 0.5, 1.2], ["noise", 0.0, 0.9, 900.0, 200.0, 0.3, 1.4], ["sub", 0.1, 0.7, 80.0, 36.0, 0.4, 1.8]]],
	"glass_shatter": [0.8, [["crackle", 0.0, 0.6, 0.0, 0.0, 0.55, 1.6], ["tone", 0.0, 0.3, 3400.0, 2600.0, 0.2, 2.0], ["noise", 0.0, 0.25, 6000.0, 2500.0, 0.35, 2.2]]],
	"hit": [0.3, [["tone", 0.0, 0.14, 420.0, 180.0, 0.5, 2.2], ["noise", 0.0, 0.12, 1400.0, 500.0, 0.3, 2.2]]],
	"flesh_hit": [0.5, [["sub", 0.0, 0.28, 160.0, 60.0, 0.7, 2.2], ["noise", 0.0, 0.22, 800.0, 220.0, 0.5, 1.9], ["crackle", 0.02, 0.3, 0.0, 0.0, 0.22, 1.8]]],
	"core_hit": [0.6, [["tone", 0.0, 0.35, 880.0, 1760.0, 0.55, 1.6], ["tone", 0.0, 0.3, 1320.0, 2200.0, 0.3, 1.8], ["noise", 0.0, 0.2, 3000.0, 1200.0, 0.2, 2.0]]],
	"roar": [2.4, [["growl", 0.0, 1.9, 82.0, 52.0, 1.0, 1.1], ["growl", 0.05, 1.7, 164.0, 104.0, 0.55, 1.2], ["noise", 0.0, 1.8, 900.0, 260.0, 0.42, 1.1], ["sub", 0.0, 2.0, 48.0, 30.0, 0.8, 1.2], ["noise", 0.7, 1.4, 1400.0, 420.0, 0.18, 1.3]]],
	"stomp": [0.9, [["sub", 0.0, 0.6, 84.0, 30.0, 0.95, 2.0], ["noise", 0.0, 0.4, 600.0, 140.0, 0.45, 1.8], ["crackle", 0.03, 0.5, 0.0, 0.0, 0.25, 1.6]]],
	"honk": [0.35, [["tone", 0.0, 0.28, 392.0, 392.0, 0.4, 1.2], ["tone", 0.0, 0.28, 494.0, 494.0, 0.3, 1.2]]],
	"car_alarm": [1.1, [["tone", 0.0, 0.18, 880.0, 660.0, 0.32, 1.4], ["tone", 0.24, 0.18, 880.0, 660.0, 0.32, 1.4], ["tone", 0.48, 0.18, 880.0, 660.0, 0.32, 1.4], ["tone", 0.72, 0.18, 880.0, 660.0, 0.3, 1.4]]],
	"jump": [0.25, [["tone", 0.0, 0.18, 320.0, 640.0, 0.3, 1.8]]],
	"dash": [0.35, [["noise", 0.0, 0.26, 900.0, 2400.0, 0.4, 1.6], ["tone", 0.0, 0.2, 500.0, 1100.0, 0.2, 1.8]]],
	"swap": [0.18, [["tone", 0.0, 0.12, 660.0, 990.0, 0.35, 1.8]]],
	"alarm": [0.9, [["tone", 0.0, 0.4, 740.0, 520.0, 0.42, 1.3], ["tone", 0.42, 0.4, 740.0, 520.0, 0.42, 1.3]]],
	"ui_click": [0.12, [["tone", 0.0, 0.09, 880.0, 1180.0, 0.35, 2.0]]],
	"reload": [0.45, [["tone", 0.0, 0.1, 300.0, 620.0, 0.4, 2.2], ["noise", 0.16, 0.12, 1800.0, 700.0, 0.35, 2.2], ["tone", 0.3, 0.1, 520.0, 880.0, 0.35, 2.2]]],
	"empty": [0.15, [["tone", 0.0, 0.1, 1200.0, 700.0, 0.4, 2.2]]],
	"crumble": [1.8, [["noise", 0.0, 1.4, 500.0, 90.0, 0.8, 1.3], ["sub", 0.0, 1.2, 88.0, 34.0, 0.8, 1.5], ["crackle", 0.1, 1.5, 0.0, 0.0, 0.5, 1.1]]],
	"scream": [0.6, [["growl", 0.0, 0.5, 980.0, 1420.0, 0.3, 1.4], ["tone", 0.0, 0.45, 1470.0, 1900.0, 0.16, 1.5]]],
	"thock": [0.3, [["sub", 0.0, 0.16, 240.0, 110.0, 0.65, 2.6], ["noise", 0.0, 0.1, 1200.0, 400.0, 0.3, 2.4], ["tone", 0.01, 0.14, 520.0, 300.0, 0.2, 2.4]]],
	"sizzle": [0.35, [["noise", 0.0, 0.28, 5000.0, 1800.0, 0.3, 1.7], ["tone", 0.0, 0.2, 2400.0, 1600.0, 0.15, 1.9], ["crackle", 0.0, 0.25, 0.0, 0.0, 0.18, 1.8]]],
	"footstep": [0.16, [["noise", 0.0, 0.09, 700.0, 220.0, 0.5, 2.6], ["sub", 0.0, 0.1, 130.0, 70.0, 0.35, 2.8]]],
	"footstep_run": [0.14, [["noise", 0.0, 0.08, 1000.0, 300.0, 0.62, 2.4], ["sub", 0.0, 0.09, 150.0, 80.0, 0.45, 2.6], ["crackle", 0.0, 0.08, 0.0, 0.0, 0.16, 2.2]]],
	"footstep_debris": [0.22, [["crackle", 0.0, 0.18, 0.0, 0.0, 0.5, 1.8], ["noise", 0.0, 0.12, 900.0, 260.0, 0.4, 2.2]]],
	"building_creak": [1.6, [["growl", 0.0, 1.3, 96.0, 64.0, 0.4, 1.0], ["tone", 0.15, 0.9, 210.0, 150.0, 0.18, 1.1], ["crackle", 0.3, 1.0, 0.0, 0.0, 0.2, 1.2]]],
	"siren": [2.4, [["tone", 0.0, 1.1, 720.0, 1180.0, 0.34, 0.7], ["tone", 1.15, 1.1, 1180.0, 720.0, 0.34, 0.7]]],
	"alarm_bell": [1.2, [["tone", 0.0, 0.5, 1560.0, 1560.0, 0.3, 1.6], ["tone", 0.55, 0.5, 1560.0, 1560.0, 0.3, 1.6], ["tone", 0.0, 0.5, 2340.0, 2340.0, 0.12, 1.8]]],
	"crowd_gasp": [0.7, [["noise", 0.0, 0.55, 1600.0, 900.0, 0.4, 1.3], ["growl", 0.05, 0.45, 620.0, 880.0, 0.14, 1.4]]],
	"unlock": [0.7, [["tone", 0.0, 0.25, 660.0, 660.0, 0.35, 1.5], ["tone", 0.14, 0.25, 880.0, 880.0, 0.35, 1.5], ["tone", 0.28, 0.35, 1320.0, 1320.0, 0.4, 1.4]]],
	"checkpoint": [0.6, [["tone", 0.0, 0.3, 523.0, 523.0, 0.32, 1.5], ["tone", 0.18, 0.35, 784.0, 784.0, 0.36, 1.4]]],
}


static func effect_names() -> Array:
	return PROFILES.keys()


static func profile_layer_count(effect: String) -> int:
	if not PROFILES.has(effect):
		return 0
	return (PROFILES[effect][1] as Array).size()


static func get_stream(effect: String) -> AudioStreamWAV:
	return get_stream_variant(effect, 0)


## Deterministic variants: same effect, different noise seed and a small
## frequency shift, so repeated hits and footsteps do not sound like one
## sample retriggered.
static func get_stream_variant(effect: String, variant: int) -> AudioStreamWAV:
	var key := effect + "#" + str(variant % 4)
	if _cache.has(key):
		return _cache[key]
	var profile: Array = PROFILES.get(effect,
		[0.2, [["tone", 0.0, 0.15, 440.0, 440.0, 0.4, 1.8]]])
	var stream := _make_layered(float(profile[0]), profile[1],
		987123 + variant * 7919, 1.0 + float(variant % 4 - 1) * 0.035)
	_cache[key] = stream
	return stream


static func frame_count(stream: AudioStreamWAV) -> int:
	return stream.data.size() / BYTES_PER_FRAME


static func stream_is_safe(stream: AudioStreamWAV) -> bool:
	var frames := frame_count(stream)
	if stream.mix_rate != SAMPLE_RATE or not stream.stereo:
		return false
	if stream.data.size() != frames * BYTES_PER_FRAME or frames <= 0:
		return false
	if stream.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		return true
	return stream.loop_begin >= 0 and stream.loop_end >= stream.loop_begin \
		and stream.loop_end < frames


static func _make_stream(frames: int, data: PackedByteArray,
		looping: bool = false) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = true
	stream.data = data
	if looping:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		# Godot 4.8 treats loop_end as an inclusive decode limit in the
		# WAV mixer. frames would read one PCM frame past the buffer in
		# the native audio callback; frames - 1 is the last valid frame.
		stream.loop_end = maxi(frames - 1, 0)
	return stream


static func _encode_stereo_frame(data: PackedByteArray, frame: int,
		value: float) -> void:
	var sample := int(clampf(value, -1.0, 1.0) * 32767.0)
	data.encode_s16(frame * BYTES_PER_FRAME, sample)
	data.encode_s16(frame * BYTES_PER_FRAME + 2, sample)


static func is_cached(effect: String) -> bool:
	return _cache.has(effect + "#0")


## Builds streams ahead of first use. AudioManager calls this in small
## deferred chunks so synthesis never blocks a gameplay frame.
static func prewarm(effects: Array) -> void:
	for effect in effects:
		get_stream(String(effect))


## Mixes the profile layers into one buffer. Noise runs through a one pole
## lowpass whose cutoff follows the layer sweep, crackle is sparse random
## pops for debris and glass, growl is amplitude modulated harmonics.
static func _make_layered(duration: float, layers: Array,
		seed_value: int = 987123, freq_scale: float = 1.0) -> AudioStreamWAV:
	var frames := int(duration * SAMPLE_RATE)
	var mix := PackedFloat32Array()
	mix.resize(frames)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for layer in layers:
		var kind := String(layer[0])
		var start := int(float(layer[1]) * SAMPLE_RATE)
		var count := int(float(layer[2]) * SAMPLE_RATE)
		var freq_start := float(layer[3]) * freq_scale
		var freq_end := float(layer[4]) * freq_scale
		var volume := float(layer[5])
		var decay := float(layer[6])
		var phase := 0.0
		var noise_state := 0.0
		for i in count:
			var index := start + i
			if index >= frames:
				break
			var t := float(i) / float(maxi(count - 1, 1))
			var freq := lerpf(freq_start, freq_end, t)
			phase += TAU * freq / SAMPLE_RATE
			var sample := 0.0
			match kind:
				"tone":
					sample = sin(phase) + 0.3 * sin(phase * 2.0)
				"sub":
					sample = sin(phase) * 1.15
				"growl":
					sample = sin(phase) + 0.55 * sin(phase * 2.0) \
						+ 0.3 * sin(phase * 3.01)
					var am := 0.55 + 0.45 * sin(TAU * 11.0 * float(i) / SAMPLE_RATE)
					sample *= am
				"noise":
					var alpha := clampf(freq / 9000.0, 0.02, 0.85)
					noise_state = lerpf(noise_state,
						rng.randf_range(-1.0, 1.0), alpha)
					sample = noise_state * 1.6
				"crackle":
					if rng.randf() < 0.012:
						noise_state = rng.randf_range(0.5, 1.0) \
							* (1.0 if rng.randf() < 0.5 else -1.0)
					noise_state *= 0.82
					sample = noise_state
			var envelope := pow(1.0 - t, decay) * minf(1.0, t * 60.0 + 0.15)
			mix[index] += sample * envelope * volume
	var data := PackedByteArray()
	data.resize(frames * BYTES_PER_FRAME)
	for i in frames:
		_encode_stereo_frame(data, i, tanh(mix[i] * 0.9))
	return _make_stream(frames, data)


static var _music_cache: AudioStreamWAV = null

const MUSIC_STATES: Array = ["menu", "calm", "combat", "kneel",
	"enrage", "climax", "victory", "defeat"]

## Music is synthesized stems per run state instead of one loop for
## everything: menu and calm are soft pads, combat adds drums and bass,
## kneel tightens to a pulse, enrage and climax push tempo and drive,
## victory resolves major, defeat falls minor. AudioManager crossfades
## between states as the run timeline and monster state change.
static func get_music_loop() -> AudioStreamWAV:
	if _music_cache != null:
		return _music_cache
	_music_cache = get_music_stem("menu")
	return _music_cache


static func get_music_stem(state: String) -> AudioStreamWAV:
	var key := state if MUSIC_STATES.has(state) else "menu"
	if _music_cache_by_state.has(key):
		return _music_cache_by_state[key]
	# note_time, bars of chord tones, arp gain, bass gain, drum gain,
	# pad gain, drive. Minor keys for danger, major for relief.
	var config: Array = {
		"menu": [0.30, [[220.0, 261.63, 329.63], [174.61, 220.0, 261.63],
			[261.63, 329.63, 392.0], [196.0, 246.94, 293.66]],
			0.20, 0.16, 0.0, 0.10, 0.0],
		"calm": [0.34, [[261.63, 329.63, 392.0], [220.0, 261.63, 329.63],
			[174.61, 220.0, 261.63], [196.0, 246.94, 293.66]],
			0.16, 0.12, 0.0, 0.14, 0.0],
		"combat": [0.22, [[220.0, 261.63, 329.63], [220.0, 261.63, 329.63],
			[174.61, 220.0, 261.63], [196.0, 246.94, 311.13]],
			0.26, 0.30, 0.5, 0.05, 0.25],
		"kneel": [0.18, [[220.0, 261.63, 329.63], [233.08, 293.66, 349.23],
			[220.0, 261.63, 329.63], [246.94, 311.13, 392.0]],
			0.30, 0.34, 0.65, 0.03, 0.4],
		"enrage": [0.17, [[196.0, 233.08, 293.66], [196.0, 233.08, 293.66],
			[185.0, 220.0, 277.18], [207.65, 261.63, 311.13]],
			0.28, 0.38, 0.8, 0.02, 0.7],
		"climax": [0.15, [[220.0, 261.63, 329.63], [207.65, 261.63, 311.13],
			[196.0, 246.94, 293.66], [233.08, 293.66, 349.23]],
			0.32, 0.42, 1.0, 0.04, 0.85],
		"victory": [0.26, [[261.63, 329.63, 392.0], [349.23, 440.0, 523.25],
			[392.0, 493.88, 587.33], [523.25, 659.25, 783.99]],
			0.28, 0.22, 0.25, 0.12, 0.0],
		"defeat": [0.42, [[220.0, 261.63, 329.63], [196.0, 233.08, 293.66],
			[174.61, 207.65, 261.63], [164.81, 196.0, 246.94]],
			0.14, 0.18, 0.0, 0.16, 0.0],
	}[key]
	var note_time := float(config[0])
	var bars: Array = config[1]
	var arp_gain := float(config[2])
	var bass_gain := float(config[3])
	var drum_gain := float(config[4])
	var pad_gain := float(config[5])
	var drive := float(config[6])
	var steps_per_bar := 8
	var total_steps := bars.size() * steps_per_bar
	var frames := int(note_time * float(total_steps) * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(frames * BYTES_PER_FRAME)
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var noise_state := 0.0
	for i in frames:
		var t := float(i) / SAMPLE_RATE
		var step := int(t / note_time) % total_steps
		var bar: Array = bars[step / steps_per_bar]
		var step_in_bar := step % steps_per_bar
		var freq: float = float(bar[step_in_bar % 3]) \
			* (2.0 if step_in_bar >= 4 else 1.0)
		var local := fmod(t, note_time) / note_time
		var envelope := pow(1.0 - local, 1.4)
		var sample := sin(TAU * freq * t) * arp_gain * envelope
		sample += sin(TAU * freq * 2.0 * t) * arp_gain * 0.35 * envelope
		# Bass pulses on eighth notes, harder as intensity rises.
		var bass_freq: float = float(bar[0]) * 0.5
		var bass_env := pow(1.0 - local, 0.8)
		sample += sin(TAU * bass_freq * t) * bass_gain * bass_env
		sample += sin(TAU * bass_freq * 2.0 * t) * bass_gain * 0.3 \
			* bass_env * drive
		# Pad chord under everything.
		for tone in bar:
			sample += sin(TAU * float(tone) * t) * pad_gain / 3.0
		# Drums: kick on quarters, hat noise on offbeats.
		if drum_gain > 0.0:
			if step_in_bar % 2 == 0:
				sample += sin(TAU * lerpf(120.0, 45.0, local) * t) \
					* drum_gain * 0.55 * pow(1.0 - local, 2.2)
			else:
				noise_state = lerpf(noise_state,
					rng.randf_range(-1.0, 1.0), 0.55)
				sample += noise_state * drum_gain * 0.16 \
					* pow(1.0 - local, 3.0)
		_encode_stereo_frame(data, i,
			tanh(sample * (1.0 + drive * 0.5)))
	var stream := _make_stream(frames, data, true)
	_music_cache_by_state[key] = stream
	return stream


const AMBIENCE_KINDS: Array = ["traffic", "wind", "crowd", "siren",
	"alarm"]

## Seamless city ambience loops. Traffic is low rumble with passing
## swells, wind is slow filtered noise, crowd is murmur with soft
## chirps, siren and alarm are distant loops the director fades in as
## destruction climbs. All loop points crossfade by construction: the
## modulation periods divide the loop length.
static func get_ambience_loop(kind: String) -> AudioStreamWAV:
	var key := kind if AMBIENCE_KINDS.has(kind) else "wind"
	if _ambience_cache.has(key):
		return _ambience_cache[key]
	var duration := 8.0
	var frames := int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(frames * BYTES_PER_FRAME)
	var rng := RandomNumberGenerator.new()
	rng.seed = 13579 + AMBIENCE_KINDS.find(key) * 101
	var noise_state := 0.0
	var slow_state := 0.0
	for i in frames:
		var t := float(i) / SAMPLE_RATE
		var phase := t / duration
		var sample := 0.0
		match key:
			"traffic":
				noise_state = lerpf(noise_state,
					rng.randf_range(-1.0, 1.0), 0.045)
				slow_state = lerpf(slow_state, noise_state, 0.01)
				var swell := 0.65 + 0.35 * sin(TAU * 2.0 * phase)
				sample = slow_state * 2.4 * swell \
					+ sin(TAU * 55.0 * t) * 0.05
			"wind":
				noise_state = lerpf(noise_state,
					rng.randf_range(-1.0, 1.0), 0.08)
				var gust := 0.55 + 0.45 * sin(TAU * phase - 1.2) \
					* sin(TAU * 3.0 * phase)
				sample = noise_state * 1.1 * maxf(gust, 0.12)
			"crowd":
				noise_state = lerpf(noise_state,
					rng.randf_range(-1.0, 1.0), 0.22)
				var murmur := 0.7 + 0.3 * sin(TAU * 5.0 * phase) \
					* sin(TAU * 2.0 * phase + 0.7)
				sample = noise_state * 0.5 * murmur
				sample += sin(TAU * (520.0 + 140.0
					* sin(TAU * 4.0 * phase)) * t) * 0.035 * murmur
			"siren":
				var wail := 760.0 + 340.0 * sin(TAU * 2.0 * phase)
				sample = sin(TAU * wail * t) * 0.16 \
					+ sin(TAU * wail * 2.0 * t) * 0.04
				noise_state = lerpf(noise_state,
					rng.randf_range(-1.0, 1.0), 0.05)
				sample += noise_state * 0.25
			"alarm":
				var bell: float = 0.5 + 0.5 * signf(sin(TAU * 2.0 * phase))
				sample = sin(TAU * 1244.0 * t) * 0.10 * bell \
					+ sin(TAU * 1866.0 * t) * 0.04 * bell
		# Short crossfade at the loop seam kills clicks.
		var seam := minf(phase, 1.0 - phase) * duration
		var fade := clampf(seam / 0.25, 0.25, 1.0)
		_encode_stereo_frame(data, i, sample * fade)
	var stream := _make_stream(frames, data, true)
	_ambience_cache[key] = stream
	return stream
