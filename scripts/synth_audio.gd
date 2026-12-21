class_name SynthAudio
extends RefCounted
## Procedural sound effects generated as AudioStreamWAV data at runtime.
## No audio files are shipped; every effect is a small synthesized buffer.

const SAMPLE_RATE := 22050

static var _cache: Dictionary = {}


static func get_stream(effect: String) -> AudioStreamWAV:
	if _cache.has(effect):
		return _cache[effect]
	var stream: AudioStreamWAV
	match effect:
		"bazooka":
			stream = _make(0.55, 160.0, 40.0, 0.9, 0.75, 0.5)
		"rocket":
			stream = _make(0.45, 300.0, 90.0, 0.7, 0.55, 0.35)
		"laser":
			stream = _make(0.16, 1400.0, 320.0, 0.45, 0.05, 0.0)
		"sniper":
			stream = _make(0.4, 900.0, 120.0, 0.95, 0.65, 0.2)
		"shotgun":
			stream = _make(0.35, 500.0, 70.0, 0.95, 0.85, 0.3)
		"bow":
			stream = _make(0.22, 700.0, 1400.0, 0.4, 0.08, 0.0)
		"sword":
			stream = _make(0.2, 1800.0, 500.0, 0.5, 0.25, 0.0)
		"explosion":
			stream = _make(0.9, 120.0, 28.0, 1.0, 0.95, 0.8)
		"hit":
			stream = _make(0.12, 420.0, 180.0, 0.55, 0.3, 0.1)
		"core_hit":
			stream = _make(0.3, 880.0, 1760.0, 0.6, 0.05, 0.0)
		"roar":
			stream = _make(1.4, 90.0, 55.0, 1.0, 0.35, 1.0)
		"stomp":
			stream = _make(0.5, 80.0, 34.0, 0.9, 0.6, 0.6)
		"honk":
			stream = _make(0.28, 392.0, 392.0, 0.4, 0.0, 0.0)
		"jump":
			stream = _make(0.18, 320.0, 640.0, 0.3, 0.0, 0.0)
		"dash":
			stream = _make(0.25, 500.0, 1100.0, 0.35, 0.45, 0.0)
		"swap":
			stream = _make(0.12, 660.0, 990.0, 0.35, 0.05, 0.0)
		"alarm":
			stream = _make(0.7, 740.0, 520.0, 0.45, 0.0, 0.0)
		"ui_click":
			stream = _make(0.09, 880.0, 1180.0, 0.35, 0.0, 0.0)
		"reload":
			stream = _make(0.3, 300.0, 620.0, 0.5, 0.45, 0.0)
		"empty":
			stream = _make(0.1, 1200.0, 700.0, 0.4, 0.3, 0.0)
		"crumble":
			stream = _make(1.1, 90.0, 36.0, 0.95, 0.9, 0.4)
		"scream":
			stream = _make(0.5, 980.0, 1420.0, 0.32, 0.08, 0.7)
		_:
			stream = _make(0.15, 440.0, 440.0, 0.4, 0.0, 0.0)
	_cache[effect] = stream
	return stream


## freq_start to freq_end sweep, noise_mix blends white noise, growl adds
## amplitude modulation for monster sounds.
static func _make(duration: float, freq_start: float, freq_end: float,
		volume: float, noise_mix: float, growl: float) -> AudioStreamWAV:
	var frames := int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var noise_state := 0.0
	for i in frames:
		var t := float(i) / float(maxi(frames - 1, 1))
		var freq := lerpf(freq_start, freq_end, t)
		phase += TAU * freq / SAMPLE_RATE
		var tone := sin(phase) + 0.35 * sin(phase * 2.0)
		noise_state = lerpf(noise_state, rng.randf_range(-1.0, 1.0), 0.35)
		var sample := lerpf(tone * 0.75, noise_state, noise_mix)
		if growl > 0.0:
			sample *= 1.0 - growl * 0.45 * (0.5 + 0.5 * sin(TAU * 13.0 * float(i) / SAMPLE_RATE))
		var envelope := pow(1.0 - t, 1.6) * minf(1.0, t * 40.0)
		var value := clampf(sample * envelope * volume, -1.0, 1.0)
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
