class_name GameState
extends Node

var rng := RandomNumberGenerator.new()
var state := "menu" # menu, loading, playing, paused, settings, help, over
var settings_return := "menu"
var elapsed := 0.0
var autosave_timer := 0.0
var menu_orbit := 0.0
var game_over := false
var won := false
var effect_cap := 56
var particle_scale := 1.0

func _init() -> void:
	rng.seed = 987654

