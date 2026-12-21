class_name EventBus
extends Node


signal run_started(continue_run: bool)
signal run_ended(player_won: bool)
signal destruction_changed(percent: float)
signal monster_damaged(zone: String, damage: float)
signal weapon_equipped(index: int)

