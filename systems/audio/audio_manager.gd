class_name AudioManager
extends Node

const Synth := preload("res://systems/audio/synth_audio.gd")

var game_state: Node

func setup(dependencies: Dictionary) -> void:
	game_state = dependencies["state"]

var music_player: AudioStreamPlayer
var audio_pool: Array = []
var audio_index := 0

func _setup_audio_buses() -> void:
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, "Master")
	music_player = AudioStreamPlayer.new()
	music_player.bus = "Music"
	music_player.stream = Synth.get_music_loop()
	add_child(music_player)
	music_player.play()

func build_pool() -> void:
	for i in 14:
		var player_node := AudioStreamPlayer.new()
		player_node.bus = "SFX"
		add_child(player_node)
		audio_pool.append(player_node)

func play_sound(effect: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if audio_pool.is_empty():
		return
	var node: AudioStreamPlayer = audio_pool[audio_index]
	audio_index = (audio_index + 1) % audio_pool.size()
	node.stream = Synth.get_stream(effect)
	node.volume_db = volume_db
	node.pitch_scale = pitch * game_state.rng.randf_range(0.96, 1.04)
	node.play()


# --- Settings and save -----------------------------------------------------
