class_name EventBus
extends Node
## Cross module signals. Emitters never reach into listeners, listeners
## connect in setup. New 0.4.0 signals are additive: old listeners keep
## working, HUD, save and audio workers subscribe to what they render.


signal run_started(continue_run: bool)
signal run_ended(player_won: bool)
signal destruction_changed(percent: float)
signal monster_damaged(zone: String, damage: float)
signal weapon_equipped(index: int)

# Weapons and build.
signal weapon_unlocked(index: int, weapon_id: String)
signal weapon_locked_attempt(index: int, weapon_id: String)
signal weapon_upgraded(index: int, tier: int)
signal ammo_changed(index: int, magazine: int, reserve: int)
signal heat_changed(heat: float, overheated: bool)
signal charge_changed(fraction: float)
signal pickup_collected(kind: String)
signal reward_offered(context: String, choices: Array)
signal reward_chosen(reward_id: String)

# Monster and body parts.
signal monster_phase_changed(phase: int)
signal monster_staggered(staggers_done: int)
signal body_part_stage(part: String, stage: int)
signal monster_adapted(weapon_id: String)
signal monster_attack(attack: String)
signal monster_retreated(act_index: int)

# Run director, objectives and checkpoints.
signal act_started(act_index: int, act_id: String)
signal objective_changed(act_index: int, objective: String, progress: float, target: float)
signal objective_completed(act_index: int, objective: String)
signal city_event(event_id: String, district: String)
signal checkpoint_saved(act_index: int)
signal checkpoint_restored(act_index: int, reason: String)

# Player risk and score.
signal player_died(deaths: int)
signal player_respawned
signal score_changed(score: int)
