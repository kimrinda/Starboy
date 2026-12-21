extends SceneTree
## Runtime smoke: boot the real scene, start a run, force the first
## reward, save and reload state, then quit. Headless software rendering
## only, never device proof.

var failures := 0
var checks := 0


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", label)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene: PackedScene = load("res://scenes/main/main.tscn")
	check(scene != null, "main scene loads")
	var main: Node = scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var deps: Dictionary = main.dependencies
	check(not deps.is_empty(), "dependencies wired")
	var registry: Node = deps["registry"]
	check(registry.destructibles.size() >= 50, "city destructibles registered")
	check(registry.pickups.size() >= 12, "city pickups registered")
	check(registry.zones.size() >= 6, "city zones forwarded")
	check(deps["npc"].npcs.size() == 22, "22 NPCs alive")
	check(deps["traffic"].cars.size() >= 20, "traffic includes parked cars")
	var manager: Node = deps["manager"]
	manager._start_run(false)
	# Loading steps plus a 0.25 second ready timer: poll for the real
	# transition instead of assuming a fixed number of headless frames.
	for i in 600:
		if String(deps["state"].state) == "playing" \
				and deps["hud"].hud_root.visible:
			break
		await process_frame
	check(String(deps["state"].state) == "playing", "new game reaches playing")
	check(deps["hud"].hud_root.visible, "HUD visible in run")
	check(not deps["weapons"].is_unlocked(2), "rocket starts locked")
	check(deps["weapons"].is_unlocked(1), "laser starts unlocked")
	# Force first objective completion through the director snapshot path.
	# Wait for the first director tick (checkpoint capture) first, then
	# poll for the reward instead of assuming a fixed frame budget.
	for i in 240:
		if not deps["state"].checkpoint.is_empty():
			break
		await process_frame
	deps["monster"].staggers_done = 1
	for i in 240:
		if not deps["state"].pending_reward_choices.is_empty() \
				and deps["hud"].reward_panel.visible:
			break
		await process_frame
	check(not deps["state"].pending_reward_choices.is_empty(),
		"first stagger offers reward choices")
	check(deps["hud"].reward_panel.visible, "reward panel shows choices")
	var choice := String(deps["state"].pending_reward_choices[0]) \
		if not deps["state"].pending_reward_choices.is_empty() else "none"
	if choice != "none":
		deps["hud"]._choose_reward(0)
	await process_frame
	check(deps["state"].pending_reward_choices.is_empty(),
		"reward choice consumed: " + choice)
	check(not get_tree_paused(), "reward choice unpauses")
	# Pause, resume, radial, weapon fire.
	manager._set_paused(true)
	check(String(deps["state"].state) == "paused", "pause works")
	manager._set_paused(false)
	check(String(deps["state"].state) == "playing", "resume works")
	deps["radial"]._open_radial(false)
	check(deps["radial"].radial_open, "radial opens")
	deps["radial"]._close_radial(false)
	var hp_before: float = deps["monster"].monster_hp
	deps["monster_combat"]._damage_monster(120.0, "knee",
		deps["monster"].monster_root.position + Vector3(0, 6, 2), "bazooka", "leg_left")
	check(deps["monster"].monster_hp < hp_before, "monster takes damage")
	# Save and reload through the real envelope.
	var saved: bool = deps["save"]._save_run()
	check(saved, "save writes: " + String(deps["save"].last_save_error))
	var loaded: Dictionary = deps["save"]._load_run_data()
	check(not loaded.is_empty(), "save reloads")
	check(loaded.has("game_state"), "save carries act state")
	check(String(loaded.get("checkpoint", {}).get("label", "")) != "",
		"save carries checkpoint label")
	# Performance snapshot from the live scene.
	var perf := load("res://systems/performance/performance_metrics.gd")
	var snap: Dictionary = perf.snapshot()
	check(int(snap.get("node_count", 0)) > 500, "performance snapshot counts nodes")
	print("STARBOY SMOKE ", "PASSED" if failures == 0 else "FAILED",
		" (", checks, " checks, nodes=", snap.get("node_count", 0),
		" draw_calls=", snap.get("draw_calls", -1), ")")
	quit(1 if failures > 0 else 0)


func get_tree_paused() -> bool:
	return paused
