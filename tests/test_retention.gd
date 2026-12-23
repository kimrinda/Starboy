extends "res://tests/test_harness.gd"
## Retention suite: the 25 to 35 minute run structure, balance caps,
## persistent wounds, save envelope, city zones and audio states.
## Run with: godot --headless --path . --script tests/test_retention.gd

const Synth := preload("res://systems/audio/synth_audio.gd")
const Director := preload("res://systems/progression/run_director.gd")


func _init() -> void:
	_test_run_structure()
	_test_balance()
	_test_monster_phases_and_parts()
	_test_save_envelope()
	_test_city_and_audio()
	finish("RETENTION", 52)


func _test_run_structure() -> void:
	check(GameStateRules.act_count() == 7, "run has seven acts")
	var first := GameStateRules.act(0)
	var last := GameStateRules.act(6)
	check(float(first["target_start"]) == 0.0, "run starts at minute zero")
	check(float(last["target_end"]) >= 1500.0
		and float(last["target_end"]) <= 2100.0,
		"target run length is 25 to 35 minutes")
	var objectives := {}
	for i in GameStateRules.act_count():
		objectives[String(GameStateRules.act(i)["objective"])] = true
	check(objectives.has("stagger") and objectives.has("defend")
		and objectives.has("rescue") and objectives.has("part_break")
		and objectives.has("kill"), "objectives change across acts")
	check(GameStateRules.reward_choices("unlock_choice_1", []).size() == 3,
		"first reward offers three choices")
	check(GameStateRules.reward_choices("build_choice_2", ["rocket"]).size() == 3,
		"build reward offers three choices")
	check(GameStateRules.run_grade(5.0, 0, 15, 1500.0, 0, 0) == "S",
		"clean fast save grades S")
	check(GameStateRules.run_grade(55.0, 8, 0, 2400.0, 4, 3) == "D",
		"ruined slow save grades D")
	check(GameStateRules.act_pressure(6, 600.0)
		> GameStateRules.act_pressure(0, 0.0),
		"pressure ramps by climax")
	check(Director.phase_for_elapsed(0.0)["id"] != Director.phase_for_elapsed(1700.0)["id"],
		"HUD timeline phases advance")
	check(Director.reward_choices(0, {}).size() == 3,
		"fallback reward pool offers three")


func _test_balance() -> void:
	var laser_dps := WeaponData.sustained_dps(1)
	check(laser_dps < 70.0, "laser sustained DPS is capped by heat")
	check(WeaponData.sustained_dps(3) > laser_dps,
		"sniper beats laser sustained with scarce ammo")
	check(WeaponData.sustained_dps(0) > 45.0,
		"bazooka remains a real stagger tool")
	var reloads := {}
	for i in WeaponData.weapon_count():
		reloads[float(WeaponData.weapon(i)["reload_time"])] = true
	check(reloads.size() >= 4, "reload times vary by weapon role")
	check(int(WeaponData.weapon(1).get("reserve_start", 0)) > 0,
		"laser reserve ammo is finite")
	check(MonsterCombatRules.MONSTER_MAX_HP >= 15000.0,
		"monster HP supports a long run")
	check(MonsterCombatRules.ACT_HP_FLOORS.size() == GameStateRules.act_count(),
		"every act has an HP floor")
	check(float(MonsterCombatRules.ACT_HP_FLOORS[6]) == 0.0,
		"climax floor allows the kill")
	check(MonsterCombatRules.stagger_threshold(4)
		> MonsterCombatRules.stagger_threshold(0),
		"stagger cost scales across the run")


func _test_monster_phases_and_parts() -> void:
	check(MonsterCombatRules.phase_for_hp(MonsterCombatRules.MONSTER_MAX_HP) == 1,
		"full HP is phase one")
	check(MonsterCombatRules.phase_for_hp(MonsterCombatRules.MONSTER_MAX_HP * 0.5) == 2,
		"half HP is phase two")
	check(MonsterCombatRules.phase_for_hp(MonsterCombatRules.MONSTER_MAX_HP * 0.2) == 3,
		"low HP is phase three enrage")
	var healthy := MonsterCombatRules.part_consequences({})
	var hurt := MonsterCombatRules.part_consequences({
		"eye": 2, "jaw": 2, "arm_left": 2, "leg_left": 2, "core": 2})
	check(float(hurt.get("turn_multiplier", 1.0)) < float(healthy.get("turn_multiplier", 1.0)),
		"eye damage slows monster turning")
	check(float(hurt.get("bite_damage", 99.0)) < float(healthy.get("bite_damage", 99.0)),
		"jaw damage weakens bite")
	check(float(hurt.get("speed_multiplier", 1.0)) < float(healthy.get("speed_multiplier", 1.0)),
		"leg damage causes persistent limp")
	check(float(hurt.get("core_damage_multiplier", 1.0))
		> float(healthy.get("core_damage_multiplier", 1.0)),
		"core cracks raise core damage")


func _test_save_envelope() -> void:
	var state := {"version": "0.4.0", "timer": 900.0, "weapon_index": 2,
		"monster_hp": 12000.0,
		"game_state": {"act_index": 3, "score": 4200},
		"checkpoint": {"label": "Act 4", "act_index": 3,
			"run_checkpoint": {"game_state": {"act_index": 3}}}}
	var text := SaveFormat.serialize_run(state)
	var loaded := SaveFormat.deserialize_with_status(text)
	check(bool(loaded["ok"]), "schema 2 save loads")
	check(int(loaded["data"]["game_state"]["act_index"]) == 3,
		"act state survives save round trip")
	check(int(loaded["data"]["checkpoint"]["run_checkpoint"]["game_state"]["act_index"]) == 3,
		"checkpoint snapshot survives save round trip")
	var corrupt := text.replace("4200", "9999")
	check(not bool(SaveFormat.deserialize_with_status(corrupt)["ok"]),
		"checksum catches edited save")
	var legacy := SaveFormat.deserialize_with_status(JSON.stringify({
		"version": "0.3.1", "timer": 120.0, "weapon_index": 1,
		"monster_hp": 3000.0}))
	check(bool(legacy["ok"]) and bool(legacy["migrated"]),
		"legacy plain save migrates")
	check(not bool(SaveFormat.deserialize_with_status(
		JSON.stringify({"timer": "soon"}))["ok"]),
		"strict validation rejects wrong types")


func _test_city_and_audio() -> void:
	check(EnvironmentData.ZONES.size() >= 6, "city has six districts")
	check(EnvironmentData.PICKUP_LOCATIONS.size() >= 12,
		"pickup routes reward movement")
	check(EnvironmentData.RESCUE_EXITS.size() >= 5,
		"rescue exits exist per district")
	check(EnvironmentData.NAMED_BUILDINGS.size() >= 8,
		"named buildings anchor protect objectives")
	check(Synth.MUSIC_STATES.size() >= 8, "music has intensity states")
	for state_name in ["menu", "calm", "combat", "kneel", "enrage",
			"climax", "victory", "defeat"]:
		check(state_name in Synth.MUSIC_STATES, "music state %s exists" % state_name)
	check(Synth.AMBIENCE_KINDS.size() >= 5, "ambience layers exist")
	var workflow := FileAccess.get_file_as_string(
		"res://.github/workflows/release.yml")
	check(workflow.contains("ANDROID_KEYSTORE_BASE64"),
		"release workflow reads persistent Android secret")
	check(workflow.contains("SHA256SUMS"), "release workflow publishes checksums")
	check(workflow.contains("test_retention") or workflow.contains("retention"),
		"release workflow runs retention suite")
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	check(presets.contains("version/code=12"), "Android version code raised")
	check(presets.contains("application/product_version=\"0.11.0\""),
		"Windows product version is 0.11.0")
