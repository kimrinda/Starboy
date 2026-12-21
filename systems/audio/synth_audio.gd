class_name SynthAudio
extends RefCounted
## Procedural sound effects generated as AudioStreamWAV data at runtime.
## No audio files are shipped; every effect is a small synthesized buffer.

const SAMPLE_RATE := 22050

static var _cache: Dictionary = {}


## Layered effect profiles. Each layer is
## [kind, delay, duration, freq_start, freq_end, volume, decay] where kind
## is tone, sub, noise, crackle or growl. A bazooka is a launch thump plus
## backblast whoosh plus motor hiss, an explosion is sub boom plus crack
## plus debris crackle, a roar is growl plus snarl harmonics plus breath.
const PROFILES: Dictionary = {
	"bazooka": [1.1, [["sub", 0.0, 0.5, 150.0, 42.0, 0.95, 2.2],
		["noise", 0.0, 0.7, 900.0, 300.0, 0.65, 1.6],
		["noise", 0.06, 0.9, 2400.0, 700.0, 0.3, 1.2],
		["crackle", 0.05, 0.8, 0.0, 0.0, 0.3, 1.4]]],
	"rocket": [1.0, [["noise", 0.0, 0.8, 1600.0, 500.0, 0.6, 1.4],
		["tone", 0.0, 0.5, 320.0, 110.0, 0.5, 1.8],
		["noise", 0.1, 0.8, 3000.0, 900.0, 0.26, 1.1],
		["sub", 0.0, 0.35, 120.0, 50.0, 0.6, 2.4]]],
	"laser": [0.3, [["tone", 0.0, 0.18, 1500.0, 340.0, 0.5, 1.6],
		["tone", 0.0, 0.14, 2900.0, 900.0, 0.22, 2.0],
		["noise", 0.0, 0.1, 4000.0, 1500.0, 0.18, 2.2]]],
	"sniper": [1.2, [["noise", 0.0, 0.16, 5000.0, 1200.0, 0.95, 2.6],
		["sub", 0.0, 0.45, 180.0, 48.0, 0.9, 2.4],
		["noise", 0.22, 0.5, 2200.0, 600.0, 0.3, 1.6],
		["noise", 0.48, 0.6, 1500.0, 400.0, 0.16, 1.4],
		["tone", 0.34, 0.08, 900.0, 1400.0, 0.2, 2.0]]],
	"shotgun": [0.9, [["noise", 0.0, 0.35, 2600.0, 500.0, 0.95, 2.2],
		["sub", 0.0, 0.4, 150.0, 44.0, 0.9, 2.4],
		["crackle", 0.02, 0.4, 0.0, 0.0, 0.35, 1.8],
		["noise", 0.3, 0.45, 1200.0, 350.0, 0.2, 1.5],
		["tone", 0.42, 0.1, 500.0, 900.0, 0.22, 2.0]]],
	"bow": [0.45, [["tone", 0.0, 0.12, 620.0, 1180.0, 0.4, 2.2],
		["noise", 0.03, 0.3, 1800.0, 700.0, 0.22, 1.5],
		["sub", 0.0, 0.14, 210.0, 120.0, 0.35, 2.6]]],
	"sword": [0.4, [["noise", 0.0, 0.24, 3200.0, 900.0, 0.45, 1.6],
		["tone", 0.02, 0.3, 2100.0, 1500.0, 0.18, 1.8],
		["tone", 0.0, 0.16, 900.0, 500.0, 0.2, 2.2]]],
	"explosion": [2.2, [["sub", 0.0, 1.4, 110.0, 26.0, 1.0, 1.7],
		["noise", 0.0, 0.5, 3000.0, 300.0, 0.85, 2.0],
		["noise", 0.08, 1.6, 700.0, 120.0, 0.55, 1.3],
		["crackle", 0.15, 1.8, 0.0, 0.0, 0.42, 1.1],
		["sub", 0.3, 1.2, 64.0, 30.0, 0.6, 1.5]]],
	"debris": [1.4, [["crackle", 0.0, 1.2, 0.0, 0.0, 0.5, 1.2],
		["noise", 0.0, 0.9, 900.0, 200.0, 0.3, 1.4],
		["sub", 0.1, 0.7, 80.0, 36.0, 0.4, 1.8]]],
	"glass_shatter": [0.8, [["crackle", 0.0, 0.6, 0.0, 0.0, 0.55, 1.6],
		["tone", 0.0, 0.3, 3400.0, 2600.0, 0.2, 2.0],
		["noise", 0.0, 0.25, 6000.0, 2500.0, 0.35, 2.2]]],
	"hit": [0.3, [["tone", 0.0, 0.14, 420.0, 180.0, 0.5, 2.2],
		["noise", 0.0, 0.12, 1400.0, 500.0, 0.3, 2.2]]],
	"flesh_hit": [0.5, [["sub", 0.0, 0.28, 160.0, 60.0, 0.7, 2.2],
		["noise", 0.0, 0.22, 800.0, 220.0, 0.5, 1.9],
		["crackle", 0.02, 0.3, 0.0, 0.0, 0.22, 1.8]]],
	"core_hit": [0.6, [["tone", 0.0, 0.35, 880.0, 1760.0, 0.55, 1.6],
		["tone", 0.0, 0.3, 1320.0, 2200.0, 0.3, 1.8],
		["noise", 0.0, 0.2, 3000.0, 1200.0, 0.2, 2.0]]],
	"roar": [2.4, [["growl", 0.0, 1.9, 82.0, 52.0, 1.0, 1.1],
		["growl", 0.05, 1.7, 164.0, 104.0, 0.55, 1.2],
		["noise", 0.0, 1.8, 900.0, 260.0, 0.42, 1.1],
		["sub", 0.0, 2.0, 48.0, 30.0, 0.8, 1.2],
		["noise", 0.7, 1.4, 1400.0, 420.0, 0.18, 1.3]]],
	"stomp": [0.9, [["sub", 0.0, 0.6, 84.0, 30.0, 0.95, 2.0],
		["noise", 0.0, 0.4, 600.0, 140.0, 0.45, 1.8],
		["crackle", 0.03, 0.5, 0.0, 0.0, 0.25, 1.6]]],
	"honk": [0.35, [["tone", 0.0, 0.28, 392.0, 392.0, 0.4, 1.2],
		["tone", 0.0, 0.28, 494.0, 494.0, 0.3, 1.2]]],
	"car_alarm": [1.1, [["tone", 0.0, 0.18, 880.0, 660.0, 0.32, 1.4],
		["tone", 0.24, 0.18, 880.0, 660.0, 0.32, 1.4],
		["tone", 0.48, 0.18, 880.0, 660.0, 0.32, 1.4],
		["tone", 0.72, 0.18, 880.0, 660.0, 0.3, 1.4]]],
	"jump": [0.25, [["tone", 0.0, 0.18, 320.0, 640.0, 0.3, 1.8]]],
	"dash": [0.35, [["noise", 0.0, 0.26, 900.0, 2400.0, 0.4, 1.6],
		["tone", 0.0, 0.2, 500.0, 1100.0, 0.2, 1.8]]],
	"swap": [0.18, [["tone", 0.0, 0.12, 660.0, 990.0, 0.35, 1.8]]],
	"alarm": [0.9, [["tone", 0.0, 0.4, 740.0, 520.0, 0.42, 1.3],
		["tone", 0.42, 0.4, 740.0, 520.0, 0.42, 1.3]]],
	"ui_click": [0.12, [["tone", 0.0, 0.09, 880.0, 1180.0, 0.35, 2.0]]],
	"reload": [0.45, [["tone", 0.0, 0.1, 300.0, 620.0, 0.4, 2.2],
		["noise", 0.16, 0.12, 1800.0, 700.0, 0.35, 2.2],
		["tone", 0.3, 0.1, 520.0, 880.0, 0.35, 2.2]]],
	"empty": [0.15, [["tone", 0.0, 0.1, 1200.0, 700.0, 0.4, 2.2]]],
	"crumble": [1.8, [["noise", 0.0, 1.4, 500.0, 90.0, 0.8, 1.3],
		["sub", 0.0, 1.2, 88.0, 34.0, 0.8, 1.5],
		["crackle", 0.1, 1.5, 0.0, 0.0, 0.5, 1.1]]],
	"scream": [0.6, [["growl", 0.0, 0.5, 980.0, 1420.0, 0.3, 1.4],
		["tone", 0.0, 0.45, 1470.0, 1900.0, 0.16, 1.5]]],
	"thock": [0.3, [["sub", 0.0, 0.16, 240.0, 110.0, 0.65, 2.6],
		["noise", 0.0, 0.1, 1200.0, 400.0, 0.3, 2.4],
		["tone", 0.01, 0.14, 520.0, 300.0, 0.2, 2.4]]],
	"sizzle": [0.35, [["noise", 0.0, 0.28, 5000.0, 1800.0, 0.3, 1.7],
		["tone", 0.0, 0.2, 2400.0, 1600.0, 0.15, 1.9],
		["crackle", 0.0, 0.25, 0.0, 0.0, 0.18, 1.8]]],
}


static func effect_names() -> Array:
	return PROFILES.keys()


static func profile_layer_count(effect: String) -> int:
	if not PROFILES.has(effect):
		return 0
	return (PROFILES[effect][1] as Array).size()


static func get_stream(effect: String) -> AudioStreamWAV:
	if _cache.has(effect):
		return _cache[effect]
	var profile: Array = PROFILES.get(effect,
		[0.2, [["tone", 0.0, 0.15, 440.0, 440.0, 0.4, 1.8]]])
	var stream := _make_layered(float(profile[0]), profile[1])
	_cache[effect] = stream
	return stream


## Mixes the profile layers into one buffer. Noise runs through a one pole
## lowpass whose cutoff follows the layer sweep, crackle is sparse random
## pops for debris and glass, growl is amplitude modulated harmonics.
static func _make_layered(duration: float, layers: Array) -> AudioStreamWAV:
	var frames := int(duration * SAMPLE_RATE)
	var mix := PackedFloat32Array()
	mix.resize(frames)
	var rng := RandomNumberGenerator.new()
	rng.seed = 987123
	for layer in layers:
		var kind := String(layer[0])
		var start := int(float(layer[1]) * SAMPLE_RATE)
		var count := int(float(layer[2]) * SAMPLE_RATE)
		var freq_start := float(layer[3])
		var freq_end := float(layer[4])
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
	data.resize(frames * 2)
	for i in frames:
		var value := clampf(tanh(mix[i] * 0.9), -1.0, 1.0)
		data.encode_s16(i * 2, int(value * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream


static var _music_cache: AudioStreamWAV = null


## A short looping synthwave style chord loop for the menu and gameplay,
## generated once. Four bars of Am, F, C, G arpeggios over a soft bass.
static func get_music_loop() -> AudioStreamWAV:
	if _music_cache != null:
		return _music_cache
	var bars: Array = [
		[220.0, 261.63, 329.63, 440.0],
		[174.61, 220.0, 261.63, 349.23],
		[261.63, 329.63, 392.0, 523.25],
		[196.0, 246.94, 293.66, 392.0],
	]
	var note_time := 0.24
	var total_notes := bars.size() * 8
	var frames := int(note_time * float(total_notes) * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / SAMPLE_RATE
		var note_index := int(t / note_time) % total_notes
		var bar: Array = bars[note_index / 8]
		var step := note_index % 8
		var freq: float = bar[step % 4] * (2.0 if step >= 4 else 1.0)
		var bass: float = bar[0] * 0.5
		var local := fmod(t, note_time) / note_time
		var envelope := pow(1.0 - local, 1.4)
		var sample := sin(TAU * freq * t) * 0.32 * envelope
		sample += sin(TAU * freq * 2.0 * t) * 0.1 * envelope
		sample += sin(TAU * bass * t) * 0.22
		sample += sin(TAU * float(bar[0]) * t) * 0.08
		var value := clampf(sample, -1.0, 1.0)
		data.encode_s16(i * 2, int(value * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames
	_music_cache = stream
	return stream
